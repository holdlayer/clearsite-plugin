import { emailFor, pageOf, parseLead, turnstileMode, type Lead } from '../src/lib/lead';
import { LEAD_FROM, TURNSTILE_SITE_KEY } from '../src/lib/lead-config';

// Minimal shapes of the bindings, so the site needs no Workers type package.
type Env = {
  ASSETS: { fetch(req: Request): Promise<Response> };
  EMAIL: { send(msg: { to: string; from: string; subject: string; text: string }): Promise<{ messageId: string }> };
  LEAD_LIMIT: { limit(o: { key: string }): Promise<{ success: boolean }> };
  LEAD_TO?: string;
  TURNSTILE_SECRET?: string;
};
type Delivered = { ok: true; id: string } | { ok: false; code: string };

// The one place a lead leaves the site. A paid sender or a second destination goes here.
async function deliver(env: Env, lead: Lead): Promise<Delivered> {
  if (!env.LEAD_TO) return { ok: false, code: 'NO_RECIPIENT' };
  const { subject, text } = emailFor(lead);
  try {
    const r = await env.EMAIL.send({ to: env.LEAD_TO, from: LEAD_FROM, subject, text });
    return { ok: true, id: r.messageId };
  } catch (e) {
    const err = e as { code?: string; name?: string };
    return { ok: false, code: err.code ?? err.name ?? 'SEND_FAILED' };
  }
}

async function turnstileOk(secret: string, token: string, ip: string): Promise<boolean> {
  if (!token) return false;
  const body = new FormData();
  body.set('secret', secret);
  body.set('response', token);
  if (ip) body.set('remoteip', ip);
  try {
    const r = await fetch('https://challenges.cloudflare.com/turnstile/v0/siteverify', { method: 'POST', body });
    const j = (await r.json()) as { success?: boolean };
    return j.success === true;
  } catch {
    return false;
  }
}

const back = (url: URL, page: string, status: string) =>
  Response.redirect(new URL(`${page}?lead=${status}`, url).toString(), 303);
// Logs carry outcomes only, never what the visitor typed or the recipient.
const log = (o: Record<string, unknown>) => console.log(JSON.stringify({ op: 'lead', ...o }));

export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    const url = new URL(req.url);
    if (url.pathname !== '/api/lead') return env.ASSETS.fetch(req);
    if (req.method !== 'POST') return new Response('Method not allowed', { status: 405 });
    let f: FormData;
    try {
      f = await req.formData();
    } catch {
      log({ outcome: 'invalid' });
      return back(url, '/', 'invalid');
    }
    const page = pageOf(f);
    const ip = req.headers.get('cf-connecting-ip') ?? '';
    const { success } = await env.LEAD_LIMIT.limit({ key: ip || 'unknown' });
    if (!success) {
      log({ outcome: 'rate-limited' });
      return back(url, page, 'busy');
    }
    const parsed = parseLead(f, new Date());
    // A bot is told it worked, so it learns nothing.
    if (parsed.kind === 'spam') {
      log({ outcome: 'honeypot' });
      return back(url, page, 'sent');
    }
    if (parsed.kind === 'invalid') {
      log({ outcome: 'invalid' });
      return back(url, page, 'invalid');
    }
    const mode = turnstileMode(TURNSTILE_SITE_KEY, !!env.TURNSTILE_SECRET, url.hostname);
    if (mode === 'half') log({ outcome: 'config', warning: 'turnstile half set: key and secret must both be set or both empty' });
    if (mode === 'on' && !(await turnstileOk(env.TURNSTILE_SECRET!, String(f.get('cf-turnstile-response') ?? ''), ip))) {
      log({ outcome: 'turnstile-failed', test: parsed.lead.test });
      return back(url, page, 'invalid');
    }
    const d = await deliver(env, parsed.lead);
    log(d.ok
      ? { outcome: 'sent', id: d.id, test: parsed.lead.test, turnstile: mode }
      : { outcome: 'send-failed', code: d.code, test: parsed.lead.test, turnstile: mode });
    return back(url, page, d.ok ? 'sent' : 'error');
  },
};
