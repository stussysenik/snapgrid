# SnapGrid — Live Code Editor (HTML/CSS/JS lenses)

**Date:** 2026-06-06
**Status:** Design — awaiting approval
**File touched:** `app.nim` (one monolith, unchanged philosophy)

## Context

SnapGrid is one Nim file compiled two ways (`nim js` → `app.js`, `nim c` → server that
`staticRead`s it). It already has a bottom **dock**: a single `<textarea>` that edits the
canvas's HTML and live-splices it into `<body>` (debounced 220ms), with `<script>`s kept
inert. The founding philosophy: four fenced compartments (THEME macro, shared MATH,
FRONTEND `when defined(js)`, BACKEND `else`), **fewest lines, zero CDN deps, build lean
and verify visually**.

The ask: grow that dock into a real **HTML / CSS / JS editor** with code-editor precision —
syntax highlighting + linting — where all three are **linked** and drive the canvas live,
including **JS that actually executes** (a scoped mini-CodePen for the inspected page).
Keep one file. Don't sacrifice quality for line count, but minimize lines.

The conceptual spine (user's framing): *"a lot of programming is viewing the same thing
through different eyes."* SnapGrid already views the DOM two ways — the left rail as a
**tree**, the overlay as **geometry**. The editor adds a third eye: the DOM as **source**.
Internally we honor the same idea: **one tokenizer → one token stream → many pure
projections** (highlight, bracket-depth color, lint). This is both the elegant design and
the fewest-lines path (one source of truth, every feature is a consumer).

## Architecture (how it works)

```mermaid
flowchart TD
    subgraph Dock["COMPARTMENT 5 · EDITOR (dock)"]
        TABS["draggable tabs: HTML | CSS | JS"]
        ED["one overlay editor (textarea + pre + gutter)"]
        TABS --> ED
    end
    ED -->|active buffer| TOK["tokenize(lang)"]
    TOK --> HL["highlight spans → pre"]
    TOK --> BR["bracket-depth color"]
    TOK --> LINT["lint → gutter dots + status chip"]
    ED -->|debounced / Cmd+Enter| APPLY{applyCanvas}
    APPLY -->|1 rebuild| BODY["canvas DOM in &lt;body&gt;"]
    APPLY -->|2 textContent| CSSEL["user &lt;style id=sg-user-css&gt;"]
    APPLY -->|3 new Function, try/catch| RUNJS["run JS vs fresh DOM"]
    BODY --> EYES["grid overlay + tree + inspector"]
    EYES <-->|lens link| HL
```

## Design

### 1. Compartment 5 · EDITOR (new, fenced like the others)

All new frontend code lives in one clearly commented compartment inside the existing
`when defined(js)` block. The tokenizer is the only piece that *could* be pure/shared, but
it's frontend-only in practice — it stays in the frontend compartment. No new files.

**Line budget:** ~250–350 added lines. We stay one file. Documented split threshold: if the
file crosses ~1200 lines *or* the tokenizer grows its own test surface, split the tokenizer
into a sibling module imported by both — not before.

### 2. The shared tokenizer + lenses (one stream, many eyes)

A single-pass tokenizer driven by **per-language rule tables** (data, not branches):

- `tokenize(src, lang) -> seq[Token]` where `Token = (kind, text, start)`.
- Rule tables cover the readable 80/20:
  - **HTML:** comment, doctype, tag, attr-name, attr-value(string), entity, punctuation.
  - **CSS:** comment, at-rule, selector, property, value, string, number/unit, color(#hex), punctuation.
  - **JS:** comment, string (`' " \``), template-interpolation, keyword, boolean/null,
    number, function-name, regex, operator, punctuation.
- Pitfalls handled by construction: ordered alternation (comments/strings before keywords),
  whole-buffer tokenize so multiline comments/template literals don't need per-line state,
  JS regex-vs-divide via "previous significant token" heuristic (accept rare misfires),
  anchored regexes (no catastrophic backtracking).

Three **pure projections** consume the one stream:

1. **highlight(tokens)** → escaped HTML spans for the `<pre>` overlay (one CSS class per kind).
2. **bracketColors(tokens)** → depth-cycled classes on `() [] {}` (the "structure eye"),
   skipping brackets inside string/comment tokens.
3. **lint(tokens, lang)** → `seq[Diag(line, msg)]`:
   - bracket balance (stack over non-string/comment brackets),
   - unterminated string/comment (tokenizer hits EOF still "open"),
   - **HTML** unclosed tags (open/close stack, ignore void elements),
   - **CSS** unknown property via built-in `CSS.supports(prop, "inherit")` — zero data,
   - **JS** syntax via `new Function(src)` in try/catch → `SyntaxError.message`.

### 3. The overlay editor (code-editor precision, hand-rolled)

The proven zero-dep technique (fits the zero-dep memory):

- Transparent `<textarea>` (native caret, selection, undo, paste — all free) **on top** of a
  `pointer-events:none` highlighted `<pre>`; pixel-matched metrics (font, line-height,
  padding, `tab-size`, `white-space:pre`); `scroll` handler copies `scrollTop/Left` to the
  `<pre>` in the same frame.
- Caret visible via `-webkit-text-fill-color:transparent` + accent `caret-color`.
- Gotchas handled: HTML-escape before highlighting; trailing-`\n` → render extra newline so
  the last line aligns.
- **Gutter:** synced line-number column sharing line-height; lint dots render in the gutter.
- **Ergonomics (cheap, high feel):** current-line band; `Tab`/`Shift+Tab` indent/dedent
  (extends current Tab handler, multi-line aware); auto-indent on Enter (copy leading
  whitespace; +1 level after `{`/`>`/`:`); bracket-match highlight on caret move;
  `Cmd/Ctrl+Enter` to force apply/run; `Cmd/Ctrl+S` intercepted to prevent browser save.

### 4. Tabs with snap-n'-drag reorder

- A segmented control in the dock header: **HTML | CSS | JS**. State = three string buffers +
  `activeLang` + remembered caret per tab. One shared editor swaps buffer+lang+caret on tab
  click — leanest possible (no triple editor state).
- **Draggable reorder** (on-brand for *SnapGrid*): pointer-drag lifts the tab
  (`scale` + shadow), siblings reflow to open a slot, drop **snaps** into place with the
  drawer curve. Tab order is just a `seq[string]`; dragging permutes it. ~40–60 lines.
- Tab **switch is instant — no animation** (frequent/keyboard-ish action, per design-eng).

### 5. Unified live canvas pipeline

One function, three inputs — the elegant core:

`applyCanvas()` =
1. **rebuild** HTML: tear down everything in `<body>` that isn't chrome (`data-sg`), parse
   the HTML buffer, splice it back ahead of the chrome (extends existing `applyContent`).
2. **CSS**: set `textContent` of a single user-owned `<style id="sg-user-css">` in `<head>`.
3. **JS**: `new Function(buffer)` inside `try/catch`, invoked against the fresh DOM.

Because HTML is rebuilt every apply, canvas-attached listeners reset → re-running JS is
idempotent for the common case (`querySelector` + `addEventListener` + DOM work). **Honest
caveat, documented in a teaching comment:** window-level side effects (global listeners,
timers) persist across runs; we deliberately don't build a heavy sandbox — fewest lines,
and the rebuild covers the 90% case. JS errors surface in the JS tab's status chip, never
break the tool.

Triggers: debounced (~280ms) on edit, immediate on `Cmd/Ctrl+Enter`.

### 6. Backend seam (1-line change)

The demo stylesheet `<style>` gets `id="sg-user-css"` so the frontend can read the real page
CSS into the CSS buffer on boot and then own it. No new static files; tokens/CSS still
generated from the shared THEME. The page still ships exactly: `<style>` (demo+chrome) +
demo HTML + `<script>` (bundled app.js).

### 7. Tree↔source lens link (the fourth eye, made literal)

- Each tree row already maps to an `Element` (`nodes[idx]`). On selecting an element
  (tree click or future canvas pick), if the HTML tab is active, **scroll the HTML editor to
  and flash-highlight the matching source span** — located by mapping the element to its
  serialized offset (walk the same DOM order used to build the buffer).
- Reverse: moving the caret in the HTML editor resolves the enclosing tag → selects that
  tree row + canvas overlay. Best-effort by offset; no full parse. Kept lightweight.

### 8. Persistence + polish

- Buffers persist to `localStorage` (reuse `lsGet/lsSet`), keyed separately from presets.
  **Reset-to-page** button in the dock header restores buffers from the shipped page (guards
  against a saved-broken-JS trap; JS run is already try/caught).
- Motion (per design-eng): dock slide uses `cubic-bezier(0.32,0.72,0,1)`; tab switch instant;
  drag lift subtle (`scale(0.97–1.02)` + shadow), snap-back fast (~180ms ease-out); lint
  debounced ~350ms so red never flashes mid-keystroke; only correctness is flagged live.

## Components & boundaries

| Unit | Does | Used by | Depends on |
| --- | --- | --- | --- |
| `tokenize(src,lang)` | source → one token stream | highlight, bracketColors, lint | rule tables only |
| `highlight` / `bracketColors` | stream → overlay HTML | editor render | tokenize |
| `lint` | stream → diagnostics | gutter + status | tokenize, `CSS.supports`, `new Function` |
| `editor` (textarea+pre+gutter) | input + visual + ergonomics | dock | tokenize projections |
| `tabs` | buffer/lang switch + reorder | dock | buffer state |
| `applyCanvas` | HTML rebuild + CSS + JS run | edit/run triggers | DOM, user style el |
| lens link | tree ⇄ source ⇄ canvas | tree select, caret move | nodes[], offsets |

## Error handling

- JS run: `try/catch` → message in JS status chip; tool never breaks.
- Lint failures are advisory (dots + chip), never block editing or applying.
- Tokenizer is total: unknown text falls through as plain spans; anchored regexes prevent hangs.
- Persistence: malformed stored buffers fall back to the shipped page; reset button always works.

## Testing & verification

- Keep the existing backend `selfTest` for the shared math.
- Visual verification in the running Mummy app (the project's MO): build both targets
  (`nimble serve`), then in-browser confirm:
  1. highlighting correct across all three langs incl. multiline strings/comments;
  2. editing HTML/CSS reflows the canvas + grid live;
  3. JS pane runs (e.g. a `querySelector` + handler), errors show in chip not console-break;
  4. lint flags an unbalanced bracket / unknown CSS prop / JS syntax error;
  5. tabs drag-reorder with snap; caret remembered per tab;
  6. tree select flashes the matching HTML source and back.
- Confirm `app.js` bundle size logged by the server is reasonable (lean check).

## Non-goals (YAGNI)

- No CodeMirror/Monaco/Prism or any CDN dep.
- No full HTML/CSS/JS parsers; "correct enough" tokenizing only.
- No JS sandbox/iframe isolation; rebuild-then-run is the model (documented caveat).
- No minimap or swappable lens themes in v1 (core lenses + tree↔source link only).
- No split-pane layout in v1 (tabs only; seam left clean for a later split).
