#!/bin/sh
# Batch-protocol driver for the PowerShell module in os/windows (see PROTOCOL.md), run in the
# official PowerShell image with the repository mounted read-only.
set -eu
root=$(cd "$(dirname "$0")/../../../.." && pwd)
exec docker run --rm -i --name "emt-cc-pwsh-$$" -u "$(id -u):$(id -g)" -e HOME=/tmp \
    -e POWERSHELL_TELEMETRY_OPTOUT=1 -v "$root":/w:ro -w /w mcr.microsoft.com/powershell:latest \
    pwsh -NoLogo -NoProfile -NonInteractive -File libs/cpp/tests/drivers/powershell-batch.ps1 \
    -ModulePath /w/os/windows/EarthMetricTime/EarthMetricTime.psd1
