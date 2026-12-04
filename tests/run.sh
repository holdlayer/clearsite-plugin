#!/usr/bin/env bash
# Each case runs under every bash found, because macOS ships bash 3.2 as /bin/bash.
set -uo pipefail

tests="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(dirname "$tests")"
scripts="$repo_root/plugins/clearsite/scripts"
comments="$tests/fixtures/comments"
export PATH="$tests/bin:$PATH" GH_FIXTURES="$tests/fixtures/gh" CLEARSITE_RETRY_DELAY=0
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

  run "built, no comment for a minute" env CLEARSITE_NOW=1796057232 "$shell" "$scripts/checks.sh" pr 17 --repo o/r
  has "preview link: pending (no preview comment yet)"
  last_is "RESULT: pending"

  run "built, no comment for ten minutes" env CLEARSITE_NOW=1796057772 "$shell" "$scripts/checks.sh" pr 17 --repo o/r --wait
  has "preview link: not posted (the preview of ddddddd built 10 minutes ago, and Cloudflare has not posted its link)"
  last_is "RESULT: no-link"

  run "merged" "$shell" "$scripts/checks.sh" pr 14 --repo o/r
  last_is "RESULT: merged"

  run "deploy" "$shell" "$scripts/checks.sh" deploy cccccccccccccccccccccccccccccccccccccccc --repo o/r
  last_is "RESULT: deployed"

  run "one bad GitHub reply is retried" "$shell" "$scripts/checks.sh" deploy 1111111111111111111111111111111111111111 --repo o/r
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

  run "preview comment read fails" "$shell" "$scripts/checks.sh" pr 16 --repo o/r
  has "GitHub call failed: repos/o/r/issues/16/comments?per_page=100: gh: Server Error (HTTP 500)"
  last_is "RESULT: error"

  run "GitHub error is named" "$shell" "$scripts/checks.sh" pr 99 --repo o/r
  has "GitHub call failed: repos/o/r/pulls/99: gh: Not Found (HTTP 404)"
  last_is "RESULT: error"
}

lead_form_cases() {
  local lf="$scripts/lead-form.sh" c
  for c in "1|the exact set|lead form: yes|RESULT: lead-form" \
    "2|the exact set without the test file|lead form: yes|RESULT: lead-form" \
    "3|one extra file|lead form: no (README.md is not part of the lead form)|RESULT: not-lead-form" \
    "4|a template file modified, not added|lead form: no (src/lib/lead.ts is modified, not added)|RESULT: not-lead-form" \
    "5|a rename|lead form: no (src/pages/kontakt.astro was renamed to src/pages/contact.astro)|RESULT: not-lead-form" \
    "6|the wrangler config missing|lead form: no (the wrangler config is not changed)|RESULT: not-lead-form" \
    "7|two pages|lead form: no (2 pages changed, not one)|RESULT: not-lead-form" \
    "8|clearsite.json removes a protected entry|lead form: no (clearsite.json changes more than adding worker/ and src/lib/lead.ts to protected)|RESULT: not-lead-form" \
    "9|clearsite.json changes another field|lead form: no (clearsite.json changes more than adding worker/ and src/lib/lead.ts to protected)|RESULT: not-lead-form"; do
    IFS='|' read -r n label line result <<<"$c"
    run "lead form: $label" "$shell" "$lf" "$n" --repo o/lf
    has "$line"
    last_is "$result"
  done
  has "head commit: 9999999999999999999999999999999999999999"

  run "lead form: app in a subfolder" "$shell" "$lf" 1 --repo o/lfsub
  has "changed files: site/src/components/LeadForm.astro site/src/lib/lead-config.ts site/src/lib/lead.test.ts site/src/lib/lead.ts site/worker/index.ts site/wrangler.jsonc site/src/pages/contact.astro clearsite.json"
  last_is "RESULT: lead-form"

  run "lead form: files outside the profile's root" "$shell" "$lf" 2 --repo o/lfsub
  has "lead form: no (src/components/LeadForm.astro is not part of the lead form)"
  last_is "RESULT: not-lead-form"

  run "lead form: merged, so the default branch already holds its profile" "$shell" "$lf" 1 --repo o/lfm
  last_is "RESULT: lead-form"

  run "lead form: no profile where the pull request began" "$shell" "$lf" 11 --repo o/lf
  has "lead form: no (there was no clearsite.json where this pull request began)"
  last_is "RESULT: not-lead-form"

  run "lead form: no pull request number" "$shell" "$lf" --repo o/lf
  last_is "RESULT: error"
}

