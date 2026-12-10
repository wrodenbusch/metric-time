#!/bin/sh
# Runs a dotnet command for this directory inside the official .NET 8 SDK image, unprivileged,
# with the repository mounted read-only and build output kept outside the tree.
#
#   ./dotnet-in-docker.sh test          run EmtCoreTest against vectors/vectors.json
#   ./dotnet-in-docker.sh tray          build EmtTray.exe (WinForms, cross-targeted from Linux)
#   ./dotnet-in-docker.sh <dotnet args> anything else, run from the repository root
#
# Output goes to $EMT_WIN_OUT (default /tmp/emt-win-build).
set -eu
root=$(cd "$(dirname "$0")/../.." && pwd)
out=${EMT_WIN_OUT:-/tmp/emt-win-build}
mkdir -p "$out"
case "${1:-test}" in
  test) cmd='dotnet build os/windows/EmtCoreTest -v q --artifacts-path /out/coretest &&
             dotnet /out/coretest/bin/EmtCoreTest/debug/EmtCoreTest.dll vectors/vectors.json' ;;
  tray) cmd='dotnet publish os/windows/EmtTray -c Release -r win-x64 --self-contained false --artifacts-path /out/tray' ;;
  *)    cmd='dotnet "$@"' ;;
esac
# The first-run and NuGet-migration sentinels are created by hand: run as an arbitrary uid, the SDK
# otherwise dies creating a named mutex ("NuGet-Migrations") before doing any work.
exec docker run --rm -u "$(id -u):$(id -g)" -e HOME=/out/home \
    -e DOTNET_CLI_TELEMETRY_OPTOUT=1 -e DOTNET_NOLOGO=1 \
    -v "$root":/w:ro -v "$out":/out -w /w mcr.microsoft.com/dotnet/sdk:8.0 sh -c '
      v=$(dotnet --version) && mkdir -p "$HOME/.dotnet" &&
      mkdir -p "$HOME/.local/share/NuGet/Migrations" &&
      touch "$HOME/.dotnet/$v.dotnetFirstUseSentinel" "$HOME/.dotnet/$v.toolpath.sentinel" \
            "$HOME/.dotnet/$v.aspNetCertificateSentinel" "$HOME/.local/share/NuGet/Migrations/1" &&
      '"$cmd" sh "$@"
