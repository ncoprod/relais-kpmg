#!/bin/sh
# Builds build/Relais.app from the Swift package (Apple silicon and Intel). Needs macOS 26 and Xcode 26.
set -eu
cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"
APP=build/Relais.app

swift build -c release --arch arm64 --arch x86_64 -Xswiftc -file-prefix-map -Xswiftc "$PWD=."
rm -rf "$APP" && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Relais" "$APP/Contents/MacOS/Relais"
cp Resources/countries.json "$APP/Contents/Resources/"
# Brand: logo SVGs, the three OFL font families (loaded through ATSApplicationFontsPath), app icon
cp -R Resources/Brand Resources/Fonts "$APP/Contents/Resources/"
iconutil -c icns Resources/Relais.iconset -o "$APP/Contents/Resources/Relais.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Relais</string>
  <key>CFBundleDisplayName</key><string>Relais</string>
  <key>CFBundleIdentifier</key><string>com.relais.mac</string>
  <key>CFBundleExecutable</key><string>Relais</string>
  <key>CFBundleIconFile</key><string>Relais</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>ATSApplicationFontsPath</key><string>Fonts</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.business</string>
  <key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
PLIST

codesign --force --sign - "$APP"   # ad-hoc signature (no Apple Developer ID: see the README)
echo "Built $APP"
