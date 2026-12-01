---
name: name-a-site
description: Saves the owner's website in clearsite. Use when the owner tells you their site's address ("my site is example.com", "our website is ...") or asks to add, watch, or remove a site.
---

# Name a site

When the owner gives their site's address, call clearsite's `name_site` tool with that address. Saving it there,
rather than only remembering it yourself, is what lets clearsite check the site later.

1. Call `name_site` with the address exactly as the owner gave it, such as `example.com`.
2. Answer. In Claude chat apps the owner sees this answer as a card, so answer in a sentence or two. In a terminal
   there is no card, so give the tool's `text` as written. Each `state` means:
   - `confirmed`: the page answered.
   - `pending`: one check failed. That is not an outage yet.
   - `failed`: two checks in a row failed.
   - `unknown`: clearsite cannot say. Give the `reason`.
   Say `pending` and `unknown` as they are, never as "working".
3. If the answer has `refused`, tell the owner why in the tool's words and ask for the address again.
4. Offer only the `thingsToTry` the tool returned; they are the only actions clearsite has.
5. If the owner asks to remove a saved site, no tool does that. Tell them to open
   https://clearsite.paul-schick.com/app, sign in, and use Remove beside the site under Saved sites. Removing deletes its
   past check results.

Done when the owner has heard the result state and its time, or the refusal.
