#!/bin/sh
# R batch driver for crosscheck.py (needs a local image emt-r-dev:local = r-base + r-cran-jsonlite, r-cran-bit64, r-cran-roxygen2):
# installs the package to a scratch library in the container, then answers stdin.
exec docker run --rm -i -u "$(id -u):$(id -g)" -e HOME=/tmp -e R_LIBS_USER=/tmp/rlib -e LANG=C.UTF-8 -v "$(cd "$(dirname "$0")/../../../.." && pwd)":/w:ro -w /tmp emt-r-dev:local sh -c 'mkdir -p /tmp/rlib && R CMD INSTALL --library=/tmp/rlib /w/libs/r >/dev/null 2>&1 && Rscript /w/libs/r/inst/bin/emt-batch.R'
