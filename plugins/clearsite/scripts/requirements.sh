#!/usr/bin/env bash
#   requirements.sh [--site <url>] [--root <dir>] [--repo R] [--worker W]
# Run in the site's checkout. Prints one line per thing setup needs. It stops early, in this order, when the repo
# has its own change, ship, or undo skill, when the stack is not astro-static, or when origin is not on GitHub.
# --root is the folder that holds package.json, relative to the repo root (default "."). --site is the live site,
# when the profile does not name it yet. Other flags are as in profile.sh.
# The last line is "RESULT: ready", "missing", "repo-skills", "unsupported", "not-github", or "error".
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
# A set-up checkout names its app folder in its own profile.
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
  stop repo-skills
fi
# A skill under another name may still cover a workflow; its description says.
echo "repo skills: none${other[0]+ (other skills: ${other[*]})}"

unsupported() {
  echo "stack: not supported ($1)"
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
  grep -Eq '^main[[:space:]]*=' <<<"$config" && unsupported "${wrangler#./} runs a Worker script (main)"
  wrangler_name="$(sed -nE "s/^name[[:space:]]*=[[:space:]]*[\"']([^\"']+)[\"'].*/\\1/p" <<<"$config" | head -1)"
else
  config="$(sed -E 's#/\*.*\*/##g; s#(^|[[:space:]])//.*$##' "$wrangler")"
  grep -Eq '"assets"[[:space:]]*:' <<<"$config" || unsupported "${wrangler#./} has no assets"
  grep -Eq '"main"[[:space:]]*:' <<<"$config" && unsupported "${wrangler#./} runs a Worker script (main)"
  # jq reads JSON and comment-free JSONC; a trailing comma sends it to the line match.
  wrangler_name="$(jq -r '.name // empty' <<<"$config" 2>/dev/null)" \
    || wrangler_name="$(sed -nE 's/^[[:space:]]*"name"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' <<<"$config" | head -1)"
fi
echo "stack: astro-static (${wrangler#./})"

if [[ " ${rest[*]+"${rest[*]}"} " != *" --repo "* ]]; then
  remote="$(git remote get-url origin 2>/dev/null)" || { echo "github pull requests: no (no origin remote)"; stop not-github; }
  remote_host="$(sed -E 's#^[a-z+]+://##; s#^[^@/]*@##; s#[:/].*$##' <<<"$remote")"
  case "$remote_host" in
    # A cloud session's origin is a local git proxy in front of GitHub; load_profile then proves the repo is there.
    github.com|www.github.com|127.0.0.1|localhost) ;;
    "") echo "github pull requests: no (origin is a local folder, not github.com)"; stop not-github ;;
    *) echo "github pull requests: no (origin is on $remote_host, not github.com)"; stop not-github ;;
  esac
fi
load_profile "${rest[@]+"${rest[@]}"}"
echo "github pull requests: yes ($repo, default branch $base)"
missing=no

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
  files="$(gh_api "$api/pulls/$n/files?per_page=100" --jq '[.[].filename] | join(" ")')"
  [[ "$files" == clearsite.json ]] && { open_setup="$n"; break; }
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
  missing=yes
fi

preview_host=""
prs="$(gh_api "$api/pulls?state=all&sort=updated&direction=desc&per_page=10" --jq '.[] | "\(.number) \(.head.sha)"')"
if [[ -z "$prs" ]]; then
  echo "preview per change: not shown yet (no pull requests yet; the setup pull request's own build shows it)"
else
  shown=no
  while read -r n sha; do
    run="$(set -e; check_run "$sha" "$build_check")"
    [[ "$run" == "missing -" ]] && continue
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
        fi ;;
      completed*) echo "preview per change: no (pull request #$n: $build_check ${run#completed })"; missing=yes ;;
      *) echo "preview per change: not shown yet (pull request #$n is still building)" ;;
    esac
    echo "ci checks on pull request #$n: ${names:-none}"
    printf '%s\n' "$lines"
    preview_host="$(sed -nE 's/^(preview|branch) link: (https?:\/\/[^ ]+)$/\2/p' <<<"$lines" | head -1)"
    shown=yes
    break
  done <<<"$prs"
  if [[ "$shown" == no ]]; then
    echo "preview per change: no (none of the last $(wc -l <<<"$prs" | tr -d ' ') pull requests has a $build_check run)"
    missing=yes
  fi
fi

base_sha="$(gh_api "$api/commits/$base" --jq .sha)"
run="$(set -e; check_run "$base_sha" "$build_check")"
case "$run" in
  "completed success") echo "deploy after merge: yes ($base ${base_sha:0:7}: $build_check succeeded)" ;;
  "missing -") echo "deploy after merge: no ($base ${base_sha:0:7} has no $build_check run)"; missing=yes ;;
  completed*) echo "deploy after merge: no ($base ${base_sha:0:7}: $build_check ${run#completed })"; missing=yes ;;
  *) echo "deploy after merge: not shown yet ($base ${base_sha:0:7} is still building)" ;;
esac

squash="$(gh_api "$api" --jq '.allow_squash_merge')"
case "$squash" in
  true) echo "squash merge: yes" ;;
  false) echo "squash merge: no (turned off in the repo's settings)"; missing=yes ;;
  *) echo "squash merge: not checked (this session cannot read the setting)" ;;
esac

for url in "$site" "$preview_host"; do
  [[ -n "$url" ]] || continue
  if reach "$url"; then echo "reachable: $(url_host "$url")"; fi
done
[[ -n "$site" ]] || echo "live site: not given, so not checked"

if [[ "$missing" == yes ]]; then stop missing; fi
stop ready