turnstile_cases() {
  local ts="$scripts/turnstile.sh" dir="$work/ts" c
  rm -rf "$dir"
  mkdir -p "$dir/site/src/lib"
  git init -q "$dir"
  ts_commit() {
    printf '%s\n' "export const LEAD_FROM = 'leads@leads.example.com';" "$1" > "$dir/site/src/lib/lead-config.ts"
    git -C "$dir" add -A && git -C "$dir" -c user.name=t -c user.email=t@t commit -q --allow-empty -m x
    git -C "$dir" update-ref refs/remotes/origin/main HEAD
  }
  for c in "empty key, no secret|export const TURNSTILE_SITE_KEY = '';|lead|turnstile: off|RESULT: off" \
    "key and secret|export const TURNSTILE_SITE_KEY = '1x00000000000000000000AA';|both|turnstile: on|RESULT: on" \
    "key typed string, as the template has it|export const TURNSTILE_SITE_KEY: string = '1x00000000000000000000AA';|both|site key: set on main (1x00000000000000000000AA)|RESULT: on" \
    "key without secret|export const TURNSTILE_SITE_KEY = '1x00000000000000000000AA';|lead|turnstile: half (the site key is set, the secret is missing)|RESULT: half" \
    "secret without key|export const TURNSTILE_SITE_KEY = '';|both|turnstile: half (the secret is set, the site key is missing)|RESULT: half" \
    "key line in another form|export const TURNSTILE_SITE_KEY = \"1x00000000000000000000AA\";|both|site/src/lib/lead-config.ts on origin/main has no single TURNSTILE_SITE_KEY line in the template's form.|RESULT: error" \
    "no such Worker|export const TURNSTILE_SITE_KEY = '';|missing|wrangler secret list failed: X [ERROR] Worker \"site-c\" not found.|RESULT: error" \
    "wrangler prints no list|export const TURNSTILE_SITE_KEY = '';|garbage|wrangler secret list printed something other than a list of secrets.|RESULT: error"; do
    IFS='|' read -r label content secrets line result <<<"$c"
    ts_commit "$content"
    run "turnstile: $label" env FAKE_SECRETS="$secrets" CLEARSITE_WRANGLER="$tests/bin/fake-wrangler" "$shell" -c 'cd "$1" && "$2" "$3" site site-c main' - "$dir" "$shell" "$ts"
    has "$line"
    last_is "$result"
    [[ "$label" != "empty key, no secret" ]] || { has "site key: empty on main"; has "secret: not set"; }
  done
  if grep -Fxq -- "secret list --name site-c --format json" "$GH_LOG"; then pass; else fail "secret list not called with --name"; fi

  ts_commit "export const TURNSTILE_SITE_KEY = '1x00000000000000000000AA';"
  run "turnstile: the key is read from origin, not the working tree" env FAKE_SECRETS=lead CLEARSITE_WRANGLER="$tests/bin/fake-wrangler" "$shell" -c 'cd "$1" && echo "export const TURNSTILE_SITE_KEY = '"''"';" > site/src/lib/lead-config.ts && "$2" "$3" site site-c main' - "$dir" "$shell" "$ts"
  has "site key: set on main (1x00000000000000000000AA)"
  last_is "RESULT: half"

  run "turnstile: no form on the base" "$shell" -c 'cd "$1" && "$2" "$3" other site-c main' - "$dir" "$shell" "$ts"
  has "other/src/lib/lead-config.ts is not on origin/main, so the site has no lead form there."
  last_is "RESULT: error"

  run "turnstile: no arguments" "$shell" "$ts"
  last_is "RESULT: error"
}

checkout() {
  local dir="$work/co/$1" remote="$2"
  rm -rf "$dir"
  mkdir -p "$dir/.github/workflows" "$dir/.claude/skills/brand"
  git init -q "$dir"
  git -C "$dir" remote add origin "$remote"
  echo '{"dependencies": {"astro": "^7.4.10"}}' > "$dir/package.json"
  printf '%s\n' '// No adapter: static output.' "export default defineConfig({ site: 'https://example.com' }); // no adapter: static" > "$dir/astro.config.mjs"
  printf '%s\n' '{' '  // Workers Builds deploys main and builds a preview of every other branch.' '  // "main": "src/worker.ts",' '  /* "main": "src/old.ts" */' '  "env": { "staging": { "name": "site-c-staging" } },' '  "name": "site-c",' \
    '  "assets": { "directory": "dist" }' '}' > "$dir/wrangler.jsonc"
  printf '%s\n' 'on:' '  pull_request:' '  push:' '    branches: [main]' > "$dir/.github/workflows/ci.yml"
  echo '# brand' > "$dir/.claude/skills/brand/SKILL.md"
  co="$dir"
}

