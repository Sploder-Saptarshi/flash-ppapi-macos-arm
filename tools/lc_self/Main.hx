import flash.net.LocalConnection;
import flash.external.ExternalInterface;
import flash.events.StatusEvent;
import flash.events.TimerEvent;
import flash.utils.Timer;
class Main {
  static function log(s:String) { try ExternalInterface.call("console.log", "LC " + s) catch (e:Dynamic) {} }
  static function main() {
    var a = new LocalConnection(); var b = new LocalConnection();
    (cast a).client = { ping: function(m:String) log("SELF got '" + m + "'  <-- IN-PROCESS OK") };
    try { a.connect("_self1"); log("self connected"); } catch (e:Dynamic) { log("self connect ERROR " + e); }
    b.addEventListener(StatusEvent.STATUS, function(e:StatusEvent) log("self status level=" + e.level));
    var t = new Timer(2000, 3);
    t.addEventListener(TimerEvent.TIMER, function(_) { b.send("_self1", "ping", "x"); log("self send issued"); });
    t.start();
  }
}
