import flash.net.SharedObject;
import flash.display.Sprite;
import flash.text.TextField;
class Main {
  static function main() {
    var s = new Sprite(); flash.Lib.current.addChild(s);
    var t = new TextField(); t.width = 760; t.height = 300; t.multiline = true; t.x = 10; t.y = 10; s.addChild(t);
    t.defaultTextFormat = new flash.text.TextFormat(null, 24);
    var so = SharedObject.getLocal("persisttest", "/");
    var n:Int = so.data.count == null ? 0 : so.data.count;
    n++; so.data.count = n;
    var r = so.flush();
    t.text = "RUN COUNT=" + n + "\nflush=" + r;
  }
}
