import flash.external.ExternalInterface;
import flash.display.Sprite;
class Main {
  static function main() {
    var s = new Sprite(); flash.Lib.current.addChild(s);
    function col(c:Int) { s.graphics.clear(); s.graphics.beginFill(c); s.graphics.drawRect(50, 50, 100, 100); s.graphics.endFill(); }
    col(0xff0000);
    if (ExternalInterface.available) col(0x00ff00);
    var oid = ExternalInterface.objectID;
    var rv = ExternalInterface.call("objid", oid);
    var h = ExternalInterface.call("hello", 42);
    if (h != null) col(0x0000ff);
    ExternalInterface.addCallback("fromJS", function(v:Int):Int { col(0xffff00); return v * 2; });
  }
}
