# Reports to clearsite

clearsite's `agent_report` tool moves the owner's onboarding progress. The set-up-changes, make-a-change,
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
