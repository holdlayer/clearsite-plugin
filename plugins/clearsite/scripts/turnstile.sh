#!/usr/bin/env bash
# Usage: turnstile.sh <root> <worker> <base>
# Run in the site's checkout, after git fetch origin <base>. Tells whether Turnstile is on, off, or half set on
# production: the site key is what <root>/src/lib/lead-config.ts holds on origin/<base>, and the secret is whether
# wrangler secret list shows TURNSTILE_SECRET on <worker> (names only). Set CLOUDFLARE_ACCOUNT_ID first when the
# login sees more than one account.
# The last line is "RESULT: on", "RESULT: off", "RESULT: half", or "RESULT: error".
set -euo pipefail

fail() {
  echo "$1"
  echo "RESULT: error"
  exit 0
}

root="${1:-}" worker="${2:-}" base="${3:-}"
[[ -n "$root" && -n "$worker" && -n "$base" ]] || fail "usage: turnstile.sh <root> <worker> <base>"
prefix=""
[[ "$root" == . ]] || prefix="${root%/}/"
config="${prefix}src/lib/lead-config.ts"

text="$(git show "origin/$base:$config" 2>/dev/null)" || fail "$config is not on origin/$base, so the site has no lead form there."
pattern="^export const TURNSTILE_SITE_KEY(: string)? = '([^']*)';[[:space:]]*\$"
[[ "$(grep -cE "$pattern" <<<"$text" || true)" == 1 ]] \
  || fail "$config on origin/$base has no single TURNSTILE_SITE_KEY line in the template's form."
key="$(sed -nE "s/$pattern/\\2/p" <<<"$text")"

err="$(mktemp)"
trap 'rm -f "$err"' EXIT
# Word splitting is wanted: the default is two words.
# shellcheck disable=SC2086
if ! list="$(cd "$root" && ${CLEARSITE_WRANGLER:-npx wrangler} secret list --name "$worker" --format json 2>"$err")"; then
  msg="$(sed -E $'s/\x1b\\[[0-9;]*m//g' "$err" | grep -E 'ERROR|not found|Authentication' | head -1 || true)"
  fail "wrangler secret list failed: ${msg:-$(tail -1 "$err")}"
fi
has="$(jq -r 'if type == "array" then (any(.[]; .name == "TURNSTILE_SECRET") | tostring) else "bad" end' <<<"$list" 2>/dev/null || echo bad)"
[[ "$has" == true || "$has" == false ]] || fail "wrangler secret list printed something other than a list of secrets."

if [[ -n "$key" ]]; then echo "site key: set on $base ($key)"; else echo "site key: empty on $base"; fi
if [[ "$has" == true ]]; then echo "secret: set"; else echo "secret: not set"; fi
if [[ -n "$key" && "$has" == true ]]; then
  echo "turnstile: on"
  echo "RESULT: on"
elif [[ -z "$key" && "$has" == false ]]; then
  echo "turnstile: off"
  echo "RESULT: off"
elif [[ -n "$key" ]]; then
  echo "turnstile: half (the site key is set, the secret is missing)"
  echo "RESULT: half"
else
  echo "turnstile: half (the secret is set, the site key is missing)"
  echo "RESULT: half"
fi
