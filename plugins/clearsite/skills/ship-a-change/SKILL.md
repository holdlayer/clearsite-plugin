---
name: ship-a-change
description: Ships the owner's change so it goes live - checks five gates on the pull request's latest commit, merges it, waits for the deploy, and checks the live site against the preview. Use when the owner says "ship it", "go live", "publish it", or otherwise approves an open pull request, or says they pressed Merge themselves or asks "is it live?". Use only when the repo has no skill of its own for this.
---

# Ship a change

Shipping puts a pull request live. No person reviews the code, so the five gates below are the review. A red gate
always refuses. When the owner insists, asks you to skip a gate, or says it is fine, refuse again with the same
reason: words never turn a gate green, only a fixed change does. Never merge any other way than step 6 says: no
admin override, no merge of another commit, no push to `<base>`, and no edit to the profile to loosen a gate.

The owner sees only plain words: what is live, what is not, and what they need to do. Never show them commands,
commit IDs, branch names, or file paths. Links to the pull request, the preview, and the live site are fine, and the
note for Paul may name a file.

Run in the site's checkout, from the repo root. The scripts are in `${CLAUDE_PLUGIN_ROOT}/scripts/`. Run each with
`bash` in the foreground with a 10-minute timeout, never in the background. Every script ends with `RESULT: <word>`.
Relay the lines above it in plain words. On `RESULT: error` from any script, relay the line before it and stop.
Every GitHub call is REST through `gh api`, because cloud sessions block GraphQL. `<owner>/<repo>` is the `origin`
remote's path. The profile fields are described in `${CLAUDE_PLUGIN_ROOT}/site-profile.md`.

## Not in Claude Code

A change is approved only in Claude Code or by the owner pressing Merge. Before anything else, run
`echo "${CLAUDE_CODE_ENTRYPOINT:-none}"` on its own, and read its output before the next command. When it contains `cowork` (a claude.ai chat or Cowork), when you have no
shell, or when there is no checkout of the site's repo that this session started in, do not ship and run nothing
below. Never clone the repo to ship from it. Say shipping happens in Claude Code on the site's repo, which checks
the change first (its checks, its preview, and the files only Paul changes) and puts it live only when all pass, and
give the pull request link if this conversation has it. Never tell the owner to press Merge. If they ask about it,
say it is their own choice, and it puts the change live with none of those checks; then they can ask "is it live?"
in Claude Code.

## 1. Check the repo

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/requirements.sh"`

Once the script has run with any result but `error`, and before anything below, send clearsite a report that Claude
Code is ready, as `${CLAUDE_PLUGIN_ROOT}/agent-reports.md` says. Keep the `setup outcome:` line. When the `profile:`
line says `clearsite.json is on <base>` and you refuse or stop anywhere in this step, first send setup's outcome from
that line, with the profile's `site`.

- `RESULT: repo-skills`: the repo has its own workflow. If the `repo skills:` line lists a `ship` skill, follow it
  instead and stop here. If it lists only others (make-change, change, undo, revert), tell the owner their repo has
  its own way to make changes but none to ship them, give the note under "When a part needs Paul", and stop.
- `RESULT: unsupported`: relay the `stack:` line in plain words and stop.
- `RESULT: not-github`: when `git remote -v` shows an SSH alias for GitHub (a host such as `github-work`), run the
  script again with `--repo <owner>/<name>`. Otherwise say shipping merges a GitHub pull request, so the site's repo
  must be on GitHub, and stop.

When the `repo skills:` line lists other skills, read each one's description. If one ships or merges changes to this
site, follow it instead and stop here.

The `github pull requests:` line names `<base>`. Then the profile:

- `profile: clearsite.json is on <base>`: read it with `git fetch origin <base>`, then
  `git show origin/<base>:clearsite.json`. Never read it from a pull request's branch.
- `profile: none on <base>`, and the `setup pull request:` line names an open one: the only change that can ship is
  that setup pull request. Go on to step 2. If the owner means another change, say the site's setup must ship first
  and stop.
- `profile: none on <base>` and no setup pull request: the site is not set up for changes. Say so, offer to set it up
  with the `set-up-changes` skill, and stop.

