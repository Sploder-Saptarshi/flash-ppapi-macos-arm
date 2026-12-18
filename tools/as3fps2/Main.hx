import flash.display.Sprite;
import flash.events.Event;
import flash.events.TimerEvent;
import flash.net.URLLoader;
import flash.net.URLRequest;
import flash.utils.Timer;
class Main {
  static var n = 0;
  static function main() {
    var st = flash.Lib.current.stage; st.frameRate = 60;
    var s = new Sprite(); flash.Lib.current.addChild(s);
    s.addEventListener(Event.ENTER_FRAME, function(_) { n++; s.graphics.clear(); s.graphics.beginFill(0xff0000 + (n & 255)); s.graphics.drawRect((n * 7) % 300, 50, 80, 80); });
    var lastN = 0; var lastT = flash.Lib.getTimer(); var k = 0;
    var t = new Timer(2000);
    t.addEventListener(TimerEvent.TIMER, function(_) {
      var now = flash.Lib.getTimer(); var fps = (n - lastN) * 1000.0 / (now - lastT); lastN = n; lastT = now; k++;
      var l = new URLLoader(); l.addEventListener("ioError", function(_) {}); l.addEventListener("securityError", function(_) {});
      l.load(new URLRequest("http://127.0.0.1:8123/fps3.swf?k=" + k + "&fps=" + Std.int(fps * 10)));
    });
    t.start();
  }
}
