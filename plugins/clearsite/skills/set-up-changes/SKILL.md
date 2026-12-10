---
name: set-up-changes
description: Sets up the owner's site repo for changes through clearsite - checks what the repo has, proposes a site profile, and opens one pull request that adds it. Use when the owner says "set up my site for changes" or "set up my repo", or asks for a first change in a repo whose default branch has no clearsite.json. Use only when the repo has no skill of its own for this.
---

# Set up a site for changes

Setup checks the site's repo, proposes a site profile (`clearsite.json`), and opens one pull request that adds only
that file. Make-change, ship, and undo read the profile later. Speak to the owner in plain words: what works, what is
missing, and what they need to do. The owner never reads the profile file, so state each field as a fact about their
site.

Run in the site's checkout, from the repo root. The scripts are in `${CLAUDE_PLUGIN_ROOT}/scripts/`. Run each with
`bash` in the foreground with a 10-minute timeout. Every script ends with `RESULT: <word>`. Relay the lines above it in
plain words. Every GitHub call is REST through `gh api`, because cloud sessions block GraphQL. The profile's shape and
each field's meaning are in `${CLAUDE_PLUGIN_ROOT}/site-profile.md`. Read it before step 2.

## 1. Check the repo

Find the live site address, if the repo names it: a `routes` entry in the wrangler config, or the README. Then run:

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/requirements.sh" --site <live site>`

Leave out `--site` when no address is known. Add `--root <folder>` when `package.json` is in a subfolder.

Once the script has run with any result but `error` (after a run with `--repo`, if you needed one), and before
anything below, send clearsite two reports as `${CLAUDE_PLUGIN_ROOT}/agent-reports.md` says: Claude Code is ready,
then setup's outcome from the `setup outcome:` line (or `stopped ownSkills`, when another skill's description makes
it one, as below). This tells clearsite right away when something is missing or setup stopped.

The script stops at the first of these, and so do you:

- `RESULT: repo-skills`: the repo has its own workflow for changes. Say so, name it in plain words, and follow the
  repo's own skill for any change. Open nothing.
- `RESULT: unsupported`: say how the site is built, from the `stack:` line, and that clearsite supports Astro sites
  served as static files by Cloudflare Workers today. Next.js and plain HTML sites are not supported yet. Open
  nothing.
- `RESULT: not-github`: say that every change is a GitHub pull request, so setup needs the site's repo on GitHub.
  Open nothing. When the origin host is an SSH alias for GitHub (`git remote -v` shows a host such as
  `github-work`), run the script again with `--repo <owner>/<name>` instead.
- `RESULT: error`: relay the line before it and stop.

When the `repo skills:` line lists other skills, read each one's description. If one makes changes, ships, or undoes
changes on this site, treat it as `RESULT: repo-skills`, and treat the outcome as `stopped ownSkills` with which of
`make`, `ship`, and `undo` the repo's skills do.

On `RESULT: ready` or `RESULT: missing`, tell the owner what each line means:

| Line | Say |
|---|---|
| `automated check` | Every change gets an automatic check before it can go live. |
| `preview per change` | Every change gets its own preview link. `not shown yet`: the setup pull request's own preview will show it. |
| `deploy after merge` | Shipping a change puts it live. `not shown yet`: the latest version is still building. |
| `squash merge` | GitHub lets a change land as one step. `not checked`: say this session could not read the setting. It is not missing. |

A `no` on any line is missing. A `cannot reach host:` line is not missing: this session's network blocks that host.
Give the owner the `domain to allow:` line exactly and where to add it:

- Web: Settings > Code > Cloud environments, select the environment, then Network access > Limited > Allowed
  domains. Add the domain on its own line and choose Save changes.
- Phone (Claude app): on the environment, the three dots > Edit environment > Allowed domains.

If Claude Code offers to allow the domain itself, the owner can say yes there. The domains apply to new sessions.

