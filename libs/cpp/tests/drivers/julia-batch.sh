#!/bin/sh
# Julia batch driver for crosscheck.py: runs libs/julia/bin/emt.jl in the official julia image.
exec docker run --rm -i -u "$(id -u):$(id -g)" -e HOME=/tmp -e JULIA_DEPOT_PATH=/tmp/depot: -v "$(cd "$(dirname "$0")/../../../.." && pwd)":/w:ro -w /tmp julia:1 julia --startup-file=no --project=/w/libs/julia /w/libs/julia/bin/emt.jl batch
