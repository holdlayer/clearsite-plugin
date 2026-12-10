---
name: make-a-change
description: Makes a change to the owner's site and gives them a checked preview - edits on a branch, runs the site's checks, opens a pull request, waits for its preview, and looks at it at phone and desktop widths. Use when the owner asks to change, add, remove, or fix anything on the site (wording, prices, images, sections, pages, layout), states a preference or business rule for the site, or asks for more changes to a pull request that is still open. Use only when the repo has no skill of its own for this.
---

# Make a change

You take the owner's request to a checked preview. The owner sees only plain words: what the site will look like
and do. Never show them commands, commit IDs, branch names, or file paths. Links to the pull request and the preview
are fine, and the note for the site's maintainer may name a file. You never merge here. Shipping is the `ship-a-change` skill.

Run in the site's checkout, from the repo root. The scripts are in `${CLAUDE_PLUGIN_ROOT}/scripts/`. Run each with
`bash` in the foreground with a 10-minute timeout, never in the background. Every script ends with `RESULT: <word>`.
Relay the lines above it in plain words. On `RESULT: error` from any script, relay the line before it and stop.
Every GitHub call is REST through `gh api`, because cloud sessions block GraphQL. `<owner>/<repo>` is the `origin`
remote's path. The profile fields are described in `${CLAUDE_PLUGIN_ROOT}/site-profile.md`.

Every commit message, pull request title, and pull request body in this skill is exactly the text you write for it,
with no lines added. Never push to `<base>`: every change goes through a pull request.

## 1. Check the repo

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/requirements.sh"`

Once the script has run with any result but `error`, and before anything below, send clearsite a report that Claude
Code is ready, as `${CLAUDE_PLUGIN_ROOT}/agent-reports.md` says. When the `profile:` line says `clearsite.json is on
<base>`, also send setup's outcome from the `setup outcome:` line, with the profile's `site` (read it with
`git show origin/<base>:clearsite.json` after `git fetch origin <base>`).

- `RESULT: repo-skills`: the repo has its own workflow. If the `repo skills:` line lists a `make-change` or `change`
  skill, follow it instead and stop here. If it lists only a ship, undo, or revert skill, tell the owner their repo
  has its own way to ship changes but none to make them, give the note under "When a part needs the site's maintainer", and stop.
- `RESULT: unsupported`: relay the `stack:` line in plain words and stop.
- `RESULT: not-github`: when `git remote -v` shows an SSH alias for GitHub (a host such as `github-work`), run the
  script again with `--repo <owner>/<name>`. Otherwise say every change is a GitHub pull request, so the site's repo
  must be on GitHub, and stop.
- `profile: none on <base>`: the site is not set up for changes yet. Say so, and offer to set it up with the
  `set-up-changes` skill. If the `setup pull request:` line names one that is open, say setup is waiting to be
  shipped instead. Make no change until the profile is on `<base>`.

When the `repo skills:` line lists other skills, read each one's description. If one makes changes to this site,
follow it instead and stop here.

Read the profile from the base branch, never from a pull request's branch: `git fetch origin <base>`, then
`git show origin/<base>:clearsite.json`. The `github pull requests:` line names `<base>`.

Read the `preview per change:` line. Only `no (none of the last ... pull requests has a ... run)` means this site
gives no preview for each change: then follow "No preview" below. Every other form, including `no (pull request
#<n>: ...)` for one failed build, means go on as written, and step 5 finds out. Other `no` lines and `RESULT:
missing` do not stop a change. Keep any `cannot reach host:` line for step 6.

Done when you know `<base>`, the profile, and whether the site has a preview per change.

## 2. Understand the request

- Read the profile's `notes` file, if it exists, and follow it: voice, words to avoid, pricing and other business
  rules. Read it from `origin/<base>`, and for more changes to an open pull request, from that branch too, because
  the pull request may already hold a new rule.
- When the owner states a preference or a business rule, or corrects you in a way that should hold next time, write
  it in the `notes` file in the same pull request as one short plain line. If the file does not exist, create it
  with the heading `# Preferences and business rules`. If the rule changes what the site shows today, apply it to
  the site in the same pull request. A rule that changes nothing visible is a pull request with only the notes line.