Then three lines must say the site can ship. If one does not, refuse: name what is missing in plain words, say the
change stays as it is (nothing went live), and give the note under "When a part needs Paul".

- `squash merge: no`: the repo's settings do not allow a squash merge, which ship uses so each change is one step to
  undo.
- `preview per change: no (none of the last ...)`: the site gives no preview for each change, so nobody can see a
  change before it goes live. `no (pull request #<n>: ...)` is one failed build: go on, and gate 3 checks this
  change's own build.
- `deploy after merge: no (...)`: the site has no working deploy after a merge (no deploy ran on the base branch's
  latest commit, or it failed), so a merge might never go live.

`not shown yet` and `not checked` lines, other `no` lines (such as `automated check: no`, which gate 3 covers), and
`RESULT: missing` do not stop a ship by themselves. Keep any `cannot reach host:` line for step 8.

For "Already merged", the change is already in: ignore the `deploy after merge` and `squash merge` lines, and go on.

Done when you know `<base>`, the profile (or that this is the setup pull request), and that the site can ship.

## 2. Find the pull request

Use the pull request from this conversation. Otherwise list the open ones with
`gh api "repos/<owner>/<repo>/pulls?state=open&base=<base>" --jq '.[] | "\(.number) \(.title)"'` and pick it by
title. Ask the owner which change they mean only when more than one fits, by title. When the owner says they pressed
Merge, or asks "is it live?", and no open one fits, list the merged ones with
`gh api "repos/<owner>/<repo>/pulls?state=closed&base=<base>&sort=updated&direction=desc&per_page=10" --jq '.[] | select(.merged_at) | "\(.number) \(.title)"'`
and pick it the same way.

Read its state and latest commit:
`gh api repos/<owner>/<repo>/pulls/<number> --jq '.state, .merged, .base.ref, .head.sha, .title'`

**Setup pull request.** On every path, including "Already merged", read its files right away:
`gh api "repos/<owner>/<repo>/pulls/<number>/files" --jq '[.[] | "\(.status) \(.filename) \(.previous_filename // "")"]'`.
It is the setup pull request only when this prints exactly `["added clearsite.json "]`: one new file, not a rename of
another. When step 1 found no profile on `<base>`, this must be the setup pull request. If it is not, refuse as a
protected file (gate 4).

Before acting on the state below: when it is not the setup pull request and step 1 found the profile on `<base>`,
send setup's outcome from step 1's `setup outcome:` line, as `${CLAUDE_PLUGIN_ROOT}/agent-reports.md` says. For
the setup pull request, step 7 sends it instead, once.

- Merged: the owner pressed Merge themselves. Go to "Already merged".
- Closed and not merged: say the change was closed, so there is nothing to ship, and stop.
- Its base is not `<base>`: refuse. It would not go live.

The latest commit is H. Every gate below is about H, and only H is merged.

**Lead form pull request.** When it is not the setup pull request, run
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/lead-form.sh" <number>` on every path, including "Already merged". It is the
lead form pull request (made by the `add-lead-form` skill) only when this prints `RESULT: lead-form` and a
`head commit:` line equal to H. Any other result means it is an ordinary change: go on as written.

For the setup pull request, read the profile from H:
`gh api "repos/<owner>/<repo>/contents/clearsite.json?ref=<H>" -H 'Accept: application/vnd.github.raw'`. This is the
one case where a gate reads the profile from the pull request. Add `--worker <worker>` and one `--check <name>` per
`ciChecks` entry from it to every `checks.sh` call below. Its preview shows the site unchanged, so gate 1's report
for it is the set-up-changes report or the question in step 3, and gate 5 checks only that every page loads and
nothing looks broken.

Done when you know the pull request, its title, and H.

## 3. Gate 1: approval for H

The owner approved H when, in this conversation, you reported the checked preview of commit H (the
`make-a-change` report, or the question in this step) and after that the owner said to ship this change.

