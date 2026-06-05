## ╔═══════════════════════════════════════════════════════════════════════╗
## ║  SnapGrid — ONE Nim file, compiled two ways.                            ║
## ╚═══════════════════════════════════════════════════════════════════════╝
##
## The whole point of this file is to *compartmentalize* four concerns while
## keeping them in one place, and to show how Nim's compile-time features let
## you DECOUPLE them:
##
##   ┌─ THEME ────────  design tokens declared once; a macro generates both the
##   │                  CSS `:root` block AND Nim constants. (metaprogramming)
##   ├─ MATH  ────────  the snap math. PURE Nim — compiles to native *and* JS,
##   │                  so the identical code runs on the server and in the
##   │                  browser. This is "decoupled from frontend & backend".
##   ├─ FRONTEND ─────  `when defined(js)` → the DOM/overlay/tree. Built with
##   │                  `nim js` into app.js.
##   └─ BACKEND ──────  `else` → the Mummy server. It `staticRead`s app.js into
##                      its own binary and renders HTML/CSS from the tokens.
##
## How `when defined(js)` works: the SAME file is fed to two compilers. The JS
## compiler defines the symbol `js`, so only the frontend block is included.
## The C compiler doesn't, so only the backend block is. The THEME and MATH
## sit outside both blocks → they compile into whichever target you build.
##
## Build (two passes of one file):
##   nim js -d:release -o:app.js  app.nim     # frontend  → app.js
##   nim c  -d:release -o:server  app.nim     # backend   → server (bundles app.js)
##   ./server                                  # http://localhost:8080
##
## (`nimble serve` does both — see mummy_playground.nimble.)

import std/[math, strutils, macros]

# ════════════════════════════════════════════════════════════════════════════
#  COMPARTMENT 1 · THEME  — declare tokens once, generate CSS + Nim consts
# ════════════════════════════════════════════════════════════════════════════
#
# `defTheme` is the metaprogramming piece. It reads `name = "value"` lines and
# emits, at compile time:
#   * one `const name = "value"` per token (so Nim code can read the palette)
#   * one `const themeVars` holding "--name:value;…" (the CSS :root payload)
# Define the design language in ONE spot; both CSS and Nim stay in sync forever.

macro defTheme(body: untyped): untyped =
  var section = nnkConstSection.newTree()
  var cssVars = ""
  for asgn in body:
    asgn.expectKind nnkAsgn                       # each line must be `name = "x"`
    let name = asgn[0].strVal
    let value = asgn[1].strVal
    cssVars.add "--" & name & ":" & value & ";"
    section.add nnkConstDef.newTree(ident(name), newEmptyNode(), newLit(value))
  section.add nnkConstDef.newTree(ident("themeVars"), newEmptyNode(), newLit(cssVars))
  newStmtList(section)

defTheme:
  ink    = "#14161a"   # primary text + grid lines
  ink2   = "#5c626b"   # secondary text
  muted  = "#9aa1ab"   # labels / tertiary
  faint  = "#c3c8cf"   # ticks / disabled
  paper  = "#ffffff"   # surfaces
  paper2 = "#f7f8f9"   # subtle fills / hovers
  line   = "#e7e9ec"   # hairline
  line2  = "#d8dbdf"   # stronger hairline
  off    = "#d83a3a"   # THE binary signal: off-grid
  railL  = "300px"
  railR  = "320px"

