import flash.media.Sound;
import flash.events.SampleDataEvent;
class Main {
  static var ph = 0.0;
  static function main() {
    var s = new Sound();
    s.addEventListener(SampleDataEvent.SAMPLE_DATA, function(e:SampleDataEvent) {
      for (i in 0...2048) { var v = Math.sin(ph) * 0.3; ph += 2 * Math.PI * 440 / 44100; e.data.writeFloat(v); e.data.writeFloat(v); }
    });
    s.play();
  }
}
