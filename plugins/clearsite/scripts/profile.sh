# Sourced by checks.sh and protected.sh. Every GitHub call is REST through `gh api`: GraphQL is blocked in cloud
# sessions, and `gh auth status` is not reliable there.
#
# load_profile "$@" sets repo, api, base, worker, ci_checks[], protected[], and args[] (what is left after the flags).
# Values come from clearsite.json on the repo's default branch, never the pull request's branch, so a pull request
# cannot change its own gates. Flags replace them: --repo <owner/name>, --worker <name>, --check <name> (repeatable),
# --protected <path> (repeatable).

# fd 3 is the script's own stdout, so a failure inside $(...) still reaches the reader.
exec 3>&1
fail() {
  echo "$*" >&3
  exit 1
}

# Any nonzero exit of the script itself, from fail, set -e, or a missing argument, ends with one RESULT line,
# on fd 3 because bash 3.2 runs the trap under the failed command's redirection.
gh_err="$(mktemp)"
trap 'rc=$?; rm -f "$gh_err"; ((rc == 0)) || echo "RESULT: error" >&3' EXIT

# Like `gh api`, but a failure prints the endpoint and gh's error in one plain line and stops the script.
# Set allow_404=1 to get exit status 4 for Not Found instead.
gh_api() {
  local out
  if out="$(gh api "$@" 2>"$gh_err")"; then
    printf '%s\n' "$out"
    return 0
  fi
  if [[ "${allow_404:-}" == 1 ]] && grep -q 'HTTP 404' "$gh_err"; then return 4; fi
  local endpoint=""
  for a in "$@"; do [[ "$a" == repos/* ]] && endpoint="$a"; done
  fail "GitHub call failed: ${endpoint:-gh api $*}: $(grep -v '^ *-\|^hint:' "$gh_err" | tail -1)"
}

load_profile() {
  repo="" worker="" ci_checks=() protected=() args=()
  local flag_worker="" flag_checks=() flag_protected=()
  while (($#)); do
    case "$1" in --repo|--worker|--check|--protected) [[ -n "${2:-}" ]] || fail "$1 needs a value." ;; esac
    case "$1" in
      --repo) repo="$2"; shift 2 ;;
      --worker) flag_worker="$2"; shift 2 ;;
      --check) flag_checks+=("$2"); shift 2 ;;
      --protected) flag_protected+=("$2"); shift 2 ;;
      *) args+=("$1"); shift ;;
    esac
  done

  if [[ -z "$repo" ]]; then
    local remote
    remote="$(git remote get-url origin 2>/dev/null)" || fail "No --repo given, and this folder is not a git checkout with an origin."
    repo="$(printf '%s\n' "$remote" | sed -E 's#\.git$##; s#^.*[:/]([^/]+/[^/]+)$#\1#')"
  fi
  api="repos/$repo"
  base="$(gh_api "$api" --jq .default_branch)"

  local json status=0
  json="$(allow_404=1 gh_api "$api/contents/clearsite.json?ref=$base" -H 'Accept: application/vnd.github.raw')" || status=$?
  # Only a 404 means there is no profile. Any other failure already printed its line.
  ((status == 0 || status == 4)) || exit 1
  if ((status == 0)); then
    local problems
    problems="$(jq -r '
      if type != "object" then "it is not a JSON object" else
        (["commands", "ciChecks", "pages", "protected"][] as $f
          | select(has($f) and ((.[$f] | type) != "array" or any(.[$f][]; type != "string")))
          | "\($f) must be a list of strings"),
        (["stack", "site", "base", "root", "worker", "notes"][] as $f
          | select(has($f) and (.[$f] | type) != "string")
          | "\($f) must be a string")
      end' <<<"$json" 2>/dev/null)" || fail "clearsite.json on $base is not valid JSON."
    [[ -z "$problems" ]] || fail "clearsite.json on $base is not valid: $(paste -sd ';' - <<<"$problems" | sed 's/;/; /g')."
    local profile_base
    profile_base="$(jq -r '.base // empty' <<<"$json")"
    [[ -z "$profile_base" || "$profile_base" == "$base" ]] \
      || fail "clearsite.json says the base branch is $profile_base, but the repo's default branch is $base."
    worker="$(jq -r '.worker // empty' <<<"$json")"
    while IFS= read -r v; do [[ -n "$v" ]] && ci_checks+=("$v"); done < <(jq -r '.ciChecks[]?' <<<"$json")
    while IFS= read -r v; do [[ -n "$v" ]] && protected+=("$v"); done < <(jq -r '.protected[]?' <<<"$json")
    profile_found=yes
  else
    profile_found=no
  fi

  [[ -n "$flag_worker" ]] && worker="$flag_worker"
  ((${#flag_checks[@]})) && ci_checks=("${flag_checks[@]}")
  ((${#flag_protected[@]})) && protected=("${flag_protected[@]}")
  local p
  for p in "${protected[@]+"${protected[@]}"}"; do
    [[ "$p" != /* && "$p" != ./* && -n "$p" ]] || fail "Protected path \"$p\" must be relative to the repo root, like .github/ or package.json."
  done
  return 0
}

# Says where a missing value should have come from.
missing() {
  if [[ "$profile_found" == yes ]]; then
    fail "clearsite.json on $base has no $1, and no $2 was given."
  fi
  fail "There is no clearsite.json on $base, and no $2 was given."
}
