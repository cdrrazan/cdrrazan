# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

GitHub **profile README** repo — `cdrrazan/cdrrazan`. Because the repo name matches the username, `README.md` renders on <https://github.com/cdrrazan> as the profile landing page.

Layout:

- `README.md`: the profile page.
- `assets/cards/{light,dark}/*.svg`: one project card per project, a light and a dark version. These are generated, so don't hand-edit them.
- `assets/logos/`: each project's own logo, copied from its app repo, as SVG or PNG (PNGs are downscaled to 96px). It's set with `logo:`. Add `backed: true` when the logo has no background of its own, and it gets a neutral tile. Cards are plain GitHub-style boxes; a project's `color` only fills its tile when it falls back to a stack icon.
- `assets/icons/*.svg`: fallback tech-stack marks (`icon:`) for projects without a logo, from Simple Icons (CC0, simpleicons.org).
- `scripts/build_cards.rb`: builds the cards from its `PROJECTS` list. It needs Ruby and nothing beyond the standard library.

No tests, no dependencies, no CI. "Deploying" = merging to `main`; GitHub renders it immediately.

## Working on it

- **Project cards:** to add, remove or change one, edit `PROJECTS` in `scripts/build_cards.rb` and run `ruby scripts/build_cards.rb`.
  - It rewrites every SVG and the README blocks between `<!-- cards:apps|tools|themes -->` markers. Never edit those blocks by hand, and keep the markers.
  - A pitch must fit two lines (about 39 characters each). The script raises an error if it doesn't.
  - Commit the regenerated SVGs together with the script change.
  - Card file names end in a hash of their content (`trackaru-1a2b3c4d.svg`), so a changed card is a new file and neither GitHub's image cache nor the browser's can serve the old one. The script deletes superseded card files itself. Always regenerate through the script; never edit or rename the SVGs by hand.
- **Rendering:** verify by rendering as GitHub-flavored Markdown (`gh api /markdown`). GitHub's profile renderer allows a limited HTML subset. In use: `<h1>`, `<h2>`, `<h4>`, `<p>`, `<a>`, `<img>`, `<picture>`/`<source>` (light/dark cards), `<sub>`, `<br/>`, and `align`/`width` attributes. No CSS, no `<script>`, no `style` attributes.
- **Images:** project cards live in the repo. Everything else is hosted externally (imgur, shields.io). Check any new external image URL resolves before committing; a dead link is a broken profile page.
- Every `<img>` gets a descriptive `alt` attribute.
- Book cover images link to `shop.digitonx.com` product pages. Cover image and shop link must be updated together.
- A profile-visit counter API was removed in `25d1ccb` — don't reintroduce tracking/counter badges.

## Repo-specific git convention

Commit subjects are plain sentence case (`Update Book Cover`, `Add alt text to README images`), not Conventional Commits. This overrides the global conventional-commit rule for this repo.

Small edits have gone straight to `main`; larger changes go through a branch and PR into `main` (e.g. #2, #3). Use a PR whenever Rajan asks for one.