- When the change touches the lead form, read `${CLAUDE_PLUGIN_ROOT}/lead-shape.md` first and follow it.
- Never guess a fact about the business: a price, a tax rate, an address, a phone number, hours, a name. If the
  request needs one you do not have, ask for it.
- Besides a missing fact, ask a question only when two readings of the request would look different on the site.
  Ask one question that names both readings, and wait. A clear request gets no question.
- Compare what the change needs with the profile's `protected` list. An entry ending in `/` covers everything below
  it. A request that needs a protected file is split: do the part that needs no protected file as its own change,
  and give the note under "When a part needs the site's maintainer" for the rest. If nothing is left without a protected file, give
  only the note and open nothing.

Done when you can say in one sentence what visitors will see differently.

## 3. Make the change on a branch

- **New change:** `git fetch origin <base>`, then `git switch -c change/<short-name> origin/<base>`. In a cloud
  session that started you on a branch of its own (not `<base>`, with no commits beyond `origin/<base>`), use that
  branch instead, and bring it up to date first with `git merge --ff-only origin/<base>`.
- **More changes to an open pull request:** find it first. In this conversation you know its number. Otherwise list
  the open ones with
  `gh api "repos/<owner>/<repo>/pulls?state=open&base=<base>" --jq '.[] | "\(.number) \(.head.ref) \(.title)"'`
  and pick it by title. Ask the owner only when more than one fits. Check it is still open with
  `gh api repos/<owner>/<repo>/pulls/<number> --jq '.state, .merged'`. If it was merged or closed, say so (merged:
  it already shipped) and make the request a new change. Otherwise `git fetch origin <branch>`, then
  `git switch <branch>`, then `git merge --ff-only origin/<branch>`.
- Check `git branch --show-current` is not `<base>`.
- Make the edit. The site's pages are in `src/pages/` under `root`, so `src/pages/services.astro` is the `/services`
  page. Never edit a file on the `protected` list.
- In `root`, run each of the profile's `commands`, in order.

Done when every command passes. If one fails, fix the cause and run them all again.

## 4. Push and open the pull request

1. Commit with a one-line imperative message that says what visitors will see, such as `Show prices with tax on the
   services page`.
2. `git push -u origin HEAD`.
3. For a new change, open the pull request over REST:
   `gh api repos/<owner>/<repo>/pulls -f title="<the commit message>" -f head=<branch> -f base=<base> -f body="<one or two plain sentences on what changed and why>"`
   The title becomes the commit message when the change ships, so keep it one imperative line. For more changes to
   an open pull request, the push updates it.
4. `bash "${CLAUDE_PLUGIN_ROOT}/scripts/protected.sh" <number>` must print `RESULT: clear`. On `RESULT: protected`,
   put each listed file back as it is on the base branch (`git checkout origin/<base> -- <file>`), or delete it if
   this change added it. Run the `commands` again, commit, push, and run `protected.sh` again. If the change cannot
   work without that file, give the note under "When a part needs the site's maintainer".

Run this step again after every push in this skill. Done when the pull request is open, its latest commit is
pushed, and `protected.sh` printed `clear`.

## 5. Wait for the preview

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/checks.sh" pr <number> --wait`

It waits for the profile's `ciChecks` and the preview build on the pull request's latest commit, for up to 9
minutes, and for Cloudflare to post that commit's preview link. First check that its `head commit:` line equals
`git rev-parse HEAD`. Right after a push, GitHub can still report the commit before it. If they differ, run the
command again.

- `RESULT: green`: go to step 6. The `preview link:` line is the preview. Use that line, never a link built from the
  branch name.
- `RESULT: red`, a CI check failed: read why with
  `gh api "repos/<owner>/<repo>/actions/runs?head_sha=<head commit>"`, then that run's jobs and logs. Fix the cause,
  run the `commands`, and go to step 4. If the same check fails on `<base>` too, the change did not cause it: give
  the note under "When a part needs the site's maintainer".
