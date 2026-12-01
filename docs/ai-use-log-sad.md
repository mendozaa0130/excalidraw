# AI Use Log: Final Software Architecture Document

**Tool:** Claude Code (model: Opus 5.5, `claude-opus-5-5`) **Date:** 2026-12-01 **Repository:** github.com/mendozaa0130/excalidraw (fork), branch `docs/sad`

This log records, in the order it happened, what Claude Code did versus what I (the student) did, for transparency.

**Network use:** read-only only.

- A clone of my course wiki into a temporary folder.
- GitHub's public issue-search API, to read upstream issues for §8.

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

## Who wrote what

Claude drafted the SAD and diagrams from my earlier work, at my direction, and the document is written in my voice. Before submitting, I still need to:

- check the GRASP, ADR and §8 reasoning against my own understanding;
- produce the PDF for OAKS.
