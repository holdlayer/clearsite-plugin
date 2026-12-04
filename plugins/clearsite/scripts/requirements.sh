#!/usr/bin/env bash
#   requirements.sh [--site <url>] [--root <dir>] [--repo R] [--worker W]
# Run in the site's checkout. Prints one line per thing setup needs. It stops early, in this order, when the repo
# has its own change, ship, or undo skill, when the stack is not astro-static, or when origin is not on GitHub.
# --root is the folder that holds package.json, relative to the repo root (default "."). --site is the live site,
# when the profile does not name it yet. Other flags are as in profile.sh.
# The last line is "RESULT: ready", "missing", "repo-skills", "unsupported", "not-github", or "error".
# Before it, except on error, "setup outcome: <outcome> [<detail>...]" names setup's outcome in agent_report's words.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/profile.sh"
source "$here/reach.sh"

stop() {
  echo "RESULT: $1"
  exit 0
}

site="" root="" rest=()
while (($#)); do
  case "$1" in
    --site|--root) [[ -n "${2:-}" ]] || fail "$1 needs a value." ;;
  esac
  case "$1" in
    --site) site="$2"; shift 2 ;;
    --root) root="$2"; shift 2 ;;
    *) rest+=("$1"); shift ;;
  esac
done

top="$(git rev-parse --show-toplevel 2>/dev/null)" || fail "This folder is not a git checkout."
cd "$top"
[[ -n "$root" ]] || root="$(jq -r '.root // empty' clearsite.json 2>/dev/null || true)"
[[ -n "$root" ]] || root=.

own=() other=()
for d in .claude/skills/*/; do
  [[ -f "$d/SKILL.md" ]] || continue
  d="${d%/}"
  case "${d##*/}" in
    make-change|change|ship|undo|revert) own+=("$d/SKILL.md") ;;
    *) other+=("$d/SKILL.md") ;;
  esac
done
if ((${#own[@]})); then
  echo "repo skills: ${own[*]}"
  has=""
  for s in make ship undo; do
    for f in "${own[@]}"; do
      case "$s:$(basename "$(dirname "$f")")" in
        make:make-change|make:change|ship:ship|undo:undo|undo:revert) has="$has $s"; break ;;
      esac
    done
  done
  echo "setup outcome: stopped ownSkills$has"
  stop repo-skills
fi
echo "repo skills: none${other[0]+ (other skills: ${other[*]})}"

unsupported() {
  echo "stack: not supported ($1)"
  echo "setup outcome: stopped notAstroStatic"
  stop unsupported
}
[[ -f "$root/package.json" ]] || unsupported "no package.json in $root, so not an Astro site"
deps="$(jq -r '(.dependencies // {}) + (.devDependencies // {}) | keys[]' "$root/package.json" 2>/dev/null)" \
  || unsupported "$root/package.json is not valid JSON"
grep -qx next <<<"$deps" && unsupported "Next.js"
grep -qx astro <<<"$deps" || unsupported "no astro in package.json"
for f in "$root"/astro.config.{mjs,js,ts,mts,cjs}; do
  [[ -f "$f" ]] || continue
  # Comments start at line start or after a space, so "https://" in a string stays.
  sed -E 's#/\*.*\*/##g; s#(^|[[:space:]])//.*$##' "$f" \
    | grep -Eq "(^|[^A-Za-z_])adapter[[:space:]]*[:,}]|output[[:space:]]*:[[:space:]]*['\"](server|hybrid)" \
    && unsupported "${f#./} renders pages on a server"
done
wrangler=""
for f in "$root"/wrangler.{jsonc,json,toml}; do [[ -f "$f" ]] && { wrangler="$f"; break; }; done
[[ -n "$wrangler" ]] || unsupported "no wrangler config in $root"
if [[ "$wrangler" == *.toml ]]; then
  config="$(sed -E 's/(^|[[:space:]])#.*$//' "$wrangler")"
  grep -Eq '^\[assets\]|^assets[[:space:]]*=' <<<"$config" || unsupported "${wrangler#./} has no assets"
  mains="$(grep -E '^main[[:space:]]*=' <<<"$config" | sed -E "s/[[:space:]]+//g; s/'/\"/g" || true)"
  wrangler_name="$(sed -nE "s/^name[[:space:]]*=[[:space:]]*[\"']([^\"']+)[\"'].*/\\1/p" <<<"$config" | head -1)"
else
  config="$(sed -E 's#/\*.*\*/##g; s#(^|[[:space:]])//.*$##' "$wrangler")"
  grep -Eq '"assets"[[:space:]]*:' <<<"$config" || unsupported "${wrangler#./} has no assets"
  mains="$(grep -oE '"main"[[:space:]]*:[[:space:]]*("[^"]*"|[^,}[:space:]]*)' <<<"$config" | sed -E 's/[[:space:]]+//g; s/^"main":/main=/' || true)"
  # A trailing comma breaks jq, so fall back to a line match.
  wrangler_name="$(jq -r '.name // empty' <<<"$config" 2>/dev/null)" \
    || wrangler_name="$(sed -nE 's/^[[:space:]]*"name"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' <<<"$config" | head -1)"
fi
# The lead form template's Worker is the one script clearsite supports, and only beside the static assets.
while read -r m; do
  [[ -z "$m" || "$m" == 'main="worker/index.ts"' ]] || unsupported "${wrangler#./} runs a Worker script (main)"
done <<<"$mains"
echo "stack: astro-static (${wrangler#./})"

not_github() {
  echo "github pull requests: no ($1)"
  echo "setup outcome: stopped notGitHub"
  stop not-github
}
if [[ " ${rest[*]+"${rest[*]}"} " != *" --repo "* ]]; then
  remote="$(git remote get-url origin 2>/dev/null)" || not_github "no origin remote"
  remote_host="$(sed -E 's#^[a-z+]+://##; s#^[^@/]*@##; s#[:/].*$##' <<<"$remote")"
  case "$remote_host" in
    github.com|www.github.com) ;;
    "") not_github "origin is a local folder, not github.com" ;;
    *) not_github "origin is on $remote_host, not github.com" ;;
  esac
