# Site profile: clearsite.json

`clearsite.json` sits at the root of the site's repo. Setup proposes it in plain words, the owner confirms, and it
lands in a pull request of its own. The owner never has to read the file.

Every gate reads it from the repo's default branch (`default_branch` over GitHub REST), never from the pull request's
branch, so a pull request cannot loosen its own checks. The scripts in `scripts/` read it with `jq` from that branch,
and their flags (`--worker`, `--check`, `--protected`) replace a field when given.

| Field | Type | Meaning |
|---|---|---|
| `stack` | string | The supported stack. Today only `astro-static`. |
| `site` | string | The production URL, such as `https://example.com`. |
| `base` | string | The repo's default branch. A profile whose `base` names another branch is an error. |
| `root` | string | The app directory, relative to the repo root, where `package.json` is and `commands` run. `.` for the root. |
| `commands` | list of strings | The local checks to run in `root` before pushing, such as `npm run check`. |
| `ciChecks` | list of strings | The exact names of the CI check runs that must pass. Matched by exact name, never by prefix. |
| `worker` | string | The Cloudflare Worker name. The preview build is the check run `Workers Builds: <worker>`. |
| `pages` | list of strings | Paths to screenshot, each starting with `/`. Always includes `/`. |
| `notes` | string | The file, relative to the repo root, that holds the owner's preferences and business rules. |
| `protected` | list of strings | Paths, relative to the repo root, that changes must not touch. An entry ending in `/` covers everything below it. Any other entry is that one file. A renamed file counts under its old and new path. The skills never change these files; the site's maintainer does, the person who looks after the site's setup: the owner, or a person the owner gave access to. |

Unknown fields are ignored. A field with the wrong type is an error the scripts name in one plain line.

Example, for the pilot site (its workers.dev subdomain replaced with `example`):

```json
{
  "stack": "astro-static",
  "site": "https://clearsite-test-site.example.workers.dev",
  "base": "master",
  "root": ".",
  "commands": ["npm run check"],
  "ciChecks": ["check"],
  "worker": "clearsite-test-site",
  "pages": ["/", "/services", "/contact"],
  "notes": "docs/business.md",
  "protected": [
    ".github/",
    ".claude/",
    "CLAUDE.md",
    "clearsite.json",
    "package.json",
    "package-lock.json",
    ".nvmrc",
    "astro.config.mjs",
    "tsconfig.json",
    "wrangler.jsonc",
    "public/_headers",
    "public/_redirects",
    "scripts/"
  ]
}
```

## Scripts

Each script's last line is `RESULT: <word>`. Run them with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/<name>"`.

- `requirements.sh [--site <url>] [--root <dir>]`: run in the checkout. One line per thing setup needs: the repo's
  own skills, the stack, GitHub, the profile, an open setup pull request, the automated check, a preview per change,
  deploy after merge, squash merge, and each host. The stack is `astro-static` only with `assets` in the wrangler
  config and no `main`. Then, except on `error`, a `setup outcome:` line for clearsite
  (see `agent-reports.md`): `done`, `waiting`, `building`, `missing <item>...`, `stopped <why> [<skill>...]`, or
  `none (...)`. `cloudflareBuilds` replaces `previewPerChange` and `deployAfterMerge` when neither the base branch's
  latest commit nor any recent pull request has a `Workers Builds:` run. With the profile on the base branch, `done` waits
  for the base branch's deploy: until it shows, the line says `building`. `ready`, `missing`, `repo-skills`,
  `unsupported`, `not-github`, or `error`.
- `checks.sh pr <number> [--wait]`: CI, the preview build, and the preview link for the pull request's head commit.
  `green`, `pending`, `no-link` (the preview built, but Cloudflare posted no link for it in 5 minutes: see
  `preview-link.md`), `red`, `merged`, `closed`, `timed-out`, or `error`.
- `checks.sh deploy <sha> [--wait]`: the production build of a commit. `deployed`, `failed`, `pending`,
  `timed-out`, or `error`.
- `protected.sh <number>`: the changed files and the protected ones among them. `clear`, `protected`, or `error`.
- `screenshots.sh <base-url> <out-dir> <page>...`: phone and desktop screenshots and text per page. `saved`,
  `unreachable`, or `error`.

A host the session cannot reach prints `cannot reach host: <host> (<reason>)`, such as `CONNECT tunnel failed,
response 403`, then `domain to allow: <domain>`. For a workers.dev host the domain is `*.<account>.workers.dev`,
because every preview gets a new host.

`--wait` polls for up to 9 minutes, so one run fits in a 10-minute foreground command. Every GitHub call is REST
through `gh api`.
