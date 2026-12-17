// @category FP
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.*;
import ghidra.program.model.symbol.*;
import ghidra.program.model.listing.*;
public class RefRange extends GhidraScript {
  public void run() throws Exception {
    Address lo = toAddr(0x100955300L), hi = toAddr(0x1009556a0L);
    AddressSet as = new AddressSet(lo, hi);
    ReferenceIterator it = currentProgram.getReferenceManager().getReferenceIterator(currentProgram.getMinAddress());
    int n = 0;
    while (it.hasNext()) { Reference r = it.next(); if (as.contains(r.getToAddress())) { Function f = getFunctionContaining(r.getFromAddress());
      println("REF "+r.getFromAddress()+" -> "+r.getToAddress()+" fn="+(f==null?"?":f.getName()+"@"+f.getEntryPoint())); if (++n>80) break; } }
    println("total "+n);
  }
}
