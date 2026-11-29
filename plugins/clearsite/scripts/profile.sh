# Every GitHub call is REST through `gh api`: GraphQL is blocked in cloud sessions, and `gh auth status` is not
# reliable there.
#
# load_profile "$@" sets repo, api, base, worker, ci_checks[], protected[], and args[] (what is left after the flags).
# Values come from clearsite.json on the repo's default branch, never the pull request's branch, so a pull request
# cannot change its own gates. Flags replace them: --repo <owner/name>, --worker <name>, --check <name> (repeatable),
# --protected <path> (repeatable).

profile_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# fd 3 is the script's own stdout, so a failure inside $(...) still reaches the reader.
exec 3>&1
fail() {
  echo "$*" >&3
  exit 1
}

gh_err="$(mktemp)"
trap 'rc=$?; rm -f "$gh_err"; ((rc == 0)) || echo "RESULT: error" >&3' EXIT

gh_failed() {
  fail "GitHub call failed: $1: $(grep -v '^ *-\|^hint:' "$gh_err" | tail -1)"
}

# Every call is a read, so one retry is safe. GitHub sometimes sends an empty or cut-off reply for a commit
# made seconds ago; an HTTP 4xx answer is not retried.
gh_api() {
  local out a endpoint="" try
  for try in 1 2; do
    if out="$(gh api "$@" 2>"$gh_err")"; then
      printf '%s\n' "$out"
      return 0
    fi
    grep -q 'HTTP 4[0-9][0-9]' "$gh_err" && break
    ((try == 2)) || sleep "${CLEARSITE_RETRY_DELAY:-3}"
  done
  for a in "$@"; do [[ "$a" == repos/* ]] && endpoint="$a"; done
  gh_failed "${endpoint:-gh api $*}"
}

# Prints clearsite.json from the default branch, or nothing when the branch has none.
read_profile() {
  local out endpoint="$api/contents/clearsite.json?ref=$base"
  if out="$(gh api "$endpoint" -H 'Accept: application/vnd.github.raw' 2>"$gh_err")"; then
    printf '%s\n' "$out"
  elif ! grep -q 'HTTP 404' "$gh_err"; then
    gh_failed "$endpoint"
  fi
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

  local json
  json="$(read_profile)" || exit 1
  if [[ -n "$json" ]]; then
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

missing() {
  if [[ "$profile_found" == yes ]]; then
    fail "clearsite.json on $base has no $1, and no $2 was given."
  fi
  fail "There is no clearsite.json on $base, and no $2 was given."
}

# Prints "<status> <conclusion>" of the newest run named $2 on commit $1, or "missing -".
check_run() {
  local name
  name="$(jq -Rn --arg n "$2" '$n')"
  gh_api --paginate "$api/commits/$1/check-runs?per_page=100" \
    --jq ".check_runs[] | select(.name == $name) | {id, status, conclusion}" \
    | jq -rs 'sort_by(.id) | last
      | if . == null then "missing -" else "\(.status) \(.conclusion // "-")" end'
}

# Prints the preview.awk lines for pull request $1 at head commit $2.
preview_lines() {
  # The bot keeps one comment per pull request and edits it on every push.
  local id body=""
  id="$(gh_api --paginate "$api/issues/$1/comments?per_page=100" \
    --jq '.[] | select(.user.login == "cloudflare-workers-and-pages[bot]") | .id' | tail -1)"
  [[ -n "$id" ]] && body="$(gh_api "$api/issues/comments/$id" --jq .body)"
  awk -v sha="$2" -v worker="$worker" -f "$profile_dir/preview.awk" <<<"$body"
}
