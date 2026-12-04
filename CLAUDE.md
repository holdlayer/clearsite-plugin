# clearsite-plugin

The Claude plugin marketplace for clearsite (claude.ai, the desktop and mobile apps, and Claude Code), the HoldLayer Technologies service for marketing sites and landing
pages, built for AI-skilled non-coders. The plugin holds generic skills and the connector URL. It must never hold
secrets, because owners install it from this repo.

The product, decisions, and layout live in the private service repo, `holdlayer/clearsite`: see
`docs/product-summary.md` and `docs/repos.md` there. Today the plugin holds the connector URL and the owner skills `name-a-site`, `is-my-site-working`, `set-up-changes`,
`make-a-change`, `ship-a-change`, `undo-a-change`, `connect-workers-builds`, and `add-lead-form`. `README.md` lists what an owner's repo needs and the domains a
cloud session must allow.

Layout:

```text
.claude-plugin/marketplace.json
plugins/clearsite/
  .claude-plugin/plugin.json
  .mcp.json          # connector URL only, no secrets
  skills/            # owner skills; later: ask, follow a brief
  scripts/           # bash scripts the skills call through ${CLAUDE_PLUGIN_ROOT}/scripts
  templates/         # files a skill copies into an owner's repo, such as lead-form/
  site-profile.md    # the clearsite.json shape and what each script prints
tests/               # script tests and fixtures, outside the plugin so owners do not install them
```

## Tests

Run `bash tests/run.sh` after changing anything in `plugins/clearsite/scripts/`. It replaces `gh` with
`tests/bin/gh`, which serves `tests/fixtures/gh`, and runs every case under each bash it finds (macOS `/bin/bash` is
3.2). Scripts find their siblings from their own location, because `CLAUDE_PLUGIN_ROOT` is not set in Bash. Every
GitHub call is REST through `gh api`: GraphQL is blocked in cloud sessions, and the tests fail on `gh pr`,
`gh repo view`, `gh auth`, or GraphQL in a script.

Fixtures are real Workers Builds bot comments with non-ASCII characters replaced by `?`, and account ids, subdomains,
and Worker names replaced. A file named `*.derived.*` is a real comment changed by one line to cover a case.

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
