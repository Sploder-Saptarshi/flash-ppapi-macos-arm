# run the patched host directly with tracing to see crashes
H="work/plug/Flash.plugin/Contents/Resources/host/Flash Player.app/Contents/MacOS"
ls -la "$H" | head
rm -f /tmp/eishm; ( FLASH_TRACE=1 FLASH_CORE="$PWD/$H/core.bundle" FLASH_SHM=/tmp/eishm perl -e 'alarm 8; exec @ARGV' "$H/Flash Player" "$PWD/work/ei.swf" > $OUT/host.log 2>&1; echo "exit=$?" >> $OUT/host.log )
tail -30 $OUT/host.log
otool -l "$H/core.bundle" | grep -A8 "segname __DATA$" | head -12
ls -t ~/Library/Logs/DiagnosticReports 2>/dev/null | head -3
