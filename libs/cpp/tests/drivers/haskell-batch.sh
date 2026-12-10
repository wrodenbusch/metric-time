#!/bin/sh
# Haskell batch driver for crosscheck.py: runs the emt executable built by
#   cabal build --offline all && cp "$(cabal list-bin --offline emt)" build/emt
# (in libs/haskell, inside the official haskell image) in that same image.
exec docker run --rm -i -u "$(id -u):$(id -g)" -e LANG=C.UTF-8 -v "$(cd "$(dirname "$0")/../../../.." && pwd)":/w:ro -w /w/libs/haskell haskell:9-slim ./build/emt batch
