# Baseline: the original x86_64 Pepper Flash (shockpkg ppapi 32.0.0.465) in x86_64 Electron 11.5.0 under Rosetta (TEST ONLY, not part of the product),
# vs. our arm64 plugin in arm64 Electron, same page: Flash timeline rate (getCount) + page rAF rate + screenshot.
(softwareupdate --install-rosetta --agree-to-license 2>&1 | tail -2); arch -x86_64 /usr/bin/true && echo rosetta-ok
mkdir -p work/x86 && cd work/x86
[ -f ../ppapi_465.dmg ] || curl -fsSL --retry 3 -o ../ppapi_465.dmg "https://archive.org/download/flash-player-32.0.0.465-20241223/849b0c86e194830b3fd24d96855ebbc864907a936ef6870c2be9afacd5dc9581/install_flash_player_osx_ppapi.dmg"
echo "849b0c86e194830b3fd24d96855ebbc864907a936ef6870c2be9afacd5dc9581  ../ppapi_465.dmg" | shasum -a 256 -c -
hdiutil detach -force /tmp/ppdmg2 2>/dev/null; hdiutil detach -force /tmp/ppdmg3 2>/dev/null; rm -rf pkgx work/x86/pkgx; hdiutil attach ../ppapi_465.dmg -mountpoint /tmp/ppdmg3 -nobrowse -quiet 2>/dev/null
find /tmp/ppdmg3 -maxdepth 5 | head -30
PK=$(find /tmp/ppdmg3 -name "*.pkg" | head -1); echo "pkg=$PK"
pkgutil --expand-full "$PK" pkgx 2>&1 | tail -2; find pkgx -iname "*Pepper*" | head
L=$(find pkgx /tmp/ppdmg3 -name "PepperFlashPlayer.plugin.lzma" | head -1); echo "lzma=$L"
python3 ../../tools/extract_ppapi.py "$L" pp.macho; python3 - <<'PY'
import struct
d=open('pp.macho','rb').read(); ncmds=struct.unpack_from('<I',d,16)[0]; off=32; end=0
for _ in range(ncmds):
    c,sz=struct.unpack_from('<II',d,off)
    if c==0x19: fo,fs=struct.unpack_from('<QQ',d,off+40); end=max(end,fo+fs)
    off+=sz
print('mach-o end',end,'of',len(d)); open('pp.macho','wb').write(d[:end])
PY
file pp.macho
P=$PWD/PepperFlashPlayer.plugin; mkdir -p $P/Contents/MacOS; cp pp.macho $P/Contents/MacOS/PepperFlashPlayer; chmod +x $P/Contents/MacOS/PepperFlashPlayer
cat > $P/Contents/Info.plist <<'X'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>PepperFlashPlayer</string><key>CFBundleIdentifier</key><string>com.adobe.PepperFlashPlayer</string>
<key>CFBundlePackageType</key><string>BNDL</string><key>CFBundleName</key><string>Pepper Flash</string><key>CFBundleVersion</key><string>34.0.0.388</string></dict></plist>
X
codesign --force --deep -s - $P 2>&1 | tail -1
mkdir -p el && cp ../../tests/electron/package.json ../../tests/electron/main.js el/ && cd el
npm_config_arch=x64 npm_config_platform=darwin npm install --no-audit --no-fund 2>&1 | tail -2
file node_modules/electron/dist/Electron.app/Contents/MacOS/Electron
cd ../../..
cp tests/swf/fps4.swf work/fps3.swf
cat > work/fps.html <<X
<html><body style='margin:0'><script>
console.log('PLUGINS='+Array.from(navigator.plugins).map(function(p){return p.name+':'+p.description}).join('|')); var raf=0; (function f(){raf++; requestAnimationFrame(f);})();
function go(){ var e=document.querySelector('embed'), c0, r0, t0;
  try { c0=e.getCount(); } catch(x){ console.log('retry '+x); return setTimeout(go,1000); }
  r0=raf; t0=performance.now();
  setTimeout(function(){ var c1=e.getCount(), r1=raf, dt=(performance.now()-t0)/1000;
    console.log('FPS flash='+((c1-c0)/dt).toFixed(1)+' pageRAF='+((r1-r0)/dt).toFixed(1)); }, 5000); }
