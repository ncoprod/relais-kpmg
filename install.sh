#!/bin/sh
# Installs Relais into /Applications from the latest release published on GitHub, then opens it.
#   curl -fsSL https://raw.githubusercontent.com/ncoprod/relais-kpmg/main/install.sh | sh
set -eu
URL=https://github.com/ncoprod/relais-kpmg/releases/latest/download/Relais.zip
major=$(sw_vers -productVersion | cut -d. -f1)
if [ "$major" -lt 26 ]; then
  echo "Relais needs macOS 26 (Tahoe) or later; this Mac has macOS $(sw_vers -productVersion)." >&2
  exit 1
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
echo "Downloading Relais…"
curl -fsSL "$URL" -o "$tmp/Relais.zip"
ditto -x -k "$tmp/Relais.zip" "$tmp/app"
[ -d "$tmp/app/Relais.app" ] || { echo "Unexpected archive." >&2; exit 1; }
if [ -d /Applications/Relais.app ]; then
  osascript -e 'quit app id "com.relais.mac"' >/dev/null 2>&1 || true
  rm -rf /Applications/Relais.app
fi
ditto "$tmp/app/Relais.app" /Applications/Relais.app
echo "Relais is installed in Applications."
open /Applications/Relais.app
