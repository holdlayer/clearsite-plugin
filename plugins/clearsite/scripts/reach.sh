# Sourced. A cloud session's proxy refuses hosts outside its allowlist, so a failed reach names the host and the
# domain the owner allows.

url_host() {
  sed -E 's#^[a-z]+://##; s#[/:?].*$##' <<<"$1"
}

# Every preview gets a new workers.dev host, so allowing one host is not enough.
allow_domain() {
  case "$1" in
    *.*.workers.dev) echo "*.${1#*.}" ;;
    *) echo "$1" ;;
  esac
}

# reach <url>: returns 0 when the host answers with any HTTP status. Otherwise prints
# "cannot reach host: <host> (<reason>)" and "domain to allow: <domain>" and returns 1.
reach() {
  local out host url="$1"
  # Without a scheme curl uses plain HTTP, which a cloud proxy can answer with a 403 page that looks reachable.
  [[ "$url" == *://* ]] || url="https://$url"
  out="$(curl -sS -o /dev/null --max-time 30 "$url" 2>&1)" && return 0
  host="$(url_host "$url")"
  echo "cannot reach host: $host ($(tail -1 <<<"$out" | sed 's/^curl: ([0-9]*) //'))"
  echo "domain to allow: $(allow_domain "$host")"
  return 1
}
