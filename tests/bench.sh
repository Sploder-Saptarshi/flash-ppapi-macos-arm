# Baselines on this runner: (a) standalone core flush rate, (b) Electron rAF rate, (c) Electron canvas 2D flush-like rate
python3 tools/mkswf_anim.py work/anim.swf
H="work/plug/Flash.plugin/Contents/Resources/host/Flash Player.app/Contents/MacOS"
rm -f /tmp/fshm; FLASH_SHOW=1 FLASH_CORE="$H/core.bundle" FLASH_SHM=/tmp/fshm "$H/Flash Player" "$PWD/work/anim.swf" >/dev/null 2>&1 & p=$!
sleep 4; a=$(python3 -c "import struct;print(struct.unpack_from('<5I',open('/tmp/fshm','rb').read(32),0)[4])"); sleep 10
b=$(python3 -c "import struct;print(struct.unpack_from('<5I',open('/tmp/fshm','rb').read(32),0)[4])"); kill $p
echo "standalone core flushes/s (visible window): $(( (b-a)/10 ))"
cat > work/el/raf.html <<'H'
<body><canvas id=c width=400 height=300></canvas><script>let n=0,t0=performance.now();const x=document.getElementById('c').getContext('2d');
function f(){x.fillStyle='#'+(n&0xfff).toString(16).padStart(3,'0');x.fillRect(0,0,400,300);n++;const t=performance.now();if(t-t0>=3000){document.title='RAF '+(n*1000/(t-t0)).toFixed(1);console.log('RAF '+(n*1000/(t-t0)).toFixed(1));n=0;t0=t}requestAnimationFrame(f)}f()</script>
H
cat > work/el/rafmain.js <<'H'
const {app,BrowserWindow}=require('electron');app.whenReady().then(()=>{const w=new BrowserWindow({width:400,height:300});w.webContents.on('console-message',(e,l,m)=>console.log(m));w.loadFile('raf.html');setTimeout(()=>app.quit(),10000)})
H
(cd work/el && ./node_modules/.bin/electron rafmain.js 2>&1 | grep RAF)
