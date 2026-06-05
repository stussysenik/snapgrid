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

task web, "Compile the frontend compartment to app.js (nim js)":
  exec "nim js -d:release --hints:off -o:app.js app.nim"

task serve, "Build frontend, then build+run the backend (bundles app.js)":
  exec "nim js -d:release --hints:off -o:app.js app.nim"
  exec "nim c -d:release --hints:off -r -o:server app.nim"
