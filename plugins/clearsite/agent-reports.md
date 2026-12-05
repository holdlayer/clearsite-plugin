# Reports to clearsite

clearsite's `agent_report` tool moves the owner's onboarding progress and tells clearsite the site's repo and
Worker. The set-up-changes, make-a-change,
ship-a-change, and add-lead-form skills send a report at the points their steps name, and nowhere else.

Every report:

- Skip it when the `agent_report` tool is not available, and when the call fails. Never retry it, wait on it, or let
  its answer change what the skill does next.
- Send only the values below, never sentences.
- Do not tell the owner about it or relay its answer. An answer that starts `Not noted` or `Already noted` is
  expected: the site is not saved in clearsite yet, or the step was already done. The owner sees their progress when
  they ask for it.

## Claude Code is ready

`{ "fact": "claudeCodeReady" }`

## Setup's outcome

Read it from the `setup outcome:` line of the latest `requirements.sh` run:

| Line | Send |
|---|---|
| `setup outcome: none (...)` | nothing |
| `setup outcome: done`, `waiting`, or `building` | `{ "fact": "setupOutcome", "site": "<site>", "outcome": "<that word>" }` |
| `setup outcome: missing <item>...` | `{ "fact": "setupOutcome", "site": "<site>", "outcome": "missing", "missing": ["<item>", ...] }` |
| `setup outcome: stopped notAstroStatic` or `notGitHub` | `{ "fact": "setupOutcome", "site": "<site>", "outcome": "stopped", "stoppedBecause": "<that word>" }` |
| `setup outcome: stopped ownSkills <skill>...` | `{ "fact": "setupOutcome", "site": "<site>", "outcome": "stopped", "stoppedBecause": "ownSkills", "ownSkills": ["<skill>", ...] }` |

Copy the words exactly as the line prints them. `<site>` is the profile's `site`. Before there is a profile, it is
the live site address setup found or the owner gave. When no address is known, send nothing.

## A change went live

`{ "fact": "changeLive", "site": "<site>" }`, with the profile's `site`.

## The site profile

After a pull request merges, read the profile from the base branch, never from a pull request's branch:
`git fetch origin <base>`, then `git show origin/<base>:clearsite.json | jq -c '{site, worker}'`. Send

`{ "fact": "siteProfile", "site": "<site>", "repo": "<owner>/<repo>", "worker": "<worker>" }`

with the profile's `site` and `worker`, and the repo as the `github pull requests:` line of `requirements.sh` names
it. When the base branch has no `clearsite.json`, or it has no `site` or `worker`, send nothing.

The answer names the repo and Worker clearsite recorded, and may ask whether a different repo in Workers Builds is
intended. Do not relay it, as with every report: clearsite shows that question on the site's card.