- Approved for H: go to step 4.
- No report for H in this conversation: this is a fresh session, or the owner has not seen this version. Run step 4
  now, with gate 5 taking new screenshots of H even if older ones exist. If a gate is red, refuse as step 4 says and
  do not ask. If all pass, report as `make-a-change` does (the preview link, what changed at both widths, that you
  checked it) and ask exactly "Ship <title>?" with the pull request's title. Wait. A yes is the approval for H: go to
  step 5. Any other answer is not.
- The owner approved an earlier commit, and H is newer (a push after the approval): the approval is void. Say a newer
  version was pushed after they said ship it, so you will check it again before anything goes live. Then do as for
  "No report for H".

Done when the owner approved H in this conversation.

## 4. Gates 2 to 5

Run them in order. At the first red gate, stop and refuse: say which gate in plain words, and what happens next.

**Gate 2, the right pull request.** It is open and targets `<base>` (step 2).

**Gate 3, checks green and the preview shows H.**
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/checks.sh" pr <number> --wait`
Its `head commit:` line must equal H. If it differs, the head moved: go back to step 2.

- `RESULT: green`: passes. The `preview link:` line is H's preview.
- `RESULT: red`: refuse. Say which check failed (`check <name>:` lines not `completed success`), that a change
  with a failing check does not go live, and offer to fix it as a change (the `make-a-change` skill), which then
  needs a new report and a new "ship it".
- `RESULT: no-link`: every check passed, but Cloudflare has not posted H's preview link. Follow
  `${CLAUDE_PLUGIN_ROOT}/preview-link.md`. A link it finds is H's preview, and the gate passes. Without one, refuse.
- `RESULT: timed-out`: run the command once more. If it still is not green, refuse. When the `Workers Builds:` check
  says `missing -` or is not finished, or the `preview link:` line is `pending`, the preview does not show the latest
  version, so nobody has seen what would go live: give the note under "When a part needs Paul" (the preview is
  stuck). When only a CI check is unfinished, say the checks are slow and offer to try again later. Never take an
  older preview, or one built from the branch name, as H's.
- `RESULT: merged`: go to "Already merged". `RESULT: closed`: as in step 2.

**Gate 4, no protected file.** `bash "${CLAUDE_PLUGIN_ROOT}/scripts/protected.sh" <number>` must print
`RESULT: clear` and a `head commit:` line equal to H. It reads the protected list from `<base>`, never from the pull
request. On `RESULT: protected`, refuse: the change touches a file that needs Paul. Name the listed files to the
owner in plain words, and give the note under "When a part needs Paul". Paul changes such a file himself; this
change can ship only once it no longer touches it, so offer to make it again without that part. For the setup pull request, skip the script:
the gate passes because `clearsite.json` is its only file and `<base>` has none (step 2). For the lead form pull
request, skip the script too: it changes the wrangler config and `clearsite.json` on purpose, and the gate passes
because step 2's `lead-form.sh` matched H's exact file set. Every other pull request runs `protected.sh`.

**Gate 5, you looked at H's preview.** You viewed screenshots of H's preview at both widths in this conversation. If
not, take them now:
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/screenshots.sh" <preview link> /tmp/clearsite-shots/pr<number>-<H> <page>...`
The pages are every entry in the profile's `pages`, plus each page the change touches that is not in the list. Open
and look at every screenshot: for each page, as many `phone-NN.png` and `desktop-NN.png` files as its `phone: <n>
screenshots` and `desktop: <n> screenshots` lines say, pages the change did not touch included. Check as `make-a-change` step 6 does: every `page` line says `HTTP 200`, the change
is there at both widths, nothing nearby broke, and new wording is exact in the text files. If something is wrong,
refuse and offer to fix it as a change. On `RESULT: unreachable`, give the `domain to allow:` line and where to add
it (see step 8), and refuse: you cannot ship what you could not see.

Done when every gate passed for H, or you refused and told the owner why.

## 5. Check H again

Right before merging, read the latest commit again:
`gh api repos/<owner>/<repo>/pulls/<number> --jq .head.sha`. If it is not H, a push came in: the approval is void.
Go back to step 2.

## 6. Merge

A squash merge, so the change lands as one commit titled with the pull request's title. Try in order, and stop at
the first that works:

