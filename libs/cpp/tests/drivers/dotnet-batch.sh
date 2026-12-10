#!/bin/sh
# Batch-protocol driver for libs/dotnet (see PROTOCOL.md): builds dotnet-batch/ against the library
# source in the official .NET 8 SDK image (output in $EMT_DOTNET_OUT, default /tmp/emt-cc-dotnet),
# then answers stdin in one process. The repository is mounted read-only.
set -eu
root=$(cd "$(dirname "$0")/../../../.." && pwd)
out=${EMT_DOTNET_OUT:-/tmp/emt-cc-dotnet}
mkdir -p "$out"
exec docker run --rm -i --name "emt-cc-dotnet-$$" -u "$(id -u):$(id -g)" -e HOME=/out/home \
    -e DOTNET_CLI_TELEMETRY_OPTOUT=1 -e DOTNET_NOLOGO=1 \
    -v "$root":/w:ro -v "$out":/out -w /w mcr.microsoft.com/dotnet/sdk:8.0 sh -c '
      v=$(dotnet --version) && mkdir -p "$HOME/.dotnet" "$HOME/.local/share/NuGet/Migrations" &&
      touch "$HOME/.dotnet/$v.dotnetFirstUseSentinel" "$HOME/.dotnet/$v.toolpath.sentinel" \
            "$HOME/.dotnet/$v.aspNetCertificateSentinel" "$HOME/.local/share/NuGet/Migrations/1" &&
      dotnet build libs/cpp/tests/drivers/dotnet-batch -c Release -v q -nologo --artifacts-path /out/a >/out/build.log 2>&1 ||
        { cat /out/build.log >&2; exit 1; }
      exec dotnet /out/a/bin/dotnet-batch/release/dotnet-batch.dll'
