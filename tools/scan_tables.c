// dlopen core.bundle; list runs of consecutive code pointers in data segments (native tables).
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include <stdlib.h>
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
int main(int argc,char**argv){
  void*h=dlopen(argv[1],RTLD_NOW); if(!h){printf("dlopen %s\n",dlerror());return 1;}
  const struct mach_header_64*mh=0; intptr_t slide=0;
  for(uint32_t i=0;i<_dyld_image_count();i++){const char*n=_dyld_get_image_name(i); if(strstr(n,"core.bundle")){mh=(void*)_dyld_get_image_header(i);slide=_dyld_get_image_vmaddr_slide(i);}}
  uint64_t tb=0,te=0;
  const struct load_command*lc=(void*)(mh+1);
  for(uint32_t i=0;i<mh->ncmds;i++,lc=(void*)((char*)lc+lc->cmdsize)){
    if(lc->cmd!=LC_SEGMENT_64)continue; const struct segment_command_64*s=(void*)lc;
    if(!strcmp(s->segname,"__TEXT")){tb=s->vmaddr+slide;te=tb+s->vmsize;}}
  int minrun=argc>2?atoi(argv[2]):4;
  lc=(void*)(mh+1);
  for(uint32_t i=0;i<mh->ncmds;i++,lc=(void*)((char*)lc+lc->cmdsize)){
    if(lc->cmd!=LC_SEGMENT_64)continue; const struct segment_command_64*s=(void*)lc;
    if(strncmp(s->segname,"__DATA",6))continue;
    uint64_t*b=(uint64_t*)(s->vmaddr+slide),*e=(uint64_t*)(s->vmaddr+slide+s->vmsize);
    for(uint64_t*q=b;q<e;){
      int n=0; while(q+n<e && q[n]>=tb && q[n]<te)n++;
      if(n>=minrun){ printf("RUN %s +%lx n=%d:",s->segname,(unsigned long)((uint8_t*)q-(uint8_t*)mh),n);
        for(int k=0;k<n&&k<16;k++)printf(" %llx",q[k]-(uint64_t)mh); printf("\n"); }
      q+= n?n:1; }
  }
  return 0;
}
