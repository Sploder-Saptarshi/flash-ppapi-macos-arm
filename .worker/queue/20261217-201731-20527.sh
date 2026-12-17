# Delivered-fps under Chromium flag variants (plugin mode 1)
for f in "" "disable-gpu-vsync disable-frame-rate-limit" "disable-gpu-vsync disable-frame-rate-limit disable-gpu-compositing"; do
 echo "== EL_FLAGS=--$f"; EL_FLAGS="$(for x in $f; do printf -- '--%s ' $x; done)" SHIM_MODE=1 bash tests/electron_shim.sh 2>&1 | grep -E "FPS" | tail -3; done
