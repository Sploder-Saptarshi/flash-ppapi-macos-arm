// @category FP
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.*;
import ghidra.program.model.listing.*;
public class ListFns extends GhidraScript {
  public void run() throws Exception {
    Address lo = toAddr(System.getenv("LO")), hi = toAddr(System.getenv("HI"));
    FunctionIterator it = currentProgram.getListing().getFunctions(lo, true);
    while (it.hasNext()) { Function f = it.next(); if (f.getEntryPoint().compareTo(hi) > 0) break;
      println("FN "+f.getEntryPoint()+" size="+f.getBody().getNumAddresses()); }
  }
}