setTimeout(go, 4000);
</script><embed type='application/x-shockwave-flash' src='file://$PWD/work/fps3.swf' width=400 height=300></body></html>
X
cp work/fps.html work/x86/el/fps.html; cp work/fps.html work/el/fps.html
pkill -f Electron; pkill -f "Flash Player.app"; pkill -f 'http.server 8123'; (cd work && nohup python3 -m http.server 8123 --bind 127.0.0.1 >$OUT/http.log 2>&1 &); sleep 1; cp work/fps.html work/fps_http.html; sed -i '' "s#file://$PWD/work/fps3.swf#http://127.0.0.1:8123/fps3.swf#" work/fps_http.html
echo "== x86 Pepper under Rosetta (clock set to 2020-12-20 to dodge the EOL kill switch)"
sudo systemsetup -setusingnetworktime off 2>&1 | tail -1; sudo date 122012002020.00; date
(cd work/x86/el && arch -x86_64 env EL_FLAGS="--enable-logging=stderr --v=1 --disable-gpu --disable-gpu-compositing --in-process-gpu" FLASH_VER=32.0.0.465 ELECTRON_ENABLE_LOGGING=1 PAGE="http://127.0.0.1:8123/fps_http.html" PLUGIN="$OLDPWD/work/x86/PepperFlashPlayer.plugin" WAIT_MS=45000 ./node_modules/.bin/electron . > $OUT/x86.log 2>&1 &)
(sudo fs_usage -w -f filesys,network > work/fsu.txt 2>&1 &); sleep 10; : > $OUT/http.mark; ps aux | grep -i "[E]lectron" | cut -c1-200 | head -12 > $OUT/x86.ps; sleep 4; screencapture -x $OUT/x86.png; sleep 25; sudo pkill fs_usage; sleep 1; cp work/fsu.txt $OUT/fsu_all.txt 2>/dev/null; wc -l work/fsu.txt; grep -ai 'macromedia\|adobe\|flash\|mms\|connect\|getaddrinfo\|\.cfg\|license' work/fsu.txt | grep -av 'Electron Framework' | cut -c1-200 | head -150 > $OUT/fsu_f.txt; grep -a 'fps=' $OUT/http.log | cut -c1-120 > $OUT/x86.fps; cat $OUT/x86.ps; arch -x86_64 file work/x86/PepperFlashPlayer.plugin/Contents/MacOS/PepperFlashPlayer; codesign -dv work/x86/PepperFlashPlayer.plugin 2>&1 | head -5; otool -L work/x86/PepperFlashPlayer.plugin/Contents/MacOS/PepperFlashPlayer | head -12; grep -a -i "PLUGINS\|FPS\|arch\|rror\|ppapi\|plugin\|pepper\|flash" $OUT/x86.log | cut -c1-240 | head -40; ls -t ~/Library/Logs/DiagnosticReports | head -3; for f in $(ls -t ~/Library/Logs/DiagnosticReports/* | head -1); do head -30 "$f"; done
mkdir -p $OUT/crash; cp ~/Library/Logs/DiagnosticReports/*Electron* ~/Library/Logs/DiagnosticReports/*Pepper* $OUT/crash/ 2>/dev/null; ls ~/Library/Logs/DiagnosticReports > $OUT/crash/list.txt 2>&1
pkill -f Electron; sleep 2
sudo log show --start "2020-12-20 11:59:00" --end "2020-12-20 12:03:00" --style compact --predicate 'process == "kernel" OR process == "amfid" OR process == "taskgated" OR process CONTAINS "Electron" OR process == "ReportCrash" OR process == "syspolicyd" OR eventMessage CONTAINS[c] "Pepper"' 2>&1 | grep -av "^Filtering" | head -300 | cut -c1-300 > $OUT/oslog.txt
sudo systemsetup -setusingnetworktime on 2>&1 | tail -1; sudo sntp -sS time.apple.com 2>&1 | tail -1; date
: > $OUT/http.log
echo "== our arm64"
BUILD_ONLY=1 bash tests/electron_shim.sh > $OUT/build.log 2>&1
(cd work/el && PAGE="http://127.0.0.1:8123/fps_http.html" PLUGIN="$OLDPWD/work/plug/Flash.plugin" WAIT_MS=14000 FLASH_TRACE=1 ./node_modules/.bin/electron . > $OUT/arm.log 2>&1 &)
sleep 8; screencapture -x $OUT/arm.png; sleep 8; grep -a "FPS\|arch\|rror" $OUT/arm.log | grep -av "\[shim\] FPS" | head

sleep 2; grep -a 'fps=' $OUT/http.log | cut -c1-120 > $OUT/arm.fps; echo X86FPS; cat $OUT/x86.fps; echo ARMFPS; cat $OUT/arm.fps
