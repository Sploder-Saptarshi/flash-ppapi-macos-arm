mkdir -p ~/ffdec ~/sw && cd ~/ffdec
if [ ! -e ffdec.jar ]; then
u=$(curl -sL https://api.github.com/repos/jindrapetrik/jpexs-decompiler/releases/latest | python3 -c "import sys,json;print([a['browser_download_url'] for a in json.load(sys.stdin)['assets'] if a['name'].endswith('.zip') and 'ffdec_' in a['name'] and 'nightly' not in a['name']][0])")
echo $u; curl -sL "$u" -o ffdec.zip && unzip -qo ffdec.zip; fi
ls; J=$(ls /opt/homebrew/opt/openjdk*/bin/java /opt/homebrew/Cellar/ghidra/*/libexec/../../../../opt/openjdk/bin/java 2>/dev/null|head -1); [ -z "$J" ] && J=$(command -v java); echo JAVA=$J; $J -version 2>&1 | head -1
cd ~/sw
curl -sL 'https://www.sploder.net/swf/contest.swf?g=1645' -o contest.swf
curl -sL 'https://www.sploder.net/make/ppg.php' | grep -io 'src=[^ >]*\.swf[^ >]*' | head
timeout 300 $J -jar ~/ffdec/ffdec.jar -export script out contest.swf 2>&1 | tail -3
grep -rl "ExternalInterface" out | head
