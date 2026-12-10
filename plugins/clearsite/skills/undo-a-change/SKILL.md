---
name: undo-a-change
description: Undoes a change that already went live - opens a pull request that reverts it, waits for its preview, and looks at it at phone and desktop widths, so the owner can ship the site back. Also gives the owner the steps to roll back in their own Cloudflare dashboard when the live site is broken. Use when the owner says "undo the last change", "undo the new price", "put it back how it was", "revert that", "take that off the site", or "my site is broken" after a change went live. Use only when the repo has no skill of its own for this.
---

# Undo a change

An undo is a new change: a pull request that reverts one that shipped. It goes through the same preview and ship as
any change, so nothing goes live until the owner says "ship it" and the `ship-a-change` skill ships it. Do not ask the
owner to confirm before you open the pull request: the report names the change you are undoing, and they decide then.

The owner sees only plain words: what the site will look like after the undo. Never show them commands, commit IDs,
branch names, or file paths. Links to the pull request, the preview, and the live site are fine, and the note for
the site's maintainer may name a file. You never merge here, and you never edit the site to make an undo work: an undo that does not
apply cleanly or fails a check goes to the site's maintainer.

Run in the site's checkout, from the repo root. The scripts are in `${CLAUDE_PLUGIN_ROOT}/scripts/`. Run each with
`bash` in the foreground with a 10-minute timeout, never in the background. Every script ends with `RESULT: <word>`.
Relay the lines above it in plain words. On `RESULT: error` from any script, relay the line before it and stop.
Every GitHub call is REST through `gh api`, because cloud sessions block GraphQL. `<owner>/<repo>` is the `origin`
remote's path. The profile fields are described in `${CLAUDE_PLUGIN_ROOT}/site-profile.md`.

Every commit message, pull request title, and pull request body in this skill is exactly the text you write for it,
with no lines added. Never push to `<base>`.

## Where this runs

Run `echo "${CLAUDE_CODE_ENTRYPOINT:-none}"` on its own, and read its output before the next command.

- It contains `cowork` (a claude.ai chat or Cowork): you may open the undo from here, because it goes live only
  through "ship it" in Claude Code. Use the site's repo from this conversation, or ask the owner for its GitHub
  address. Clone it with `gh repo clone <owner>/<repo>`, `cd` into the clone, and run every step below from there.
- You have no shell: say undoing a change needs Claude Code on the site's repo. If the owner said the site is
  broken, give the steps under "The live site is broken", naming "your site's Worker" instead of its name. Stop.

## 1. Check the repo

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/requirements.sh"`

- `RESULT: repo-skills`: the repo has its own workflow. If the `repo skills:` line lists an `undo` or `revert`
  skill, follow it instead and stop here. If it lists only others (make-change, change, ship), tell the owner their
  repo has its own way to make changes but none to undo them, give the note under "When a part needs the site's maintainer", and stop.
- `RESULT: unsupported`: relay the `stack:` line in plain words and stop.
- `RESULT: not-github`: when `git remote -v` shows an SSH alias for GitHub (a host such as `github-work`), run the
  script again with `--repo <owner>/<name>`. Otherwise say an undo is a GitHub pull request, so the site's repo must
  be on GitHub, and stop.
- `profile: none on <base>`: the site is not set up for changes. Say so, offer to set it up with the
  `set-up-changes` skill, and stop. If the `setup pull request:` line names one that is open, say setup is waiting to
  be shipped instead.

When the `repo skills:` line lists other skills, read each one's description. If one undoes or reverts changes to
this site, follow it instead and stop here.

The `github pull requests:` line names `<base>`. Read the profile from the base branch, never from a pull request's
branch: `git fetch origin <base>`, then `git show origin/<base>:clearsite.json`.

An undo must be able to ship, so check the same three lines as step 1 of the `ship-a-change` skill: `squash merge:`,
`preview per change:`, and `deploy after merge:`. When one of them says the site cannot ship, as that step says,
open nothing: name what is missing in plain words, say the site stays as it is, and give the note under "When a part
needs the site's maintainer". If the owner said the site is broken, give the steps under "The live site is broken" too, since the
dashboard rollback still works. Other lines do not stop an undo. Keep any `cannot reach host:` line for step 6.

Done when you know `<base>`, the profile, and that the site can ship.

## 2. Find the change to undo

List the changes that shipped, newest first:

```
gh api "repos/<owner>/<repo>/pulls?state=closed&base=<base>&sort=updated&direction=desc&per_page=100" --jq '
  [.[] | select(.merged_at != null)] | sort_by(.merged_at) | reverse | .[:15][]
  | "#\(.number)  \(.merged_at)  \(.merge_commit_sha)  \(.title)"'
```

