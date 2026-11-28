# clearsite plugin

The Claude marketplace for clearsite. The plugin holds the connector URL and skills that tell Claude when to use
clearsite, so "is my site working?" reaches clearsite without naming it.

## Claude on the web and the desktop app

Plugins need a paid plan (Pro, Max, Ultra, Team, or Enterprise).

1. Open Customize in the left sidebar, then the Plugins tab.
2. Choose Add, then Add marketplace, and enter `paulschick/clearsite-plugin`.
3. Add the `clearsite` plugin.
4. On the plugin's Connectors tab, add and connect `clearsite`, and sign in.
5. Skills need Settings > Capabilities > "Code execution and file creation" (or "Create and edit files") turned on.

The plugin then works in chat on the web, the desktop app, and the mobile apps, and syncs to Claude Code.

## Claude Code

```
/plugin marketplace add paulschick/clearsite-plugin
/plugin install clearsite@clearsite
```

Then run `/mcp`, pick `clearsite`, and sign in.

## Updating

On the web or desktop, new versions arrive on their own. To get one sooner, open the marketplace in Customize >
Plugins and choose Check for updates, or turn on Sync automatically. In Claude Code, run
`/plugin marketplace update clearsite`.