## The full stylesheet. Only the `:root{…}` values come from tokens; every rule
## references them via `var(--ink)` so re-theming is a one-line change above.
const styles = ":root{" & themeVars &
  # — parametric layout vars: the *effective* offsets the canvas/bar center
  #   against. They default to each rail's clamped width and flip to 0 the
  #   moment a rail is collapsed (html.l-off / html.r-off below), so every
  #   downstream `calc()` re-solves itself — deterministic at any viewport.
  "--offL:min(var(--railL),86vw);--offR:min(var(--railR),86vw);--dockH:38vh}\n" &
  "html.l-off{--offL:0px}html.r-off{--offR:0px}\n" &
  # the bottom editor dock lifts the status bar above itself while open — again
  # everything keys off one var (--dockH) so the geometry stays single-sourced.
  "html.dock-open .sg-bar{bottom:calc(var(--dockH) + 14px)}\n" & """
*[data-sg],[data-sg] *{box-sizing:border-box;font-family:ui-sans-serif,system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;color:var(--ink)}
.mono,[data-sg] .num{font-family:ui-monospace,"SF Mono",Menlo,monospace;font-variant-numeric:tabular-nums}
/* paint layers (fixed → glued to viewport, repainted on scroll) */
.sg-overlay{position:fixed;inset:0;pointer-events:none;z-index:2147482990}
.sg-grid{position:absolute;overflow:visible;left:0;top:0}
.sg-grid line{stroke-width:1;shape-rendering:crispEdges}
.sg-sel{position:fixed;outline:1px solid var(--ink);background:rgba(20,22,26,.02)}
.sg-sel.off{outline-color:var(--off);background:rgba(216,58,58,.04)}
.sg-tick{position:absolute;font:600 10px/1.4 ui-monospace,monospace;padding:1px 5px;border-radius:999px;white-space:nowrap;background:var(--ink);color:#fff;transform:translate(-50%,-50%)}
.sg-tick.bad{background:var(--off)}
/* two symmetric rails frame the canvas as one shell */
.sg-side{position:fixed;top:0;left:0;bottom:0;width:min(var(--railL),86vw);background:var(--paper);border-right:1px solid var(--line);z-index:2147483000;display:flex;flex-direction:column;font-size:12px;transition:transform .18s ease}
.sg-side.is-hidden{transform:translateX(-100%)}
.sg-panel{position:fixed;top:0;right:0;bottom:0;width:min(var(--railR),86vw);background:var(--paper);border-left:1px solid var(--line);z-index:2147483000;display:flex;flex-direction:column;overflow:hidden;font-size:12px;transition:transform .18s ease}
.sg-panel.is-hidden{transform:translateX(100%)}
.sg-head{height:44px;flex:0 0 44px;border-bottom:1px solid var(--line);display:flex;align-items:center;justify-content:space-between;padding:0 14px;font-size:11px;font-weight:600;letter-spacing:.06em;text-transform:uppercase;color:var(--ink2)}
.sg-scroll{overflow:auto;flex:1;padding:8px 6px 24px}
/* edge tabs — surfaced only while a rail is collapsed; click to bring it back */
.sg-tab-l,.sg-tab-r{position:fixed;top:14px;z-index:2147483000;background:var(--paper);color:var(--ink2);border:1px solid var(--line);cursor:pointer;font:600 13px/1 ui-sans-serif,system-ui;padding:10px 8px;display:none;transition:background .12s ease,color .12s ease}
.sg-tab-l{left:0;border-left:0;border-radius:0 8px 8px 0}
.sg-tab-r{right:0;border-right:0;border-radius:8px 0 0 8px}
.sg-tab-l.show,.sg-tab-r.show{display:block}
.sg-tab-l:hover,.sg-tab-r:hover{background:var(--paper2);color:var(--ink)}
/* the hide control living in each rail's header */
.sg-x{margin-left:auto;background:transparent;border:0;color:var(--muted);cursor:pointer;font:inherit;font-size:15px;line-height:1;padding:2px 6px;border-radius:5px}
.sg-x:hover{background:var(--paper2);color:var(--ink)}
/* bottom dock — a tiny live HTML editor that drives the canvas; sits between the
   open rails (left/right keyed to the same offsets) and slides up from below */
.sg-dock{position:fixed;left:var(--offL);right:var(--offR);bottom:0;height:var(--dockH);background:var(--paper);border-top:1px solid var(--line2);z-index:2147482995;display:flex;flex-direction:column;font-size:12px;transition:transform .2s ease,left .18s ease,right .18s ease;box-shadow:0 -10px 28px rgba(20,22,26,.07)}
.sg-dock.is-hidden{transform:translateY(100%)}
.sg-dh{height:40px;flex:0 0 40px;border-bottom:1px solid var(--line);display:flex;align-items:center;gap:10px;padding:0 14px;font-size:11px;font-weight:600;letter-spacing:.06em;text-transform:uppercase;color:var(--ink2)}
.sg-dh-hint{font-weight:400;letter-spacing:0;text-transform:none;color:var(--muted)}
.sg-ed{flex:1;width:100%;border:0;outline:0;resize:none;padding:14px;font:13px/1.55 ui-monospace,"SF Mono",Menlo,monospace;color:var(--ink);background:var(--paper);tab-size:2;-moz-tab-size:2}
.sg-ed::placeholder{color:var(--muted)}
/* the edit arrow that lives in the status bar — the bottom toggle */
.sg-eb{background:var(--paper2);border:1px solid var(--line2);color:var(--ink2);border-radius:6px;cursor:pointer;font:inherit;font-size:11px;line-height:1;padding:4px 9px;margin-left:6px}
.sg-eb:hover{background:var(--paper);border-color:var(--ink);color:var(--ink)}
/* component tree */
.sg-row{display:flex;align-items:center;gap:5px;padding:3px 8px;border-radius:6px;cursor:pointer;white-space:nowrap;font-family:ui-monospace,Menlo,monospace;color:var(--ink2)}
.sg-row:hover{background:var(--paper2)}
.sg-row.is-sel{background:var(--ink);color:#fff}
.sg-row.is-sel .t-tag,.sg-row.is-sel .t-id,.sg-row.is-sel .t-cls,.sg-row.is-sel .t-comp{color:#fff}
.sg-tg{width:12px;flex:0 0 12px;text-align:center;color:var(--faint);font-size:9px}
.t-tag{color:var(--ink)}.t-id{color:var(--ink2)}.t-cls{color:var(--muted)}.t-comp{color:var(--muted);font-style:italic}
.sg-badge{margin-left:auto;font-size:9px}.sg-badge.ok{color:var(--faint)}.sg-badge.off{color:var(--off)}
.sg-row.is-sel .sg-badge.ok{color:rgba(255,255,255,.5)}
/* inspector */
.sg-tab{height:44px;flex:0 0 44px;border-bottom:1px solid var(--line);display:flex;align-items:center;padding:0 14px;font-size:11px;font-weight:600;letter-spacing:.06em;text-transform:uppercase;color:var(--ink2)}
.sg-body{padding:14px;overflow:auto}
.sg-chip{display:flex;align-items:center;gap:8px;width:100%;background:transparent;border:1px solid transparent;color:var(--ink2);border-radius:7px;padding:7px 9px;cursor:pointer;font:inherit;font-size:12px;text-align:left}
.sg-chip:hover{background:var(--paper2)}
.sg-chip.is-active{border-color:var(--line2);background:var(--paper2);color:var(--ink);font-weight:600}
.sg-sw{width:9px;height:9px;border-radius:2px;border:1px solid rgba(20,22,26,.15);flex:0 0 9px}
.sg-ct{margin-left:auto;color:var(--muted);font-size:10px;font-family:ui-monospace,monospace}
.sg-acts{display:flex;flex-wrap:wrap;gap:6px;margin:14px 0;padding:14px 0;border-top:1px solid var(--line);border-bottom:1px solid var(--line)}
.sg-btn{background:var(--paper);border:1px solid var(--line2);color:var(--ink);border-radius:6px;padding:6px 11px;cursor:pointer;font:inherit;font-size:11px}
.sg-btn:hover{background:var(--paper2);border-color:var(--ink)}
.sg-btn.danger:hover{border-color:var(--off);color:var(--off)}
.sg-empty{color:var(--muted);line-height:1.6}
.sg-mh{display:flex;justify-content:space-between;align-items:center;padding:9px 11px;border-radius:8px;margin-bottom:12px;border:1px solid var(--line2);font-size:11px;color:var(--ink2)}
.sg-mh.bad{border-color:var(--off);color:var(--off)}.sg-mh code{color:var(--ink)}.sg-mh.bad code{color:var(--off)}
table.sg-mt{width:100%;border-collapse:collapse;font-size:12px}
.sg-mt th{text-align:left;color:var(--muted);font-weight:500;font-size:10px;letter-spacing:.04em;text-transform:uppercase;border-bottom:1px solid var(--line);padding:5px 6px}
.sg-mt td{padding:5px 6px;border-bottom:1px solid var(--line);color:var(--ink2)}
.sg-mt td.num{color:var(--ink)}.sg-mt td.d{font-family:ui-monospace,monospace}
.sg-mt tr.ok .d{color:var(--muted)}.sg-mt tr.bad .d{color:var(--off);font-weight:600}.sg-mt tr.bad td:first-child{color:var(--off)}
.sg-note{color:var(--muted);margin-top:12px;line-height:1.6;font-size:11px}.sg-note b{color:var(--ink2)}
/* status bar, centered between the rails */
.sg-bar{position:fixed;bottom:16px;left:calc(var(--offL) + (100% - var(--offL) - var(--offR))/2);transform:translateX(-50%);transition:left .18s ease,bottom .2s ease;z-index:2147483000;display:flex;align-items:center;gap:8px;background:var(--paper);border:1px solid var(--line2);border-radius:999px;padding:6px 14px;color:var(--muted);font-size:11px}
.sg-dot{width:7px;height:7px;border-radius:50%;border:1px solid var(--faint)}
.sg-bar.on .sg-dot{background:var(--ink);border-color:var(--ink)}
.sg-st{color:var(--ink);font-weight:600;margin-right:4px}
.sg-kbd{display:inline-block;background:var(--paper2);border:1px solid var(--line2);border-radius:4px;padding:1px 5px;color:var(--ink2);font-family:ui-monospace,monospace}
"""

