# SnapGrid — one Nim file

A DOM snap-grid dev overlay. Press `g` for an 8-pt mesh (or a 12-col content
grid), pick any element, and see how far each edge sits from the grid — quiet
when snapped, **red with the pixel delta** when not. Light, minimal, monochrome:
two rails frame the canvas (left = component tree, right = inspector) and the
only color is the **binary verdict**.

Everything lives in **`app.nim`**, compiled two ways from the same source.

## Why one file

`app.nim` is split into four compartments that stay decoupled via Nim's
compile-time features:

| Compartment | Mechanism | Runs where |
|-------------|-----------|------------|
| **Theme** | `defTheme` macro → generates CSS `:root` vars **and** Nim consts | both |
| **Math** | pure `func`s (`snap`, `snapToLines`, `columnEdges`) | **server *and* browser** |
| **Frontend** | `when defined(js):` → DOM/overlay/tree | `nim js` → `app.js` |
| **Backend** | `else:` → Mummy server, `staticRead`s `app.js` into its binary | `nim c` |

The same compiler symbol `js` is set only by the JS backend, so each `when`
branch compiles into exactly one target. The Theme + Math sit outside both
branches, so they compile into **both** — the snap math literally runs on the
server (a startup `doAssert` self-test) and in the browser (every repaint).

## Build & run

```bash
nimble serve          # = nim js → app.js, then nim c -r → ./server
# open http://localhost:8080
```

Or by hand:

```bash
nim js -d:release -o:app.js app.nim    # frontend compartment
nim c  -d:release -r      app.nim      # backend (bundles app.js, serves :8080)
```

## Keys

`g` overlay · `b` tree · `[` `]` cycle preset · click a tree node to inspect.
Presets are CRUD’d in `localStorage` (`snapgrid.v2`).
