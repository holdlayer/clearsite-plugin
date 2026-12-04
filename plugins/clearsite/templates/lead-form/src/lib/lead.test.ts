import { describe, expect, it, vi } from 'vitest';
import { emailFor, parseLead, turnstileMode } from './lead';

// The tests pass whether or not the site's config is filled in yet.
vi.mock('./lead-config', () => ({ PRODUCTION_HOST: 'example.com' }));

const now = new Date('2026-12-04T15:00:00Z');
const form = (o: Record<string, string>) => {
  const f = new FormData();
  for (const [k, v] of Object.entries(o)) f.set(k, v);
  return f;
};
const live = 'example.com';
const preview = 'abc123-site.owner.workers.dev';

describe('parseLead', () => {
  it('treats a filled honeypot as spam', () => {
    expect(parseLead(form({ name: 'a', contact: 'b', website: 'x' }), now)).toEqual({ kind: 'spam' });
  });
  it('needs a name and a way to reach the visitor', () => {
    expect(parseLead(form({ name: 'a' }), now).kind).toBe('invalid');
  });
  it('keeps page, utm, and a well-formed test code', () => {
    const p = parseLead(form({ name: 'A', contact: 'a@x.test', page: '/contact', utm_source: 'g', cs_test: 'SPK002' }), now);
    expect(p).toMatchObject({ kind: 'ok', lead: { page: '/contact', utm: { utm_source: 'g' }, test: 'SPK002' } });
  });
  it('drops a malformed test code and an off-site page', () => {
    for (const page of ['https://evil.test', '//evil.test', '/\\evil.test']) {
      const p = parseLead(form({ name: 'A', contact: 'b', page, cs_test: 'bad code' }), now);
      expect(p).toMatchObject({ kind: 'ok', lead: { page: '/', test: null } });
    }
  });
});

describe('emailFor', () => {
  it('keeps answers out of the subject', () => {
    const p = parseLead(form({ name: 'Secret Name', contact: 'c', message: 'secret', page: '/contact', cs_test: 'SPK002' }), now);
    if (p.kind !== 'ok') throw new Error('expected ok');
    const e = emailFor(p.lead);
    expect(e.subject).toBe('New lead from /contact [test SPK002]');
    expect(e.text).toContain('Secret Name');
  });
});

describe('turnstileMode', () => {
  it('is on only with both key and secret', () => {
    expect(turnstileMode('k', true, live)).toBe('on');
    expect(turnstileMode('', false, live)).toBe('off');
    expect(turnstileMode('k', false, live)).toBe('half');
  });
  it('is off on a preview, which has the key but never the secret', () => {
    expect(turnstileMode('k', false, preview)).toBe('off');
  });
  it('is half with a secret and no key on the production host', () => {
    expect(turnstileMode('', true, live)).toBe('half');
  });
});