- "The last change", or the site broke after the last change: the first line that is not the site's setup (a pull
  request whose only file is `clearsite.json`). Then check nothing newer went on the base branch without a pull
  request: `git log --first-parent --format='%h %s' <its merge commit>..origin/<base>`, and for each commit listed,
  `gh api "repos/<owner>/<repo>/commits/<sha>/pulls" --jq 'length'`. A commit with `0` was put on the base branch
  directly, so it is newer than any change you could undo: name it by its commit message, say this skill cannot undo
  it, and give the note under "When a part needs the site's maintainer" (with the steps under "The live site is broken" if it is).
- A described change ("undo the new price"): match it by title, and by the files it changed
  (`gh api "repos/<owner>/<repo>/pulls/<number>/files" --jq '.[].filename'`) when the titles are not clear. Ask the
  owner, by title, only when more than one fits.
- No line fits: the change did not ship as a pull request, so this skill cannot find it. Say so in plain words, and
  give the note under "When a part needs the site's maintainer".
- Undoing an undo (a title that starts with `Revert `) brings the original change back. That is fine. Say so in the
  report.

Check the change before you touch anything:

1. **Already being undone:** list open pull requests with
   `gh api "repos/<owner>/<repo>/pulls?state=open&base=<base>" --jq '.[] | "\(.number) \(.head.ref) \(.title)"'`.
   One titled `Revert <title>` is this undo, opened earlier: say so, give its link, and go to step 6 for it.
2. **A setup file:** `bash "${CLAUDE_PLUGIN_ROOT}/scripts/protected.sh" <number>`. On `RESULT: protected`, the
   change touched a file that only the site's maintainer changes, so its undo would too. Open nothing: say so, and give the note under
   "When a part needs the site's maintainer", naming the listed files.
3. **All of it is in one commit:** compare `gh api repos/<owner>/<repo>/pulls/<number> --jq '"\(.additions) \(.deletions)"'`
   with `git diff --numstat <M>^1 <M> | awk '{a+=$1; d+=$2} END {print a+0, d+0}'`. If they differ, the change
   was merged in pieces, so reverting the merge commit would undo only part of it. Open nothing, and give the note
   under "When a part needs the site's maintainer".

Done when you have the pull request's number, its title, and its merge commit M, and all three checks passed.

## 3. Check for business rules

If the change's files include the profile's `notes` file, read what it added or changed:
`git diff <M>^1 <M> -- <notes>`. For each rule it added or changed, ask the owner in plain words whether it still
holds, for example: "That change also noted that estimates are always free. Should that rule stay?" Ask about all of
them in one message and wait.

- **Still holds:** the rule stays in the `notes` file (step 4).
- **No longer holds:** the undo takes it out too. If the change replaced an older line for that rule, the older line
  comes back.

Done when the owner has answered for every rule, or the change did not touch the `notes` file.

## 4. Make the undo on a branch

1. `git fetch origin <base>`, then `git switch -c undo/pr<number> origin/<base>`. If that branch already exists,
   locally or on `origin` (`git ls-remote --heads origin undo/pr<number>`), add `-2`, then `-3`, to the name. In a
   cloud session that started you on a branch of its own (not `<base>`, with no commits beyond `origin/<base>`), use
   that branch instead, and bring it up to date first with `git merge --ff-only origin/<base>`.
2. Check `git branch --show-current` is not `<base>`. If it is, stop and switch as in 1.
3. `git revert --no-commit <M>`. If git says the commit "is a merge but no -m option was given", run
   `git revert --no-commit -m 1 <M>` instead.
4. **Conflict** (the revert stops and lists conflicting files): if the only conflicting file is the `notes` file and
   every rule from step 3 stays, `git checkout origin/<base> -- <notes>` settles it: go on to 5. Any other conflict:
   do not resolve it yourself. Do "When a later change is in the way" below, then stop.
5. **Rules:** when step 3 asked, `git checkout origin/<base> -- <notes>`, so the `notes` file is as it is on the base
   branch. Then take out each line of a rule that no longer holds, and put back the older line it replaced, if any.
   If the base branch has no `notes` file, the change created it: when every rule stays, the checkout restores it,
   and when none stays, `git rm -q --cached <notes>` and delete it.
6. **Nothing to undo:** if `git diff --cached --quiet` succeeds, nothing on the site would change (the change only
   added rules that stay, or a later change already put it back). Run `git revert --abort`, say so in plain words,
   and open nothing.
7. In `root`, run each of the profile's `commands`, in order. If one fails, the undo does not work on the site as it
   is now. Run `git revert --abort` and push nothing. If the same command fails on `origin/<base>` too, the undo did
   not cause it. Either way, tell the owner the undo could not pass the site's checks, and give the note under "When
   a part needs the site's maintainer".

Done when every command passes.

## 5. Push and open the pull request

