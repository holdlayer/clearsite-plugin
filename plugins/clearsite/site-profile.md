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
| `protected` | list of strings | Paths, relative to the repo root, that changes must not touch. An entry ending in `/` covers everything below it. Any other entry is that one file. A renamed file counts under its old and new path. |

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
  config and no `main`, or `main` exactly `worker/index.ts` (the lead form below). Then, except on `error`, a `setup outcome:` line for clearsite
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
- `lead-form.sh <number>`: whether the pull request is the lead form pull request, by its exact file set: every
  file under `templates/lead-form/src/` and `templates/lead-form/worker/` added (the test file may be absent), the
  wrangler config modified, one page under `src/pages/` modified or added, and `clearsite.json` modified only to add
  `worker/` and `src/lib/lead.ts` to `protected` (compared with the profile where the pull request began, so it
  still matches once merged). Paths are under the profile's `root`; no rename and nothing else. `lead-form` (ship
  then skips `protected.sh`), `not-lead-form`, or `error`.
- `turnstile.sh <root> <worker> <base>`: run in the checkout after `git fetch origin <base>`. Whether the lead
  form's Turnstile is on in production: the site key is what `<root>/src/lib/lead-config.ts` holds on
  `origin/<base>`, and the secret is whether `wrangler secret list --name <worker>` shows `TURNSTILE_SECRET` (names
  only). A `turnstile:` line names the missing part when exactly one is set. `on`, `off`, `half`, or `error`.
- `screenshots.sh <base-url> <out-dir> <page>...`: phone and desktop screenshots and text per page. `saved`,
  `unreachable`, or `error`.

A host the session cannot reach prints `cannot reach host: <host> (<reason>)`, such as `CONNECT tunnel failed,
response 403`, then `domain to allow: <domain>`. For a workers.dev host the domain is `*.<account>.workers.dev`,
because every preview gets a new host.

`--wait` polls for up to 9 minutes, so one run fits in a 10-minute foreground command. Every GitHub call is REST
through `gh api`.

## Templates

`templates/` holds files a skill copies into the site's `root`, at the same paths. The `add-lead-form` skill copies
`lead-form/`.

### lead-form

The site's own lead form: it posts to a Worker in the owner's Cloudflare account, which emails the lead through
Cloudflare Email Sending. The template holds no secret and no address.

| File | What it is |
|---|---|
| `src/lib/lead.ts` | The lead shape (name, phone or email, message, page, UTM, time, test code), `parseLead`, `emailFor`, and `turnstileMode`. |
| `src/lib/lead.test.ts` | Its vitest tests. Left out when the site has no vitest. |
| `src/lib/lead-config.ts` | `LEAD_FROM`, `PRODUCTION_HOST`, and `TURNSTILE_SITE_KEY`, empty in the template. The skill fills `LEAD_FROM` and `PRODUCTION_HOST` (the host of the profile's `site`). An empty `TURNSTILE_SITE_KEY` turns Turnstile off. |
| `src/components/LeadForm.astro` | The form, with the prop `contact`: the phone number or email the error text gives the visitor. |
| `worker/index.ts` | The Worker. It answers only `/api/lead`; every other path is the static site. |
| `wrangler-fragment.jsonc` | Not copied: the keys the skill merges into the wrangler config. |

What the form does:

- Fields `name`, `contact` (both required), and `message`; an off-screen honeypot field `website`; hidden `page` (the
  path the visitor is on), `cs_test`, and the five `utm_` fields, filled from the page's query.
- A post goes through the rate limit, the honeypot, the required fields, Turnstile when it is on, then one send to
  the Worker secret `LEAD_TO`. The visitor comes back to the same page with `?lead=sent`, `error`, `busy`, or
  `invalid`, and the form shows the matching line. A honeypot post is told `sent`.
- The email's subject is `New lead from <page>`, plus ` [test <code>]` when `cs_test` is 6 capital letters or digits.
  It never holds an answer.
- Worker log lines are JSON with `op: "lead"` and an `outcome`: `sent` (with the message id), `honeypot`,
  `invalid`, `rate-limited`, `turnstile-failed`, `config` (Turnstile half set), or `send-failed` (with its error
  code, such as `NO_RECIPIENT` or `E_RECIPIENT_PLAN_RESTRICTED`). They carry the test code, never a field the
  visitor typed or the recipient.
- Turnstile: the widget shows only when `TURNSTILE_SITE_KEY` is set and the page's host is `PRODUCTION_HOST`. The
  Worker checks a token only when the key and the Worker secret `TURNSTILE_SECRET` are both set. With exactly one
  of them it sends without checking, and on `PRODUCTION_HOST` logs `config`. Previews get no secret, so Turnstile is
  off there. Another host the production Worker answers on (its `workers.dev` address, or the other of `www` and
  the bare domain) shows no widget, so with Turnstile on its posts end as `turnstile-failed`.

The fragment adds `main` (`worker/index.ts`), `assets.binding` (`ASSETS`) and `assets.run_worker_first`
(`["/api/*"]`), `send_email` (`EMAIL`), and `ratelimits` (`LEAD_LIMIT`, 5 per 60 seconds), and repeats `send_email`
and `ratelimits` under `previews`, because previews do not inherit bindings. Its two `namespace_id` values,
`PRODUCTION_NAMESPACE_ID` and `PREVIEW_NAMESPACE_ID`, are placeholders: a `namespace_id` is one counter for the whole
Cloudflare account, so the skill writes a new random number for each. `wrangler deploy --dry-run` does not catch a
placeholder left in.
