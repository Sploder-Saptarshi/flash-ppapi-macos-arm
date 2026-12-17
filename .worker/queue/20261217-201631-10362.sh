# A/B delivered fps: SHIM_MODE=0 (new image + ReplaceContents) vs 1 (reused image + PaintImageData)
for m in 0 1; do echo "== SHIM_MODE=$m"; SHIM_MODE=$m bash tests/electron_shim.sh 2>&1 | grep -E "FPS" | tail -4; done
