# Finds the preview link for commit `sha` in a Workers Builds bot comment.
# Two formats exist, depending on the repo's Preview command:
# - a Markdown table with "Latest Commit" and "Preview URL" columns (wrangler versions upload)
# - a "### Preview URL: <url> (commit <sha>)" headline over an HTML table with one row per commit (wrangler preview).
#   The headline names the latest successful preview, which can be an older commit, so only the table row counts.
# Columns are found by header text, not position. When `worker` is set, a Markdown row for another Worker is skipped. Emoji in the comment are never relied on.

function is_sha(cell) { return tolower(cell) ~ /^[0-9a-f]+$/ && length(cell) >= 7 }

function same_commit(cell, full,   n) {
  cell = tolower(cell)
  if (!is_sha(cell)) return 0
  n = length(cell) < length(full) ? length(cell) : length(full)
  return substr(cell, 1, n) == substr(full, 1, n)
}

function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }

function first_href(s) {
  if (!match(s, /href=["'][^"']+["']/)) return ""
  return substr(s, RSTART + 6, RLENGTH - 7)
}

function href_of(s, text) {
  if (!match(s, "href=[\"'][^\"']+[\"']>" text "<")) return ""
  return first_href(substr(s, RSTART, RLENGTH))
}

function markdown_table(   i, j, n, cells, col_commit, col_url, col_name, c) {
  for (i = 1; i <= nlines; i++) {
    if (lines[i] !~ /^\|/) continue
    n = split(lines[i], cells, "|")
    if (lines[i] ~ /Latest Commit/) {
      for (j = 1; j <= n; j++) {
        if (trim(cells[j]) == "Latest Commit") col_commit = j
        if (trim(cells[j]) == "Preview URL") col_url = j
        if (trim(cells[j]) == "Name") col_name = j
      }
      continue
    }
    if (!col_commit || !col_url) continue
    c = trim(cells[col_commit])
    if (!is_sha(c)) continue
    if (worker != "" && col_name && trim(cells[col_name]) != worker) { found_other = 1; continue }
    if (!same_commit(c, sha)) { found_other = 1; continue }
    found_row = 1
    commit_link = href_of(cells[col_url], "Commit Preview URL")
    branch_link = href_of(cells[col_url], "Branch Preview URL")
    if (commit_link != "") ready = 1
  }
}

function html_table(   body, rows, cells, n, m, i, j, col_status, col_url, col_commit, c, status, h) {
  body = ""
  for (i = 1; i <= nlines; i++) body = body " " lines[i]
  n = split(body, rows, /<tr>/)
  for (i = 2; i <= n; i++) {
    sub(/<\/tr>.*/, "", rows[i])
    if (rows[i] ~ /<th/) {
      m = split(rows[i], cells, /<th[^>]*>/)
      for (j = 2; j <= m; j++) {
        h = cells[j]; sub(/<\/th>.*/, "", h); h = trim(h)
        if (h == "Status") col_status = j
        if (h == "Deployment URL") col_url = j
        if (h == "Commit") col_commit = j
      }
      continue
    }
    if (!col_status || !col_url || !col_commit) continue
    m = split(rows[i], cells, /<td[^>]*>/)
    c = cells[col_commit]; sub(/<\/td>.*/, "", c); c = trim(c)
    if (!is_sha(c)) continue
    if (!same_commit(c, sha)) { found_other = 1; continue }
    found_row = 1
    status = cells[col_status]
    if (status !~ /Build:<\/b> Success/ || status !~ /Deployment:<\/b> Success/) continue
    commit_link = first_href(cells[col_url])
    if (commit_link != "") ready = 1
  }
  if (ready && match(body, /### Preview URL: [^ ]+ \(commit [0-9a-fA-F]+\)/)) {
    h = substr(body, RSTART, RLENGTH)
    split(h, cells, " ")
    c = cells[6]; sub(/\)$/, "", c)
    if (same_commit(c, sha)) branch_link = cells[4]
  }
}

{ lines[++nlines] = $0 }

END {
  sha = tolower(sha)
  short = substr(sha, 1, 7)
  markdown_table()
  if (!ready) html_table()
  if (ready) {
    print "preview link: " commit_link
    if (branch_link != "") print "branch link: " branch_link
  } else if (found_row) {
    print "preview link: pending (the preview of " short " is not ready yet)"
  } else if (found_other) {
    print "preview link: pending (the preview comment does not show " short " yet)"
  } else {
    print "preview link: pending (no preview comment yet)"
  }
}
