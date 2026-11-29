#!/usr/bin/env bash
# Usage: spike.sh <url>
# Throwaway probe: prints where it runs from, makes one REST gh call on the current repo, and takes one screenshot.
set -uo pipefail

url="${1:?usage: spike.sh <url>}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "script: $here/$(basename "${BASH_SOURCE[0]}")"
echo "env CLAUDE_PLUGIN_ROOT: ${CLAUDE_PLUGIN_ROOT:-<unset>}"
# A sibling is found from the script's own location, never from the environment.
"$here/spike-sibling.sh" || echo "sibling: FAIL exit $?"

echo "gh: $(gh --version 2>&1 | head -1)"
remote="$(git remote get-url origin 2>&1)"
echo "origin: $remote"
repo="$(printf '%s' "$remote" | sed -E 's#(\.git)?/*$##' | awk -F/ '{print $(NF-1)"/"$NF}' | sed 's#^.*:##')"
if out="$(gh api "repos/$repo" --jq '.full_name + " default_branch=" + .default_branch' 2>&1)"; then
  echo "gh api: OK $out"
else
  echo "gh api: FAIL repos/$repo: $out"
fi

if command -v agent-browser >/dev/null 2>&1; then
  ab=(agent-browser)
else
  ab=(npx -y agent-browser@0.43.0)
fi
echo "agent-browser: ${ab[*]} ($("${ab[@]}" --version 2>&1 | tail -1))"
shot="$(mktemp -d)/spike.png"
session="spike-$$"
if "${ab[@]}" --session "$session" open "$url" >/dev/null 2>"$shot.err" &&
  "${ab[@]}" --session "$session" screenshot "$shot" >/dev/null 2>>"$shot.err"; then
  echo "screenshot: OK $shot ($(wc -c <"$shot" | tr -d ' ') bytes, $(file -b "$shot" | cut -d, -f1-2))"
else
  echo "screenshot: FAIL $(tr '\n' ' ' <"$shot.err")"
fi
"${ab[@]}" --session "$session" close >/dev/null 2>&1 || true
