#!/usr/bin/env bash
# Usage: protected.sh <pr-number> [--repo <owner/name>] [--protected <path>]...
# Lists the pull request's changed files and the ones that match the protected list from clearsite.json on the
# default branch. An entry ending in "/" matches everything below it; any other entry matches that one path.
# A renamed file counts under its old path too, so moving a protected file away is caught.
# The last line is "RESULT: clear", "RESULT: protected", or "RESULT: error".
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/profile.sh"
load_profile "$@"
set -- "${args[@]+"${args[@]}"}"
pr="${1:-}"
[[ -n "$pr" ]] || fail "usage: protected.sh <pr-number> [--repo <owner/name>] [--protected <path>]..."
((${#protected[@]})) || missing "protected list" "--protected"

pr_json="$(gh_api "$api/pulls/$pr")"
expected="$(jq -r .changed_files <<<"$pr_json")"
rows="$(gh_api --paginate "$api/pulls/$pr/files?per_page=100" \
  --jq '.[] | (.previous_filename // "") as $old | [.filename, (.filename | ascii_downcase), $old, ($old | ascii_downcase)] | @tsv')"
# The possibly empty old path comes last: tab is IFS whitespace, so an empty middle field would shift the rest.
# Case-insensitive, because macOS checkouts are: a new .Claude/x lands in .claude/.
lower=()
while IFS= read -r p; do lower+=("$p"); done < <(printf '%s\n' "${protected[@]}" | tr '[:upper:]' '[:lower:]')

changed=() hits=()
while IFS=$'\t' read -r new lnew old lold; do
  [[ -z "$new" ]] && continue
  changed+=("$new")
  for pair in "$new	$lnew" "$old	$lold"; do
    f="${pair%%	*}" lf="${pair#*	}"
    [[ -z "$f" ]] && continue
    for p in "${lower[@]}"; do
      if [[ "$lf" == "$p" || ( "$p" == */ && "$lf" == "$p"* ) ]]; then
        hits+=("$f")
        break
      fi
    done
  done
done <<<"$rows"

# GitHub lists at most 3000 files, so a longer pull request cannot be checked.
((${#changed[@]} == expected)) || fail "GitHub listed ${#changed[@]} of the $expected changed files, so the protected check cannot run."
echo "head commit: $(jq -r .head.sha <<<"$pr_json")"
echo "changed files: ${changed[*]-none}"
if ((${#hits[@]})); then
  echo "protected files changed: ${hits[*]}"
  echo "RESULT: protected"
else
  echo "protected files changed: none"
  echo "RESULT: clear"
fi
