import flash.net.LocalConnection;
import flash.external.ExternalInterface;
import flash.events.StatusEvent;
import flash.events.TimerEvent;
import flash.utils.Timer;
class Main {
  static var keep:Array<Dynamic> = []; static var spr = new flash.display.Sprite(); static var n = 0;
  static function log(s:String) { try ExternalInterface.call("console.log", "LC " + s) catch (e:Dynamic) {} }
  static function main() {
    flash.Lib.current.stage.frameRate = 30; flash.Lib.current.addChild(spr);
    spr.addEventListener(flash.events.Event.ENTER_FRAME, function(_) { n++; spr.graphics.clear(); spr.graphics.beginFill(0xff0000 + (n & 255)); spr.graphics.drawRect((n * 5) % 150, 10, 40, 40); });
    var lc = new LocalConnection();
    var rep = new LocalConnection(); keep.push(lc); keep.push(rep);
    (cast rep).client = { pong: function(m:String) log("SEND got reply '" + m + "'  <-- ROUNDTRIP OK") };
    rep.allowDomain("*"); rep.allowInsecureDomain("*");
    try { rep.connect("lcx_reply"); log("send listening domain=" + rep.domain); } catch (e:Dynamic) { log("send connect ERROR " + e); }
    lc.addEventListener(StatusEvent.STATUS, function(e:StatusEvent) log("send status level=" + e.level));
    var n = 0; var t = new Timer(2000, 4);
    t.addEventListener(TimerEvent.TIMER, function(_) { n++; try { lc.send("lcx_test", "ping", "hello" + n); log("send #" + n + " issued"); } catch (e:Dynamic) { log("send ERROR " + e); } });
    t.start();
  }
}
