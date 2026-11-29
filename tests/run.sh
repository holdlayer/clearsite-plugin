#!/usr/bin/env bash
# Runs the tests for plugins/clearsite/scripts: bash tests/run.sh
# GitHub is replaced by tests/bin/gh, which serves tests/fixtures/gh. Each case runs under every bash found,
# because macOS ships bash 3.2 as /bin/bash.
set -uo pipefail

tests="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(dirname "$tests")"
scripts="$repo_root/plugins/clearsite/scripts"
comments="$tests/fixtures/comments"
export PATH="$tests/bin:$PATH" GH_FIXTURES="$tests/fixtures/gh"
GH_LOG="$(mktemp)"
export GH_LOG
trap 'rm -f "$GH_LOG"' EXIT

H=a631703ff27ec44a122fee0bcdd61dcce45985cb
passed=0 failed=0 name="" out=""

run() {
  name="$1"; shift
  : > "$GH_LOG"
  out="$("$@" 2>&1)"
}
pass() { passed=$((passed + 1)); }
fail() {
  failed=$((failed + 1))
  echo "FAIL [$shell] $name: $1"
  sed 's/^/    | /' <<<"$out"
}
has() { if grep -Fxq -- "$1" <<<"$out"; then pass; else fail "missing line: $1"; fi; }
contains() { if grep -Fq -- "$1" <<<"$out"; then pass; else fail "missing text: $1"; fi; }
lacks() { if grep -Fq -- "$1" <<<"$out"; then fail "unexpected text: $1"; else pass; fi; }
last_is() { if [[ "$(tail -1 <<<"$out")" == "$1" ]]; then pass; else fail "last line is not: $1"; fi; }

parser_cases() {
  run "Markdown table (wrangler versions upload)" "$shell" "$scripts/preview.sh" 4c3845fe80436b1e3c623525568d040273dd37e5 < "$comments/markdown-table.md"
  has "preview link: https://3a979a5d-site-a.owner.workers.dev"
  has "branch link: https://feature-a-site-a.owner.workers.dev"

  run "Markdown table (wrangler versions upload), older commit" "$shell" "$scripts/preview.sh" 1234567890abcdef < "$comments/markdown-table.md"
  has "preview link: pending (the preview comment does not show 1234567 yet)"
  lacks "workers.dev"

  run "HTML table (wrangler preview), headline commit" "$shell" "$scripts/preview.sh" 1476c08 < "$comments/html-table-lagging-headline.html"
  has "preview link: https://a63f313f-site-b.owner.workers.dev"
  has "branch link: https://feature-b-site-b.owner.workers.dev"

  run "HTML table (wrangler preview), lagging headline" "$shell" "$scripts/preview.sh" 18fff3a5b52a141bd598ddc84dc670f8641849c0 < "$comments/html-table-lagging-headline.html"
  has "preview link: https://89702248-site-b.owner.workers.dev"
  lacks "branch link:"

  run "pilot, one commit" "$shell" "$scripts/preview.sh" 4b34cd36dd4a8780ac67edd2cdca107210cd60f6 < "$comments/pilot-one-commit.html"
  has "preview link: https://6ecfd2f7-site-c.owner.workers.dev"

  run "pilot, head still building" "$shell" "$scripts/preview.sh" "$H" < "$comments/pilot-mid-build.html"
  has "preview link: pending (the preview of a631703 is not ready yet)"
  lacks "workers.dev"

  run "pilot, head built" "$shell" "$scripts/preview.sh" "$H" < "$comments/pilot-built.html"
  has "preview link: https://2e94c731-site-c.owner.workers.dev"
  has "branch link: https://test-preview-comment-site-c.owner.workers.dev"

  run "pilot, head row has a URL but its deployment failed" "$shell" "$scripts/preview.sh" "$H" < "$comments/pilot-deploy-failed.derived.html"
  has "preview link: pending (the preview of a631703 is not ready yet)"

  run "pilot, comment for an older commit" "$shell" "$scripts/preview.sh" "$H" < "$comments/pilot-one-commit.html"
  has "preview link: pending (the preview comment does not show a631703 yet)"

  run "Markdown table, row for another Worker" "$shell" "$scripts/preview.sh" 4c3845fe80436b1e3c623525568d040273dd37e5 other-worker < "$comments/markdown-table.md"
  has "preview link: pending (the preview comment does not show 4c3845f yet)"

  run "no comment yet" "$shell" "$scripts/preview.sh" "$H" < /dev/null
  has "preview link: pending (no preview comment yet)"
}

