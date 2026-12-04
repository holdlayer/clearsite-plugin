// Leads are sent from this address, on the domain Cloudflare Email Sending is set up for.
export const LEAD_FROM = '';
// The host of the live site, such as example.com. Only this host shows the Turnstile widget.
export const PRODUCTION_HOST = '';
// The Turnstile widget's site key (public). Empty turns Turnstile off.
// Typed string: as a literal type, a set key fails the form's comparison with '' in astro check.
export const TURNSTILE_SITE_KEY: string = '';
