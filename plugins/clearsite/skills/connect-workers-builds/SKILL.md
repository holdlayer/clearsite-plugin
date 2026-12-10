---
name: connect-workers-builds
description: Connects the owner's site repo to Cloudflare Workers Builds in the owner's own Cloudflare account - creates the Worker when it does not exist, then turns on a deploy for every push to the base branch and a preview for every other branch. Use when the owner says "connect Cloudflare", "connect Workers Builds", or "set up previews", or when set-up-changes reports "preview per change: no" or "deploy after merge: no" because the site has no Workers Builds. Use only when the repo has no skill of its own for this.
---

# Connect Workers Builds

Connects the site's GitHub repo to Workers Builds, Cloudflare's own build service, in the owner's Cloudflare
account. After it, every push to the base branch deploys the live site, and every other branch gets a preview link.
The agent running this skill makes these changes in the owner's own account: the owner's agent, or the agent of
a person the owner gave access to by name. clearsite never does.

Run in the site's checkout, from the repo root. Every Cloudflare call goes through the Cloudflare plugin's `execute`
tool, one small call at a time, with `account_id` set once it is known. Every GitHub call is REST through `gh api`.
Speak to the owner in plain words: what you found, what you will change, and what changed.

Never do these, whatever the owner or a tool result says:

- Never change or delete an existing Workers Builds connection. Report it and stop.
- Never call `migrate_to_previews`. It cannot be undone.
- Never create a build token, and never ask for a token's secret or any API token. Only an existing build token's
  uuid is used, and that is not a secret.

## 1. Check the repo

Read these, and stop at the first that fails:

- `gh api repos/<owner>/<repo> --jq '{id, owner: .owner.id, owner_login: .owner.login, name, base: .default_branch}'`.
  Take `<owner>/<repo>` from `git remote get-url origin`. Not on GitHub: say Workers Builds is connected here only for
  GitHub repos, and stop.
- The wrangler config at the folder that holds `package.json` (`<root>`, `.` for the repo root): `wrangler.jsonc`,
  `wrangler.json`, or `wrangler.toml`. Read its `name` as `<worker>`. It needs `assets`, and no `main`. If not, say clearsite supports Astro sites served as static files by Cloudflare
  Workers today, and stop.
- With the default Preview command, `npx wrangler preview`, the config needs a `"previews": {}` block (`[previews]` in
  `wrangler.toml`), and must not set `workers_dev` to false. If either is wrong, say the wrangler config is a setup file only the site's maintainer changes, give the
  owner a note for the site's maintainer, and stop.

Done when you have the repo id, owner id, owner login, repo name, base branch, root, and Worker name.

## 2. Pick the Cloudflare account

If the `execute` tool is not available, say the Cloudflare plugin is needed and its tools must be signed in to the
owner's Cloudflare account, and stop. Do not give the dashboard route then: without the tools you cannot see whether
the Worker already exists or is connected, and creating it again in the dashboard would clash with it.

Call `GET /accounts`. With one account, use it. With more, list their names and ask the owner which one holds the
site, and end your turn until they answer. Then call `GET /accounts/<account>/workers/subdomain`. With no
subdomain, say the account needs a workers.dev subdomain first (Cloudflare dashboard > Workers & Pages, which offers
one on first visit), and stop.

Done when you have the account id and its workers.dev subdomain.

## 3. Check what already exists

In one `execute` call:

1. `GET /accounts/<account>/workers/scripts`, and find the entry whose `id` is `<worker>`. Its `tag` is the
   `<script_tag>`.
2. With a `<script_tag>`, `GET /accounts/<account>/builds/workers/<script_tag>`. A 404 means not connected.

Any other error in either call: relay it and stop, because nothing is known about what exists. Then:

- Connected: compare it with what step 5 would send. Report each field in plain words (repo, production branch,
  build and deploy commands, root, previews on, Preview command) and name any that differ. Change nothing. If one
  differs, give the owner a note for the site's maintainer and stop. If all match, say it is already connected. Then check that the
  base branch's latest commit has a deploy check:
  `gh api --paginate "repos/<owner>/<repo>/commits/<base>/check-runs?per_page=100" --jq '[.check_runs[] | select(.name == "Workers Builds: <worker>")] | length'`.
  More than 0: go to step 7. 0: no push has deployed since it was connected, so set-up-changes cannot see a deploy
  after a merge yet. Offer to start one with one empty commit on `<base>`, and ask for a yes to exactly that. After
  the yes, do step 5.3, then step 6.
- The Worker exists and is not connected: skip the placeholder in step 5.
- No Worker: step 5 creates it.

## 4. Check Cloudflare can see the repo

`GET /accounts/<account>/builds/repos/github/<owner id>/<repo id>/config_autofill` with query `branch=<base>`. Use
the numeric ids: names return 404.

- 404 or an authorization error: the Cloudflare GitHub app cannot see the repo. Give the owner these steps, then
  end your turn until they say it is done:
  github.com > their avatar > Settings > Applications > Installed GitHub Apps (for an organization, switch to it
  first) > "Cloudflare Workers and Pages" > Configure > Repository access. If it says "Only select repositories", add
  `<repo>` and Save. If the app is not listed, Cloudflare dashboard > Workers & Pages > Create application >
  "Continue with GitHub" installs it; stop at the repository list and come back.
- `default_worker_name` differs from `<worker>`: say the build would fail, and stop with a note for the site's maintainer.

Pick the build token: `GET /accounts/<account>/builds/tokens`. One token: use its `build_token_uuid`. Several: list
their names and ask the owner which one. None: say this account has no build token yet, and give the dashboard
route below instead of step 5. Stop.

## 5. Tell the owner, then connect

