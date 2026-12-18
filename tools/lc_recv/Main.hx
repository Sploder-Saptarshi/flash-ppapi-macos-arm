import flash.net.LocalConnection;
import flash.external.ExternalInterface;
import flash.events.StatusEvent;
class Main {
  static function log(s:String) { try ExternalInterface.call("console.log", "LC " + s) catch (e:Dynamic) {} }
  static function main() {
    var lc = new LocalConnection();
    var back = new LocalConnection();
    back.addEventListener(StatusEvent.STATUS, function(e:StatusEvent) log("recv reply-send status=" + e.level));
    (cast lc).client = { ping: function(m:String) { log("RECV ping got '" + m + "'"); back.send("lcx_reply", "pong", m + "!"); } };
    lc.allowDomain("*"); lc.allowInsecureDomain("*");
    try { lc.connect("lcx_test"); log("recv connected domain=" + lc.domain); } catch (e:Dynamic) { log("recv connect ERROR " + e); }
  }
}