Two lines change what comes next. The first wins when both appear:

- `profile: clearsite.json is on <base>`: the site is already set up. Report the requirements, give the note under
  "When something is missing" for any `no`, and open nothing. A change to the profile is a change to a protected
  file, so it needs the site's maintainer.
- `setup pull request: #<n> is open`: a setup pull request already exists. Read its profile with
  `gh api "repos/<owner>/<repo>/contents/clearsite.json?ref=<its branch>" -H 'Accept: application/vnd.github.raw'`,
  check its `site` against saved sites as step 2's `site` field says, save the site in clearsite as the end of step
  2 says, then skip to step 4 with that
  number and that profile's `worker` and `ciChecks`.

Done when the owner has heard every requirement line in plain words, or why setup stopped.

## 2. Propose the profile

Propose each field from the repo, as `site-profile.md` describes it:

- `stack`: `astro-static`.
- `site`: the live site address. Ask the owner when the repo does not name it. When clearsite's `list_sites` tool is
  available, call it. If a saved site and this address differ only by a leading `www.`, name both and ask the owner
  which one is the live site. Use that one in the profile and in every report.
- `base`: the default branch from the `github pull requests:` line. Say it is the branch the live site is built from.
- `root`: the folder that holds `package.json`, `.` for the repo root.
- `commands`: the CI job's `run` steps for the check, in order, such as `npm ci`, `npm run check`, `npm test`,
  `npm run build`. Say they are the checks run on each change before it is pushed.
- `ciChecks`: the names on the `ci checks on pull request` line. With no pull request yet, the CI jobs that run on
  `pull_request`, by their `name:` when they have one.
- `worker`: the `worker:` line.
- `pages`: `/` plus up to two pages the owner names. Offer the main pages in `src/pages/`.
- `notes`: the file that already holds the owner's preferences and business rules, else `docs/business.md`. Say it is
  created the first time the owner states a rule.
- `protected`: always `.github/`, `.claude/`, `CLAUDE.md`, `AGENTS.md`, and `clearsite.json`, because they steer the
  checks and the agent. Then each of these that is present: the package manifest and lockfiles, Node version files
  (`.nvmrc`, `.node-version`, `.tool-versions`), the Astro, TypeScript, and test configs, the wrangler config,
  `public/_headers`, `public/_redirects`, and `scripts/`. Paths are relative to the repo root. Say these are the
  site's setup and build files, which only the site's maintainer changes.

Ask the owner to confirm or correct the list, and end your turn there. Wait for their answer, even when the owner
cannot reply in this run: the request to set up the site is not a yes to this list. If they give a live site address
that step 1 did not check, run `requirements.sh` again with `--site` and relay any new `cannot reach host:` line.

Then, once the owner has confirmed every field, save the site in clearsite: when the `name_site` tool is available,
call it with `address` set to the profile's `site`, and answer as step 2 of the `name-a-site` skill says. Skip this
when the tool is not available. Never let its answer hold up setup.

Done when the owner has confirmed every field, and the site is saved or the tool is not available.

## 3. Open the setup pull request

1. `git fetch origin <base>`, then `git switch -c clearsite/setup origin/<base>`. If the session already started you
   on a fresh branch of its own, use that branch.
2. Write `clearsite.json` at the repo root with the confirmed fields, two-space indented. Check that `jq . clearsite.json`
   parses it and `git status --short` lists only `?? clearsite.json`.
3. `git add clearsite.json`, then commit with the message `Add the clearsite site profile`, then `git push -u origin HEAD`. Use this message and
   the pull request title and body below exactly as written, with no lines added.
4. Open the pull request over REST:
   `gh api repos/<owner>/<repo>/pulls -f title="Add the clearsite site profile" -f head=<branch> -f base=<base> -f body="Adds clearsite.json, the site profile clearsite's change, ship, and undo skills read. Changes nothing else."`
