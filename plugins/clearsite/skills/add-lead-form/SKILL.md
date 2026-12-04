---
name: add-lead-form
description: Adds a lead form to the owner's site that emails each lead to them - turns on Cloudflare Email Sending in the owner's own Cloudflare account, verifies the address that receives leads, opens a pull request that adds the form to one page, and has the owner send one test lead on its preview. Use when the owner asks for a contact form, a lead form, a quote request form, or for leads or enquiries from the site to reach their email. Use only when the repo has no skill of its own for this, and only in Claude Code on the owner's computer.
---

# Add a lead form

The form posts to a small Worker in the owner's own Cloudflare account, which emails each lead from
`leads.<domain>` to the address the owner gives. You make every change yourself, in the owner's Cloudflare account
and repo, with their own `wrangler login`, after their yes. clearsite makes none.

The owner does at most three things: approve `wrangler login` (only when it is not signed in already), click the
link Cloudflare emails to the address that receives leads (only when it is not verified already), and send one test
lead on the preview and say whether it arrived. Do everything else yourself.

The owner sees only plain words: what the form does, what will change, and what they need to do. Never show them
commands, commit IDs, branch names, or file paths. Links to the pull request and the preview are fine, and the note
for Paul may name a file.

Run in the site's checkout, from the repo root. The scripts are in `${CLAUDE_PLUGIN_ROOT}/scripts/`, and the form's
files in `${CLAUDE_PLUGIN_ROOT}/templates/lead-form/` (described in `${CLAUDE_PLUGIN_ROOT}/site-profile.md`). Run
each script with `bash` in the foreground with a 10-minute timeout. Every script ends with `RESULT: <word>`. Relay the
lines above it in plain words. On `RESULT: error` from any script, relay the line before it and stop. Every GitHub
call is REST through `gh api`. `<owner>/<repo>` is the `origin` remote's path. Run every `npx wrangler` command in the
profile's `root`.

**The address that receives leads** goes only into wrangler commands on stdin, as step 4 says. Never write it in a
file, a commit, a pull request title or body, a comment, or a report to clearsite, and never repeat it in your
replies beyond confirming it once in step 1.

## 1. Check, then say what will happen

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/requirements.sh"`

Act on it as `make-a-change` step 1 says, and send the same two reports (`${CLAUDE_PLUGIN_ROOT}/agent-reports.md`).
This skill sends no report of its own. A repo skill that adds forms or makes changes comes first: follow it and stop.
The profile must be on `<base>`, and the `preview per change:` line must not say `no (none of the last ...)`: the
owner's test runs on the preview. If either fails, say what is missing as `make-a-change` does, and stop.

Read the profile with `git fetch origin <base>`, then `git show origin/<base>:clearsite.json`. `<root>` is its
`root`, `<worker>` its `worker`, `<site>` its `site`. Then check these, and stop at the first that fails:

- **The form is not there yet:** the wrangler config on `origin/<base>` has no `main`, and none of the template's
  paths exist there (`git ls-tree -r --name-only origin/<base> -- <root>/src/lib/lead.ts <root>/worker` prints
  nothing). When the form is there, say so: adding it to another page is a normal change (`make-a-change`).
- **Previews:** the wrangler config has a `"previews"` block (`[previews]` in `wrangler.toml`). With none, stop with
  the note under "When a part needs Paul": this form has only been proven on sites that preview with
  `npx wrangler preview`.
- **Wrangler:** `npx wrangler --version` is 4.169.0 or later. Older: stop with the note (the lockfile is a file only
  Paul changes).
- **Cloudflare login:** `npx wrangler whoami`. It must list `email_sending (write)` and `email_routing (write)`.
  - Not logged in: say Cloudflare needs their OK once, run `npx wrangler login`, and tell the owner to approve it in
    the browser window that opens (owner step 1). Run `whoami` again. In a cloud session, or with no browser on
    this computer, say this setup runs in Claude Code on the owner's own computer, and stop.
  - Logged in without those two: run `npx wrangler login` again the same way.
  - More than one account: find the one that holds the Worker. For each account id, run
    `CLOUDFLARE_ACCOUNT_ID=<id> npx wrangler deployments list --name <worker>`; the account where it works is
    `<account>`. Put `CLOUDFLARE_ACCOUNT_ID=<account>` before every wrangler command below. When the wrangler config
    names an `account_id` other than `<account>`, stop with the note.