matcher_cases() {
  run "directory entry" "$shell" "$scripts/protected.sh" 1 --repo o/r
  has "protected files changed: .github/workflows/ci.yml"
  last_is "RESULT: protected"

  run "lockfile" "$shell" "$scripts/protected.sh" 2 --repo o/r
  has "protected files changed: package-lock.json"
  last_is "RESULT: protected"

  run "files outside the list" "$shell" "$scripts/protected.sh" 3 --repo o/r
  has "changed files: src/pages/index.astro src/components/Hero.astro"
  has "protected files changed: none"
  last_is "RESULT: clear"

  run "protected file renamed away" "$shell" "$scripts/protected.sh" 4 --repo o/r
  has "protected files changed: wrangler.jsonc"
  last_is "RESULT: protected"

  run "branch profile drops an entry" "$shell" "$scripts/protected.sh" 5 --repo o/r
  has "protected files changed: clearsite.json wrangler.jsonc"
  last_is "RESULT: protected"
  if grep -q 'ref=main$' "$GH_LOG" && ! grep -q 'ref=feature' "$GH_LOG"; then pass; else fail "profile not read from main only"; fi

  run "protected list from flags" "$shell" "$scripts/protected.sh" 3 --repo o/none --protected src/components/
  has "protected files changed: src/components/Hero.astro"

  run "case differs from the protected entry" "$shell" "$scripts/protected.sh" 6 --repo o/r
  has "protected files changed: .GitHub/workflows/ci.yml Package-Lock.json"

  run "more files than GitHub lists" "$shell" "$scripts/protected.sh" 7 --repo o/r
  has "GitHub listed 1 of the 3001 changed files, so the protected check cannot run."
  last_is "RESULT: error"

  run "protected path not relative to the root" "$shell" "$scripts/protected.sh" 3 --repo o/r --protected /src/
  has 'Protected path "/src/" must be relative to the repo root, like .github/ or package.json.'

  run "no pull request number" "$shell" "$scripts/protected.sh" --repo o/r
  last_is "RESULT: error"

  run "flag without a value" "$shell" "$scripts/protected.sh" 3 --repo
  has "--repo needs a value."
  last_is "RESULT: error"

  run "no profile and no flags" "$shell" "$scripts/protected.sh" 3 --repo o/none
  has "There is no clearsite.json on main, and no --protected was given."
  last_is "RESULT: error"
}

checks_cases() {
  run "green, values from the profile" "$shell" "$scripts/checks.sh" pr 10 --repo o/r
  has "check check: completed success"
  has "check Workers Builds: site-c: completed success"
  lacks "check-links"
  has "preview link: https://2e94c731-site-c.owner.workers.dev"
  last_is "RESULT: green"

  run "green, values from flags" "$shell" "$scripts/checks.sh" pr 10 --repo o/none --worker site-c --check check
  last_is "RESULT: green"

  run "stale preview" "$shell" "$scripts/checks.sh" pr 11 --repo o/r
  has "preview link: pending (the preview comment does not show a631703 yet)"
  last_is "RESULT: pending"

  run "red check while the build runs" "$shell" "$scripts/checks.sh" pr 12 --repo o/r
  has "check check: completed failure"
  last_is "RESULT: red"

  run "no comment yet" "$shell" "$scripts/checks.sh" pr 13 --repo o/r
  last_is "RESULT: pending"

  run "merged" "$shell" "$scripts/checks.sh" pr 14 --repo o/r
  last_is "RESULT: merged"

  run "deploy" "$shell" "$scripts/checks.sh" deploy cccccccccccccccccccccccccccccccccccccccc --repo o/r
  last_is "RESULT: deployed"

  run "profile base is not the default branch" "$shell" "$scripts/checks.sh" pr 10 --repo o/bad-base
  has "clearsite.json says the base branch is develop, but the repo's default branch is main."
  last_is "RESULT: error"

  run "profile with wrong types" "$shell" "$scripts/checks.sh" pr 10 --repo o/bad-shape
  has "clearsite.json on main is not valid: pages must be a list of strings; worker must be a string."

  run "no profile and no worker" "$shell" "$scripts/checks.sh" pr 10 --repo o/none
  has "There is no clearsite.json on main, and no --worker was given."

  run "profile read fails with 403" "$shell" "$scripts/checks.sh" pr 10 --repo o/rate
  has "GitHub call failed: repos/o/rate/contents/clearsite.json?ref=main: gh: API rate limit exceeded for user ID 1. (HTTP 403)"
  last_is "RESULT: error"
  if [[ "$(grep -c '^RESULT:' <<<"$out")" == 1 ]]; then pass; else fail "more than one RESULT line"; fi
  lacks "There is no clearsite.json"

  run "queued re-run after a failure" "$shell" "$scripts/checks.sh" pr 15 --repo o/r
  has "check check: queued -"
  last_is "RESULT: pending"

  run "GitHub error is named" "$shell" "$scripts/checks.sh" pr 99 --repo o/r
  has "GitHub call failed: repos/o/r/pulls/99: gh: Not Found (HTTP 404)"
  last_is "RESULT: error"
}

