#!/usr/bin/env bash
# Usage: preview.sh <sha> [worker] < comment-body
# Prints "preview link: <url>" (and "branch link: <url>" when the comment has one) for commit <sha>,
# or "preview link: pending (<reason>)". An empty body means there is no comment yet.
set -euo pipefail

sha="${1:?usage: preview.sh <sha> < comment-body}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
awk -v sha="$sha" -v worker="${2:-}" -f "$here/preview.awk"
