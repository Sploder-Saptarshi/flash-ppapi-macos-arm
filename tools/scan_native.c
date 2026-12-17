// dlopen core.bundle, find the "ExternalInterface" native-class record and dump the table around it.
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/getsect.h>
#include <mach-o/loader.h>
int main(int argc,char**argv){
  void*h=dlopen(argv[1],RTLD_NOW); if(!h){printf("dlopen %s\n",dlerror());return 1;}
  const struct mach_header_64*mh=0; intptr_t slide=0;
  for(uint32_t i=0;i<_dyld_image_count();i++){const char*n=_dyld_get_image_name(i); if(strstr(n,"core.bundle")){mh=(void*)_dyld_get_image_header(i);slide=_dyld_get_image_vmaddr_slide(i);}}
  printf("mh=%p slide=%lx\n",mh,(long)slide);
  const char*needle="ExternalInterface\0""8_initJS"; uint8_t*p=0;
  { const struct load_command*l=(void*)(mh+1);
    for(uint32_t i=0;i<mh->ncmds&&!p;i++,l=(void*)((char*)l+l->cmdsize)){
      if(l->cmd!=LC_SEGMENT_64)continue; const struct segment_command_64*s=(void*)l;
      if(!strncmp(s->segname,"__LINKEDIT",10)||!strncmp(s->segname,"__PAGEZERO",10))continue;
      uint8_t*b=(uint8_t*)(s->vmaddr+slide);
      for(uint64_t o=0;o+26<s->filesize&&!p;o++) if(!memcmp(b+o,needle,26)){p=b+o;printf("found in %s\n",s->segname);} } }
  printf("str=%p (img+%lx)\n",p,(unsigned long)(p-(uint8_t*)mh));
  if(!p)return 2;
  uint8_t*lst=p+18; // member list string "8_initJS,..."
  const struct load_command*lc=(void*)(mh+1);
  for(uint32_t i=0;i<mh->ncmds;i++,lc=(void*)((char*)lc+lc->cmdsize)){
    if(lc->cmd!=LC_SEGMENT_64)continue; const struct segment_command_64*s=(void*)lc;
    if(!strncmp(s->segname,"__TEXT",6)||!strncmp(s->segname,"__LINKEDIT",10)||!strncmp(s->segname,"__PAGEZERO",10))continue;
    uint64_t*b=(uint64_t*)(s->vmaddr+slide), *e=(uint64_t*)(s->vmaddr+slide+s->vmsize);
    for(uint64_t*q=b;q<e;q++){
      if(*q==(uint64_t)p||*q==(uint64_t)lst){
        printf("REF %s +%lx -> %s\n",s->segname,(unsigned long)((uint8_t*)q-(uint8_t*)mh),*q==(uint64_t)p?"name":"list");
        for(int k=-4;k<12;k++){uint64_t v=q[k]; const char*str=""; 
          if(v>=(uint64_t)mh&&v<(uint64_t)mh+0x4000000){ printf("  [%+d] %016llx (img+%llx)\n",k,v,v-(uint64_t)mh);} else printf("  [%+d] %016llx\n",k,v);}
      }
    }
  }
  return 0;
}