screenshot_cases() {
  local fake="$tests/fake-browser"
  run "agent-browser fails" env PATH="$fake:$PATH" FAKE_AB=fail "$shell" "$scripts/screenshots.sh" "$site" "$shots" /
  last_is "RESULT: error"

  run "page height unreadable" env PATH="$fake:$PATH" FAKE_AB=noheight "$shell" "$scripts/screenshots.sh" "$site" "$shots" /
  contains "could not read the page height of $site/?check="
  last_is "RESULT: error"

  run "both widths per page, folders stay inside out-dir" env PATH="$fake:$PATH" FAKE_AB=ok "$shell" "$scripts/screenshots.sh" "$site" "$shots" / /a/b /..
  last_is "RESULT: saved"
  for f in home/phone-00.png home/phone-01.png home/desktop-00.png home/desktop-text.txt a-b/phone-text.txt -/desktop-00.png; do
    if [[ -f "$shots/$f" ]]; then pass; else fail "missing $f"; fi
  done
  if [[ ! -e "$(dirname "$shots")/phone-00.png" ]]; then pass; else fail "wrote outside out-dir"; fi

  run "host cannot be reached" "$shell" "$scripts/screenshots.sh" http://127.0.0.1:9 "$shots" /
  contains "cannot reach host: 127.0.0.1 (Failed to connect to 127.0.0.1 port 9"
  last_is "RESULT: unreachable"
}

static_cases() {
  shell=static
  name="no GraphQL, gh pr, gh repo view, or gh auth status"
  out="$(grep -rnE 'gh (pr|repo view|auth)|graphql' "$scripts" | grep -vE '^[^:]+:[0-9]+: *#' || true)"
  if [[ -z "$out" ]]; then pass; else fail "forbidden gh call"; fi

  name="typable ASCII only"
  out="$(cd "$repo_root" && LC_ALL=C grep -rnI --exclude-dir=.git '[^ -~	]' . || true)"
  if [[ -z "$out" ]]; then pass; else fail "non-ASCII characters"; fi
}

shells=()
for b in /bin/bash "$(command -v bash)"; do
  [[ -x "$b" ]] || continue
  v="$("$b" -c 'echo $BASH_VERSION')"
  [[ " ${shells[*]-} " == *" $b "* || " ${versions-} " == *" $v "* ]] && continue
  shells+=("$b") versions="${versions-} $v"
done
work="$(mktemp -d)"
mkdir -p "$work/site" "$work/out"
python3 -u -m http.server 0 --bind 127.0.0.1 --directory "$work/site" > "$work/server.log" 2>&1 &
server=$!
trap 'kill $server 2>/dev/null; rm -rf "$work" "$GH_LOG"' EXIT
for _ in 1 2 3 4 5 6 7 8 9 10; do
  port="$(sed -nE 's/.*port ([0-9]+).*/\1/p' "$work/server.log" | head -1)"
  [[ -n "$port" ]] && break
  sleep 0.3
done
site="http://127.0.0.1:$port"

for shell in "${shells[@]}"; do
  echo "bash $("$shell" -c 'echo $BASH_VERSION') ($shell)"
  for s in "$scripts"/*.sh; do "$shell" -n "$s" || { failed=$((failed + 1)); echo "FAIL syntax $s"; }; done
  parser_cases
  matcher_cases
  checks_cases
  shots="$work/out/$(basename "$shell")"
  screenshot_cases
done
static_cases

echo "$passed passed, $failed failed"
((failed == 0))