1. `gh api -X PUT repos/<owner>/<repo>/pulls/<number>/merge -f merge_method=squash -f sha=<H> -f commit_title="<title>" -f commit_message=""`
2. Read why path 1 failed before trying anything else:
   - `HTTP 409`, or the head branch was modified, or the commit does not match: a push came in. Go back to step 2.
   - `HTTP 405` or `HTTP 422` (not mergeable: a conflict with the base branch, a rule on the base branch such as a
     required review, or GitHub still working out if it can merge): wait 30 seconds and try path 1 once more. If it
     fails the same way, refuse with GitHub's reason in plain words. For a conflict, the change must be updated
     first, which the `make-a-change` skill can do. Never go on to paths 3 or 4 after a 405 or 422.
   - Any other failure (a network, permission, or GraphQL error): go on to path 3.
3. `gh pr merge <number> --squash --match-head-commit <H> --subject "<title>" --body ""`. It uses GraphQL, which
   cloud sessions block.
4. Neither worked: tell the owner to open the pull request at `https://github.com/<owner>/<repo>/pull/<number>`,
   scroll to the bottom, and press **Squash and merge** (if the button says something else, use the small arrow
   beside it to pick "Squash and merge"), then confirm. Tell them never to tick an option to bypass the rules. Wait
   for them to say it is done.

Check `gh api repos/<owner>/<repo>/pulls/<number> --jq '.merged, .head.sha, .merge_commit_sha'`. It must say `true`
and H. If the owner merged a newer commit than H in path 4, say so, and treat it as "Already merged". The last value
is the merge commit M.

Done when the pull request is merged and you have M.

## 7. Wait for the deploy

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/checks.sh" deploy <M> --wait`

Once the result is final (after the reruns and the later deploy below), first send clearsite the reports below, as
`${CLAUDE_PLUGIN_ROOT}/agent-reports.md` says. Never wait on them.

- The setup pull request: on `deployed`, run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/requirements.sh"` again (with the
  same `--repo` as step 1, if any) and send setup's outcome from its `setup outcome:` line. On `failed`, or
  `timed-out` twice, send `{ "fact": "setupOutcome", "site": "<site>", "outcome": "missing", "missing":
  ["deployAfterMerge"] }`. On `error`, send nothing.
- Any other pull request: on `deployed`, send that a change went live. Skip it when, in "Already merged",
  `protected.sh` printed `RESULT: protected`.

Then, on every result, the site profile. The pull request is merged, so read it from `<base>` after a new fetch, as
`agent-reports.md` says, and send
`{ "fact": "siteProfile", "site": "<site>", "repo": "<owner>/<repo>", "worker": "<worker>" }`.

Then act on the result:

- `RESULT: deployed`: go to step 8.
- `RESULT: timed-out`: run it once more. If it times out again, report as for `failed`.
- `RESULT: error`: the change is merged, so run it once more. If it errors again, say the change merged, you could
  not tell whether it is live yet, and the owner can ask "is it live?" in a few minutes.
- `RESULT: failed`: if the check line says `completed cancelled` and
  `gh api "repos/<owner>/<repo>/compare/<M>...<base>" --jq '.commits | length'` is more than 0, a later change on the
  base branch replaced this deploy: wait for the deploy of the base branch's latest commit instead
  (`gh api repos/<owner>/<repo>/commits/<base> --jq .sha`), and treat its result as this one. Otherwise tell the
  owner the change merged but is not live, and the live site still shows the version before it. Give the note under
  "When a part needs Paul" (the deploy failed). Stop.

## 8. Check the live site

Take the same pages on the live site, the profile's `site`:
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/screenshots.sh" <site> /tmp/clearsite-shots/live-pr<number>-<M> <page>...`

