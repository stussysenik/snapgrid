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

## Run the dev server

One command. It frees port 8080, builds both compartments, and runs:

```bash
nimble serve
```

Then open **http://localhost:8080**. Stop it with `Ctrl-C`.

When it's up you'll see:

```
math self-test ok · snap(13,8).delta = -3.0px
SnapGrid → http://localhost:8080  (frontend bundled: 160498 bytes)
```

### Commands

| Command        | What it does                                                       |
|----------------|-------------------------------------------------------------------|
| `nimble serve` | **The dev server.** Frees the port, builds frontend + backend, runs. |
| `nimble web`   | Rebuild the frontend only (`app.js`).                              |
| `nimble stop`  | Kill a stale `./server` that's still holding port 8080.           |

### Troubleshooting

- **`Address already in use`** — a previous `./server` is still running. `nimble serve`
  now frees the port automatically; if you ran the binary by hand, use `nimble stop` first.
- **Need a different port** — `PORT=3000 ./server` (after building once with `nimble serve`).

### By hand (the two passes behind `nimble serve`)

```bash
nim js -d:release -o:app.js app.nim    # frontend compartment → app.js
nim c  -d:release -r      app.nim      # backend bundles app.js, serves :8080
```

## Keys

`g` overlay · `b` tree · `[` `]` cycle preset · click a tree node to inspect.
Presets are CRUD’d in `localStorage` (`snapgrid.v2`).
