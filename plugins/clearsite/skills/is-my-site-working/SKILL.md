---
name: is-my-site-working
description: Checks whether the owner's website is working, through clearsite. Use when the owner asks if their site is working, up, down, broken, or reachable ("is my site working?", "is example.com down?").
---

# Is my site working?

Call clearsite's `is_site_working` tool. It checks the live page now, so its answer is fresher than anything you
remember.

1. Call `is_site_working`. If the owner named a site, pass it as `site`; otherwise pass nothing.
2. If the answer has `question: "Which site?"`, the owner chooses. Show them the `sites` list, ask only which one they
   mean, and wait for their reply. Then call `is_site_working` again with that site.
3. Answer. In Claude chat apps the owner sees this answer as a card, so answer in a sentence or two. In a terminal
   there is no card, so give the tool's `text` as written. Each `state` means:
   - `confirmed`: the page answered, and has answered every check since `since`.
   - `pending`: one check failed. That is not an outage yet; asking again checks once more.
   - `failed`: the site is down, since `since`.
   - `unknown`: clearsite cannot say. Give the `reason`.
   Say `pending` and `unknown` as they are, never as "working". `since` starts over when checks are more than 15
   minutes apart, so `since` equal to `at` means the current run starts now, not that the site is new to clearsite.
4. If the answer has `refused`, tell the owner why in the tool's words. If it says there is no saved site, offer to
   name one (the `name-a-site` skill).
5. Offer only the `thingsToTry` the tool returned; they are the only actions clearsite has.
6. If the owner asks to remove a saved site, no tool does that. Tell them to open
   https://clearsite.paul-schick.com/app, sign in, and use Remove beside the site under Saved sites. Removing deletes its
   past check results.

Done when the owner has heard one site's result state and its time, or has been asked which site.
