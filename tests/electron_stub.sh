# Build arm64 stub PPAPI bundle and load it in Electron 11.5.0 (arm64).
set -x
mkdir -p work/stub/Stub.plugin/Contents/MacOS
clang -arch arm64 -bundle -o work/stub/Stub.plugin/Contents/MacOS/Stub tests/stub/ppapi_stub.c
cat > work/stub/Stub.plugin/Contents/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Stub</string><key>CFBundleIdentifier</key><string>test.ppapi.stub</string>
<key>CFBundlePackageType</key><string>BNDL</string><key>CFBundleName</key><string>Stub</string><key>CFBundleVersion</key><string>1</string></dict></plist>
P
codesign --force -s - work/stub/Stub.plugin
file work/stub/Stub.plugin/Contents/MacOS/Stub
[ -d work/el/node_modules/electron ] || { mkdir -p work/el && cp tests/electron/package.json tests/electron/main.js work/el/ && (cd work/el && npm install --no-audit --no-fund 2>&1 | tail -3); }
cp tests/electron/main.js work/el/main.js
rm -f /tmp/ppapi_stub.log
cd work/el && PLUGIN="$OLDPWD/work/stub/Stub.plugin" STUB_LOG=/tmp/ppapi_stub.log ELECTRON_ENABLE_LOGGING=1 ./node_modules/.bin/electron . 2>&1 | grep -v -E "^\[[0-9:/.]+ ?[A-Z]*:" | head -40
echo "--- stub log"; cat /tmp/ppapi_stub.log 2>&1 || echo "(no log: plugin never loaded)"
