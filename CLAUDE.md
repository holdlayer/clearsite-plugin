# clearsite-plugin

The Claude plugin marketplace for clearsite (claude.ai, the desktop and mobile apps, and Claude Code), the HoldLayer Technologies service for marketing sites and landing
pages, built for AI-skilled non-coders. The plugin holds generic skills and the connector URL. It must never hold
secrets, because owners install it from this repo.

The product, decisions, and layout live in the private service repo, `paulschick/clearsite`: see
`docs/product-summary.md` and `docs/repos.md` there. Today the plugin holds the connector URL and the owner skills `name-a-site` and `is-my-site-working`.

Layout:

```text
.claude-plugin/marketplace.json
plugins/clearsite/
  .claude-plugin/plugin.json
  .mcp.json          # connector URL only, no secrets
  skills/            # owner skills; later: ask, change, ship, undo, follow a brief, site profile setup
```

## Typable characters only

Use only characters that are easy to type on a standard US keyboard, in chat replies, code, comments, file contents,
and commit messages.

- Arrows: use `->` or the word "to", never the arrow glyph.
- Dashes: use a plain hyphen `-` (or `--`), never en-dash or em-dash.
- Quotes/apostrophes: use straight `'` and `"`, never curly/smart quotes.
- Checks/crosses/bullets: use `x`, `-`, `*`, `[x]`, `[ ]`, "yes"/"no", never the glyphs.
- Ellipsis: use three periods `...`, never the single-character ellipsis.

## Comment rules

- Never reference an issue ID in a comment. Issue IDs are transient.
- Only add comments for non-obvious "why" context, invariants, or edge cases. Never narrate obvious code or restate
  what the function or line already does.
- Keep comments as concise as possible.

## Commit rules

- Commit messages are one line only.
- NEVER add attribution of any kind. No `Co-Authored-By` trailers, no "Generated with" lines, no tool or model names.

## PR rules

- NEVER add attribution to any PR title or body. Same rule as commits: no `Co-Authored-By`, no "Generated with" lines,
  no tool or model names.
