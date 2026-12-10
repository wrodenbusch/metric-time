#!/usr/bin/env bash
# Package smoke test: `dotnet pack`, then install the built .nupkg files from a local folder into
# fresh projects OUTSIDE the repository tree (under /tmp in a throwaway SDK container) and run them.
#   libs/dotnet/tests/package-smoke/run.sh
# Nothing is published; the container is removed afterwards; bin/ and obj/ are chowned back.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../../.." && pwd)"
docker run --rm --name "emt-nuget-smoke-$$-$RANDOM" -v "$root":/w -w /w/libs/dotnet \
    mcr.microsoft.com/dotnet/sdk:8.0 sh -c "sh /w/libs/dotnet/tests/package-smoke/inside.sh; rc=\$?; chown -R $(id -u):$(id -g) /w/libs/dotnet; exit \$rc"
