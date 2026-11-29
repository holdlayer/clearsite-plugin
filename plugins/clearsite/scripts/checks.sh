#!/usr/bin/env bash
# Reads the state of a pull request or a deploy from GitHub's REST API.
#
#   checks.sh pr <number> [--wait] [flags]   CI, the preview build, and the preview link for the head commit
#   checks.sh deploy <sha> [--wait] [flags]  the Workers Builds deploy of a commit on the base branch
#
# Flags (see profile.sh): --repo <owner/name>, --worker <name>, --check <name>..., --protected <path>...
# Each CI check is matched by its exact name, so "check" never matches a later "check-links".
# --wait checks every 20 seconds until everything has finished, for up to 9 minutes, so one run fits in a
# 10-minute foreground command. The last line is always "RESULT: <word>".
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/profile.sh"

usage="usage: checks.sh pr <number> | deploy <sha> [--wait] [--repo R] [--worker W] [--check NAME]..."
wait=no
rest=()
for a in "$@"; do
  if [[ "$a" == --wait ]]; then wait=yes; else rest+=("$a"); fi
done
load_profile "${rest[@]+"${rest[@]}"}"
set -- "${args[@]+"${args[@]}"}"
mode="${1:-}"
target="${2:-}"
[[ ( "$mode" == pr || "$mode" == deploy ) && -n "$target" ]] || fail "$usage"
[[ -n "$worker" ]] || missing "worker" "--worker"
build_check="Workers Builds: $worker"

# Prints "<status> <conclusion>" for the newest check run (highest id; a queued re-run has no started_at) named exactly $2 on commit $1, or "missing -".
check_run() {
  local name
  name="$(jq -Rn --arg n "$2" '$n')"
  gh_api --paginate "$api/commits/$1/check-runs?per_page=100" \
    --jq ".check_runs[] | select(.name == $name) | {id, status, conclusion}" \
    | jq -rs 'sort_by(.id) | last
      | if . == null then "missing -" else "\(.status) \(.conclusion // "-")" end'
}

pr_once() {
  local json state merged pr_base head
  json="$(gh_api "$api/pulls/$1")"
  state="$(jq -r .state <<<"$json")"
  merged="$(jq -r .merged <<<"$json")"
  pr_base="$(jq -r .base.ref <<<"$json")"
  head="$(jq -r .head.sha <<<"$json")"

  echo "pr: #$1  state: $state  merged: $merged  targets: $pr_base  base: $base"
  echo "head commit: $head"

  local red=no pending=no name run
  for name in "${ci_checks[@]+"${ci_checks[@]}"}" "$build_check"; do
    run="$(check_run "$head" "$name")"
    echo "check $name: $run"
    case "$run" in
      "completed success") ;;
      completed*) red=yes ;;
      *) pending=yes ;;
    esac
  done

  # The bot keeps one comment per pull request and edits it on every push.
  local id body="" preview
  id="$(gh_api --paginate "$api/issues/$1/comments?per_page=100" \
    --jq '.[] | select(.user.login == "cloudflare-workers-and-pages[bot]") | .id' | tail -1)"
  [[ -n "$id" ]] && body="$(gh_api "$api/issues/comments/$id" --jq .body)"
  preview="$(awk -v sha="$head" -v worker="$worker" -f "$here/preview.awk" <<<"$body")"
  echo "$preview"

  if [[ "$merged" == true ]]; then RESULT=merged
  elif [[ "$state" != open ]]; then RESULT=closed
  elif [[ "$red" == yes ]]; then RESULT=red
  elif [[ "$pending" == yes ]]; then RESULT=pending
  # Cloudflare edits its comment a minute or two after the build check finishes.
  elif [[ "$preview" == "preview link: pending"* ]]; then RESULT=pending
  else RESULT=green
  fi
}

deploy_once() {
  local run
  run="$(check_run "$1" "$build_check")"
  echo "commit: $1"
  echo "check $build_check: $run"
  case "$run" in
    "completed success") RESULT=deployed ;;
    completed*) RESULT=failed ;;
    *) RESULT=pending ;;
  esac
}

RESULT=""
deadline=$(( $(date +%s) + 540 ))
while :; do
  # set -e again: bash does not carry it into $(...), and a failed GitHub call must stop the run.
  out="$(set -e; "${mode}_once" "$target"; echo "@@$RESULT")"
  RESULT="${out##*@@}"
  [[ "$wait" == yes && "$RESULT" == pending && $(date +%s) -lt $deadline ]] || break
  sleep 20
done
printf '%s' "${out%@@*}"
[[ "$RESULT" == pending && "$wait" == yes ]] && RESULT=timed-out
echo "RESULT: $RESULT"
