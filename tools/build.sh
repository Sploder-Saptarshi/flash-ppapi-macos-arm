#!/usr/bin/env bash
# Build dist/Flash.plugin (native arm64 PPAPI Flash for Electron) on an Apple Silicon Mac.
# Needs: Xcode command line tools (clang, codesign), python3, curl, unzip, shasum. Everything else is downloaded.
set -euo pipefail
cd "$(dirname "$0")/.."
[ "$(uname -sm)" = "Darwin arm64" ] || { echo "run this on an Apple Silicon Mac" >&2; exit 1; }
tools/fetch.sh work                                   # standalone player (sha256-checked) -> work/sa
[ -x work/venv/bin/python ] || { python3 -m venv work/venv; work/venv/bin/pip install -q lief; }
P=dist/Flash.plugin; rm -rf "$P"; mkdir -p "$P/Contents/MacOS" "$P/Contents/Resources/host"
cp -R "work/sa/Flash Player.app" "$P/Contents/Resources/host/"; xattr -cr "$P"
H="$P/Contents/Resources/host/Flash Player.app/Contents/MacOS"; chmod +x "$H/Flash Player"
clang -arch arm64 -Ithird_party/ppapi -bundle -o "$P/Contents/MacOS/FlashShim" plugin/shim.c
clang -arch arm64 -fobjc-arc -w -framework Cocoa -framework OpenGL -o "$H/Flash Player" host/host.m
work/venv/bin/python tools/macho_to_bundle.py "work/sa/Flash Player.app/Contents/MacOS/Flash Player" "$H/core.bundle"
codesign --force -s - "$H/core.bundle"
clang -O2 -o "$P/Contents/Resources/flash-broker" broker/broker.c -lpthread
cat > "$P/Contents/Info.plist" <<'X'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>FlashShim</string><key>CFBundleIdentifier</key><string>unofficial.flash.arm64</string>
<key>CFBundlePackageType</key><string>BNDL</string><key>CFBundleName</key><string>Flash</string><key>CFBundleVersion</key><string>1</string></dict></plist>
X
codesign --force --deep -s - "$P"
mkdir -p dist/electron && cp electron/flash-broker.js electron/flash-cookies.js dist/electron/
echo "built $P"