1. `git commit -m "Revert <title>"`, then `git push -u origin HEAD`.
2. `gh api repos/<owner>/<repo>/pulls -f title="Revert <title>" -f head=<branch> -f base=<base> -f body="Reverts #<number>: <one plain sentence on what goes back to how it was>."`
3. `bash "${CLAUDE_PLUGIN_ROOT}/scripts/protected.sh" <undo number>` must print `RESULT: clear`. If it prints
   `RESULT: protected`, close the undo pull request
   (`gh api -X PATCH repos/<owner>/<repo>/pulls/<undo number> -f state=closed`) and give the note under "When a part
   needs the site's maintainer".

Done when the undo pull request is open, its latest commit is pushed, and `protected.sh` printed `clear`.

## 6. Preview, check, and report

Follow the `make-a-change` skill, steps 5 to 7, for the undo pull request: wait for its preview, take and view every
screenshot, then report. Where that skill says to fix the cause or go back to its step 3 (a failed CI check, or a
screenshot that looks wrong), do not edit: tell the owner what is wrong in plain words, and give the note under "When
a part needs the site's maintainer". Its retry of a failed preview build and its other steps apply as written.

One more check: take the same pages on the live site, the profile's `site`:
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/screenshots.sh" <site> /tmp/clearsite-shots/live-undo<undo number> <page>...`
and compare each page's text, for each width (`phone`, `desktop`):
`diff /tmp/clearsite-shots/live-undo<undo number>/<folder>/<width>-text.txt /tmp/clearsite-shots/pr<undo number>-<head commit>/<folder>/<width>-text.txt`
The folder is the one the script's `page` line printed. The only difference must be the original change, backed out.
If the owner already rolled back in the dashboard, the live site may show no difference at all. Name anything else
to the owner in plain words. A rule kept in the `notes` file does not show on the site. On `RESULT: unreachable` for
the live site, say you could not compare it with the live site, with the `domain to allow:` line and where to add
it, as `make-a-change` step 6 says.

In the report, name the change you are undoing by its title and say what visitors will see instead. Say which rules
stay and which go, if step 3 asked. End with exactly: "Say ship it to put the site back, or tell me what to change."
When "Where this runs" found `cowork`, end instead with: shipping happens in Claude Code on the site's repo, which
checks the undo before it goes live, so open the site there and say "ship it" with the undo pull request link.

When the owner says "ship it", use the `ship-a-change` skill for the undo pull request.

Done when you reported, or told the owner what is stuck.

## When a later change is in the way

1. List the conflicting files: `git diff --name-only --diff-filter=U`. Then `git revert --abort`, and check
   `git status --short` is empty.
2. List the changes on the base branch after M that touched those files, newest first:
   `git log --first-parent --format='%H %s' <M>..origin/<base> -- <file>...`
3. For each, find its pull request:
   `gh api "repos/<owner>/<repo>/commits/<sha>/pulls" --jq '.[] | select(.merged_at != null) | "#\(.number) \(.title)"'`.
   Its name is the pull request's title. List each pull request once. A commit with no pull request was put on the
   base branch directly, by whoever looks after the site's setup: its name is its commit message, without a ` (#<n>)`
   ending.
4. Tell the owner, by name, which later changes touched the same part of the site, newest first, and that undoing
   this one alone would undo part of them too. Offer two choices:
   - Undo the later changes too: one undo at a time, newest first. Start with the newest, as its own undo from step
     2. Once it has shipped, undo the next, and last the one they asked for. Only changes that came from a pull
     request can be undone this way.
   - Ask the site's maintainer: give the note under "When a part needs the site's maintainer".
   When a change in the way has no pull request, offer only the note to the site's maintainer.

Wait for the owner's choice. Open nothing until they choose.

## The live site is broken

When the owner says the live site is broken, down, blank, or showing something wrong, an undo still takes several
minutes to build and check. The owner can put the site back right now in their own Cloudflare account. Give them
these steps first, in plain words:

1. Sign in to the Cloudflare dashboard and go to **Workers & Pages**.
2. Select the Worker `<worker>` (the profile's `worker`), then the **Deployments** tab.
3. The list is newest first. Find the version that was live just before the change that broke the site. Pick only one
   that was live on the site before, never a preview of a change that has not shipped.
4. Select the three dots on the right of that version, then **Rollback**, and confirm.

Say a rollback lasts only until the next change ships, so the undo below makes the fix stick. Then make the undo as
usual, from step 1, for the change that broke the site (the last one, unless the owner says which).

## When a part needs the site's maintainer

Say: "This part needs the person who looks after the site's setup." If that is the person you are working
for, name the files or the stuck part and say they change it themselves, in a pull request of its own, then ask
again; give no note. Otherwise give a short note the owner can copy to them:

- what they asked for, in their words
- what must change: the change to undo and why it cannot be undone here (a later change, a setup file, a failed
  check, a change merged in pieces, or a repo setting such as a failing deploy)
- the pull request link, when there is one
