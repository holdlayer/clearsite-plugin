#!/usr/bin/env bash
# Usage: lead-form.sh <pr-number> [--repo <owner/name>]
# Tells whether the pull request is the lead form pull request, by its exact file set: every file of the plugin's
# lead form template added (its test file may be absent), the wrangler config modified, one page under src/pages/
# modified or added, and clearsite.json modified only to add worker/ and src/lib/lead.ts to protected. Paths are under
# the profile's root. No rename and nothing else.
# The last line is "RESULT: lead-form", "RESULT: not-lead-form", or "RESULT: error".
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/profile.sh"
load_profile "$@"
set -- "${args[@]+"${args[@]}"}"
pr="${1:-}"
[[ -n "$pr" ]] || fail "usage: lead-form.sh <pr-number> [--repo <owner/name>]"
template="$here/../templates/lead-form"
[[ -d "$template/src" && -d "$template/worker" ]] || fail "The plugin has no lead form template."

pr_json="$(gh_api "$api/pulls/$pr")"
head="$(jq -r .head.sha <<<"$pr_json")"
count="$(jq -r .changed_files <<<"$pr_json")"
profile_json="$(read_profile)" || exit 1
root="$(jq -r '.root // "."' <<<"${profile_json:-null}")"
prefix=""
[[ "$root" == . || -z "$root" ]] || prefix="${root%/}/"
optional="${prefix}src/lib/lead.test.ts"
expected_files="$(cd "$template" && find src worker -type f | sort | sed "s#^#$prefix#")"

# The possibly empty old path comes last: tab is IFS whitespace, so an empty middle field would shift the rest.
rows="$(gh_api --paginate "$api/pulls/$pr/files?per_page=100" \
  --jq '.[] | [.status, .filename, (.previous_filename // "")] | @tsv')"

echo "head commit: $head"
not_it() {
  echo "lead form: no ($1)"
  echo "RESULT: not-lead-form"
  exit 0
}

changed=() seen="" configs=0 pages=0 profile=no
while IFS=$'\t' read -r status file old; do
  [[ -z "$file" ]] && continue
  changed+=("$file")
  [[ -z "$old" && "$status" != renamed ]] || not_it "$old was renamed to $file"
  if grep -Fxq -- "$file" <<<"$expected_files"; then
    [[ "$status" == added ]] || not_it "$file is $status, not added"
    seen="$seen$file"$'\n'
  elif [[ "$file" == "${prefix}wrangler.jsonc" || "$file" == "${prefix}wrangler.json" || "$file" == "${prefix}wrangler.toml" ]]; then
    [[ "$status" == modified ]] || not_it "$file is $status, not modified"
    configs=$((configs + 1))
  elif [[ "$file" == "${prefix}src/pages/"* ]]; then
    [[ "$status" == modified || "$status" == added ]] || not_it "$file is $status"
    pages=$((pages + 1))
  elif [[ "$file" == clearsite.json ]]; then
    [[ "$status" == modified ]] || not_it "clearsite.json is $status, not modified"
    profile=yes
  else
    not_it "$file is not part of the lead form"
  fi
done <<<"$rows"

# GitHub lists at most 3000 files, so a longer pull request cannot be checked.
((${#changed[@]} == count)) || fail "GitHub listed ${#changed[@]} of the $count changed files, so the lead form check cannot run."
echo "changed files: ${changed[*]-none}"

while IFS= read -r f; do
  [[ "$f" == "$optional" ]] && continue
  grep -Fxq -- "$f" <<<"$seen" || not_it "$f is not added"
done <<<"$expected_files"
((configs == 1)) || not_it "the wrangler config is not changed"
((pages == 1)) || not_it "$pages pages changed, not one"
[[ "$profile" == yes ]] || not_it "clearsite.json does not add the form's files to protected"

# Compare with the profile where the pull request began: once it is merged, the default branch already holds it.
fork="$(gh_api "$api/compare/$base...$head" --jq .merge_base_commit.sha)"
raw=(-H 'Accept: application/vnd.github.raw')
before="$(base="$fork" read_profile)" || exit 1
[[ -n "$before" ]] || not_it "there was no clearsite.json where this pull request began"
after="$(gh_api "$api/contents/clearsite.json?ref=$head" "${raw[@]}")"
jq -en --argjson h "$after" --argjson b "$before" --arg w "${prefix}worker/" --arg l "${prefix}src/lib/lead.ts" '
  ($h | del(.protected)) == ($b | del(.protected))
  and (($h.protected // []) | sort) == ((($b.protected // []) + [$w, $l]) | sort)' >/dev/null 2>&1 \
  || not_it "clearsite.json changes more than adding ${prefix}worker/ and ${prefix}src/lib/lead.ts to protected"

echo "lead form: yes"
echo "RESULT: lead-form"
