#!/usr/bin/env bash
#   checks.sh pr <number> [--wait] [flags]   CI, the preview build, and the preview link for the head commit; "no-link"
#                                            when the preview built but Cloudflare posted no link for 5 minutes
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

  local preview age
  preview="$(set -e; preview_lines "$1" "$head")"

  # Cloudflare edits its comment a minute or two after the build check finishes, but sometimes never posts it
  # although the preview built. Past no_link_after, say so, so the skill can find the link another way.
  if [[ "$state" == open && "$red" == no && "$pending" == no && "$preview" == "preview link: pending"* ]]; then
    age="$(set -e; build_age "$head")"
    if [[ -n "$age" ]] && ((age >= no_link_after)); then
      preview="preview link: not posted (the preview of ${head:0:7} built $((age / 60)) minutes ago, and Cloudflare has not posted its link)"
    fi
  fi
  echo "$preview"

  if [[ "$merged" == true ]]; then RESULT=merged
  elif [[ "$state" != open ]]; then RESULT=closed
  elif [[ "$red" == yes ]]; then RESULT=red
  elif [[ "$pending" == yes ]]; then RESULT=pending
  elif [[ "$preview" == "preview link: not posted"* ]]; then RESULT=no-link
  elif [[ "$preview" == "preview link: pending"* ]]; then RESULT=pending
  else RESULT=green
  fi
}

no_link_after=300

# Seconds since the Workers Builds run on commit $1 finished, or nothing when it has no finish time.
build_age() {
  local name done_at
  name="$(jq -Rn --arg n "$build_check" '$n')"
  done_at="$(gh_api --paginate "$api/commits/$1/check-runs?per_page=100" \
    --jq ".check_runs[] | select(.name == $name) | {id, completed_at}" \
    | jq -rs 'sort_by(.id) | last | .completed_at // empty | fromdateiso8601')"
  [[ -n "$done_at" ]] && echo $(( ${CLEARSITE_NOW:-$(date +%s)} - done_at ))
  return 0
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
