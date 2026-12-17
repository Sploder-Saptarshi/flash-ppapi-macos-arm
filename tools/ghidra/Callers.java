// @category FP
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.*;
import ghidra.program.model.symbol.*;
import ghidra.program.model.listing.*;
import java.util.*;
public class Callers extends GhidraScript {
  public void run() throws Exception {
    for (String s : System.getenv("FNS").split(",")) {
      Address a = toAddr(s.trim());
      Set<String> seen = new TreeSet<>();
      ReferenceIterator it = currentProgram.getReferenceManager().getReferencesTo(a);
      while (it.hasNext()) { Reference r = it.next(); Function f = getFunctionContaining(r.getFromAddress());
        seen.add((f==null?"?":f.getName()+"@"+f.getEntryPoint())+" from "+r.getFromAddress()); }
      println("CALLERS of "+s+": "+seen.size());
      for (String x : seen) println("   "+x);
    }
  }
}
