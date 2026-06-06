# Package

version     = "0.2.0"
author      = "senik"
description = "SnapGrid — one Nim file: macro-themed CSS, shared snap-math, JS frontend + Mummy backend"
license     = "MIT"
bin         = @["app"]

# Dependencies

requires "nim >= 2.0.0"
requires "mummy >= 0.4.0"

# --- Tasks: one source file, two compile passes ---------------------------
#
#   nimble serve   → THE one command. Frees port 8080, builds both, runs.
#   nimble web     → frontend only (app.js).
#   nimble stop    → kill a stale ./server holding port 8080.

task web, "Compile the frontend compartment to app.js (nim js)":
  exec "nim js -d:release --hints:off -o:app.js app.nim"

task stop, "Kill a stale ./server still holding port 8080":
  exec "lsof -ti tcp:8080 | xargs kill 2>/dev/null || true"

task serve, "Free port 8080, build frontend + backend, then run (the dev server)":
  exec "lsof -ti tcp:8080 | xargs kill 2>/dev/null || true"  # reclaim a stale port
  exec "nim js -d:release --hints:off -o:app.js app.nim"     # frontend → app.js
  exec "nim c  -d:release --hints:off -r -o:server app.nim"  # backend bundles app.js, serves :8080
