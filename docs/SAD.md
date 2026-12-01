# Excalidraw: Software Architecture Document

|  |  |
| --- | --- |
| **Repository** | `github.com/mendozaa0130/excalidraw`, a fork of `excalidraw/excalidraw` |
| **Branch / code state** | `feat/partial-eraser`. The feature commit is `f3aeba4c5`, built on the upstream merge `930f40c78`. |
| **Author** | Allie |
| **Date** | 2026-12-01 |
| **Diagram sources** | [`docs/sad-diagrams/`](sad-diagrams/). Run `render.sh` to regenerate every figure. |

## Contents

1. [Introduction](#1-introduction)
2. [Use Case View](#2-use-case-view)
3. [Logical View](#3-logical-view)
4. [Architectural View](#4-architectural-view)
5. [GRASP Analysis](#5-grasp-analysis)
6. [Design Patterns](#6-design-patterns)
7. [Security Analysis](#7-security-analysis)
8. [Global and Cultural Impact](#8-global-and-cultural-impact)
9. [Activity and State Diagrams](#9-activity-and-state-diagrams)
10. [Testing](#10-testing)
11. [Architecture Decision Records](#11-architecture-decision-records)
12. [Conclusion](#12-conclusion)

Appendix A: [The feature, end to end](#appendix-a-the-feature-end-to-end), an index into the sections above.

---

## 1. Introduction

### 1.1 The project and its purpose

Excalidraw is an open-source whiteboard for sketching diagrams that look hand-drawn. It ships in two forms from one monorepo:

- **`@excalidraw/excalidraw`**, a React component on npm that other applications embed. It is built from `packages/excalidraw` on top of `packages/element`, `packages/common` and `packages/math`.
- **excalidraw.com**, the web app in `excalidraw-app/`. It adds end-to-end-encrypted live collaboration, share links, Firebase storage, Sentry crash reporting and an AI diagram feature.

The license is MIT (`LICENSE`).

### 1.2 Who uses it

| User | Evidence |
| --- | --- |
| **Drawers**: people sketching in the browser, alone or together | The three use cases in §2. 59 locale files in `packages/excalidraw/locales/` (§8.1). |
| **Host applications** that embed the npm package | The package's public API (`initialData`, `updateScene`, `onChange`). Issue #7492: a hiring product's Deque accessibility audit of its embedded whiteboard. PR #11661: an enterprise user. The Obsidian plugin, named in DESIGN.md §2. |
| **Pen and tablet users** who handwrite | The three upstream issues behind my feature: #4904, #9199 and #10332 (§2.2). |
| **Maintainers** | They read Sentry reports (`excalidraw-app/sentry.ts`) and review contributions. |

### 1.3 Scope of this document

This document describes the code **as it stands on `feat/partial-eraser`**. It pulls my semester's work into one view: requirements (A1), SSDs and contracts (A2b), logical architecture and GRASP (A3), security (A5), testing (A7), patterns (A8) and the final-project feature. One thread runs through every section: **the partial eraser**, which lets a Drawer cut part of a freehand stroke instead of deleting all of it. Appendix A lists where each part of that thread is covered.

Out of scope: the collaboration relay, the JSON share backend and the AI backend, because their code is not in this repository. The same goes for deployment topology.

### 1.4 Conventions

- **One name per concept.** Where the domain vocabulary and the code use different words, this table is the mapping. Every diagram uses the left column at the domain level and the right column at the design level.

  | Domain model / use cases | Code | Note |
  | --- | --- | --- |
  | Drawer | the person at the browser; no class | **Changed in this report.** Earlier documents called the domain class `Collaborator` while the use-case actor was `Drawer`. Both are now `Drawer` (§3.1). |
  | Drawing | `Scene` (`packages/element/src/Scene.ts`) |  |
  | Element | `ExcalidrawElement` |  |
  | Stroke | `ExcalidrawFreeDrawElement` (`type: "freedraw"`) | The UI calls it a "pen stroke". The code calls it "freedraw". |
  | CollaborationSession | a room (`excalidraw-app/collab/`) |  |
  | eraser mode | `AppState.eraserMode: "element" \| "partial"` |  |
  | fragment | `FreedrawFragment` (`packages/element/src/freedrawSplit.ts`) |  |

- **Diagrams** are PlantUML sources in [`diagrams/`](sad-diagrams/), and the PNG next to each source is generated from it. In every diagram, **orange means new for the partial eraser**, **yellow means existing and changed**, and red dashed arrows are layering violations or threats. `<<module>>` marks a TypeScript module of functions drawn as a class.
- **Line references** point to commit `f3aeba4c5`, unless the text names an earlier commit.
- **Evidence rule.** Every claim cites a file, commit, test output or upstream issue. Where I could not check something, the text says so.
- **Earlier documents** in `docs/` (for example `logical-architecture.md` and `security-analysis.md`) are the per-assignment snapshots. Where this document disagrees with them, this document reflects the current code, and §3.4 lists the corrections.

---

## 2. Use Case View

### 2.1 Use case diagram

![Use case diagram](sad-diagrams/01-use-case.png)

Source: [`diagrams/01-use-case.puml`](sad-diagrams/01-use-case.puml). The diagram adds **UC4 Erase Part of a Stroke** and the **Host Application** actor, who can set the eraser mode through the API.

### 2.2 Refined use cases

UC1 Draw a Diagram, UC2 Collaborate in Real Time and UC3 Export a Drawing are unchanged from [requirements-and-use-cases.md](requirements-and-use-cases.md) §4 and are summarized here. UC4 is new and is written out fully.

| UC | Primary actor | Goal | Implemented in |
| --- | --- | --- | --- |
| UC1 Draw a Diagram | Drawer | Create, resize and restyle elements, and undo mistakes | `components/App.tsx`, `packages/element` |
| UC2 Collaborate in Real Time | Drawer (host and joiner) | Edit the same drawing live, end-to-end encrypted | `excalidraw-app/collab/Collab.tsx`, `Portal.tsx` |
| UC3 Export a Drawing | Drawer | Get a PNG, SVG or clipboard copy | `ImageExportDialog.tsx`, `scene/export.ts` |
| **UC4 Erase Part of a Stroke** | Drawer | Remove only part of a freehand stroke | see below |

#### Use Case UC4: Erase Part of a Stroke

**Who wanted it.** This has been requested upstream for four years:

- **#4904**, opened by maintainer dwelle on 2022-03-11. The eraser _"should split the shape into two when a middle point is removed"_, and _"if we implement this we should make this opt-in."_
- **#9199**, from 2025. Maintainer Mrazator: _"IMO partial removal makes sense as well … so I'll leave this one in the backlog."_
- **#10332**, a duplicate of #9199.

All three come from people who write or sketch with a pen. For them, one stroke is often a whole word.

**Primary actor:** Drawer. **Supporting actors:** Host Application (can set the mode) and Collaboration Backend (relays the result).

**Stakeholders and interests:**

- **Drawer:** wants to fix a mistake in handwriting without redrawing the whole word, and expects erased ink to be gone.
- **Collaborators in the same room:** want to see the same result, including on older clients.
- **Host application:** wants existing behavior unchanged unless it opts in, and wants files that existing readers still render.
- **Maintainers:** want no file-format change (#4904: "opt-in").

**Preconditions:** the eraser tool is active, and the scene contains at least one unlocked freedraw stroke.

**Success guarantee:** only the ink under the eraser path is gone. Every surviving piece is an ordinary freedraw element with the original's style, group, frame, link and custom data, at the original's z-position. The whole gesture is one undo step. Non-freedraw and locked elements are unchanged.

**Main success scenario:**

1. The Drawer clicks the eraser button while the eraser is already active (**includes Switch Eraser Mode**).
2. The system switches `eraserMode` to `partial` and updates the button label and hint bar.
3. The Drawer drags the eraser across one or more strokes.
4. The system records the path and shows the fading eraser trail. It marks nothing for deletion.
5. The Drawer releases the pointer.
6. The system cuts each touched stroke at the tolerance boundary. It marks the original deleted and inserts the surviving fragments in its place.
7. The system records one history entry. In a collaboration room, the change is broadcast as one deletion plus N new elements.

**Extensions:**

- **1a. The Drawer uses the command palette** (`Ctrl+/` → "Toggle partial eraser"). Same result as steps 1–2. This is the only route for keyboard users (see §8.6).
- **1b. A host sets the mode** through `initialData.appState.eraserMode` or `updateScene`. `restoreAppState` replaces any invalid value with `"element"`.
- **3a. The path crosses an end of a stroke.** Step 6 shortens the stroke.
- **3b. The path covers the whole stroke.** Step 6 deletes it and creates no fragments.
- **3c. The path crosses the same stroke several times.** Step 6 leaves several fragments.
- **3d. The path crosses a rectangle, text, an arrow or a locked stroke.** It is untouched.
- **6a. A fragment is shorter than `1/zoom` or has fewer than 2 points.** It is dropped.
- **6b. The path touches nothing.** Nothing changes, and no history entry is created.
- **7a. The Drawer presses `Ctrl+Z`.** The original stroke returns with its original id. Redo cuts it again.

**Special requirements:** the default mode stays `"element"`, which is today's behavior. The element schema must not change. `eraserMode` must never be exported or sent to the server.

**Implemented in:** `packages/element/src/freedrawSplit.ts`, `packages/excalidraw/eraser/partialErase.ts`, `actions/actionToggleEraserMode.ts`, plus changes to `App.tsx`, `eraser/index.ts`, `Tools.tsx`, `appState.ts`, `types.ts` and `data/restore.ts`.

---

## 3. Logical View

### 3.1 Domain model

![Domain model](sad-diagrams/02-domain-model.png)

Source: [`diagrams/02-domain-model.puml`](sad-diagrams/02-domain-model.puml).

Two changes from the A2b model ([`domain-model.mmd`](domain-model.mmd)):

1. **`Collaborator` is renamed `Drawer`.** It is the same real-world person as the use-case actor, so the two names were a naming defect. The association to `CollaborationSession` keeps the role name `participants`. A Drawer drawing alone is still a Drawer.
2. **`Stroke` is added** as a specialization of `Element`, with `points`, `pressures` and `strokeWidth`, a self-association `split into`, and `Drawer — partially erases → Stroke`. The domain needs it because UC4 talks about strokes and pieces of strokes, which `Element.category` cannot express. `Element` also gains `isDeleted`. Erasing does not remove an element from the drawing. It marks it, and that difference is the root of the data-remanence finding in §7.

The `commitElement` operation contract from A2b is unchanged, except that its "Collaborator" now reads "Drawer". The contract for UC4's system operation is:

**Operation:** `erasePartOfStrokes(eraserPath: Point[], zoom: Number)` **Cross-reference:** UC4 **Preconditions:** a Drawing is open, and the eraser mode is `partial`. **Postconditions:**

- For each unlocked, non-deleted Stroke within tolerance of `eraserPath`, `Stroke.isDeleted` was set to true.
- For each surviving run of such a Stroke, a new Stroke was created with the original's style. It was associated with the Drawing (`contains`) and with the original (`split into`).
- No other Element changed.

### 3.2 Design class diagrams

**Figure 3: Editor core.** These are the classes every interaction below passes through, as they stand after A8. `Store` now takes two getters, not `App`.

![Core class diagram](sad-diagrams/03-class-core.png)

**Figure 4: The partial eraser as built.**

![Partial eraser class diagram](sad-diagrams/04-class-partial-eraser.png)

Sources: [`03-class-core.puml`](sad-diagrams/03-class-core.puml), [`04-class-partial-eraser.puml`](sad-diagrams/04-class-partial-eraser.puml).

How to read Figure 4: the geometry (`splitFreedrawByPath`, which returns `FreedrawFragment`s) sits in the domain package and depends only on `math` and `bounds.ts`. The editor-layer module `applyPartialErase` turns fragments into elements through the existing **Factory** `newFreeDrawElement`, then fixes their z-order with `syncMovedIndices`. `App` gains a single method and a single branch. The mode toggle has one source of truth, `toggleEraserMode()`, and two entry points: the toolbar button and the registered `Action` used by the command palette.

### 3.3 Interaction diagrams

**Figure 5, Diagram A: one partial-erase gesture.** This shows UC4 steps 3–7 in the code.

![Partial erase sequence](sad-diagrams/05-seq-partial-erase.png)

Three things the sequence shows that the use case does not:

- **Nothing is decided during the drag.** In partial mode, `EraserTrail.addPointToPath` returns `[]` before any hit test. The cut happens once, on pointer-up.
- **The candidate set is broad on purpose.** `App` passes every visible freedraw element. `splitFreedrawByPath` rejects a stroke the path misses with a cheap bounds check.
- **"One undo step" comes for free.** `scheduleCapture()` followed by `replaceAllElements()` produces one `StoreDelta` with one deletion and N additions. The existing Observer chain, `Store` → `Emitter` → `History.record`, records it, so the feature never calls `History`.

**Figure 6, Diagram B: switching mode** (UC4 step 1 and extension 1a).

![Toggle sequence](sad-diagrams/06-seq-toggle-mode.png)

**Figure 7, Diagram C: undo**, regenerated from A3. The code is unchanged. It is included because acceptance criterion 7 depends on it.

![Undo sequence](sad-diagrams/07-seq-undo.png)

Sources: [`05-seq-partial-erase.puml`](sad-diagrams/05-seq-partial-erase.puml), [`06-seq-toggle-mode.puml`](sad-diagrams/06-seq-toggle-mode.puml), [`07-seq-undo.puml`](sad-diagrams/07-seq-undo.puml). The A3 `commitElement` diagram ([`seq-commit-element.mmd`](seq-commit-element.mmd)) is still accurate, apart from line numbers. Its commit-and-record tail is the same as the end of Diagram A.

### 3.4 Contradictions resolved in this report

| Where | Contradiction | Resolution |
| --- | --- | --- |
| Domain model vs. use cases | `Collaborator` vs. `Drawer` | Renamed to `Drawer` (§3.1) |
| A3 architecture vs. code | A3 showed `Store` holding `App` at runtime (violation ②). A8 removed that. | Figure 8 marks ② as type-only |
| A3 text vs. code | "`App.tsx` is 14,034 lines" | It is now **11,533** lines (`wc -l`, `f3aeba4c5`). Upstream split parts out after A3. |
| DESIGN.md vs. build | DESIGN said `EraserTrail` would collect freedraw candidates, and the tolerance would be `strokeWidth/2` | As built, `EraserTrail` only records the path, and the tolerance uses `getFreedrawStrokeRadius` (BUILD.md, revisions 1–2). The diagrams show the build, and ADR-001 records it. |
| BUILD.md vs. code | "The Action remains for the command palette", but it wasn't listed there | Fixed in the self-review (SELF-REVIEW.md #1). Figure 6 shows the working path. |

---

## 4. Architectural View

![Logical architecture](sad-diagrams/08-logical-architecture.png)

Source: [`diagrams/08-logical-architecture.puml`](sad-diagrams/08-logical-architecture.puml).

**Style.** Excalidraw has a layered architecture, though not a strict one. The layers are Yarn workspaces, and imports point downward:

- **Application** (`excalidraw-app/`)
- **Editor/UI** (`packages/excalidraw`)
- **Domain** (`packages/element`)
- **Foundation** (`packages/common`, `math`, `fractional-indexing`, `laser-pointer`)

The import counts on the package arrows are from A3. Five places break the layering, numbered ①–⑤ (A3). A8 removed the runtime half of ②: `Store` no longer calls into `App`. The type-only imports of `AppState` remain.

**Where the feature sits:**

| Layer | New | Changed | Reused unchanged |
| --- | --- | --- | --- |
| Application | — | — | `collab/` broadcasts the delete and the new elements like any other edit |
| Editor/UI | `eraser/partialErase.ts`, `actions/actionToggleEraserMode.ts` | `App.tsx` (+30 lines), `eraser/index.ts`, `Tools.tsx`, `HintViewer.tsx`, `CommandPalette.tsx`, `types.ts`, `appState.ts`, `data/restore.ts`, `locales/en.json` | `actions/manager.tsx`, `history.ts`, renderers |
| Domain | `freedrawSplit.ts` | `shape.ts` (`getFreedrawStrokeRadius`) | `newElement.ts` (Factory), `fractionalIndex.ts`, `bounds.ts`, `Scene`, `Store` |
| Foundation | — | — | `math` (points, rotation) |

**Every new dependency points down or stays in the same layer, and the feature adds no new red arrow.** The geometry went into the domain layer because it needs only element data and math, which is Information Expert and also what made it testable without mounting React. Renderers, collaboration, the file format and `excalidraw-app/` did not change. That was the design's prediction (DESIGN.md §4, point 4), and the diff confirms it (`git diff --stat master...feat/partial-eraser`).

---

## 5. GRASP Analysis

### 5.1 Findings in the project

| Principle | Followed / violated | Where | Evidence |
| --- | --- | --- | --- |
| **Information Expert** | Followed | `History.record/undo/redo` (`history.ts:97`) | Only `History` touches its stacks (A3) |
| **Polymorphism** | Followed | `ActionManager.handleKeyDown` with the `Action` interface (`actions/manager.tsx:92`) | No switch on commands. New commands are new `Action` objects (A3). |
| **Polymorphism / Protected Variations** | Violated, then partly fixed | 11 `switch (element.type)` blocks, 129 `case` labels (A8 Part 2) | Sticky notes needed 13 new `case`s in 9 files. A8 replaced 2 of the 11 switches with a Strategy (§6). |
| **High Cohesion** | Violated | `App.onPointerUpFromPointerDownHandler` (`App.tsx:9458`), about 1,100 lines | 30 tool- and type-specific branches in one method (A3) |
| **Low Coupling** | Violated, then fixed | `Store` held all of `App` | Fixed in A8 Part 4: `Store` takes two getters |
| **Low Coupling** | Violated | `EraserTrail(app)` reads 5 members of the whole `App` class; `snapping.ts` similar | Tests had to cast stand-ins `as unknown as App` (A7, "what the code told me") |

### 5.2 My own code

**Followed:**

- **Information Expert.** `getFreedrawStrokeRadius()` lives in `shape.ts`, next to the private `SIZE_FACTOR` constants that define how wide ink is drawn. My first design copied that knowledge as `strokeWidth/2`, and it was wrong by a factor of up to 4.25 (BUILD.md, revision 1). Putting the function with its information fixed the bug.
- **Pure Fabrication.** `applyPartialErase` is not a domain concept. It exists to keep "turn touched strokes into elements" out of `App` and out of `EraserTrail`.
- **Creator / Factory.** Every fragment comes from `newFreeDrawElement`, so it gets a valid `id`, `seed`, `version` and `versionNonce`. Reconciliation depends on those.
- **Low Coupling and Protected Variations.** The fragments are ordinary elements. This kept the change behind the element model's stable interface, so renderers, collaboration and persistence are untouched (ADR-001).
- **Indirection, via Observer.** The feature reaches undo only through `Store`, never through `History` directly.

**Violated, honestly:**

- **High Cohesion.** I added one more tool-specific branch, `if (eraserMode === "partial")`, to the pointer-up handler that A3 flagged. It is one branch and a 20-line method, but it still makes the problem worse.
- **Low Coupling.** `EraserTrail` now reads `app.state.eraserMode`. That is one more dependency on the class A7 already found too coupled.
- **Polymorphism.** Mode behavior is chosen by two `if` checks, not by an `EraserStrategy`. I chose this deliberately (ADR-002, consequences): the whole-element behavior is spread across five places, so it cannot become one strategy without a refactor of `App.tsx`.
- **Indirection skipped.** The toolbar calls `app.syncActionResult(toggleEraserMode(...))` directly instead of dispatching through `ActionManager`. The toolbar receives only `AppClassProperties`, which doesn't expose `actionManager`. One function shared by both paths keeps a single source of truth, but the button bypasses the Command dispatcher that every other mode toggle uses.

---

## 6. Design Patterns

### 6.1 GoF patterns identified (A8)

| Pattern | Roles in Excalidraw | Seam it creates |
| --- | --- | --- |
| **Observer** | Subject `Emitter<T>` (`common/src/emitter.ts`). ConcreteSubject `Store` (`onDurableIncrementEmitter`). Observers `History.record` and the host's `onIncrement`. A second link from `History.onHistoryChangedEmitter` to the undo/redo buttons. | Domain changes reach editor history without the domain importing the editor |
| **Factory** | `newElement.ts`: `newElement`, `newFreeDrawElement`, `newTextElement`, … | One place builds valid elements with collaboration fields |
| **Strategy** | Text measurement: `setCustomTextMetricsProvider` / `TextMetricsProvider` | The domain measures text without assuming a browser canvas |
| **Command** (used, not analyzed in A8) | `Action` objects run by `ActionManager` | Undo, toggles and palette entries |

Diagrams: [`pattern-observer.png`](pattern-observer.png), [`pattern-factory.png`](pattern-factory.png), [`pattern-strategy.png`](pattern-strategy.png).

### 6.2 The pattern I applied: Strategy for element geometry

**Commit `3e3a6d7e1`.** `distanceToElement` (`distance.ts`) and `intersectElementWithLineSegment` (`collision.ts`) each switched over 14 element types. They are now one-line lookups into a type-checked registry of `ElementGeometryStrategy` objects in `packages/element/src/elementGeometry.ts`: rectanguloid, diamond, ellipse, linear and freedraw. Adding a type is one registry line, and forgetting it is a compile error (`TS2741`, verified by deleting the `stickynote` entry). All 20 call sites were unchanged. The full suite passed with no snapshot updates. Diagram: [`pattern-implemented-strategy.png`](pattern-implemented-strategy.png).

### 6.3 Patterns in the feature

- **Factory, reused.** Fragments are created through `newFreeDrawElement` and never as object literals.
- **Command, reused.** `actionToggleEraserMode` is an `Action` like `actionToggleGridMode`.
- **Observer, relied on.** "One undo step" with no reference to `History`.
- **Strategy, deliberately not applied.** An `EraserStrategy` with `WholeElementEraser` and `PartialStrokeEraser` is the design I would choose, following my A8 argument. ADR-002 records why I didn't, and when I would: when a third mode arrives.

---

## 7. Security Analysis

### 7.1 Misuse cases

![Misuse case diagram](sad-diagrams/11-misuse-case.png)

Source: [`diagrams/11-misuse-case.puml`](sad-diagrams/11-misuse-case.puml). Full write-ups for MC1–MC5 are in [security-analysis.md](security-analysis.md) Parts 1–2.

| Misuse case | Threatens | Attacker | Control | Mitigates? |
| --- | --- | --- | --- | --- |
| Steal Room Link | UC2 | External | Key in the URL fragment, plus Sentry scrubbing (§7.5) | Partial. A leaked link cannot be revoked. |
| Read Another User's Drawing | UC2 | External | AES-GCM end-to-end encryption; Firestore denies listing | Yes, without the link |
| Overwrite a Stored Scene | UC2 | External, Malicious Collaborator | Encryption (detects only) | Partial. `allow write: if true` (`firebase-project/firestore.rules:5`) |
| Plant Malicious Link in a Scene | UC1 | Malicious Collaborator | `sanitizeUrl` on restore; embed allowlist and sandbox | Yes for `javascript:` links |
| Recover Source Scene from Exported Image | UC3 | External | Scene embedding is opt-in | Yes by default |
| **Recover Erased Ink from a Saved File or Room** (new) | **UC4** | External (holds a file), Malicious Collaborator | **None today.** "Purge deleted elements on save" is proposed, not built. | **No** (see §7.4) |

### 7.2 Trust boundaries

![Trust boundary diagram](sad-diagrams/12-trust-boundary.png)

Source: [`diagrams/12-trust-boundary.puml`](sad-diagrams/12-trust-boundary.puml). There are eight boundaries:

- TB1: the Drawer's browser
- TB2: sandboxed iframes
- TB3: Excalidraw-operated services
- TB4: Firebase, with no authentication
- TB5: third-party services
- TB6–TB8: CI

There are twelve numbered crossings. The **unvalidated** ones are:

- (1)/(2): nothing identifies who joins a room or who sent an edit, and `version` numbers are trusted as sent (`data/reconcile.ts:35`).
- (3): the data store validates nothing.
- (4c): `#url=` loads a scene from any host.
- (7): nothing reviews package contents, and the release job installs an unpinned `@actions/core` after writing `NPM_TOKEN`.
- (9): AI-generated HTML is not validated, so the sandbox is the only control.
- (8) was unvalidated before my control (§7.5).

### 7.3 Threat model (top three of the STRIDE grid)

| # | Risk | STRIDE | OWASP 2025 | L × I |
| --- | --- | --- | --- | --- |
| 1 | Room link leaks and can never be revoked | Information Disclosure | A04 Cryptographic Failures | 3 × 3 = 9 |
| 2 | Stored scene overwritten by anyone who knows its path | Tampering | A01 Broken Access Control | 2 × 3 = 6 |
| 3 | Anyone holding the link is accepted as a collaborator | Spoofing | A07 Authentication Failures | 3 × 2 = 6 |

All three come from one design decision: **the room link is the only credential.** The mitigations belong on the server side of crossings 2 and 3 (expiry, key epochs, authenticated Firestore rules), plus client-side key rotation in `Collab.tsx`. The full reasoning is in security-analysis.md Part 4.

### 7.4 Security implications of the partial eraser

- **New entry point: none.** No network call, file format, URL parameter, iframe or host is added. All new code runs inside TB1.
- **New input crossing an existing boundary: `AppState.eraserMode`.** It can arrive from `localStorage` (inside TB1), from a host's `initialData`/`updateScene`, or from a crafted `.excalidraw` file (crossing 4a). `restoreAppState` accepts only `"element"` or `"partial"`. Five tests in `tests/data/restore.test.ts` pin this, including `"pixel"`, `""`, `1`, `null` and an object. The storage config `{ browser: true, export: false, server: false }` keeps it out of crossings 2, 3, 4a and 11. Most AppState keys are copied from imported data without type checks (`restore.ts:1291`). This one now is checked.
- **Asset: scene content. New exposure: data remanence.** A cut stroke stays in the scene as an `isDeleted: true` tombstone with its complete `points` array. It stays in undo history, is broadcast to collaborators, and **is written to saved `.excalidraw` files**. The system test "keeps the erased stroke's points in a saved file" runs the real _Save to disk_ action and confirms it. This is how the Delete key and whole-element erasing already behave, so it is not a new weakness. But a Drawer who erases one mistyped word reasonably believes it is gone, so the feature makes the gap more likely to matter. I documented it rather than fixing it, because collaboration reconciliation needs tombstones to propagate deletions. Approach B (ADR-001) would have been worse: the erased ink would sit in the **live** element, and older readers would draw it again.
- **Availability.** A crafted scene with a huge freedraw element could stall the tab. The bounds pre-check and the allocation-free hit test address this. A 250,000-point test exists because the first version **crashed** with `RangeError` inside the very bounds check meant to protect it (SELF-REVIEW.md #2).
- **Integrity.** Fragments get fresh `version`/`versionNonce` values from the Factory. The finding that collaborator versions are "trusted as sent" still applies, and the feature does not widen it.

### 7.5 Supply chain findings

- **SBOM** ([`sbom.json`](sbom.json), CycloneDX 1.7, Syft 1.56.0): 110 direct npm dependencies, 1,604 packages in the lockfiles, and 452 package versions in the shipped runtime set.
- **Vulnerabilities** (`osv-scanner` 2.7.0): 547 findings in total, 21 of them in shipped runtime versions.
  - `socket.io-parser` 4.2.4 is **reachable** (GHSA-677m-j7p3-52f9, unbounded attachments, memory exhaustion). Every relay message passes through the decoder. Fixed by refreshing the lockfile to 4.2.6.
  - `protobufjs` 7.4.0 is **in the tree but not reachable**. It is only used by Firestore's Node build, never by the browser bundle.
- **Provenance:** none. No npm attestations, no Sigstore, no signed GitHub releases. Recommendation: npm trusted publishing with `--provenance` and `id-token: write`, then delete `NPM_TOKEN`.
- **The feature adds no dependencies.**

### 7.6 The control I implemented

**Commit `87b2b490d`: scrub URL fragments from Sentry breadcrumbs (`excalidraw-app/sentry.ts`).** `beforeSend` already stripped the fragment from `event.request.url`. But I showed, under jsdom with an in-memory transport, that the navigation **breadcrumb** still carried `#room=<id>,<key>`. That means a crash report could send the room key to a third party. A `beforeBreadcrumb` hook now strips fragments from `from`, `to` and `url`.

It defends crossing 8 and closes one path in Risk 1. `excalidraw-app/tests/sentry.test.ts` includes an end-to-end test that fails without the hook. It does **not** make links revocable, scrub other string fields, or remove keys already sent.

---

## 8. Global and Cultural Impact

### 8.1 Who actually uses it

**Languages.**

- `packages/excalidraw/locales/` holds **59 locale files**, fed by Crowdin (`crowdin.yml` maps `en.json` to `%locale%.json`). **651 "New translations en.json (…)" commits** arrive through the upstream `l10n_master` branch, the latest on 2026-11-08.
- `i18n.ts` registers **45 languages**, including three right-to-left ones (`ar-SA`, `fa-IR`, `he-IL`). The completion table (`locales/percentages.json`) ranges from 100% (Italian, Indonesian, Swedish, …) down to 0% (Uzbek).

**Contributors.**

- Across the last 2,000 upstream commits, the author time zones are:

  | Time zone                      | Commits  | Likely region               |
  | ------------------------------ | -------- | --------------------------- |
  | **+0200**                      | 658      | Central Europe, summer time |
  | **+0530**                      | 544      | India                       |
  | **+0100**                      | 491      | Central Europe              |
  | +0800                          | 68       |                             |
  | +0000                          | 65       |                             |
  | Americas, all offsets combined | about 70 |                             |

- 41 distinct author names have committed since 2025-12-01.
- **The core team is concentrated in Central Europe and India.**

**Platforms.**

- Every CI job runs on `ubuntu-latest` (`.github/workflows/*.yml`).
- The product is a web app, so there are no per-OS builds.
- The production browser targets are in `excalidraw-app/package.json` `browserslist`. They **exclude** `op_mini all` (Opera Mini), `kaios <= 2.5`, `and_uc < 13` (UC Browser), `chrome < 70` and `safari < 12`.

**Deployments and sectors.**

- **Hosted app:** excalidraw.com.
- **Self-hosting:** a Docker image (`publish-docker.yml`).
- **Embedding:** the npm package, used in hiring interviews (#7492, a Deque audit of an interview product's embedded whiteboard) and enterprise collaboration (#11661).
- **Paid tier:** Excalidraw+ (`excalidraw-app/components/ExportToExcalidrawPlus.tsx`).
- **Not found:** I found no evidence in the repository of hospital, school, government or banking deployments. That is an absence in the repository, not proof that there are none.

### 8.2 What it assumes about its users

| # | Assumption | Where it lives | Layer (Figure 8) | Bug or redesign? |
| --- | --- | --- | --- | --- |
| A1 | **A language is either 85% translated or not offered.** `COMPLETION_THRESHOLD = 85` filters the language list. | `packages/excalidraw/i18n.ts:9`, `:68–74` | Editor / UI (i18n) | **Bug-sized.** One constant and one filter. Hindi is at 81%, Marathi 79%, Tamil 76%, Punjabi 51%, Bengali 37%, so **none of India's languages are selectable**, though India is the second-largest contributor time zone. Korean is at exactly 85%. |
| A2 | **English is the source and the fallback.** Missing keys fall back to `en.json` (`i18n.ts:142`). The page is `lang="en"` until JS runs (`excalidraw-app/index.html:2`). The AI rate-limit message is hardcoded English HTML (`excalidraw-app/components/AI.tsx:96`). | Editor (i18n) and Application (`AI.tsx`) | Presentation | **Bug-sized** per string. My feature's three strings exist only in `en.json`, so Arabic users see English labels inside an RTL UI until Crowdin catches up. |
| A3 | **A text element's direction can be guessed from its first strong character.** Text elements have no direction field. `isRTL()` checks the first strong character at render time and sets `dir` on the canvas. | `packages/common/src/utils.ts:395`, `packages/element/src/renderElement.ts:661` | **Domain / data model** (the element schema) | **Redesign.** A mixed Hebrew–English label that starts with a Latin word renders LTR. Storing direction means a new persisted field, handled by restore, the canvas and SVG renderers, collaboration, and older readers. That is the same cost that made me reject Approach B in ADR-001. (The many open UI RTL issues, such as #12362, #12421 and #6210, are presentation bugs, a different and cheaper class.) |
| A4 | **"Hand-drawn" means Latin, Cyrillic, Greek or CJK.** Excalifont's `unicodeRange` covers Latin, Latin Extended, Cyrillic and Greek. CJK falls back to the hand-drawn Xiaolai (`CJK_HAND_DRAWN_FALLBACK_FONT`). **Arabic, Persian, Hebrew and Devanagari fall back to a generic sans-serif.** | `packages/excalidraw/fonts/Excalifont/index.ts:121–150`, `packages/common/src/constants.ts:135–203` | Editor (fonts) and Foundation (font ids, persisted in elements) | **Medium.** A new font is a new persisted `fontFamily` id, which older clients render with a fallback. Requests: #8394 (2024), #9984. PRs #9986 and #11725 are still open. |
| A5 | **A modern browser on a reasonable device, online for anything shared.** The browserslist exclusions above. The service worker precaches the app shell, so solo drawing works offline. Firebase is excluded from precache because "collab/sharing … require network anyway" (`excalidraw-app/vite.config.mts:333`). | Application (build config) | Infrastructure | **Config-sized**, but Opera Mini's proxy rendering and KaiOS's hardware are real limits, not just settings. |
| A6 | **The user can see the canvas.** The drawing is pixels on a `<canvas>` with no role, label or alternative representation (`components/canvases/InteractiveCanvas.tsx:211`). The toolbar does have `aria-label`s (42 component files). | Editor (renderer / canvases) | Presentation, but structural | **Large, but not a data-model change.** It needs a parallel accessible view generated from `Scene`. PR #11661 builds one, and it has been open since 2026-07. |
| A7 | **No identity, no money, no email.** There are no accounts. A collaborator's name is free text. The only paid path is the optional Excalidraw+. | `excalidraw-app/collab/Collab.tsx` | Application | Serves people without email or cards **well**. The flip side is the security findings in §7 (no identity, no revocation). |
| A8 | **Time.** Default filenames use local time in a neutral, sortable `YYYY-MM-DD-HHMM` order (`common/src/utils.ts:33`). I found no week-start, calendar or unit assumptions, because the canvas has no units. | Foundation | — | A good default. Recorded so the search is visible. |

### 8.3 Who it serves badly

**Blind and low-vision people who use screen readers.** I chose them because the evidence is direct, not inferred:

- **PR #11661** (open since 2026-07-14) was written by a blind screen-reader user who uses Excalidraw at work. They describe it as _"a complete blackbox"_ for screen-reader users before their change.
- **#7492** reports a professional Deque audit of the embedded whiteboard, filed by a host company (duplicate active-element ids, focus issues). It has been open since 2023.
- **#5759** (open since 2022) notes that screen-reader support covers _"the interface, not the canvas contents."_

**Precisely why:** the controls are labeled, but the **content** exists only as pixels. A screen reader can tell you that a "Rectangle — R" button exists, but not that the diagram contains a box labeled "Database" with an arrow to "API". The architecture does not cause this. `Scene` has every element, its text and its bindings. Nothing in the presentation layer exposes them to assistive technology.

**A second group with evidence: speakers of Indian languages.** Issue #9951 reports `langCode="hi-IN"` silently falling back to English. A commenter identifies the cause: Hindi's completion is below the threshold. PR #11190 records the same thing happening to Arabic when it dropped below 85% (the UI showed raw keys like `[[buttons.load]]`).

### 8.4 Where the assumptions live, and what changing them costs

Mapping onto Figure 8:

- **Presentation-layer bugs**, cheap and local: A1 (one constant), A2 (per string), the UI-chrome RTL issues, and A5's browser targets.
- **Presentation-layer, but structural**: A6. It needs a new component (an accessible scene outline) that reads the domain `Scene` and renders a DOM tree. That is a sizeable feature, but the domain already holds everything it needs.
- **Data-model redesigns**: A3 (text direction) and, to a lesser degree, A4 (persisted font ids). Both change what is written to files and synced to collaborators. That puts them in the same cost class as the change I avoided in ADR-001.

### 8.5 Legal and regulatory reach

- **GDPR.** Plausibly applies to excalidraw.com. Users are in the EU (the German, French, Polish and other locales), the core maintainers' time zones are European, and the app sends crash reports with breadcrumbs and URLs to Sentry (`excalidraw-app/sentry.ts`), runs analytics (`index.html:218`, Simple Analytics), and stores scenes in Firebase. Scenes are end-to-end encrypted, which limits the personal data the operator can see. Crash reports were the leak path for room keys until my control (§7.6). The repository does not show the operator's privacy policy or data-processing agreements, so I cannot say how compliance is handled.
- **EU Cyber Resilience Act.** It applies to products with digital elements made available on the EU market in the course of a commercial activity. Its vulnerability-reporting obligations start in September 2026, and its full obligations in December 2027. Excalidraw+ is commercial, and companies that embed the MIT package in commercial products take on obligations for it. My §7.5 findings are exactly what the CRA asks manufacturers to manage: no SBOM published by the project, no build provenance, and 21 vulnerable runtime package versions. Non-commercial open-source development is largely exempt, but that exemption does not extend to the hosts.
- **Accessibility law (WCAG 2.x, EN 301 549, Section 508, European Accessibility Act).** Excalidraw is not itself a regulated service. But hosts in public-sector, educational or covered commercial settings must meet these standards, and they inherit the canvas gap in §8.3. #7492 is a host doing exactly that audit.
- **MIT license.** Anyone may use, modify and sell it, provided they keep the copyright and permission notice, and there is no warranty. My fork must keep `LICENSE`. Contributions need no CLA or DCO (PROJECT-RULES.md).

### 8.6 My own feature

**Who it helps:** people who handwrite with a pen, tablet or mouse, and who fix mistakes by erasing part of a word. They are the authors of #4904, #9199 and #10332.

**Who it does not reach:**

- **Keyboard-only users.** Erasing is a pointer drag, and there is no keyboard alternative. I made the button toggle pointer-only on purpose (`pointerType !== null` in `Tools.tsx`), so keyboard activation of the button only selects the tool. The command palette is the keyboard route to the mode, but the erasing itself still needs a pointer.
- **Screen-reader users.** The mode change is announced through the button's `aria-label` ("Eraser (partial: cuts pen strokes)"). **I have not tested it with a screen reader**, so I do not know whether NVDA or VoiceOver announce the change. In any case, a screen-reader user cannot see what they would erase (§8.3).
- **Speakers of other languages.** The three new strings exist only in `en.json`. Every other locale shows English until Crowdin translators add them. In Arabic, Persian or Hebrew, English text appears inside an RTL layout. **I have not looked at it in an RTL locale.**
- **Slow connections.** The feature makes no network calls and works offline. In a collaboration room, each cut sends one deletion plus N new elements, each with its full `points` array. That is more data than a whole-element delete. **I have not measured it on a slow link.**

**What I assumed while building it** (specific and honest):

1. That the user has a precise pointer and can see the canvas.
2. That "pen strokes" is a phrase users understand. The code says "freedraw" and the toolbar says "Draw".
3. That users will discover "click the active tool again". I copied this from selection ⇄ lasso, and my own self-review calls it hard to discover.
4. That "erased" can safely mean "tombstoned". For a user who erased something private, it doesn't, and I documented that rather than fixing it.
5. That the demo in Chromium on a Mac represents the platform. It was the only browser I ran.

### 8.7 One thing worth fixing

**Let a language below the threshold be used when someone explicitly asks for it, and offer it in the picker marked "partial".**

- **Evidence:** #9951 (Hindi requested via `langCode` silently becomes English), #11190 (Arabic broke when it fell below 85%), and `percentages.json`, where five Indian languages sit at 37–81% while India is the project's second-largest contributor region.
- **Where:** `packages/excalidraw/i18n.ts`, Editor/UI layer, presentation. Keep `COMPLETION_THRESHOLD` for automatic browser detection. Add the below-threshold languages to the exported list with a `partial: true` flag. Honor an explicit `langCode` regardless of the threshold. Missing keys already fall back to English (`i18n.ts:142`), so a partly translated UI degrades key by key instead of breaking.
- **Cost to maintainers:** about 15 lines and a test. They would also need to decide whether a mixed-language UI is acceptable, which is why the threshold exists. There is no data-model, file-format or collaboration change, and it is reversible in one commit.
- **Why this and not accessibility:** the screen-reader layer in #11661 would help a group the software fails more completely. But it is a large feature already in review, and I cannot justify its design from my own evidence. The language fix is small, the evidence for it is direct, and it reaches millions of potential users on day one.

---

## 9. Activity and State Diagrams

> **Provenance.** I could not find my Week 12 activity and state diagrams in `docs/` or in the course wiki. The two diagrams below are **redrawn from the code at `f3aeba4c5`**. They describe the eraser, which is the behavior my feature changed, and mark the change in orange.

### 9.1 Activity: one eraser gesture, both modes

![Activity diagram](sad-diagrams/09-activity-erase.png)

Source: [`diagrams/09-activity-erase.puml`](sad-diagrams/09-activity-erase.puml).

The swimlanes are the layers from Figure 8. Note where the work happens:

- **Element mode:** the decision happens **during** the drag. Each move hit-tests, marks elements and whole groups, and fades them; Alt un-marks.
- **Partial mode:** nothing is decided until pointer-up, and the work runs in the Domain lane.

This is why the activity diagram adds something the sequence diagram (Figure 5) does not. It puts the two modes side by side and shows that partial mode removed the per-move hit-test entirely (BUILD.md, revision 2).

### 9.2 State: the eraser tool

![State diagram](sad-diagrams/10-state-eraser.png)

Source: [`diagrams/10-state-eraser.puml`](sad-diagrams/10-state-eraser.puml).

The feature turns the eraser from one state machine into two sub-machines with a **history** pseudo-state. `eraserMode` survives switching to another tool and reloading the page (localStorage), so re-selecting the eraser returns to the last mode.

---

## 10. Testing

### 10.1 TDD evidence: Red, Green, Refactor commits (A7, issue #11945)

| Step | Commit | What happened |
| --- | --- | --- |
| **Red** | `8ef92ce6d` | Three tests using the issue's exact stroke data failed with the issue's error, `Freepath outline must have at least 2 points` ([`a7-tdd/red-output.txt`](a7-tdd/red-output.txt)). An earlier version **passed by mistake**, because it used default stroke options and so didn't reproduce the bug. |
| **Green** | `983f8dd8a` | One `if` in `eraser/index.ts`: when the outline is empty, measure distance to the stroke's own points. 2,738 tests pass. |
| **Refactor** | `699c83413` | Split `eraserTest` by type and extracted `isAnySegmentWithinTolerance` and `toScenePoints`. No test files changed, and the same 2,738 tests pass. |

### 10.2 TDD on the feature

The feature was built test-first in three steps. The saved output for each step is in [`final-project/`](final-project/):

| Step | Red | Green |
| --- | --- | --- |
| `splitFreedrawByPath` (unit, domain) | 13 of 15 failed against a stub. The 2 "untouched" tests passed vacuously. | 15/15 |
| `applyPartialErase` (unit, editor) | 6 of 11 failed. All 5 "must not touch" tests passed vacuously. | 11/11 |
| Through `<Excalidraw>` (system) | **Red for the wrong reason first:** jsdom's 0×0 viewport meant a dragged eraser hit nothing. After `mockBoundingClientRect`, 5 of 7 failed correctly. | 7/7 |

**These are not separate commits.** For an upstream-style history, I squashed them into the single `feat(editor)` commit `f3aeba4c5` (CODE-COMPLETE.md §6). The evidence for the Red and Green steps is the saved output, not the git log. The Refactor step was the allocation-free rewrite of the hit test in Part 3: all 15 unit tests passed unchanged before and after.

**Lesson recorded twice:** negative tests ("does not touch X") cannot fail against a stub that does nothing. They only start to mean something once positive tests force real behavior.

**Tests written after the code:** the 5 `restoreAppState` tests, the hint-bar test and the data-remanence test. The self-review added three tests that each fail without their fix, verified by mutation: the palette entry, the 250,000-point stroke, and the `EraserTrail` partial mode. The 43 new tests are listed in [`PR.md`](PR.md).

### 10.3 Coverage

| Scope | Lines | Branches | Source |
| --- | --- | --- | --- |
| Whole project, A7 baseline | 77.77% | 85.40% | [`coverage-baseline.md`](coverage-baseline.md) |
| Whole project, after A7 | 78.24% | 85.51% | [`coverage-after/`](coverage-after/coverage-report.txt) |
| `freedrawSplit.ts` (new) | 98.49% | 94.11% | run on 2026-12-01, see below |
| `partialErase.ts` (new) | 100% | 100% | same |
| `eraser/index.ts` (changed) | 94.05% | 90.47% | same (20.7% lines before A7) |
| `actionToggleEraserMode.ts` (new) | 100% | 100%; 3 of 4 functions | same |

The feature-file run used Vitest with V8 and the project's `vitest.coverage.config.mts`, restricted to these four files, over `freedrawSplit.test.ts`, `eraser/`, `partialEraser.test.tsx` and `restore.test.ts`. Result: 140 tests passed, and the four files together reached 96.74% of lines and 93.23% of branches.

**The uncovered lines are informative:**

- `freedrawSplit.ts:47–48` is the empty-path / empty-stroke guard.
- `freedrawSplit.ts:179–180` is **a stroke whose bounding box overlaps the eraser but none of whose points come within tolerance**. That is a real case: an eraser passing through the empty middle of a "C" shape. No test exercises it.

The last full suite run is **159 files, 2,826 passed, 47 skipped, 1 todo, exit 0**. `tsc` and `eslint --max-warnings=0` were also clean.

### 10.4 What is still untested

- **Mixed-version collaboration.** "Older clients render fragments correctly" is reasoning from the reconciler, not a test.
- **Real pens and touch screens, and browsers other than Chromium.**
- **Visual quality at cuts on thick, high-variability strokes,** where the regenerated taper may look thinner (PR.md, question 3).
- **Performance on large real scenes,** beyond the single 250,000-point unit test.
- **Screen readers, RTL locales, slow networks** (§8.6).
- **Bounds-overlap-but-no-hit** (`freedrawSplit.ts:179–180`).

### 10.5 What the project's testing history told me

1. **The coverage number describes code that ran, not code that was checked.** Rendering is "covered" through a canvas mock that draws nothing. 33 tests assert only through snapshots, and `history.test.tsx:5105` has an empty body. V8 reported `eraser/index.ts` at **100% branch** coverage while only 21% of its lines ran (A7).
2. **The design shows up in the tests.** Code that takes plain arguments (`encryption.ts`, and my `splitFreedrawByPath`) was easy to test. Code that takes the whole `App` (`EraserTrail`, `snapping.ts`, `Store` before A8) needed stand-ins cast `as unknown as App`. That is exactly why I put the feature's logic in pure functions.
3. **Before my feature, nothing drove the eraser by dragging through the editor.** The jsdom viewport is 0×0, so a dragged eraser hits nothing. The existing tests only reached `EraserTrail` directly.
4. **Full-AppState snapshots turn every new AppState field into a 133-line snapshot diff** across three suites. A single snapshot mismatch then cascaded into 14 unrelated `contextmenu` failures, because a retry rendered a second editor into the same document.
5. **There are flaky tests.** `cropElement.test.tsx` (random scale with exact float equality) and `duplicate.test.tsx` ("still loading" under load). I documented both rather than hiding them.

---

## 11. Architecture Decision Records

All four use the same format. ADR-001 and ADR-002 are decisions I made building the feature.

### ADR-001: Represent a partial erase by splitting the stroke into new freedraw elements

- **Status:** Accepted. Implemented in `f3aeba4c5`.
- **Date:** 2026-11-18
- **Context:** A cut stroke has to be represented somehow. Several forces pushed on the choice:
  - The element schema is persisted in files, synced to collaborators, and read by older editor versions and third-party readers (such as the Obsidian plugin).
  - A maintainer asked for the feature to be opt-in (#4904).
  - The user's intent is that erased ink disappears.
- **Decision:** On pointer-up, cut each touched freedraw stroke at the tolerance boundary.
  - Mark the original `isDeleted`.
  - Create one new `freedraw` element per surviving run through `newFreeDrawElement`, copying the original's style, `groupIds`, `frameId`, `link` and `customData`.
  - Place the fragments at the original's z-position with `syncMovedIndices`.
  - Tolerance is `max(2.25, 5/zoom) + getFreedrawStrokeRadius(el)`.
  - Drop fragments shorter than `1/zoom` or with fewer than 2 points.
- **Alternatives considered:**
  - **Keep one element and store erased ranges or a mask on it.** This keeps ids stable and the outline exact. **Rejected:** it changes the file format across restore, two renderers, hit-testing and bounds. Every reader that doesn't know the field would **draw the erased ink again**, which is a confidentiality failure for exactly the users who erased something on purpose.
  - **Apply the cut live on every pointer-move.** **Rejected:** collaboration would broadcast intermediate states, and Alt-restore would have to rebuild elements that were already split.
  - **Delete the nearest sample point** (suggested in #9199). **Rejected:** the gap would depend on how densely the stroke was sampled rather than on where the eraser went.
- **Consequences:**
  - (+) No schema change, no migration. Undo and collaboration work as they are. Older clients render the result.
  - (+) The geometry is a pure, unit-tested domain function.
  - (−) **Element ids change.** `#element=` links and host data keyed by id stop resolving.
  - (−) **Scenes grow.** Each cut adds a tombstone plus N elements.
  - (−) **Erased ink survives in the tombstone**, in history, in what collaborators receive, and in saved files (§7.4). I am not happy about this. It needs a separate "purge deleted elements on save" decision that applies to every eraser mode.
  - (−) Cut ends taper as if they were new stroke ends.
  - (−) The design's original tolerance (`strokeWidth/2`) was wrong by up to 4.25×. It was corrected during the build.

### ADR-002: Make the eraser mode an AppState field, toggled by clicking the active eraser

- **Status:** Accepted. Implemented in `f3aeba4c5`.
- **Date:** 2026-11-18
- **Context:**
  - Users need a way to choose partial erasing.
  - `activeTool.type === "eraser"` is checked in at least seven places in the editor, and host apps switch on it too.
  - `Alt` already means "restore" while erasing.
  - The main audience uses pens and touch, so they have no modifier keys.
  - The properties panel is hidden while the eraser is active with nothing selected.
- **Decision:**
  - Add a public field `AppState.eraserMode: "element" | "partial"`, defaulting to `"element"`, with storage `{browser: true, export: false, server: false}`.
  - `restoreAppState` validates it.
  - A pointer click on the already-active eraser button toggles it, the same gesture as selection ⇄ lasso.
  - The command palette entry ("Toggle partial eraser") calls the same `toggleEraserMode()` function.
  - Mode behavior is chosen by two `if` checks, one in `App` and one in `EraserTrail`, not by a strategy object.
- **Alternatives considered:**
  - **A new `ToolType` "partialEraser".** **Rejected:** every `activeTool.type === "eraser"` check, in the editor and in hosts, would need a second case.
  - **A modifier key.** **Rejected:** `Alt` is taken, and pen and touch users can't press one.
  - **A prop on `ExcalidrawProps`.** **Rejected:** the host could fix the mode, but the user couldn't change it.
  - **An `EraserStrategy` (whole-element vs. partial).** **Rejected for now:** the whole-element behavior is spread across `EraserTrail`, `App.elementsPendingErasure`, the click special case, `App.eraseElements` and the renderer. Extracting it is an `App.tsx` refactor that doesn't belong in a feature PR.
- **Consequences:**
  - (+) Hosts see no change to `activeTool`.
  - (+) The mode persists per browser and is never exported or synced.
  - (−) The gesture is hard to discover.
  - (−) Keyboard activation of the button deliberately does not toggle, so keyboard users depend on the palette.
  - (−) One more branch in the low-cohesion pointer-up handler, and one more `App` dependency in `EraserTrail`.
  - (−) Hosts that build a complete `AppState` by hand must add the field.
  - (−) 133 snapshot lines changed.
  - **Revisit when a third eraser mode is proposed.** That is when the strategy pays for itself.

### ADR-003: Replace element-type switches in geometry with a Strategy registry

- **Status:** Accepted. Implemented in `3e3a6d7e1` (A8).
- **Date:** 2026-10-15
- **Context:** 11 `switch (element.type)` blocks with 129 `case` labels. Adding sticky notes needed 13 new cases in 9 files. The two geometry switches already disagreed about where `freedraw` belongs.
- **Decision:** An `ElementGeometryStrategy` interface (`distanceTo`, `intersectLineSegment`), five strategy objects, and a registry typed over every `ExcalidrawElementType`. Both geometry functions become lookups. Public signatures are unchanged.
- **Alternatives considered:**
  - **Methods on element objects.** **Rejected:** elements must stay plain JSON for files and collaboration.
  - **Convert all 11 switches at once.** **Rejected:** the renderers are less well tested, so I started where tests were strong.
  - **Leave it.** **Rejected:** the drift between the two files was already real.
- **Consequences:**
  - (+) A forgotten type is a compile error, and the classification is written once.
  - (−) Nine switches remain.
  - (−) Nine per-shape functions became public exports of `@excalidraw/element`.
  - (−) A circular import forced each strategy method to wrap its call in an arrow function.

### ADR-004: Scrub URL fragments from Sentry breadcrumbs at the Sentry client

- **Status:** Accepted. Implemented in `87b2b490d` (A5).
- **Date:** 2026-11-03
- **Context:** The room key travels in the URL fragment. `beforeSend` scrubbed `request.url`, but navigation breadcrumbs still carried `#room=<id>,<key>` to Sentry. I showed this under jsdom with an in-memory transport.
- **Decision:** Add a `beforeBreadcrumb` hook in `excalidraw-app/sentry.ts` that strips fragments from `from`, `to` and `url`, sharing one helper with `beforeSend`.
- **Alternatives considered:**
  - **Scrub at each `pushState` call site.** **Rejected:** the next call site would be missed.
  - **Scrub on Sentry's servers.** **Rejected:** the key has already left the browser by then.
  - **Disable breadcrumbs.** **Rejected:** maintainers lose debugging context.
- **Consequences:**
  - (+) One choke point covers every event.
  - (−) It covers only three fields. A key logged in a message would still leak.
  - (−) It does nothing about the root problem, which is that links can't be revoked (Risk 1).
  - (−) Keys already sent stay in Sentry.

---

## 12. Conclusion

### 12.1 What I would do differently next iteration

1. **Design from what is rendered, not from the data model.** My tolerance was wrong because I reasoned from `strokeWidth`, while the ink is drawn up to 4.25× wider by code private to `shape.ts`. Next time I would measure the rendered output before writing the formula.
2. **Start with a test of the existing behavior through the real editor.** My first system Red failed for the wrong reason (the 0×0 viewport). A plain "today's eraser still works when dragged" test written first would have exposed the harness gap before it hid my feature's failures.
3. **Keep Red/Green/Refactor as commits on a working branch,** and squash only for the upstream-facing branch. As it is, the feature's TDD evidence is saved output rather than history.
4. **Decide data remanence on purpose.** I documented that erased ink survives in saved files. The next step is to propose "purge deleted elements on save" upstream, for every eraser mode.
5. **Test with the people §8 names.** Before calling the feature done, try it with a screen reader, in an RTL locale, and on a tablet with a pen. I did none of these.
6. **Extract the eraser strategy before adding a third mode,** and give `EraserTrail` a narrow context interface instead of the whole `App`.

### 12.2 How AI assistants changed how I worked

I used Claude Code (Opus) for every assignment and for the feature. The per-assignment logs are in `docs/ai-use-log-*.md`. **This document was also drafted by Claude Code**, from my earlier documents and from evidence it gathered at my direction. I directed it and chose what to keep, and I am responsible for its claims.

**What changed for the better:**

- **Speed of investigation.** For #11945 it decrypted the issue's shared scene and ran the real eraser over each stroke. That found the exception that the upstream thread had not found in two months.
- **More verification, not less.** Mutation checks (break the code, confirm a test fails) became routine. Several of my tests exist only because one of those checks showed the earlier test could not fail.

**What it got wrong, which is why I had to read everything:**

- A Red test that passed without reproducing the bug.
- Characterization tests asserting what the code _should_ do rather than what it does.
- "Probe" tests that asserted nothing.
- A claim that an upstream commenter had found the root cause when they hadn't.
- The wrong tolerance in my design.
- A command-palette Action that BUILD.md said worked but that nothing could trigger.
- A bounds check, meant as a safety measure, that itself crashed on large input.

Each of these was caught by reading code or running a test, never by trusting the summary.

**The honest cost:** the assistant wrote most of the code and prose, so the risk is that I can describe work I couldn't have produced myself. I tried to counter that by:

- choosing the feature and the trade-offs myself;
- reviewing the diff as a stranger (SELF-REVIEW.md);
- holding every claim to the evidence rule in §1.4.

The places where this document says "I do not know" are where that rule had nothing to point to.

---

## Appendix A: The feature, end to end

| Thread | Section |
| --- | --- |
| Use case and who wanted it (#4904, #9199, #10332) | §2.2 UC4 |
| Domain concepts (`Stroke`, `split into`, `isDeleted`) and operation contract | §3.1 |
| Design classes | §3.2, Figure 4 |
| Behavior: interaction diagrams | §3.3, Figures 5–6 (and 7 for undo) |
| Behavior: activity and state diagrams | §9, Figures 9–10 |
| Place in the architecture and components touched | §4, Figure 8 |
| GRASP followed and violated in my code | §5.2 |
| Patterns used and avoided | §6.3 |
| Design decisions and rejected alternatives | §11, ADR-001 and ADR-002 |
| Tests, coverage, and what is untested | §10.2–10.4 |
| Security: no new entry point, one validated input, data remanence | §7.4 |
| Who it helps and who it misses | §8.6 |

**Supporting records:**

- [`DESIGN.md`](DESIGN.md): design before code
- [`final-project/BUILD.md`](final-project/BUILD.md): build log
- [`final-project/PROJECT-RULES.md`](final-project/PROJECT-RULES.md)
- [`final-project/CODE-COMPLETE.md`](final-project/CODE-COMPLETE.md): demo screenshots
- [`final-project/SELF-REVIEW.md`](final-project/SELF-REVIEW.md)
- [`PR.md`](PR.md)
