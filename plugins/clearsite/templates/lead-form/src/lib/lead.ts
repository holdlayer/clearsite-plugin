import { PRODUCTION_HOST } from './lead-config';

export type Lead = {
  name: string;
  contact: string;
  message: string;
  page: string;
  utm: Record<string, string>;
  at: string;
  test: string | null;
};
export type Parsed = { kind: 'ok'; lead: Lead } | { kind: 'spam' } | { kind: 'invalid' };
export type TurnstileMode = 'off' | 'on' | 'half';

const TEST_CODE = /^[A-Z0-9]{6}$/;
export const UTM_KEYS = ['utm_source', 'utm_medium', 'utm_campaign', 'utm_term', 'utm_content'];
const MAX = 2000;
const field = (f: FormData, k: string) => String(f.get(k) ?? '').trim().slice(0, MAX);

// Only a path on this site; "//host" and "/\host" are other sites to a browser.
export function pageOf(f: FormData): string {
  const p = field(f, 'page');
  if (!p.startsWith('/')) return '/';
  const u = new URL(p, 'https://site.invalid');
  return u.host === 'site.invalid' ? u.pathname : '/';
}

// The honeypot field is hidden from people; anything in it came from a bot.
export function parseLead(f: FormData, now: Date): Parsed {
  if (field(f, 'website') !== '') return { kind: 'spam' };
  const name = field(f, 'name');
  const contact = field(f, 'contact');
  if (!name || !contact) return { kind: 'invalid' };
  const utm: Record<string, string> = {};
  for (const k of UTM_KEYS) {
    const v = field(f, k);
    if (v) utm[k] = v;
  }
  const code = field(f, 'cs_test');
  return {
    kind: 'ok',
    lead: {
      name,
      contact,
      message: field(f, 'message'),
      page: pageOf(f),
      utm,
      at: now.toISOString(),
      test: TEST_CODE.test(code) ? code : null,
    },
  };
}

// The subject never carries answers, so anything that reads subjects sees only the page and a test code.
export function emailFor(lead: Lead): { subject: string; text: string } {
  const subject = `New lead from ${lead.page}${lead.test ? ` [test ${lead.test}]` : ''}`;
  const utm = Object.entries(lead.utm).map(([k, v]) => `${k}: ${v}`);
  const text = [
    `Name: ${lead.name}`,
    `Phone or email: ${lead.contact}`,
    '',
    lead.message || '(no message)',
    '',
    `Page: ${lead.page}`,
    ...utm,
    `Sent: ${lead.at}`,
  ].join('\n');
  return { subject, text };
}

// Half-set sends without checking, so no order of setting the key and the secret leaves a check with no widget.
// Only the production host shows the widget and gets the secret, so elsewhere a half-set pair is just off.
export function turnstileMode(siteKey: string, hasSecret: boolean, host: string): TurnstileMode {
  if (siteKey && hasSecret) return 'on';
  if (!siteKey && !hasSecret) return 'off';
  return host === PRODUCTION_HOST ? 'half' : 'off';
}