# ════════════════════════════════════════════════════════════════════════════
#  COMPARTMENT 2 · MATH  — pure, shared, runs on the server AND in the browser
# ════════════════════════════════════════════════════════════════════════════
#
# Not one line here touches the DOM or the server. Because it's pure Nim it
# compiles to BOTH targets — the backend self-tests it at startup, the frontend
# calls it on every paint. That is the whole "decouple the math" lesson.

type
  GridKind* = enum gkBaseline, gkColumns
  Snap* = object              ## how one measurement relates to the grid
    value*, nearest*, delta*: float
    ok*: bool                 ## within tolerance? (the binary verdict)

const Tol = 0.5               ## px of sub-pixel rounding we forgive

func snap*(value, unit: float): Snap =
  ## Nearest multiple of `unit`. `delta` is signed (+ = past the line).
  let nearest = round(value / unit) * unit
  let delta = value - nearest
  Snap(value: value, nearest: nearest, delta: delta, ok: abs(delta) <= Tol)

func snapToLines*(value: float, lines: seq[float]): Snap =
  ## Nearest line from an explicit set — used for column edges.
  var best = if lines.len > 0: lines[0] else: 0.0
  for ln in lines:
    if abs(value - ln) < abs(value - best): best = ln
  let delta = value - best
  Snap(value: value, nearest: best, delta: delta, ok: abs(delta) <= Tol)

func columnEdges*(containerW, maxW, marginX, gutter: float; cols: int):
    tuple[starts, ends: seq[float]] =
  ## Geometry of a centered content grid (à la Sarah Drasner): a `maxW` band,
  ## side margins, `cols` columns + gutters. Returns each column's left/right.
  let content = min(containerW, maxW)
  let innerLeft = (containerW - content) / 2 + marginX
  let innerW = content - 2 * marginX
  let colW = (innerW - float(cols - 1) * gutter) / float(cols)
  for i in 0 ..< cols:
    let l = innerLeft + float(i) * (colW + gutter)
    result.starts.add l
    result.ends.add l + colW

# A shared preset shape (used by the frontend; harmless to the backend).
type Preset* = object
  id*, name*: string
  kind*: GridKind
  unit*, gutter*, marginX*, maxW*, opacity*: float
  cols*: int

