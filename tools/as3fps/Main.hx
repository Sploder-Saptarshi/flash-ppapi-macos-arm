import flash.external.ExternalInterface;
import flash.display.Sprite;
import flash.events.Event;
class Main {
  static var n = 0;
  static function main() {
    var st = flash.Lib.current.stage; st.frameRate = 60;
    var s = new Sprite(); flash.Lib.current.addChild(s);
    s.addEventListener(Event.ENTER_FRAME, function(_) { n++; s.graphics.clear(); s.graphics.beginFill(0xff0000 + (n & 255)); s.graphics.drawRect((n * 7) % 300, 50, 80, 80); });
    ExternalInterface.addCallback("getCount", function():Int { return n; });
  }
}
