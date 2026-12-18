// @category FP
import ghidra.app.script.GhidraScript;
import ghidra.program.model.symbol.*;
import ghidra.program.model.listing.*;
public class SymRefs extends GhidraScript {
  public void run() throws Exception {
    for (String nm : System.getenv("SYMS").split(",")) {
      SymbolIterator si = currentProgram.getSymbolTable().getSymbolIterator("*" + nm + "*", true);
      while (si.hasNext()) { Symbol s = si.next();
        println("SYM " + s.getName() + " @ " + s.getAddress());
        for (Reference r : getReferencesTo(s.getAddress())) { Function f = getFunctionContaining(r.getFromAddress());
          println("  REF " + r.getFromAddress() + " fn=" + (f == null ? "?" : f.getName() + "@" + f.getEntryPoint())); }
      }
    }
  }
}
