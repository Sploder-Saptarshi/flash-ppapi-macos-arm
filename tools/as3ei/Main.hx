import flash.external.ExternalInterface;
import flash.display.Sprite;
import flash.text.TextField;
class Main {
  static function main() {
    var s = new Sprite(); flash.Lib.current.addChild(s);
    var t = new TextField(); t.width = 760; t.height = 500; t.multiline = true; t.wordWrap = true; t.x = 10; t.y = 10; s.addChild(t);
    function log(m:String) { t.appendText(m + "\n"); }
    log("available=" + ExternalInterface.available);
    try { log("objectID=" + ExternalInterface.objectID); } catch (e:Dynamic) { log("objectID err " + e); }
    try { log("call objid -> " + ExternalInterface.call("objid", "x")); } catch (e:Dynamic) { log("call err " + e); }
    try { log("call hello -> " + ExternalInterface.call("hello", 42)); } catch (e:Dynamic) { log("hello err " + e); }
    try { ExternalInterface.addCallback("fromJS", function(v:Int):Int { log("fromJS called " + v); return v * 2; }); log("addCallback ok"); } catch (e:Dynamic) { log("addCallback err " + e); }
  }
}