- `RESULT: red`, only the `Workers Builds:` check failed: the change built in CI, so the cause is usually Cloudflare's
  settings. Retry once with an empty commit, `git commit --allow-empty -m "Retry the preview build"`, then
  `git push`, and wait again. If it fails again, tell the owner the preview is stuck and give the note under "When a
  part needs the site's maintainer".
- `RESULT: no-link`: the preview built, but Cloudflare has not posted its link. Follow
  `${CLAUDE_PLUGIN_ROOT}/preview-link.md`. With a link, go to step 6 and use it as the preview.
- `RESULT: timed-out`: look at the check lines. A check that still says `missing -` never started: the profile names
  a check this site does not run, or the build never starts. Say the checks could not run and give the note under
  "When a part needs the site's maintainer". Otherwise run the same command once more. If it times out again, tell the owner the
  build is slow and offer to check again later.
- `RESULT: closed`: the pull request was closed. Say so, and offer to start the change again.
- `RESULT: merged`: it already shipped. A new request is a new change.

Done when the script printed `green` for the latest commit, or you have told the owner what is stuck.

## 6. Look at the preview yourself

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/screenshots.sh" <preview link> /tmp/clearsite-shots/pr<number>-<head commit> <page>...`

The pages are every entry in the profile's `pages`, plus each page the change touches that is not in the list, such
as a new page or one edited under `src/pages/`. It saves, per page, one screenshot per screen at phone (390 wide) and
desktop (1440 wide) widths, and the page text at each width.

Open and look at every screenshot: for each page, as many `phone-NN.png` and `desktop-NN.png` files as its
`phone: <n> screenshots` and `desktop: <n> screenshots` lines say. Check:

- Every `page` line says `HTTP 200`.
- The change is there at both widths, and looks the way the owner asked.
- Nothing nearby broke: no overlapping or cut-off text, no blank sections, nothing wider than the screen, and images
  load.
- New wording appears in `phone-text.txt` and `desktop-text.txt` exactly as intended: spelling, punctuation, and
  prices.

If something is wrong, go back to step 3 on the same branch.

On `RESULT: unreachable`, this session's network blocks the preview. That is not a failed change. Give the owner
the `domain to allow:` line exactly and where to add it:

- Web: Settings > Code > Cloud environments, select the environment, then Network access > Limited > Allowed
  domains. Add the domain on its own line and choose Save changes.
- Phone (Claude app): on the environment, the three dots > Edit environment > Allowed domains.

If Claude Code offers to allow the domain itself, the owner can say yes there. The domains apply to new sessions.
On `RESULT: unreachable` or `RESULT: error`, say you could not look at the preview yourself, so the owner should
look at it before shipping. Never say you checked it.

Done when every screenshot of the latest commit has been viewed and all checks pass, or you have said why you could
not look. Remember the commit you checked: ship needs it.

## 7. Report

Send the owner:

- the preview link, and the pull request link
- two or three plain sentences on what changed, at phone and desktop widths
- any rule you saved, in their words
- that you checked it at both widths and anything you noticed, or that you could not look and why
- last, exactly: "Say ship it when you're happy, or tell me what to change."

## Revising

When the owner asks for more changes after a report ("make it bigger"), it is the same pull request. Run steps 2 to
4 on its branch, then steps 5 to 7 for the new latest commit. Every revise gets new screenshots and a new report.

## No preview

When step 1 says the site gives no preview for each change, run steps 2 to 4, then skip steps 5 to 7. Tell the owner
the change passed the site's checks before it was pushed, that this site has no preview for each change, so there
is nothing to look at before it goes live, and that ship and undo will not work until it has one. Give the pull
request link and the note under "When a part needs the site's maintainer", with what is missing. Do not say "ship it".

## When a part needs the site's maintainer

Say: "This part needs the person who looks after the site's setup." If that is the person you are working
for, name the files or the stuck part and say they change it themselves, in a pull request of its own, then ask
again; give no note. Otherwise give a short note the owner can copy to them:

- what they asked for, in their words
- what must change: the file, for a protected file, or what is stuck
- the pull request link, when there is one
