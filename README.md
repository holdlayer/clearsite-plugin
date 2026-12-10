# clearsite plugin

The Claude marketplace for clearsite, HoldLayer's plugin for changing, previewing, shipping, and undoing a marketing
site. The plugin holds the connector URL and skills that tell Claude when to use clearsite, so "is my site working?"
reaches clearsite without naming it.

## Who this is for

The skills that set up, change, preview, ship, and undo a site work in the site's own repo with your own GitHub and
Cloudflare. The `clearsite` connector is HoldLayer's hosted service and is by invitation: `name-a-site` and
`is-my-site-working` need it. Without an invitation, skip the connector steps below.

## Claude on the web and the desktop app

Plugins need a paid plan (Pro, Max, Ultra, Team, or Enterprise).

1. Open Customize in the left sidebar, then the Plugins tab.
2. Choose Add, then Add marketplace, and enter `holdlayer/clearsite-plugin`.
3. Add the `clearsite` plugin.
4. If HoldLayer invited you: on the plugin's Connectors tab, add and connect `clearsite`, and sign in.
5. Skills need Settings > Capabilities > "Code execution and file creation" (or "Create and edit files") turned on.

The plugin then works in chat on the web, the desktop app, and the mobile apps, and syncs to Claude Code.

## Claude Code

```
/plugin marketplace add holdlayer/clearsite-plugin
/plugin install clearsite@clearsite
```

If HoldLayer invited you, run `/mcp`, pick `clearsite`, and sign in.

## What the skills do

- `name-a-site`: saves your site in clearsite ("my site is example.com").
- `is-my-site-working`: checks your live site through clearsite ("is my site working?").
- `set-up-changes`: checks your site's repo and opens one pull request that adds `clearsite.json`, the site profile
  ("set up my site for changes").
- `make-a-change`: edits your site on a branch, opens a pull request, waits for its preview, and looks at it at phone
  and desktop widths ("change the price on the home page").
- `ship-a-change`: checks five gates on the pull request, merges it, waits for the deploy, and checks the live site
  ("ship it").
- `undo-a-change`: opens a pull request that reverts a change that went live, and gives the rollback steps in your own
  Cloudflare dashboard when the site is broken ("undo the last change").
- `connect-workers-builds`: connects your site's repo to Workers Builds in your own Cloudflare account, so each push
  to the default branch deploys and each other branch gets a preview ("connect Cloudflare"). It needs the Cloudflare
  plugin signed in to your account, and reuses your account's build token. It starts the first deploy by pushing one
  empty commit to the default branch, after your yes.

The four change skills support one stack for now: an Astro site built to static files and deployed by Cloudflare
Workers Builds. Shipping happens in Claude Code, on your computer or in a cloud session. "Ship it" in chat links to the
pull request instead. If your repo has its own skill for a workflow in `.claude/skills/` (such as `change`, `ship`, or
`undo`), the clearsite skill follows it instead.

`set-up-changes`, `make-a-change`, and `ship-a-change` also tell clearsite how far your setup has got, so it can show
your progress when you ask: that Claude Code is ready, how setup ended, and that a change went live. They send only
your site's address and fixed choices, never your words or your site's code (`plugins/clearsite/agent-reports.md`).

## What your site's repo needs

- It is on GitHub, and changes go through pull requests.
- An automated check runs on each pull request.
- Each change gets its own preview link (Workers Builds with non-production branch builds on).
- Merging to the default branch deploys the site.
- Squash merge is allowed.

`set-up-changes` checks each one and says in plain words what is missing and what still works. When previews and
deploys are missing because Workers Builds is not connected, `connect-workers-builds` connects it.

When Cloudflare builds a preview but does not post its link on the pull request, the skills read the link from
Cloudflare through the Cloudflare plugin, when it is installed (`plugins/clearsite/preview-link.md`).

## Domains a cloud session must allow

A Claude Code cloud session reaches only the domains its environment allows:

- `registry.npmjs.org`, for the screenshot tool. Allowed by default ("Allow package managers").
- `*.<your-subdomain>.workers.dev`, for your live site and its previews. Not allowed by default. If your site has its
  own domain, allow that too.
- GitHub needs nothing: it goes through the session's own GitHub proxy, which blocks GraphQL, so the skills use REST.

Add a domain on the web in Settings > Code > Cloud environments > the environment > Network access > Allowed
domains, or in the Claude app on the environment's three dots > Edit environment > Allowed domains. The change
applies to new sessions.

## Updating

On the web or desktop, new versions arrive on their own. To get one sooner, open the marketplace in Customize >
Plugins and choose Check for updates, or turn on Sync automatically. In Claude Code, run
`/plugin marketplace update clearsite`.

## License

MIT. See `LICENSE`.