# ════════════════════════════════════════════════════════════════════════════
#  COMPARTMENT 3 · FRONTEND   (only compiled by `nim js`)
# ════════════════════════════════════════════════════════════════════════════
when defined(js):
  import std/[dom, sequtils]

  # — tiny JS interop shims (only where std/dom has no binding; `#` = arg slot) —
  proc lsGet(k: cstring): cstring {.importjs: "(window.localStorage.getItem(#)||'')".}
  proc lsSet(k, v: cstring) {.importjs: "window.localStorage.setItem(#,#)".}
  template vw(): float = float(window.innerWidth)
  template vh(): float = float(window.innerHeight)

  # — ephemeral STATE ————————————————————————————————————————————————————————
  var
    presets: seq[Preset]
    activeId: string
    selected: Element
    visible = false
    sideOpen = true              # left rail (component tree) collapsed?
    panelOpen = true             # right rail (inspector) collapsed?
    dockOpen = false             # bottom HTML editor open?
    nodes: seq[Element]          # tree index → element (for click mapping)
    side, panel, overlay, bar, tabL, tabR, dock, editor: Element
    applyTimer: TimeOut          # debounce handle for live re-render

  proc active(): Preset =
    for p in presets:
      if p.id == activeId: return p
    presets[0]

  # — number → tidy string ——————————————————————————————————————————————————
  proc num(x: float): string =
    result = $(round(x * 100) / 100)
    if result.endsWith(".0"): result = result[0 ..< result.len - 2]
  proc signed(x: float): string = (if x > 0: "+" else: "") & num(x)

  # — PERSISTENCE  (hand-rolled, no JSON dep — fewest lines) ——————————————————
  proc encode(p: Preset): string =
    @[p.id, p.name, $ord(p.kind), num(p.unit), $p.cols,
      num(p.gutter), num(p.marginX), num(p.maxW), num(p.opacity)].join("|")
  proc save() =
    lsSet("snapgrid.v2", (activeId & "\n" & presets.map(encode).join("\n")).cstring)
  proc seedPresets() =
    presets = @[
      Preset(id: "8pt", name: "8-pt baseline", kind: gkBaseline, unit: 8, opacity: 0.10),
      Preset(id: "4pt", name: "4-pt fine", kind: gkBaseline, unit: 4, opacity: 0.07),
      Preset(id: "12col", name: "12-col content", kind: gkColumns, unit: 8,
             cols: 12, gutter: 24, marginX: 32, maxW: 1024, opacity: 0.06)]
    activeId = "8pt"
  proc load() =
    let raw = $lsGet("snapgrid.v2")
    let lines = raw.splitLines()
    if lines.len < 2 or lines[1].len == 0:
      seedPresets(); return
    activeId = lines[0]
    presets = @[]
    for i in 1 ..< lines.len:
      let f = lines[i].split('|')
      if f.len < 9: continue
      presets.add Preset(id: f[0], name: f[1], kind: GridKind(parseInt(f[2])),
        unit: parseFloat(f[3]), cols: parseInt(f[4]), gutter: parseFloat(f[5]),
        marginX: parseFloat(f[6]), maxW: parseFloat(f[7]), opacity: parseFloat(f[8]))
    if presets.len == 0: seedPresets()

  # null-safe attribute read ($ on a null cstring would crash on .length)
  proc attr(el: Element; name: cstring): string =
    let v = el.getAttribute(name)
    if v.isNil: "" else: $v

  # — geometry helpers ———————————————————————————————————————————————————————
  proc rectOf(el: Element): tuple[l, t, w, h: float] =
    let r = el.getBoundingClientRect()
    (float(r.left), float(r.top), float(r.width), float(r.height))

  type Report = object
    px, py, w, h: float
    left, top, width, height, right, bottom: Snap
    aligned: bool
    worst: float

  proc measure(el: Element; p: Preset): Report =
    let (l, t, w, h) = rectOf(el)
    let (bl, bt, bw, _) = rectOf(document.body)
    let x = l - bl
    let y = t - bt
    result.px = l; result.py = t; result.w = w; result.h = h
    result.width = snap(w, p.unit)
    result.height = snap(h, p.unit)
    result.top = snap(y, p.unit)
    result.bottom = snap(y + h, p.unit)
    if p.kind == gkBaseline:
      result.left = snap(x, p.unit)
      result.right = snap(x + w, p.unit)
    else:
      let e = columnEdges(bw, p.maxW, p.marginX, p.gutter, p.cols)
      result.left = snapToLines(x, e.starts)
      result.right = snapToLines(x + w, e.ends)
    result.aligned = result.left.ok and result.top.ok and result.right.ok and
                     result.bottom.ok and result.width.ok and result.height.ok
    for s in [result.left, result.top, result.right, result.bottom,
              result.width, result.height]:
      result.worst = max(result.worst, abs(s.delta))

  # — PAINT  (build SVG/HTML strings, set innerHTML — minimal DOM surface) ——————
  proc gridSvg(p: Preset): string =
    let (bl, bt, bw, _) = rectOf(document.body)   # container origin (client coords)
    let W = vw()
    let H = vh()
    result = "<svg class='sg-grid' width='" & num(W) & "' height='" & num(H) & "'>"
    if p.kind == gkColumns:
      let e = columnEdges(bw, p.maxW, p.marginX, p.gutter, p.cols)
      for i in 0 ..< p.cols:
        result.add "<rect x='" & num(bl + e.starts[i]) & "' y='0' width='" &
          num(e.ends[i] - e.starts[i]) & "' height='" & num(H) &
          "' fill='var(--ink)' fill-opacity='" & num(p.opacity) & "'/>"
      for x in e.starts & e.ends:
        result.add "<line x1='" & num(bl + x) & "' y1='0' x2='" & num(bl + x) &
          "' y2='" & num(H) & "' stroke='var(--ink)' stroke-opacity='.22' stroke-dasharray='2 3'/>"
    else:
      var i = ceil((0 - bt) / p.unit).int                 # first horizontal line in view
      while bt + float(i) * p.unit <= H:
        let yy = bt + float(i) * p.unit
        let op = (if i mod 8 == 0: "0.16" else: "0.07")
        result.add "<line x1='0' y1='" & num(yy) & "' x2='" & num(W) & "' y2='" &
          num(yy) & "' stroke='var(--ink)' stroke-opacity='" & op & "'/>"
        inc i
      i = ceil((0 - bl) / p.unit).int                     # first vertical line in view
      while bl + float(i) * p.unit <= W:
        let xx = bl + float(i) * p.unit
        let op = (if i mod 8 == 0: "0.13" else: "0.05")
        result.add "<line x1='" & num(xx) & "' y1='0' x2='" & num(xx) & "' y2='" &
          num(H) & "' stroke='var(--ink)' stroke-opacity='" & op & "'/>"
        inc i
    result.add "</svg>"

  proc paint() =
    if not visible:
      overlay.innerHTML = "".cstring
      return
    let p = active()
    var html = gridSvg(p)
    if not selected.isNil:
      let r = measure(selected, p)
      let cls = (if r.aligned: "sg-sel" else: "sg-sel off")
      html.add "<div class='" & cls & "' style='left:" & num(r.px) & "px;top:" &
        num(r.py) & "px;width:" & num(r.w) & "px;height:" & num(r.h) & "px'>"
      html.add "<div class='sg-tick" & (if r.left.ok: "" else: " bad") &
        "' style='left:0;top:50%'>" & (if r.left.ok: "L" else: "L " & signed(r.left.delta)) & "</div>"
      html.add "<div class='sg-tick" & (if r.top.ok: "" else: " bad") &
        "' style='left:50%;top:0'>" & (if r.top.ok: "T" else: "T " & signed(r.top.delta)) & "</div>"
      html.add "<div class='sg-tick" & (if r.width.ok: "" else: " bad") &
        "' style='left:50%;top:100%'>" & (if r.width.ok: "W" else: "W " & signed(r.width.delta)) & "</div>"
      html.add "<div class='sg-tick" & (if r.height.ok: "" else: " bad") &
        "' style='left:100%;top:50%'>" & (if r.height.ok: "H" else: "H " & signed(r.height.delta)) & "</div>"
      html.add "</div>"
    overlay.innerHTML = html.cstring
    bar.className = (if visible: "sg-bar on" else: "sg-bar").cstring

  # — TREE (left rail) ———————————————————————————————————————————————————————
  proc verdict(el: Element): string =
    if not visible: return ""
    let r = measure(el, active())
    "<span class='sg-badge " & (if r.aligned: "ok'>○" else: "off'>●") & "</span>"

  proc walk(el: Element; depth: int; sb: var string) =
    if not el.getAttribute("data-sg").isNil: return     # skip our own chrome
    let idx = nodes.len
    nodes.add el
    let tag = ($el.nodeName).toLowerAscii
    let cls = attr(el, "class")
    let comp = attr(el, "data-component")
    var label = "<span class='t-tag'>" & tag & "</span>"
    if cls.len > 0: label.add "<span class='t-cls'>." & cls.split(' ')[0] & "</span>"
    if comp.len > 0: label.add " <span class='t-comp'>‹" & comp & "›</span>"
    var kids: seq[Element]
    for c in el.childNodes:
      if c.nodeType == ElementNode: kids.add cast[Element](c)
    let arrow = (if kids.len > 0: "▾" else: "")
    let sel = (if el == selected: " is-sel" else: "")
    sb.add "<div class='sg-row" & sel & "' data-idx='" & $idx &
      "' style='padding-left:" & $(depth * 12 + 8) & "px'><span class='sg-tg'>" &
      arrow & "</span>" & label & verdict(el) & "</div>"
    for k in kids: walk(k, depth + 1, sb)

  # — INSPECTOR (right rail) —————————————————————————————————————————————————
  proc mathHtml(): string =
    if selected.isNil:
      return "<p class='sg-empty'>Select an element in the tree to see its snap math.</p>"
    let p = active()
    let r = measure(selected, p)
    proc row(label: string; s: Snap): string =
      let c = (if s.ok: "ok" else: "bad")
      let v = (if s.ok: "snapped" else: signed(s.delta) & "px off")
      "<tr class='" & c & "'><td>" & label & "</td><td class='num'>" & num(s.value) &
        "</td><td class='num'>" & num(s.nearest) & "</td><td class='d'>" & v & "</td></tr>"
    let tag = ($selected.nodeName).toLowerAscii
    result = "<div class='sg-mh " & (if r.aligned: "" else: "bad") & "'><code>" & tag &
      "</code><span>" & (if r.aligned: "on grid" else: "worst " & num(r.worst) & "px") & "</span></div>"
    result.add "<table class='sg-mt'><thead><tr><th>field</th><th>value</th><th>nearest</th><th>verdict</th></tr></thead><tbody>"
    result.add row("left", r.left) & row("top", r.top) & row("right", r.right) &
      row("bottom", r.bottom) & row("width", r.width) & row("height", r.height)
    result.add "</tbody></table><p class='sg-note'>" &
      (if p.kind == gkColumns: "left/right snap to <b>column edges</b>; rest to the <b>" & num(p.unit) & "px</b> rhythm."
       else: "all fields snap to the <b>" & num(p.unit) & "px</b> grid.") & "</p>"

  proc renderPanel() =
    var chips = ""
    for p in presets:
      let a = (if p.id == activeId: " is-active" else: "")
      chips.add "<button class='sg-chip" & a & "' data-act='pick:" & p.id &
        "'><span class='sg-sw' style='background:var(--ink);opacity:" & num(0.2 + p.opacity * 4) &
        "'></span>" & p.name & "<span class='sg-ct'>" & $p.kind & "</span></button>"
    panel.innerHTML = ("<div class='sg-tab'>inspector" &
      "<button class='sg-x' data-act='hide:panel' title='hide inspector (i)'>&rsaquo;</button></div>" &
      "<div class='sg-body'>" & chips &
      "<div class='sg-acts'><button class='sg-btn' data-act='add:base'>+ baseline</button>" &
      "<button class='sg-btn' data-act='add:cols'>+ columns</button>" &
      "<button class='sg-btn danger' data-act='del'>delete</button></div>" &
      mathHtml() & "</div>").cstring

  proc renderTree() =
    nodes = @[]
    var sb = ""
    for c in document.body.childNodes:
      if c.nodeType == ElementNode: walk(cast[Element](c), 0, sb)
    side.innerHTML = ("<div class='sg-head'><span>Component tree</span>" &
      "<button class='sg-x' data-act='hide:side' title='hide tree (b)'>&lsaquo;</button></div>" &
      "<div class='sg-scroll'>" & sb & "</div>").cstring

  proc renderBar() =
    bar.innerHTML = ("<span class='sg-dot'></span><span class='sg-st'>" &
      (if visible: "on · " & active().name else: "off") & "</span>" &
      "<span class='sg-kbd'>g</span>grid <span class='sg-kbd'>b</span>tree " &
      "<span class='sg-kbd'>i</span>panel " &
      "<span class='sg-kbd'>[</span><span class='sg-kbd'>]</span>preset" &
      "<button class='sg-eb' data-act='dock' title='edit HTML (e)'>" &
      (if dockOpen: "&#9662; close" else: "&#9652; edit") & "</button>").cstring
    bar.className = (if visible: "sg-bar on" else: "sg-bar").cstring

  proc render() =
    renderTree(); renderPanel(); renderBar(); paint()

  # — actions ————————————————————————————————————————————————————————————————
  # Collapsing a rail does three things in lock-step: slide the rail off-screen
  # (.is-hidden), surface its edge-tab (.show), and flip the matching offset var
  # on <html> (l-off/r-off) so the status bar re-centers in the space that's
  # actually open. State is a plain bool → toggling is fully deterministic.
  proc setSide(open: bool) =
    sideOpen = open
    let h = document.documentElement
    if open: (side.classList.remove("is-hidden"); tabL.classList.remove("show"); h.classList.remove("l-off"))
    else:    (side.classList.add("is-hidden");    tabL.classList.add("show");    h.classList.add("l-off"))
  proc setPanel(open: bool) =
    panelOpen = open
    let h = document.documentElement
    if open: (panel.classList.remove("is-hidden"); tabR.classList.remove("show"); h.classList.remove("r-off"))
    else:    (panel.classList.add("is-hidden");    tabR.classList.add("show");    h.classList.add("r-off"))
  proc selectEl(el: Element) =
    selected = el; render()
  proc cycle(dir: int) =
    var i = 0
    for k in 0 ..< presets.len:
      if presets[k].id == activeId: i = k
    activeId = presets[(i + dir + presets.len) mod presets.len].id
    selected = nil; save(); render()
  proc setVisible(v: bool) =
    visible = v; render()

  # — LIVE EDITOR  (the bottom dock controls the canvas's HTML) ————————————————
  #
  # The "website output" is everything in <body> that isn't our own chrome
  # (data-sg) and isn't a <script>. captureContent serialises that on boot to
  # seed the editor; applyContent splices the editor's HTML back in, leaving the
  # chrome untouched, then re-renders the tree/inspector against the new DOM.
  proc captureContent(): string =
    for c in document.body.childNodes:
      if c.nodeType != ElementNode: continue
      let e = cast[Element](c)
      if not e.getAttribute("data-sg").isNil: continue        # our overlay
      if ($e.nodeName).toLowerAscii == "script": continue     # don't round-trip JS
      result.add $e.outerHTML & "\n"

  proc applyContent(html: cstring) =
    # tear down the current canvas (everything that isn't chrome)…
    var doomed: seq[Node]
    for c in document.body.childNodes:
      let chrome = c.nodeType == ElementNode and
                   not cast[Element](c).getAttribute("data-sg").isNil
      if not chrome: doomed.add c
    for d in doomed: document.body.removeChild(d)
    # …then parse the editor's HTML and splice it in ahead of the chrome.
    let tmp = document.createElement("div")
    tmp.innerHTML = html
    let anchor = document.body.firstChild                      # first chrome node
    var incoming: seq[Node]
    for c in tmp.childNodes: incoming.add c
    for n in incoming:
      if n.nodeType == ElementNode and ($cast[Element](n).nodeName).toLowerAscii == "script":
        continue                                               # scripts stay inert
      document.body.insertBefore(n, anchor)
    selected = nil
    render()

  proc onEdit(e: Event) =
    if not applyTimer.isNil: clearTimeout(applyTimer)          # debounce keystrokes
    applyTimer = setTimeout(proc() = applyContent(cast[TextAreaElement](editor).value), 220)

  proc onEditKey(e: Event) =
    # Tab inserts two spaces instead of leaving the editor — basic editor feel.
    if $cast[KeyboardEvent](e).key != "Tab": return
    e.preventDefault()
    let ta = cast[TextAreaElement](editor)
    let s = ta.selectionStart
    let v = $ta.value
    ta.value = (v[0 ..< s] & "  " & v[s .. ^1]).cstring
    ta.selectionStart = s + 2; ta.selectionEnd = s + 2

  proc setDock(open: bool) =
    dockOpen = open
    let h = document.documentElement
    if open: (dock.classList.remove("is-hidden"); h.classList.add("dock-open"); editor.focus())
    else:    (dock.classList.add("is-hidden");    h.classList.remove("dock-open"))
    renderBar()

  proc addPreset(kind: GridKind) =
    let id = "p" & $presets.len & $kind
    if kind == gkColumns:
      presets.add Preset(id: id, name: "new columns", kind: kind, unit: 8,
        cols: 12, gutter: 24, marginX: 32, maxW: 1024, opacity: 0.06)
    else:
      presets.add Preset(id: id, name: "new baseline", kind: kind, unit: 8, opacity: 0.10)
    activeId = id; save(); render()
  proc delPreset() =
    if presets.len <= 1: return
    presets.keepItIf(it.id != activeId)
    activeId = presets[0].id; save(); render()

  # — events (delegation: one click + one keydown handler) ————————————————————
  proc attrUp(start: Node; name: cstring): Element =
    var n = start
    while not n.isNil:
      if n.nodeType == ElementNode and not cast[Element](n).getAttribute(name).isNil:
        return cast[Element](n)
      n = n.parentNode
    nil

  proc onClick(e: Event) =
    let rowEl = attrUp(e.target, "data-idx")
    if not rowEl.isNil:
      selectEl(nodes[parseInt(attr(rowEl, "data-idx"))]); return
    let actEl = attrUp(e.target, "data-act")
    if actEl.isNil: return
    let a = attr(actEl, "data-act")
    if a.startsWith("pick:"): (activeId = a[5 .. ^1]; selected = nil; save(); render())
    elif a == "add:base": addPreset(gkBaseline)
    elif a == "add:cols": addPreset(gkColumns)
    elif a == "del": delPreset()
    elif a == "hide:side": setSide(false)
    elif a == "show:side": setSide(true)
    elif a == "hide:panel": setPanel(false)
    elif a == "show:panel": setPanel(true)
    elif a == "dock": setDock(not dockOpen)

  proc onKey(e: Event) =
    let t = cast[Element](e.target)
    if not t.isNil and ($t.nodeName in ["INPUT", "TEXTAREA"]): return
    case $cast[KeyboardEvent](e).key
    of "g": setVisible(not visible)
    of "b": setSide(not sideOpen)
    of "i": setPanel(not panelOpen)
    of "e": setDock(not dockOpen)
    of "[": cycle(-1)
    of "]": cycle(1)
    of "Escape": (if visible: setVisible(false))
    else: discard

  # — boot ————————————————————————————————————————————————————————————————————
  proc mkRoot(cls: string): Element =
    result = document.createElement("div")
    result.setAttribute("data-sg", "")
    result.className = cls.cstring
    document.body.appendChild(result)

  proc boot() =
    load()
    let initialHtml = captureContent()        # snapshot the canvas before chrome lands
    side = mkRoot("sg-side")
    panel = mkRoot("sg-panel")
    bar = mkRoot("sg-bar")
    overlay = mkRoot("sg-overlay")
    tabL = mkRoot("sg-tab-l"); tabL.setAttribute("data-act", "show:side");  tabL.innerHTML = "&rsaquo;".cstring
    tabR = mkRoot("sg-tab-r"); tabR.setAttribute("data-act", "show:panel"); tabR.innerHTML = "&lsaquo;".cstring
    dock = mkRoot("sg-dock is-hidden")
    dock.innerHTML = ("<div class='sg-dh'><span>HTML</span>" &
      "<span class='sg-dh-hint'>edits render the canvas live</span>" &
      "<button class='sg-x' data-act='dock' title='close (e)'>&#9662;</button></div>").cstring
    editor = document.createElement("textarea")
    editor.className = "sg-ed"
    editor.setAttribute("spellcheck", "false")
    editor.setAttribute("placeholder", "<section>…</section>  — type HTML here to redraw the page")
    cast[TextAreaElement](editor).value = initialHtml.cstring
    editor.addEventListener("input", onEdit)
    editor.addEventListener("keydown", onEditKey)
    dock.appendChild(editor)
    document.addEventListener("click", onClick)
    document.addEventListener("keydown", onKey)
    window.addEventListener("scroll", proc(e: Event) = paint())
    window.addEventListener("resize", proc(e: Event) = paint())
    render()

  # run after the inspected DOM exists
  window.addEventListener("load", proc(e: Event) = boot())

