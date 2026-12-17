brew search ffdec 2>&1 | head; brew install --cask jpexs-ffdec 2>&1 | tail -3 || true
which ffdec ffdec-cli 2>&1; ls /Applications | grep -i ffdec; ls /opt/homebrew/bin | grep -i ffdec
mkdir -p ~/sw && cd ~/sw
curl -sL 'https://www.sploder.net/swf/contest.swf?g=1645' -o contest.swf; ls -l contest.swf
FF=$(ls /Applications/FFDec*.app/Contents/Resources/ffdec.sh /opt/homebrew/bin/ffdec 2>/dev/null | head -1); echo FF=$FF
for f in contest.swf; do "$FF" -export script out_$f $f 2>&1 | tail -3; grep -rl "ExternalInterface" out_$f | head; done
