// @category FP
import ghidra.app.script.GhidraScript;
import ghidra.app.decompiler.*;
import ghidra.program.model.address.*;
import ghidra.program.model.listing.*;
public class Decomp extends GhidraScript {
  public void run() throws Exception {
    DecompInterface di = new DecompInterface(); di.openProgram(currentProgram);
    for (String s : System.getenv("ADDRS").split(",")) {
      Address a = toAddr(s.trim()); Function f = getFunctionContaining(a);
      if (f == null) { println("NOFUNC "+s); continue; }
      DecompileResults r = di.decompileFunction(f, 120, monitor);
      println("=== "+f.getName()+" @ "+f.getEntryPoint()+" ===");
      println(r.getDecompiledFunction()==null? "(fail)" : r.getDecompiledFunction().getC());
    }
  }
}
