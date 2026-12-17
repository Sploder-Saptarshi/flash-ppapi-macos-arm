// @category FP
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.*;
import ghidra.program.model.listing.*;
public class Ptrs extends GhidraScript {
  public void run() throws Exception {
    // env RANGES="addr:count,addr:count"
    for (String r : System.getenv("RANGES").split(",")) {
      String[] p = r.split(":"); Address a = toAddr(p[0]); int n = Integer.parseInt(p[1]);
      println("PTRS @ "+a);
      for (int k=0;k<n;k++) {
        long q = currentProgram.getMemory().getLong(a.add(k*8));
        Function f = null; try { f = getFunctionAt(toAddr(q)); } catch(Exception e){}
        println(String.format("  +0x%x: %x %s", k*8, q, f==null?"":f.getName()));
      }
    }
  }
}