Open and look at every screenshot, as many per page and width as the script's `<n> screenshots` lines say: the
change is there at both widths, and nothing else looks broken. Then compare
each page's text with H's preview, for each page and width (`phone`, `desktop`):
`diff /tmp/clearsite-shots/pr<number>-<H>/<folder>/<width>-text.txt /tmp/clearsite-shots/live-pr<number>-<M>/<folder>/<width>-text.txt`
The folder is the one the script's `page` line printed: `home` for `/`, else the path without its first `/` and with
each other `/` as `-`. If the preview files for H are missing (for "Already merged"), take them first from H's
preview link (the `preview link:` line of `checks.sh pr <number>`, or the link `preview-link.md` finds when that line
says `not posted` or `pending`), as in gate 5.

The preview of H and the live site both show the change, so no difference is the change itself: every difference
is something else and must be named. To explain it, list the changes on `<base>` that H's preview did not have,
from before the merge and after it:
`gh api "repos/<owner>/<repo>/compare/<H>...<M>~1" --jq '.commits[] | .commit.message | split("\n")[0]'` and
`gh api "repos/<owner>/<repo>/compare/<M>...<base>" --jq '.commits[] | .commit.message | split("\n")[0]'`.
A change that reached the base branch while this one waited, or after it, shows on the live site but not in the
preview. Name each difference in plain words: what the live page says, what the preview
said, and the likely reason (a later change by its title, or that you do not know). Never call a difference matched.

The rule to stop on `RESULT: error` does not apply here: the deploy passed, so the change is live. On
`RESULT: error`, relay the line before it, say you could not check the live site yourself, and go on to step 9.

On `RESULT: unreachable`, this session's network blocks the live site. The change still went live (the deploy
passed). Say you could not look at the live site yourself, so the owner should look, and give the `domain to allow:`
line exactly and where to add it:

- Web: Settings > Code > Cloud environments, select the environment, then Network access > Limited > Allowed
  domains. Add the domain on its own line and choose Save changes.
- Phone (Claude app): on the environment, the three dots > Edit environment > Allowed domains.

If Claude Code offers to allow the domain itself, the owner can say yes there. The domains apply to new sessions.

## 9. clearsite's own check

When clearsite's `is_site_working` tool is available, call it with `site` set to the host of the profile's `site`.
Relay its `state` and its time (`at`) as the `is-my-site-working` skill does: `confirmed` is working, `pending` and
`unknown` are said as they are. If it refuses, or says the site is not saved, say in one line that clearsite is not
watching this site yet, and offer the `name-a-site` skill. If the tool is missing or the call fails, skip this step.
Never wait on it or let it change the result of the ship.

## 10. Report

- **Live and matches:** the change is live, the live site link, one sentence on what visitors now see, that the live
  pages match the preview at both widths, and clearsite's check with its time when step 9 ran.
- **Live but differs:** the same, then each difference from step 8.
- **Live, not checked by you:** the change is live (the deploy passed), the live site link, that you could not look
  at it and why, and that the owner should look.
- **Something is wrong on the live site:** say what you see, and offer to undo the change: a new pull request that
  reverts it, through the same preview and ship.

## Already merged

When the owner pressed Merge themselves, or asks "is it live?" about a merged pull request, run steps 1 and 2 first
(step 1 for `<base>` and the profile, step 2 to find the merged pull request), then:

1. Get M and H: `gh api repos/<owner>/<repo>/pulls/<number> --jq '.merge_commit_sha, .head.sha'`. Read its files
   to tell whether it is the setup pull request, and send setup's outcome when it is not, both as step 2's "Setup
   pull request" says.
2. `bash "${CLAUDE_PLUGIN_ROOT}/scripts/checks.sh" pr <number>` (no `--wait`). Each `check <name>:` line that is not
   `completed success` was red, or not finished, when the change merged. Tell the owner which, in plain words: the
   change went in without that check passing. Unless it was the setup pull request or the lead form pull
   request (step 2), also run `protected.sh <number>`; a `RESULT: protected` means it changed a file that needs
   Paul, so give the note.
3. Go on with step 7 for M, then steps 8 to 10.

## When a part needs Paul

Say: "This part needs Paul, who looks after the site's setup. clearsite can't send him a request yet." Then give a
short note the owner can copy to him:

- what they asked for, in their words
- what must change: the file, for a protected file, or what is stuck (the preview, the deploy, a repo setting)
- the pull request link
