import flash.net.LocalConnection;
import flash.external.ExternalInterface;
import flash.events.StatusEvent;
class Main {
  static var keep:Array<Dynamic> = []; static var spr = new flash.display.Sprite(); static var n = 0;
  static function log(s:String) { try ExternalInterface.call("console.log", "LC " + s) catch (e:Dynamic) {} }
  static function main() {
    flash.Lib.current.stage.frameRate = 30; flash.Lib.current.addChild(spr);
    spr.addEventListener(flash.events.Event.ENTER_FRAME, function(_) { n++; spr.graphics.clear(); spr.graphics.beginFill(0xff0000 + (n & 255)); spr.graphics.drawRect((n * 5) % 150, 10, 40, 40); });
    var lc = new LocalConnection();
    var back = new LocalConnection(); keep.push(lc); keep.push(back);
    back.addEventListener(StatusEvent.STATUS, function(e:StatusEvent) log("recv reply-send status=" + e.level));
    (cast lc).client = { ping: function(m:String) { log("RECV ping got '" + m + "'"); back.send("lcx_reply", "pong", m + "!"); } };
    lc.allowDomain("*"); lc.allowInsecureDomain("*");
    try { lc.connect("lcx_test"); log("recv connected domain=" + lc.domain); } catch (e:Dynamic) { log("recv connect ERROR " + e); }
  }
}
