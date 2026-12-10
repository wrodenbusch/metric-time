#!/bin/sh
# Runs the PowerShell tests on any machine with docker. The repository is mounted read-only.
set -eu
root=$(cd "$(dirname "$0")/../../.." && pwd)
exec docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$root":/w:ro -w /w \
    mcr.microsoft.com/powershell:latest \
    pwsh -NoLogo -NoProfile -File os/windows/tests/Invoke-Tests.ps1
