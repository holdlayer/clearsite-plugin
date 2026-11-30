# When Cloudflare does not post the preview link

`checks.sh pr` prints `RESULT: no-link` when every check passed on the head commit H, so the preview built, but
Cloudflare's comment still has no link for H five minutes later. Cloudflare sometimes posts it much later, or never.
The link can then come from Cloudflare itself, through the Cloudflare plugin's `execute` tool. Use only a link
whose tag is H. Never use the branch link (`<branch>-<worker>.<subdomain>.workers.dev`), because it does not say
which commit it shows.

1. If the `execute` tool is not available, skip to step 4.
2. `GET /accounts`. With one account, use it. With more, use the one whose `GET /accounts/<id>/workers/scripts`
   lists `<worker>`.
3. With `account_id` set, in one call: list the Worker's previews, take the one whose `name` is the pull request's
   branch, and find its deployment tagged with H:

   ```js
   async () => {
     const base = `/accounts/${accountId}/workers/workers/<worker>/previews`;
     const preview = (await cloudflare.request({ method: "GET", path: base })).result.find((p) => p.name === "<branch>");
     if (!preview) return { link: null, why: "no preview for this branch" };
     const deployments = (await cloudflare.request({ method: "GET", path: `${base}/${preview.id}/deployments` })).result;
     const d = deployments.find((x) => "<H>".startsWith(x.annotations?.["workers/tag"] || "-"));
     return d ? { link: d.urls[0] } : { link: null, why: "no deployment of this commit yet" };
   }
   ```

   A `link` is H's preview link: use it exactly as the `preview link:` line would be used, and say Cloudflare did
   not post it on the pull request, so it was read from Cloudflare.
   A site whose Preview command is `npx wrangler versions upload` has no previews here, so this finds none.
4. With no link, or no `execute` tool: tell the owner the preview built but Cloudflare has not posted its link, so
   nobody can look at it yet. Offer to check again in a few minutes by running `checks.sh pr <number>` again, which
   prints `green` once the link is posted. Ship refuses until then.
