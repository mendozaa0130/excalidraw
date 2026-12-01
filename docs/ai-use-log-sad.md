# AI Use Log: Final Software Architecture Document

**Tool:** Claude Code (model: Opus 5.5, `claude-opus-5-5`) **Date:** 2026-12-01 **Repository:** github.com/mendozaa0130/excalidraw (fork), branch `docs/sad`

This log records, in the order it happened, what Claude Code did versus what I (the student) did, for transparency.

**Network use:**

- Read-only: a clone of my course wiki into a temporary folder, and GitHub's public issue-search API to read upstream issues for §8.
- For the PDF: GitHub's public Markdown-rendering API (the already-pushed `docs/SAD.md`), and a one-time download of Playwright's headless Chromium into a temporary folder.
- Writes, each after I said yes: pushing `docs/sad` to my fork, and pushing one page to my fork's wiki.

Nothing was posted to the upstream project.

## Writing the document

I pasted the required sections and the Global and Cultural Impact brief. Claude:

- Read my earlier course documents (A1–A8, the partial eraser design, build, rules, self-review and PR description) and the wiki, so the SAD reuses their findings and names.
- **Found no Week 12 activity or state diagrams** in `docs/` or the wiki. It redrew both from the code, and §9 says they are redrawn.
- Gathered the evidence for §8 from the repository:

  - the locale files and the 85% completion threshold
  - font Unicode ranges
  - the `browserslist` exclusions
  - the canvas markup
  - commit time zones

  It also read upstream issues and PRs (#9951, #11190, #11661, #7492, #5759, #8394, #9984). **It chose screen-reader users as the group served worst, and the language threshold as the one thing worth fixing.** I need to confirm I agree with both.

- Ran coverage on the feature's four files. This found two untested paths in `freedrawSplit.ts`, which are reported in §10.3.
- Wrote 12 PlantUML diagrams in `docs/sad-diagrams/` with a `render.sh`, rendered them, and looked at each image. On that check it fixed a deprecated colour syntax, an ignored setting, and an "Esc" transition it had not verified.
- Renamed the domain class `Collaborator` to `Drawer` to match the use-case actor. It listed every contradiction it resolved (§3.4), including the stale `App.tsx` line count from A3.

## Where it went in the repository

- Claude first wrote the document as `docs/final-report/FINAL-REPORT.md` and offered to commit it to `feat/partial-eraser`.
- **I said not to put it on the feature branch.** Claude agreed. It also advised against `master`: the SAD links to the design, build records and feature code, which exist only on the feature branch.
- It created `docs/sad` from `feat/partial-eraser`, renamed the file to `docs/SAD.md` as the brief asks, moved the diagrams to `docs/sad-diagrams/`, and fixed every link.
- It committed with the required message. It asked before pushing, because pushing makes the commit public.
- **I said to push and to make the PDF.** Claude pushed `docs/sad`.

## The PDF

- This machine has no Markdown converter or PDF tool. Claude had GitHub's API render `docs/SAD.md` to HTML, so the PDF matches the page on GitHub.
- It printed the HTML with a temporary headless Chromium, adding page numbers, and saved the PDF to my Desktop. The PDF is not committed.
- Its checks: all 12 diagrams loaded, the contents links jump within the PDF, and file links point to the `docs/sad` branch on GitHub. It could not render PDF pages to look at, so it checked screenshots of the same page in print layout. I should still skim the PDF before uploading.

## Resume evidence page

- I wrote a Resume Evidence page and asked for it to go on the wiki. Claude checked it against the repository before publishing:
  - every commit exists on my fork;
  - every file and wiki link resolves;
  - every number matches its source, including the 43 new tests per file, 2,826 passing tests, coverage figures, SBOM package counts, osv-scanner counts, misuse cases and trust boundaries.
- Everything checked out. Claude added one link, to the SAD and its commit, in the architecture row, and linked the page from Home. Wiki commit `a38af8b`.
- My resume itself stays off the fork. I submit it on OAKS only.

## Who wrote what

Claude drafted the SAD and diagrams from my earlier work, at my direction, and the document is written in my voice. Before submitting, I still need to:

- check the GRASP, ADR and §8 reasoning against my own understanding;
- skim the PDF, then upload it, the commit link, my resume and this log to OAKS.