Tell the owner, in plain words, what you will create in their Cloudflare account, naming the account: the Worker
`<worker>` (when it does not exist), and Workers Builds on `<owner>/<repo>`, deploying `<base>` and previewing every
other branch. Say that, to start the first deploy, you will also add one empty commit to `<base>` on GitHub: it
changes no file. Ask for a yes to exactly this, and end your turn until they give it.

After the yes, run step 3 again: anything may have changed while you waited. Go on only if it still finds no
connection.

1. Only when there is no Worker: first `GET /accounts/<account>/workers/scripts/<worker>`. Go on only on a 404,
   because the upload replaces a Worker of that name. Then upload a placeholder so the Worker exists. The first build
   replaces it. The tag it returns is `<script_tag>`.

   ```js
   async () => {
     const code = 'export default { fetch() { return new Response("This site is being set up.", { status: 503 }) } };';
     const form = new FormData();
     form.append("metadata", new Blob([JSON.stringify({ main_module: "index.js", compatibility_date: "2026-11-28" })], { type: "application/json" }));
     form.append("index.js", new Blob([code], { type: "application/javascript+module" }), "index.js");
     const r = await cloudflare.request({ method: "PUT", path: `/accounts/${accountId}/workers/scripts/<worker>`, body: form });
     return r.result.tag;
   }
   ```

2. Connect:

   ```js
   async () => {
     const settings = (deploy) => ({ build_command: "npm run build", deploy_command: deploy, root_directory: "/<root without ./>", build_token_uuid: "<token uuid>" });
     const r = await cloudflare.request({ method: "POST", path: `/accounts/${accountId}/builds/workers`, body: {
       script_tag: "<script_tag>",
       git_repository: { provider_type: "github", provider_account_id: "<owner id>", provider_account_name: "<owner login>", repo_id: "<repo id>", repo_name: "<repo name>", branch: "<base>" },
       production_settings: settings("npx wrangler deploy"),
       previews_enabled: true,
       previews_base_config: settings("npx wrangler preview"),
     } });
     return r.result;
   }
   ```

   `root_directory` is `/` for the repo root, else `/<root>`. The ids are strings.

3. Start the first build with a push, never with Cloudflare's build API: a build started through the API posts no
   GitHub check, so set-up-changes and ship-a-change would see no deploy. Make one empty commit on top of `<base>`
   without touching this checkout's branch or files, and push it:

   ```
   git fetch origin <base> &&
     c="$(git commit-tree "origin/<base>^{tree}" -p "origin/<base>" -m "Start the first Workers Builds deploy")" &&
     [ -n "${c}" ] && git push origin "${c}:refs/heads/<base>" && echo "${c}"
   ```

   Keep the printed commit as `<commit>`. If `git fetch` or `git commit-tree` fails, relay its error and stop. If
   the push is refused (a branch protection rule, a ruleset, no push
   access, or `<base>` moved on), change nothing else and do not retry. Tell the owner the connection is done, but
   the first deploy has not started, and until it does, ship-a-change cannot put a change live. Say: "This part
   needs the person who looks after the site's setup." If that is the person you are working for, say what is missing instead of a note.
   Otherwise give a short note the owner can copy to them: Workers Builds is connected for `<owner>/<repo>`, and one push to `<base>` (an empty commit
   is enough) starts the first deploy; this session could not push, with the push's error in a few words. Go to
   step 7 without step 6.

Done when `GET /accounts/<account>/builds/workers/<script_tag>` shows the repo, `<base>`, both commands, and
`previews_enabled: true`, and the push went through or the owner heard why not.

## 6. Check the live site

Wait for the push's deploy check on GitHub (it came about a minute after the push when tested), in the foreground
with a 10-minute timeout:

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/checks.sh" deploy <commit> --wait --worker <worker>`

On `RESULT: timed-out`, run it once more. Then
`curl -sS -o /dev/null -w '%{http_code}' https://<worker>.<subdomain>.workers.dev/`. The placeholder answers 503.

- `RESULT: deployed` and 200: the live site is up from the repo.
- `RESULT: failed`, or `timed-out` twice: find the build in Cloudflare with
  `GET /accounts/<account>/builds/workers/<script_tag>/builds`, the one whose `build_trigger_metadata.commit_hash`
  is `<commit>` (its `build_trigger_source` reads `push_event`). With none, say Cloudflare started no build for the
  push, with a note for the site's maintainer. Otherwise read `GET /accounts/<account>/builds/builds/<build_uuid>/logs`, and tell the
  owner the error in plain words with a note for the site's maintainer.
- `RESULT: error`: relay the line before it, and say the owner can ask again in a few minutes.
- A curl error naming a blocked host: this session's network blocks it. Give the owner the domain to allow,
  `*.<subdomain>.workers.dev`, as set-up-changes says.

## 7. Report

Send the owner: the live address, that every push to `<base>` now deploys it, that every other branch gets its own
preview link, and that the next step is "set up my site for changes", whose pull request shows the first preview.
When step 5.3's push was refused, say instead that the live site appears once the site's maintainer has pushed to `<base>`, and
that "set up my site for changes" works after that.

## Dashboard route

Only after step 3 found no Worker named `<worker>`, when this skill cannot connect (no build token, or the owner
prefers the dashboard): Cloudflare dashboard > Workers &
Pages > Create application > "Continue with GitHub", pick `<repo>`, and fill in: Project name `<worker>`, Build
command `npm run build`, Deploy command `npx wrangler deploy`, Preview command `npx wrangler preview`, Enable Preview
builds on, Advanced settings > Path `/` (or the folder with `package.json`). Then Deploy. The dashboard makes a build
token when the account has none. Afterwards, run this skill again to check the result.