5. Check `gh api repos/<owner>/<repo>/pulls/<number>/files --jq '.[].filename'` prints only `clearsite.json`.

Done when the pull request is open and adds only `clearsite.json`.

## 4. Wait for its checks

The profile is not on `<base>` yet, so pass its values as flags:

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/checks.sh" pr <number> --wait --worker <worker> --check "<name>"`

Give `--check "<name>"` once for each `ciChecks` name, in quotes.

- `RESULT: green`: the automated check and the preview build both passed on this change. The `preview link:` line is
  its preview. Use that line, never a link built from the branch name.
- `RESULT: red`, a CI check failed: this pull request changes no site file, so the check fails on the base branch too,
  or the check's name is wrong. Relay the failing check and treat it as missing.
- `RESULT: red`, only the Workers Builds check failed: push one empty commit (`git commit --allow-empty -m "Retry the
  preview build"`, then `git push`) and wait again. If it fails again, treat the preview as missing.
- `RESULT: no-link`: both checks passed, but Cloudflare has not posted the preview link. Follow
  `${CLAUDE_PLUGIN_ROOT}/preview-link.md`. A link it finds is this change's preview. Without one, the preview is not
  missing: say it built and its link is not posted yet.
- `RESULT: timed-out`: look at the check lines. A check that says `missing -` never started: for a CI check, its name
  is wrong, so read the real names with
  `gh api "repos/<owner>/<repo>/commits/<head commit>/check-runs" --jq '.check_runs[].name'`, correct `ciChecks` with
  the owner, push the corrected profile, and wait again. For `Workers Builds:`, the site builds no preview of other
  branches, so treat the preview as missing. Otherwise run the same command once more, and if it times out again, say
  the build is slow and offer to check later.
- `RESULT: closed`: the pull request was closed. Say so, and offer to open a new one from step 3.
- `RESULT: merged`: setup is finished.
- `RESULT: error`: relay the line before it and stop.

When step 1 printed no preview link, run `requirements.sh` again now: it finds this pull request's preview and
checks that this session can reach it. Relay any new `cannot reach host:` line as step 1 says.

Done when the script printed `green`, `preview-link.md` found the link, or you have said which check failed, is
slow, or has no link posted yet.

## 5. Report

First run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/requirements.sh" --site <the profile's site>` again (with the same
`--root` or `--repo` as before), and send setup's outcome from its `setup outcome:` line as
`${CLAUDE_PLUGIN_ROOT}/agent-reports.md` says. Relay any new `cannot reach host:` line as step 1 says.

When its `profile:` line says `clearsite.json is on <base>`, the setup pull request shipped while step 4 waited.
Then also send the site profile, read from `origin/<base>` as `agent-reports.md` says:
`{ "fact": "siteProfile", "site": "<site>", "repo": "<owner>/<repo>", "worker": "<worker>" }`. Otherwise send
nothing for it here: the `ship-a-change` skill sends it when it ships this pull request.

Then send the owner:

- each requirement in plain words, as step 1 says
- the pull request link and the preview link, or that the preview built and its link is not posted yet
- "Setup is finished once this pull request is shipped."

## When something is missing

When the `setup outcome:` line names `cloudflareBuilds`, the site has no Workers Builds (no
`Workers Builds: <worker>` run at all). Offer the `connect-workers-builds` skill first: it connects the repo in the
owner's own Cloudflare account. Setup itself changes nothing there.

Say what still works: a change is still a pull request with local checks, with a preview only if the site has one.
Say that ship and undo will refuse until it is fixed. Then say: "This part needs the person who looks after the site's
setup." If that is the person you are working for, say what is missing instead of a note. Otherwise give a short note the owner can copy to them: what they asked for,
what is missing (the requirement, or the file that must change), and the pull request link. An unreachable host needs
no note, because the owner allows the domain.

When the repo has no profile yet, still open the setup pull request once the owner confirms it.
