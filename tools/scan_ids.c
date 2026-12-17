// find native registration tables: entries holding (classId=14, idx=k) for k=0..4 at a fixed stride
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
static uint64_t rd(const uint8_t*p,int w){uint64_t v=0;memcpy(&v,p,w);return v;}
int main(int argc,char**argv){
  void*h=dlopen(argv[1],RTLD_NOW); if(!h){printf("dlopen %s\n",dlerror());return 1;}
  const struct mach_header_64*mh=0; intptr_t slide=0;
  for(uint32_t i=0;i<_dyld_image_count();i++){const char*n=_dyld_get_image_name(i); if(strstr(n,"core.bundle")){mh=(void*)_dyld_get_image_header(i);slide=_dyld_get_image_vmaddr_slide(i);}}
  int cls=argc>2?atoi(argv[2]):14;
  const struct load_command*lc=(void*)(mh+1);
  for(uint32_t i=0;i<mh->ncmds;i++,lc=(void*)((char*)lc+lc->cmdsize)){
    if(lc->cmd!=LC_SEGMENT_64)continue; const struct segment_command_64*s=(void*)lc;
    if(strncmp(s->segname,"__DATA",6)&&strcmp(s->segname,"__TEXT"))continue;
    const uint8_t*b=(uint8_t*)(s->vmaddr+slide); uint64_t sz=s->filesize;
    for(int w=2;w<=4;w+=2) for(int st=w*2;st<=64;st+=(w==2?2:4)) for(uint64_t o=0;o+st*5+8<=sz;o+=w){
      int ok=1; for(int k=0;k<5&&ok;k++){ if(rd(b+o+k*st,w)!=(uint64_t)cls||rd(b+o+k*st+w,w)!=(uint64_t)k) ok=0; }
      if(ok){ printf("TABLE %s +%lx w=%d stride=%d:",s->segname,(unsigned long)(b+o-(uint8_t*)mh),w,st);
        for(int k=0;k<10;k++){ const uint8_t*e=b+o+k*st; printf(" [");for(int q=0;q<st&&q<32;q+=4)printf("%x ",(unsigned)rd(e+q,4));printf("]");} printf("\n"); }
    }
  }
  return 0;
}
