#!/bin/zsh
# Compila a Beira em release e monta build/Beira.app (assinatura ad-hoc).
set -euo pipefail
cd "${0:A:h}"
swift build -c release --arch arm64 --arch x86_64
BIN=$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Beira
APP=build/Beira.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Beira"
strip -x "$APP/Contents/MacOS/Beira"
cp Resources/Info.plist "$APP/Contents/Info.plist"
[[ -f Resources/AppIcon.icns ]] || swift scripts/make-icon.swift Resources
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - --options runtime --entitlements Resources/Beira.entitlements "$APP"
echo "Pronto: $PWD/$APP ($(du -sh "$APP" | cut -f1))"
