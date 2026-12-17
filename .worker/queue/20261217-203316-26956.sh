# Electron with the Chromium sandbox ENABLED (no --no-sandbox): does the plugin still spawn the host and render?
SANDBOX=1 bash tests/electron_shim.sh 2>&1 | grep -v "^FPS" | tail -14; grep -c "FPS" /tmp/shim.log
