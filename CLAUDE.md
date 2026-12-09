# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

GitHub **profile README** repo — `cdrrazan/cdrrazan`. Because the repo name matches the username, `README.md` renders on <https://github.com/cdrrazan> as the profile landing page.

`README.md` is the only content file (plus this `CLAUDE.md`). No build, no tests, no dependencies, no CI. "Deploying" = merging to `main`; GitHub renders it immediately.

## Working on it

- Changes are content edits to `README.md`. Verify by rendering as GitHub-flavored Markdown — GitHub's profile renderer allows a limited HTML subset (`<h1>`, `<h2>`, `<h4>`, `<p>`, `<a>`, `<img>`, `<table>`/`<tr>`/`<td>`, `<sub>`, `<br/>`, and `align`/`width`/`valign`/`colspan` attributes are all in use); no CSS, no `<script>`, no `style` attributes.
- All images are hosted externally (imgur, shields.io). Check any new image URL resolves before committing — a dead link is a broken profile page.
- Every `<img>` gets a descriptive `alt` attribute.
- Book cover images link to `shop.digitonx.com` product pages. Cover image and shop link must be updated together.
- A profile-visit counter API was removed in `25d1ccb` — don't reintroduce tracking/counter badges.

## Repo-specific git convention

Commit subjects are plain sentence case (`Update Book Cover`, `Add alt text to README images`), not Conventional Commits. This overrides the global conventional-commit rule for this repo.

Small edits have gone straight to `main`; larger changes go through a branch and PR into `main` (e.g. #2, #3). Use a PR whenever Rajan asks for one.
