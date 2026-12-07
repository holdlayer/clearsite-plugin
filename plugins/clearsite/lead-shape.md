# The lead shape

Read this before a change that touches how the site captures leads: the form, its fields, where it appears, or the
form tool behind it.

## The shape

A lead is the visitor's answers, the time it was sent, and three fields: `utm_source`, `utm_medium`, and
`utm_campaign`. Nothing else: no page field and no test flag. Every change keeps this shape.

## Where it lives today

The site has one form component that embeds the owner's form tool. That file is the only part of the site tied to
the tool. Example: `src/components/tally-form.tsx`, which embeds the owner's Tally form by its ID.

The three UTM fields are hidden fields on the Tally form, not site code. The Tally embed passes the page's query to
the form by itself, so a visit to `/?utm_source=x` fills them. A hidden field added to a live Tally form takes effect
only after the form is published.

## The test lead

After a change that touches the form, a test lead checks it: named TEST, sent from each place the form appears on the
site, on a page address that ends in `?utm_source=test`. Check that it reached the tool with its UTM, then delete it
in the tool.

## Swapping the tool

Moving to another form tool is one pull request through the `make-a-change` skill: replace the one component and keep
this shape. The new tool must store every lead and email each one to the owner, so no lead is lost. Add no shared
form component and no form tool setting in `clearsite.json`.

## Reading leads

Leads stay in the owner's form tool. You read them through that tool's official connector, when the owner has
connected it, and what you say about them counts as reported, not checked. clearsite reads nothing from the tool and
stores no lead.
