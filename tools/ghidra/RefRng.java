// @category FP
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.*;
import ghidra.program.model.symbol.*;
import ghidra.program.model.listing.*;
public class RefRng extends GhidraScript {
  public void run() throws Exception {
    for (String rng : System.getenv("RNG").split(",")) {
      String[] p = rng.split("-"); AddressSet as = new AddressSet(toAddr(p[0]), toAddr(p[1]));
      println("## range " + rng);
      ReferenceIterator it = currentProgram.getReferenceManager().getReferenceIterator(currentProgram.getMinAddress());
      int n = 0;
      while (it.hasNext()) { Reference r = it.next(); if (as.contains(r.getToAddress())) { Function f = getFunctionContaining(r.getFromAddress());
        println("REF "+r.getFromAddress()+" -> "+r.getToAddress()+" fn="+(f==null?"?":f.getName()+"@"+f.getEntryPoint())); if (++n>60) break; } }
    }
  }
}
