J=/opt/homebrew/opt/openjdk@27/bin/java; mkdir -p ~/sw && cd ~/sw
for n in contest events7 game2 TextureGenBridge creator5_b22; do
  curl -sL "https://www.sploder.net/swf/$n.swf" -o $n.swf
  rm -rf out_$n; perl -e 'alarm 240; exec @ARGV' $J -jar ~/ffdec/ffdec.jar -export script out_$n $n.swf > /dev/null 2>&1
  echo "== $n $(stat -f%z $n.swf) bytes; files=$(find out_$n -type f 2>/dev/null | wc -l)"
  grep -rn "ExternalInterface" out_$n 2>/dev/null | head -8 | cut -c1-200
done