fi
load_profile "${rest[@]+"${rest[@]}"}"
echo "github pull requests: yes ($repo, default branch $base)"
missing=no gaps="" not_shown=no deploy_shown=yes

if [[ "$profile_found" == yes ]]; then
  echo "profile: clearsite.json is on $base"
  [[ -n "$site" ]] || site="$(gh_api "$api/contents/clearsite.json?ref=$base" -H 'Accept: application/vnd.github.raw' | jq -r '.site // empty')"
else
  echo "profile: none on $base"
fi
[[ -n "$worker" ]] || worker="$wrangler_name"
[[ -n "$worker" ]] || fail "No worker name in ${wrangler#./}, and no --worker was given."
echo "worker: $worker"
build_check="Workers Builds: $worker"

open_setup=""
open_prs="$(gh_api "$api/pulls?state=open&base=$base&per_page=30" --jq '.[].number')"
while read -r n; do
  [[ -n "$n" ]] || continue
  # A rename into clearsite.json would remove a protected file, so only a new file counts.
  files="$(gh_api "$api/pulls/$n/files?per_page=100" --jq '[.[] | "\(.status) \(.filename) \(.previous_filename // "")"] | join(",")')"
  [[ "$files" == "added clearsite.json " ]] && { open_setup="$n"; break; }
done <<<"$open_prs"
if [[ -n "$open_setup" ]]; then
  echo "setup pull request: #$open_setup is open"
else
  echo "setup pull request: none open"
fi

workflows=()
for f in .github/workflows/*.yml .github/workflows/*.yaml; do
  [[ -f "$f" ]] || continue
  grep -v '^[[:space:]]*#' "$f" | grep -Eq '(^|[^_a-z])pull_request([^_a-z]|$)' && workflows+=("$f")
done
if ((${#workflows[@]})); then
  echo "automated check: yes (${workflows[*]} runs on pull_request)"
else
  echo "automated check: no (no workflow in .github/workflows runs on pull_request)"
  missing=yes gaps="$gaps automaticCheck"
fi

preview_host=""
prs="$(gh_api "$api/pulls?state=all&sort=updated&direction=desc&per_page=10" --jq '.[] | "\(.number) \(.head.sha)"')"
pr_run=no
if [[ -z "$prs" ]]; then
  echo "preview per change: not shown yet (no pull requests yet; the setup pull request's own build shows it)"
  not_shown=yes
else
  shown=no
  while read -r n sha; do
    run="$(set -e; check_run "$sha" "$build_check")"
    [[ "$run" == "missing -" ]] && continue
    pr_run=yes
    lines="$(set -e; preview_lines "$n" "$sha")"
    # Skipped jobs (such as a deploy job limited to the base branch) never pass on a pull request.
    names="$(gh_api --paginate "$api/commits/$sha/check-runs?per_page=100" \
      --jq '.check_runs[] | select(.app.slug == "github-actions" and .conclusion != "skipped" and .conclusion != "neutral") | .name' \
      | awk '!seen[$0]++' | paste -sd ',' - | sed 's/,/, /g')"
    case "$run" in
      "completed success")
        if grep -q '^preview link: http' <<<"$lines"; then
          echo "preview per change: yes (pull request #$n)"
        else
          # Cloudflare edits its comment a minute or two after the build finishes.
          echo "preview per change: not shown yet (pull request #$n built, but its preview comment has no link for it yet)"
          not_shown=yes
        fi ;;
      completed*) echo "preview per change: no (pull request #$n: $build_check ${run#completed })"; missing=yes gaps="$gaps previewPerChange" ;;
      *) echo "preview per change: not shown yet (pull request #$n is still building)"; not_shown=yes ;;
    esac
    echo "ci checks on pull request #$n: ${names:-none}"
    printf '%s\n' "$lines"
    preview_host="$(sed -nE 's/^(preview|branch) link: (https?:\/\/[^ ]+)$/\2/p' <<<"$lines" | head -1)"
    shown=yes
    break
  done <<<"$prs"
  if [[ "$shown" == no ]]; then
    echo "preview per change: no (none of the last $(wc -l <<<"$prs" | tr -d ' ') pull requests has a $build_check run)"
    missing=yes gaps="$gaps previewPerChange"
  fi
fi

base_sha="$(gh_api "$api/commits/$base" --jq .sha)"
run="$(set -e; check_run "$base_sha" "$build_check")"
case "$run" in
  "completed success") echo "deploy after merge: yes ($base ${base_sha:0:7}: $build_check succeeded)" ;;
  "missing -") echo "deploy after merge: no ($base ${base_sha:0:7} has no $build_check run)"; missing=yes gaps="$gaps deployAfterMerge" ;;
  completed*) echo "deploy after merge: no ($base ${base_sha:0:7}: $build_check ${run#completed })"; missing=yes gaps="$gaps deployAfterMerge" ;;
  *) echo "deploy after merge: not shown yet ($base ${base_sha:0:7} is still building)"; not_shown=yes deploy_shown=no ;;
esac
# No Workers Builds run on the base head or on any recent pull request: the repo is not connected to Workers Builds.
if [[ "$run" == "missing -" && "$pr_run" == no ]]; then
  gaps="$(sed -E 's/ (previewPerChange|deployAfterMerge)//g' <<<"$gaps") cloudflareBuilds"
fi

squash="$(gh_api "$api" --jq '.allow_squash_merge')"
case "$squash" in
  true) echo "squash merge: yes" ;;
  false) echo "squash merge: no (turned off in the repo's settings)"; missing=yes gaps="$gaps oneStepMerge" ;;
  *) echo "squash merge: not checked (this session cannot read the setting)" ;;
esac

for url in "$site" "$preview_host"; do
  [[ -n "$url" ]] || continue
  if reach "$url"; then echo "reachable: $(url_host "$url")"; fi
done
[[ -n "$site" ]] || echo "live site: not given, so not checked"

if [[ -n "$gaps" ]]; then
  echo "setup outcome: missing${gaps}"
elif [[ "$profile_found" == yes && "$deploy_shown" == yes ]]; then
  echo "setup outcome: done"
elif [[ "$profile_found" == yes ]]; then
  # Done is final in clearsite, so wait for the deploy before sending it.
  echo "setup outcome: building"
elif [[ -z "$open_setup" ]]; then
  echo "setup outcome: none (no setup pull request yet)"
elif [[ "$not_shown" == yes ]]; then
  echo "setup outcome: building"
else
  echo "setup outcome: waiting"
fi
if [[ "$missing" == yes ]]; then stop missing; fi
stop ready
