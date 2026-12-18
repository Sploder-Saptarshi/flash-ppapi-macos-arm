// @category FP
import ghidra.app.script.GhidraScript;
import ghidra.program.model.mem.*;
public class Info extends GhidraScript {
  public void run() throws Exception {
    println("IMAGEBASE "+currentProgram.getImageBase()+" fns="+currentProgram.getFunctionManager().getFunctionCount()+" refs-to-data="+currentProgram.getReferenceManager().getReferenceDestinationCount());
    for (MemoryBlock b : currentProgram.getMemory().getBlocks()) println("BLK "+b.getName()+" "+b.getStart()+"-"+b.getEnd());
  }
}
