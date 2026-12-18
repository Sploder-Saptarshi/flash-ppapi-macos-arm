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
    try ExternalInterface.addCallback("lcnoop", function() {}) catch (e:Dynamic) {}
    var a = new LocalConnection(); var b = new LocalConnection(); keep.push(a); keep.push(b);
    (cast a).client = { ping: function(m:String) log("SELF got '" + m + "'  <-- IN-PROCESS OK") };
    try { a.connect("_self1"); log("self connected"); } catch (e:Dynamic) { log("self connect ERROR " + e); }
    b.addEventListener(StatusEvent.STATUS, function(e:StatusEvent) log("self status level=" + e.level));
    var t = new Timer(2000, 3);
    t.addEventListener(TimerEvent.TIMER, function(_) { b.send("_self1", "ping", "x"); log("self send issued"); });
    t.start();
  }
}