requirements_cases() {
  local req="$scripts/requirements.sh"
  local offline=(env https_proxy=http://127.0.0.1:9 HTTPS_PROXY=http://127.0.0.1:9)

  checkout ok https://github.com/o/s.git
  run "every requirement met" "${offline[@]}" "$shell" -c 'cd "$1" && "$2" "$3" --site "$4"' - "$co" "$shell" "$req" "$site"
  has "repo skills: none (other skills: .claude/skills/brand/SKILL.md)"
  has "stack: astro-static (wrangler.jsonc)"
  has "github pull requests: yes (o/s, default branch main)"
  has "profile: none on main"
  has "worker: site-c"
  has "setup pull request: #2 is open"
  has "automated check: yes (.github/workflows/ci.yml runs on pull_request)"
  has "preview per change: yes (pull request #1)"
  has "ci checks on pull request #1: check, check-links"
  has "preview link: https://2e94c731-site-c.owner.workers.dev"
  has "deploy after merge: yes (main ccccccc: Workers Builds: site-c succeeded)"
  has "squash merge: yes"
  has "setup outcome: waiting"
  has "reachable: 127.0.0.1"
  contains "cannot reach host: 2e94c731-site-c.owner.workers.dev (Failed to connect to 127.0.0.1 port 9"
  has "domain to allow: *.owner.workers.dev"
  last_is "RESULT: ready"

  checkout gitlab https://gitlab.com/o/s.git
  run "origin not on GitHub" "$shell" -c 'cd "$1" && "$2" "$3"' - "$co" "$shell" "$req"
  has "github pull requests: no (origin is on gitlab.com, not github.com)"
  lacks "https://gitlab.com/o/s.git"
  has "setup outcome: stopped notGitHub"
  last_is "RESULT: not-github"
  if [[ ! -s "$GH_LOG" ]]; then pass; else fail "called GitHub"; fi

  checkout ship https://github.com/o/s.git
  mkdir -p "$co/.claude/skills/ship" && echo '# ship' > "$co/.claude/skills/ship/SKILL.md"
  mkdir -p "$co/src"
  run "repo has its own ship skill" "$shell" -c 'cd "$1/src" && "$2" "$3"' - "$co" "$shell" "$req"
  has "repo skills: .claude/skills/ship/SKILL.md"
  has "setup outcome: stopped ownSkills ship"
  last_is "RESULT: repo-skills"
  if [[ ! -s "$GH_LOG" ]]; then pass; else fail "called GitHub"; fi

  local c
  for c in "no astro|{\"dependencies\": {\"vite\": \"^6\"}}|package.json|stack: not supported (no astro in package.json)" \
    "Next.js|{\"dependencies\": {\"next\": \"^16\", \"astro\": \"^7\"}}|package.json|stack: not supported (Next.js)" \
    "server adapter|export default defineConfig({ adapter: cloudflare() });|astro.config.mjs|stack: not supported (astro.config.mjs renders pages on a server)" \
    "server output|export default defineConfig({ output: 'server' });|astro.config.mjs|stack: not supported (astro.config.mjs renders pages on a server)" \
    "Worker script|{ \"name\": \"site-c\", \"main\": \"src/index.ts\", \"assets\": {} }|wrangler.jsonc|stack: not supported (wrangler.jsonc runs a Worker script (main))" \
    "no assets|{ \"name\": \"site-c\" }|wrangler.jsonc|stack: not supported (wrangler.jsonc has no assets)" \
    "template Worker path written another way|{ \"name\": \"site-c\", \"main\": \"./worker/index.ts\", \"assets\": {} }|wrangler.jsonc|stack: not supported (wrangler.jsonc runs a Worker script (main))" \
    "template Worker and another one in an env|{ \"name\": \"site-c\", \"main\": \"worker/index.ts\", \"assets\": {}, \"env\": { \"x\": { \"main\": \"src/x.ts\" } } }|wrangler.jsonc|stack: not supported (wrangler.jsonc runs a Worker script (main))" \
    "template Worker without assets|{ \"name\": \"site-c\", \"main\": \"worker/index.ts\" }|wrangler.jsonc|stack: not supported (wrangler.jsonc has no assets)"; do
    IFS='|' read -r label content file line <<<"$c"
    checkout stack https://github.com/o/s.git
    printf '%s\n' "$content" > "$co/$file"
    run "unsupported stack: $label" "$shell" -c 'cd "$1" && "$2" "$3"' - "$co" "$shell" "$req"
    has "$line"
    has "setup outcome: stopped notAstroStatic"
    last_is "RESULT: unsupported"
  done

  checkout toml https://github.com/o/s.git
  rm "$co/wrangler.jsonc"
  printf '%s\n' "name = 'site-c'" "main = 'src/index.ts'" '[assets]' 'directory = "dist"' > "$co/wrangler.toml"
  run "unsupported stack: another Worker script (wrangler.toml)" "$shell" -c 'cd "$1" && "$2" "$3"' - "$co" "$shell" "$req"
  has "stack: not supported (wrangler.toml runs a Worker script (main))"
  last_is "RESULT: unsupported"

  checkout lead https://github.com/o/s.git
  grep '"main"' "$repo_root/plugins/clearsite/templates/lead-form/wrangler-fragment.jsonc" > "$work/main-line"
  printf '%s\n' '{' '  "name": "site-c",' "$(sed 's/,*$/,/' "$work/main-line")" '  "assets": {' '    "directory": "dist",' '    "binding": "ASSETS",' \
    '    "run_worker_first": ["/api/*"]' '  },' '  "send_email": [{ "name": "EMAIL" }],' '  "previews": { "send_email": [{ "name": "EMAIL" }] }' '}' > "$co/wrangler.jsonc"
  run "the lead form template's Worker script" "${offline[@]}" "$shell" -c 'cd "$1" && "$2" "$3"' - "$co" "$shell" "$req"
  has "stack: astro-static (wrangler.jsonc)"
  has "worker: site-c"
  last_is "RESULT: ready"

  checkout leadtoml https://github.com/o/s.git
  rm "$co/wrangler.jsonc"
  printf '%s\n' "name = 'site-c'" "main = 'worker/index.ts' # the lead form" '[assets]' 'directory = "dist"' 'binding = "ASSETS"' > "$co/wrangler.toml"
  run "the lead form template's Worker script (wrangler.toml)" "${offline[@]}" "$shell" -c 'cd "$1" && "$2" "$3"' - "$co" "$shell" "$req"
  has "stack: astro-static (wrangler.toml)"
  last_is "RESULT: ready"

  checkout html https://github.com/o/s.git
  rm "$co/package.json"
  run "unsupported stack: plain HTML" "$shell" -c 'cd "$1" && "$2" "$3"' - "$co" "$shell" "$req"
  has "stack: not supported (no package.json in ., so not an Astro site)"
  has "setup outcome: stopped notAstroStatic"
  last_is "RESULT: unsupported"

  checkout fail https://github.com/o/s-fail.git
  run "preview build failed" "${offline[@]}" "$shell" -c 'cd "$1" && "$2" "$3"' - "$co" "$shell" "$req"
  has "preview per change: no (pull request #1: Workers Builds: site-c failure)"
  has "setup outcome: missing previewPerChange"
  last_is "RESULT: missing"

  checkout lag https://github.com/o/s-lag.git
  run "preview built, comment not updated yet; bare site address" "${offline[@]}" "$shell" -c 'cd "$1" && "$2" "$3" --site www.example.org' - "$co" "$shell" "$req"
  has "preview per change: not shown yet (pull request #1 built, but its preview comment has no link for it yet)"
  contains "cannot reach host: www.example.org (Failed to connect to 127.0.0.1 port 9"
  has "setup outcome: building"
  last_is "RESULT: ready"

  checkout mv https://github.com/o/s-mv.git
  run "a rename to clearsite.json is not a setup pull request" "${offline[@]}" "$shell" -c 'cd "$1" && "$2" "$3"' - "$co" "$shell" "$req"
  has "setup pull request: none open"
  has "setup outcome: none (no setup pull request yet)"

  checkout done https://github.com/o/s-done.git
  run "profile on main and nothing missing is done, even with no preview shown yet" "${offline[@]}" "$shell" -c 'cd "$1" && "$2" "$3"' - "$co" "$shell" "$req"
  has "preview per change: not shown yet (no pull requests yet; the setup pull request's own build shows it)"
  has "deploy after merge: yes (main 1212121: Workers Builds: site-c succeeded)"
  has "setup outcome: done"
  last_is "RESULT: ready"

  checkout wait https://github.com/o/s-wait.git
  run "profile on main with its deploy still building is building, not done" "${offline[@]}" "$shell" -c 'cd "$1" && "$2" "$3"' - "$co" "$shell" "$req"
  has "deploy after merge: not shown yet (main 5656565 is still building)"
  has "setup outcome: building"
  last_is "RESULT: ready"

  checkout nocf https://github.com/o/s-nocf.git
  run "no Workers Builds run anywhere is Cloudflare builds not connected" "$shell" -c 'cd "$1" && "$2" "$3"' - "$co" "$shell" "$req"
  has "deploy after merge: no (main 3434343 has no Workers Builds: site-c run)"
  has "setup outcome: missing cloudflareBuilds"
  lacks "deployAfterMerge"
  last_is "RESULT: missing"

  checkout json https://github.com/o/s.git
  rm "$co/wrangler.jsonc"
  echo '{"name":"site-c","assets":{"directory":"dist"}}' > "$co/wrangler.json"
  run "one-line wrangler.json" "${offline[@]}" "$shell" -c 'cd "$1" && "$2" "$3"' - "$co" "$shell" "$req"
  has "worker: site-c"
  last_is "RESULT: ready"

  checkout sub https://github.com/o/s-off.git
  mkdir -p "$co/site"
  mv "$co/package.json" "$co/astro.config.mjs" "$co/site/"
  rm "$co/wrangler.jsonc"
  printf '%s\n' '# Workers Builds deploys main' "name = 'site-c' # main = 'x'" '[assets]' 'directory = "dist"' > "$co/site/wrangler.toml"
  echo '{"root": "site"}' > "$co/clearsite.json"
  run "app in a subfolder named by the checkout's profile, squash merge off, no pull requests yet" "$shell" -c 'cd "$1" && "$2" "$3"' - "$co" "$shell" "$req"
  has "worker: site-c"
  has "stack: astro-static (site/wrangler.toml)"
  has "setup pull request: none open"
  has "preview per change: not shown yet (no pull requests yet; the setup pull request's own build shows it)"
  has "deploy after merge: not shown yet (main bbbbbbb is still building)"
  has "squash merge: no (turned off in the repo's settings)"
  has "setup outcome: missing oneStepMerge"
  last_is "RESULT: missing"

  checkout null git@github.com:o/s-null.git
  run "squash setting unreadable is not missing" "$shell" -c 'cd "$1" && "$2" "$3"' - "$co" "$shell" "$req"
  has "squash merge: not checked (this session cannot read the setting)"
  has "setup outcome: waiting"
  last_is "RESULT: ready"

  checkout bad git@github.com:o/s-bad.git
  printf '%s\n' 'on:' '  pull_request_target:' '# on: pull_request' > "$co/.github/workflows/ci.yml"
  run "profile on main, no preview, failed deploy" "${offline[@]}" "$shell" -c 'cd "$1" && "$2" "$3"' - "$co" "$shell" "$req"
  has "profile: clearsite.json is on main"
  has "automated check: no (no workflow in .github/workflows runs on pull_request)"
  has "preview per change: no (none of the last 1 pull requests has a Workers Builds: site-c run)"
  has "deploy after merge: no (main fffffff: Workers Builds: site-c failure)"
  contains "cannot reach host: www.example.com ("
  has "domain to allow: www.example.com"
  has "setup outcome: missing automaticCheck previewPerChange deployAfterMerge"
  last_is "RESULT: missing"

  checkout err https://github.com/o/missing.git
  run "GitHub error" "$shell" -c 'cd "$1" && "$2" "$3"' - "$co" "$shell" "$req"
  has "GitHub call failed: repos/o/missing: gh: Not Found (HTTP 404)"
  lacks "setup outcome:"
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
  has "domain to allow: 127.0.0.1"
  last_is "RESULT: unreachable"
}

static_cases() {
  shell=static
  name="no GraphQL, gh pr, gh repo view, or gh auth status"
  out="$(grep -rnE 'gh (pr|repo view|auth)|graphql' "$scripts" | grep -vE '^[^:]+:[0-9]+: *#' || true)"
  if [[ -z "$out" ]]; then pass; else fail "forbidden gh call"; fi

  name="template site key typed string, so a set key still passes astro check"
  out="$(grep -n TURNSTILE_SITE_KEY "$repo_root/plugins/clearsite/templates/lead-form/src/lib/lead-config.ts")"
  if grep -Fq "export const TURNSTILE_SITE_KEY: string = '';" <<<"$out"; then pass; else fail "the key's literal type breaks the form's comparison"; fi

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
  lead_form_cases
  turnstile_cases
  shots="$work/out/$(basename "$shell")"
  screenshot_cases
  requirements_cases
done
static_cases

echo "$passed passed, $failed failed"
((failed == 0))