# ════════════════════════════════════════════════════════════════════════════
#  COMPARTMENT 4 · BACKEND   (only compiled by `nim c`)
# ════════════════════════════════════════════════════════════════════════════
else:
  import std/os
  import mummy, mummy/routers

  # Bundle the frontend INTO the server binary at compile time. `nim js` must
  # have produced app.js first (see nimble `serve` task). One file in → one
  # self-contained binary out, frontend included.
  const appJs = staticRead(currentSourcePath().parentDir / "app.js")

  ## The page being inspected ("momentary visual app"). A couple of elements are
  ## intentionally off-grid (13px pad, 145px height) so the overlay has real
  ## deviations to flag. The <style>/<script> are generated from the shared
  ## tokens + the bundled frontend — the backend ships NO static files.
  const demo = """
  <main class="page" data-component="App">
    <header class="bar" data-component="TopBar">
      <div class="brand">◆ SnapGrid</div>
      <nav><a href="#">Overview</a><a href="#">Components</a><a href="#">Grids</a></nav>
      <button class="cta">New preset</button>
    </header>
    <section class="hero" data-component="Hero">
      <p class="eyebrow">DEV UTILITY · ONE NIM FILE</p>
      <h1>Snap math, made visible.</h1>
      <p class="lede">Press <kbd>g</kbd> for the 8-pt mesh (or a 12-col content grid).
      Pick any element to see how far each edge sits from the grid — quiet when
      snapped, red with the pixel delta when not.</p>
    </section>
    <section class="cards" data-component="CardGrid">
      <article class="card" data-component="Card"><h3>8-pt baseline</h3><p>Every box snaps to multiples of 8.</p></article>
      <article class="card off" data-component="Card"><h3>Off-grid card</h3><p>13px pad, 145px height — watch it flag red.</p></article>
      <article class="card" data-component="Card"><h3>Column grid</h3><p>Cycle presets with [ and ].</p></article>
    </section>
  </main>"""

  ## Demo-app styling. Light + minimal to match the tool's language.
  const demoCss = """
  body{margin:0;background:#fbfbfc;color:#14161a;font-family:ui-sans-serif,system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;-webkit-font-smoothing:antialiased}
  .page{max-width:1024px;margin:0 auto;padding:0 32px}
  .bar{display:flex;align-items:center;gap:24px;height:64px;border-bottom:1px solid #ebedf0}
  .brand{font-weight:700}.bar nav{display:flex;gap:24px;margin-left:8px}
  .bar a{color:#5c626b;text-decoration:none;font-size:14px}
  .cta{margin-left:auto;height:40px;padding:0 16px;border:0;border-radius:8px;background:#14161a;color:#fff;font-weight:600;cursor:pointer}
  .hero{padding:64px 0 48px}.eyebrow{letter-spacing:.2em;color:#9aa1ab;font-size:11px;margin:0 0 8px}
  .hero h1{font-size:48px;line-height:56px;margin:0 0 16px;letter-spacing:-.02em}
  .lede{max-width:560px;color:#5c626b;font-size:16px;line-height:24px;margin:0}
  .cards{display:grid;grid-template-columns:repeat(3,1fr);gap:24px;padding-bottom:64px}
  .card{background:#fff;border:1px solid #ebedf0;border-radius:16px;padding:24px;min-height:160px}
  .card h3{margin:0 0 8px;font-size:18px}.card p{margin:0;color:#5c626b;font-size:14px;line-height:20px}
  .card.off{padding:13px;min-height:145px}
  kbd{font-family:ui-monospace,monospace;background:#eef0f3;border:1px solid #e2e5e9;border-radius:4px;padding:1px 5px;font-size:.85em}
  """

  proc page(): string =
    "<!doctype html><html lang=en><head><meta charset=utf-8>" &
    "<meta name=viewport content='width=device-width,initial-scale=1'>" &
    "<title>SnapGrid · Mummy + Nim</title><style>" & demoCss & styles &
    "</style></head><body>" & demo & "<script>" & appJs & "</script></body></html>"

  proc serve(request: Request) {.gcsafe.} =
    var headers: HttpHeaders
    headers["Content-Type"] = "text/html; charset=utf-8"
    headers["Cache-Control"] = "no-store"
    request.respond(200, headers, page())

  # Prove the SHARED math runs server-side too — identical code, native target.
  block selfTest:
    doAssert snap(16, 8).ok                      # on grid
    doAssert not snap(13, 8).ok                  # the off-grid card's pad
    echo "math self-test ok · snap(13,8).delta = ", snap(13, 8).delta, "px"

  var router: Router
  router.get("/", serve)
  router.get("/**", serve)                       # SPA: everything → the one page
  echo "SnapGrid → http://localhost:8080  (frontend bundled: ", appJs.len, " bytes)"
  newServer(router.toHandler()).serve(Port(8080))
