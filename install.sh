#!/bin/sh
# Installe Relais dans /Applications à partir de la dernière version publiée sur GitHub, puis l'ouvre.
#   curl -fsSL https://raw.githubusercontent.com/ncoprod/relais-kpmg/main/install.sh | sh
set -eu
URL=https://github.com/ncoprod/relais-kpmg/releases/latest/download/Relais.zip
major=$(sw_vers -productVersion | cut -d. -f1)
if [ "$major" -lt 26 ]; then
  echo "Relais demande macOS 26 (Tahoe) ou plus récent ; ce Mac a macOS $(sw_vers -productVersion)." >&2
  exit 1
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
echo "Téléchargement de Relais…"
curl -fsSL "$URL" -o "$tmp/Relais.zip"
ditto -x -k "$tmp/Relais.zip" "$tmp/app"
[ -d "$tmp/app/Relais.app" ] || { echo "Archive inattendue." >&2; exit 1; }
if [ -d /Applications/Relais.app ]; then
  osascript -e 'quit app id "com.relais.mac"' >/dev/null 2>&1 || true
  rm -rf /Applications/Relais.app
fi
ditto "$tmp/app/Relais.app" /Applications/Relais.app
echo "Relais est installé dans Applications."
open /Applications/Relais.app
