---
name: explainer
description: Show the user a choice as an interactive decision card — 2–4 options side by side, what each gives and costs in plain English, your pick marked. Use when you ask the user to choose between options that differ on several trade-offs or are easier to judge by seeing them, or when the user asks for a visual comparison of options.
---

# Explainer

A wall of text makes the user hold every option in their head at once. The card shows all of
them side by side; tapping one opens its trade-offs, so the broad view comes first and the
detail is one tap away. You write a small JSON spec and `render.mjs` builds the page, so every
card looks the same and you never hand-write HTML.

## When

- A decision whose options differ on two or more things the user cares about (cost, effort,
  what changes for them), or whose options are looks.
- Not for a yes/no, a single fact, or a question with one sensible answer. Ask those in text.

## How

1. Write the spec to a temporary folder outside the repo (your scratchpad if you have one).
   Copy the shape of `examples/decision.json` in this folder. Write it the way you would say it
   to a beginner: plain English, any unavoidable term defined in the same sentence. `gives` and
   `costs` are what the option means for *their* project, one short sentence each. `compare` is
   optional: rows the options can be measured on side by side.
2. Run `node ~/.claude/skills/explainer/render.mjs <spec.json>`. It checks the spec, prints
   warnings for text that will crowd the card, and prints the `.html` path. On an error, fix the
   spec and rerun.
3. Call `html_preview` with that `path` and look at the PNG. Then call `html_render` with the
   same `path`, the question as `title`, and `height` set to the preview's `contentHeight`.
4. Still ask the question in your reply, briefly: the question, the option letters and names,
   and your pick. Notifications, search and other agents only see text. The user answers in chat.

If `html_render` is not available, give the user the `.html` path to open in a browser.
