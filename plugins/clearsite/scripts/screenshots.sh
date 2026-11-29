#!/usr/bin/env bash
# Usage: screenshots.sh <base-url> <out-dir> <page-path>...
# For each page (such as / or /services), writes <out-dir>/<page>/ with phone-NN.png (390x844) and desktop-NN.png
# (1440x900), one per screen from top to bottom, plus phone-text.txt and desktop-text.txt (the visible text).
# The page folder is "home" for /, else the path with "/" as "-".
# The last line is "RESULT: saved", "RESULT: unreachable" (a cloud session's network allowlist, DNS, or a down host),
# or "RESULT: error".
set -euo pipefail

# Any other failure, such as agent-browser or npx failing, still ends with a RESULT line. It goes to fd 3, because
# bash 3.2 runs the trap with the failed command's ">/dev/null" still in place.
exec 3>&1
done_result=""
trap 'rc=$?; ((rc == 0)) || [[ -n "$done_result" ]] || echo "RESULT: error" >&3' EXIT

usage="usage: screenshots.sh <base-url> <out-dir> <page-path>..."
(($# >= 3)) || { echo "$usage"; exit 1; }
base_url="$1"
out="$2"
shift 2
base_url="${base_url%/}"
host="$(sed -E 's#^[a-z]+://##; s#[/:?].*$##' <<<"$base_url")"

if command -v agent-browser >/dev/null 2>&1; then
  ab_cmd=(agent-browser)
else
  ab_cmd=(npx -y agent-browser@0.43.0)
fi

# A cloud session's proxy refuses hosts outside its allowlist. Say which host, so the owner can allow it.
unreachable() {
  echo "cannot reach host: $host ($1)"
  echo "RESULT: unreachable"
  done_result=yes
  exit 1
}

reach="$(curl -sS -o /dev/null --max-time 30 "$base_url/" 2>&1)" \
  || unreachable "$(tail -1 <<<"$reach" | sed 's/^curl: ([0-9]*) //')"

shoot() {
  local url="$1" dir="$2" name="$3" width="$4" height="$5"
  local session="shots-$name-$$-$RANDOM"
  ab() { "${ab_cmd[@]}" --session "$session" "$@"; }
  # The last all-digit line, so a notice printed around the value is not read as part of it.
  page_height() {
    local h
    h="$(ab eval "document.documentElement.scrollHeight" | tr -d '\r' | grep -E '^[0-9]+$' | tail -1 || true)"
    [[ -n "$h" ]] || { echo "could not read the page height of $url" >&3; exit 1; }
    echo "$h"
  }

  ab set viewport "$width" "$height" >/dev/null
  local opened
  if ! opened="$(ab open "$url" 2>&1)"; then
    ab close >/dev/null 2>&1 || true
    if grep -q 'ERR_TUNNEL_CONNECTION_FAILED\|ERR_PROXY' <<<"$opened"; then
      unreachable "$(grep -o 'net::ERR_[A-Z_]*' <<<"$opened" | head -1)"
    fi
    echo "could not open $url: $(tail -1 <<<"$opened")"
    exit 1
  fi
  # Covers web fonts and scripts that paint after load.
  ab wait 1500 >/dev/null

  # Scroll through once, so content that loads on scroll is there for the screenshots.
  local total y=0
  total="$(page_height)"
  while (( y < total )); do
    ab eval "window.scrollTo(0, $y)" >/dev/null
    ab wait 300 >/dev/null
    y=$(( y + height / 2 ))
    total="$(page_height)"
  done

  local i=0
  y=0
  while (( y < total )); do
    ab eval "window.scrollTo(0, $y)" >/dev/null
    ab wait 400 >/dev/null
    ab screenshot "$dir/$(printf '%s-%02d.png' "$name" "$i")" >/dev/null
    i=$(( i + 1 ))
    y=$(( y + height ))
  done

  ((i > 0)) || { echo "no screenshots taken of $url at $name width"; exit 1; }
  ab get text body > "$dir/$name-text.txt"
  ab close >/dev/null
  echo "  $name: $i screenshots, page height ${total}px"
}

stamp="$(date +%s)"
for page in "$@"; do
  [[ "$page" == /* ]] || page="/$page"
  folder="$(sed -E 's#^/+##; s#/+$##; s#/+#-#g; s#[^A-Za-z0-9._-]#-#g; s#\.\.+#-#g' <<<"$page")"
  [[ -n "$folder" ]] || folder=home
  dir="$out/$folder"
  mkdir -p "$dir"
  # A unique query string gets past caches.
  sep='?'; [[ "$page" == *\?* ]] && sep='&'
  url="$base_url$page${sep}check=$stamp"
  code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 30 "$url" || true)"
  echo "page $page (HTTP $code) -> $dir"
  shoot "$url" "$dir" phone 390 844
  shoot "$url" "$dir" desktop 1440 900
done
echo "Saved in $out"
echo "RESULT: saved"
done_result=yes
