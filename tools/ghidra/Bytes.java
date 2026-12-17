// @category FP
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.*;
public class Bytes extends GhidraScript {
  public void run() throws Exception {
    Address a = toAddr(System.getenv("AT")); int n = Integer.parseInt(System.getenv("N"));
    for (int i = 0; i < n; i += 16) {
      StringBuilder sb = new StringBuilder(String.format("%s: ", a.add(i)));
      for (int k = 0; k < 16 && i + k < n; k++) sb.append(String.format("%02x ", currentProgram.getMemory().getByte(a.add(i + k)) & 0xff));
      long[] q = new long[2]; for (int k=0;k<2;k++) q[k]=currentProgram.getMemory().getLong(a.add(i+k*8));
      println(sb.toString());
    }
  }
}