- **The sending domain:** the host of `<site>` without a leading `www.`. When that host ends in `.workers.dev`, the
  site has no domain of its own, so it sends from another domain in the same Cloudflare account: run
  `npx wrangler email sending list` and offer each domain it shows (a `leads.` subdomain there is already set up),
  and ask the owner which domain of theirs on Cloudflare to send from. With none, say the form needs a domain in
  their Cloudflare account to send email from, and stop. Leads are sent from `leads@leads.<domain>`.

Then ask for three things in one message, and wait:

- the email address that should receive leads
- the phone number or email address the form shows a visitor when sending fails
- the page the form goes on (one of the site's pages, such as the contact page)

Then say what will change, in plain words, and ask for their yes: sending is turned on for `leads.<domain>` (six
email records under `leads.<domain>`, nothing else on the domain changes), Cloudflare emails a link to the address
that receives leads unless it is verified already, and a pull request adds the form to that page, to look at on its
preview before anything goes live. Wait for the yes. Anything else is not a yes.

Done when the owner said yes.

## 2. Turn on sending

`npx wrangler email sending list <domain>`. When it shows `leads.<domain>`, reuse it and change nothing. Otherwise
run `npx wrangler email sending enable leads.<domain>`, then `npx wrangler email sending list <domain>` again: it must
show `leads.<domain>`.

When `enable` says "Could not find a zone", the domain's DNS is not in this Cloudflare account: say so, and stop with
the note. Never run `email sending disable`.

## 3. Verify the address

`npx wrangler email routing addresses list`. When the address is there and verified, skip this step: it is not an
owner step then.

Otherwise `npx wrangler email routing addresses create <address>`. Tell the owner Cloudflare just emailed a link to
that inbox, and to click it (owner step 2). Then check every 30 seconds, for up to 10 minutes, with
`npx wrangler email routing addresses get <address-id>` (the id that `create` or `list` printed, not the address),
until it shows verified. Not verified after 10 minutes: ask the owner to look in that inbox and its spam folder, and
check again when they say they clicked it. Never delete an address.

## 4. Set the address as a secret

Pipe it on stdin, so wrangler does not prompt for it:

- Production: `printf '%s' '<address>' | npx wrangler secret put LEAD_TO --name <worker>`
- Previews: `printf '%s' '<address>' | npx wrangler preview base-config secret put LEAD_TO --worker-name <worker>`
  (`--name` there would be a preview's name, not the Worker's)

## 5. The pull request

This skill carries its own steps here instead of `make-a-change`, because the form changes the wrangler config and
`clearsite.json` on purpose. Never push to `<base>`.

1. `git fetch origin <base>`, then `git switch -c change/lead-form origin/<base>`.
2. Copy `${CLAUDE_PLUGIN_ROOT}/templates/lead-form/src/` and `.../worker/` into `<root>`, keeping their paths. Leave
   out `src/lib/lead.test.ts` when `package.json` has no `vitest`. Do not copy `wrangler-fragment.jsonc`. Change no
   copied file except `src/lib/lead-config.ts`.
3. In `src/lib/lead-config.ts`, set `LEAD_FROM` to `leads@leads.<domain>` and `PRODUCTION_HOST` to the host of
   `<site>` (as it is, `www.` included). Leave `TURNSTILE_SITE_KEY` empty.
4. Merge `${CLAUDE_PLUGIN_ROOT}/templates/lead-form/wrangler-fragment.jsonc` into the wrangler config by editing it,
   as the fragment's comment says, keeping the config's comments and its other keys. For `wrangler.toml`, write the
   same keys in TOML. Replace the two placeholders with two different random 7-digit numbers, from
   `for i in 1 2; do echo $(( $(od -An -N4 -tu4 /dev/urandom) % 9000000 + 1000000 )); done`. Then
   `grep -n NAMESPACE_ID <the config>` must print nothing.
5. Add the form to the page the owner named: import `LeadForm` from `src/components/LeadForm.astro` (relative to the
   page) and place `<LeadForm contact="<the phone or email for the error text>" />` where a visitor would expect it.
6. In `clearsite.json`, add `worker/` and `src/lib/lead.ts` to `protected` (each with `<root>/` in front when
   `<root>` is not `.`), so later changes cannot edit the form's code. Change nothing else in it.
7. In `<root>`, run each of the profile's `commands`, in order. Fix any failure in the files you wrote and run them
   all again.
8. `git status --short` must list only the copied files, the wrangler config, the page, and `clearsite.json`.
9. Commit with the message `Add a lead form that emails each lead`, then `git push -u origin HEAD`.
10. Open the pull request:
    `gh api repos/<owner>/<repo>/pulls -f title="Add a lead form that emails each lead" -f head=change/lead-form -f base=<base> -f body="Adds a form that emails each lead to the business, sent by Cloudflare Email Sending in the business's own Cloudflare account. Turnstile is off."`
11. `bash "${CLAUDE_PLUGIN_ROOT}/scripts/lead-form.sh" <number>` must print `RESULT: lead-form`. Otherwise the
    pull request holds something else: fix it from the `lead form: no (...)` line, push, and run it again.
12. `bash "${CLAUDE_PLUGIN_ROOT}/scripts/checks.sh" pr <number> --wait`, then `screenshots.sh` of the preview, as
    `make-a-change` steps 5 and 6 say, with the form's page among the pages.

Done when `lead-form.sh` printed `lead-form`, the checks are green, and you looked at the preview at both widths.

## 6. The test lead on the preview

Make a test code of six capital letters and digits: `LC_ALL=C tr -dc 'A-Z0-9' </dev/urandom | head -c 6`.

Give the owner the preview link to the form's page with `?cs_test=<code>` added, and ask them to fill in the form
there, send it, and say whether an email titled "New lead from <page> [test <code>]" arrived at the address that
receives leads (owner step 3).

Record what they said as a comment on the pull request, in these words only:
`gh api repos/<owner>/<repo>/issues/<number>/comments -f body="Lead form test, preview, code <code>: the owner's agent reports the owner said it arrived. <UTC time, such as 2026-12-04 15:00 UTC>"`
(or `said it did not arrive`).

- **Arrived:** report as `make-a-change` step 7 does, and say the test arrived. End with exactly: "Say ship it when
  you're happy, or tell me what to change."
- **Did not arrive:** do not offer to ship. You cannot read the preview's log (`wrangler tail` does not work before
  the form's Worker is deployed, the `wrangler login` cannot read saved logs, and a preview's lines do not show in
  the Worker's Observability view). Instead, send one test to the preview yourself with a new code, and read where
  it sends you back:
  `curl -s -o /dev/null -w '%{redirect_url}\n' -X POST <preview link>/api/lead --form-string name='Test lead' --form-string contact='Test from your agent' --form-string page=<the form's page> --form-string cs_test=<new code>`
  - Ends in `lead=sent`: Cloudflare accepted it. Ask the owner to look for both test emails in the spam folder. If
    neither is there, give the note under "When a part needs Paul".
  - Ends in `lead=error`: sending failed. Check the address is verified (step 3's `list`); if not, go back to step
    3. If it is, run step 4's preview line again, push an empty commit (`git commit --allow-empty -m "Rebuild the
    preview"`), wait for the preview as in step 5, and repeat this step. Still `error`: give the note.
  - Ends in `lead=busy`: too many tests in a minute. Wait a minute and send it again.
  - Anything else: say the test did not get through, and give the note with what it printed.

## 7. Ship, then the live test

Shipping is the `ship-a-change` skill, after the owner's "ship it". It recognizes this pull request by its files
(`lead-form.sh`) and runs every other gate as usual.

After `ship-a-change` reports the change live, send one test lead to the live form yourself, with a new code:

`curl -s -o /dev/null -w '%{redirect_url}\n' -X POST <site>/api/lead --form-string name='Test lead' --form-string contact='Test from your agent' --form-string message='Sent by your agent to check the live form.' --form-string page=<the form's page> --form-string cs_test=<new code>`

It must print a link ending in `lead=sent`. Then tell the owner a second test email, "New lead from <page> [test
<new code>]", is in their inbox; ask nothing. If it printed anything else, or the owner later says it is missing, do
as step 6's "Did not arrive" says. When the owner says whether it arrived, record it as in step 6, with `live`
instead of `preview`.

## 8. Report

- what the form does, the page it is on, and that leads go to the address they gave (do not repeat the address)
- the owner steps they did, each by name: approving Cloudflare, clicking the verification link, and the preview
  test, or that a step was not needed
- apart from those, the two approvals they gave: the yes in step 1 and "ship it"
- that spam protection is on (a hidden field bots fill in and a limit on how often one visitor can send), and that
  a check that stops more bots (Turnstile) can be added later

## Undoing it

Undoing the form's pull request with `undo-a-change` touches the wrangler config, a file only Paul changes, so undo
stops with its note for Paul. Taking the form off a page, or changing its wording around it, is a normal change.

## When a part needs Paul

Say: "This part needs Paul, who looks after the site's setup. clearsite can't send him a request yet." Then give a
short note the owner can copy to him:

- what they asked for, in their words
- what is stuck: the check that failed, or the outcome and code from step 6
- the pull request link, when there is one
