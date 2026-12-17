// Native arm64 PPAPI "Flash" plugin shim. Spawns the hosted arm64 Flash core (host/host.m)
// as a child and blits its exported frames to PPB_Graphics2D.
#include <dlfcn.h>
#include <fcntl.h>
#include <libgen.h>
#include <limits.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <errno.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/stat.h>
#include <dirent.h>
#include <mach/mach.h>
#include <servers/bootstrap.h>
#include <time.h>
#include "ppapi/c/pp_errors.h"
#include "ppapi/c/ppb.h"
#include "ppapi/c/ppb_core.h"
#include "ppapi/c/ppb_graphics_2d.h"
#include "ppapi/c/ppb_image_data.h"
#include "ppapi/c/ppb_instance.h"
#include "ppapi/c/ppb_url_loader.h"
#include "ppapi/c/ppb_url_response_info.h"
#include "ppapi/c/pp_var.h"
#include "ppapi/c/ppb_view.h"
#include "ppapi/c/ppb_input_event.h"
#include "ppapi/c/ppp_input_event.h"
#include "ppapi/c/ppb_var.h"
#include "ppapi/c/dev/ppb_url_util_dev.h"
#include "ppapi/c/ppp.h"
#include "ppapi/c/private/ppb_tcp_socket_private.h"
#include "ppapi/c/ppp_instance.h"
#include "ppapi/c/private/ppb_instance_private.h"
#include "ppapi/c/private/ppp_instance_private.h"
#include "ppapi/c/dev/ppb_var_deprecated.h"
#include "ppapi/c/dev/ppp_class_deprecated.h"
#include "ppapi/c/private/ppb_flash_message_loop.h"
#include "../shared/frame.h"

extern char **environ;
static PPB_GetInterface g_get;
static const struct PPB_Core_1_0 *core;
static const struct PPB_Graphics2D_1_1 *g2d;
static const struct PPB_ImageData_1_0 *img;
static const struct PPB_Instance_1_0 *inst_if;
static const struct PPB_View_1_2 *view_if;
static FILE *logf_;
#define LOG(...) do { if (!logf_) logf_ = fopen(getenv("SHIM_LOG") ? getenv("SHIM_LOG") : "/tmp/shim.log", "a"); if (logf_) { fprintf(logf_, __VA_ARGS__); fputc('\n', logf_); fflush(logf_); } if (getenv("SHIM_STDERR")) { fprintf(stderr, "[shim] "); fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); } } while (0)

typedef struct Inst {
  PP_Instance inst; PP_Resource g; struct PP_Size size; pid_t child; FrameShm *shm;
  uint32_t last_seq; int flushing; char shmpath[PATH_MAX]; int active;
  double t0; uint32_t seq0, delivered;
  /* broker (sandbox) mode: frames/input over loopback TCP via PPB_TCPSocket_Private */
  char url[8192]; int net, connected; PP_Resource sock; uint8_t hdr[8]; uint8_t *rbuf, *pbuf; size_t rcap, pcap, rgot, rneed; int rphase; uint32_t pw, ph; int have_frame;
  uint8_t *wa, *wp; size_t wa_len, wa_off, wp_len, wp_cap, wa_cap; int wbusy;
  char objid[128]; uint32_t ei_handled, in_ctr, rtype; int in_done, in_ok; char *in_rsp; PP_Resource ml; int ml_running;
  PP_Resource reuse; struct PP_Size reuse_sz; double ft0, a_create, a_copy, a_flush; uint32_t n_stat;
} Inst;
static int mode_ = -1;  // SHIM_MODE: 0 ReplaceContents(new image), 1 PaintImageData(reused image)
#define MAXI 16
static Inst *insts[MAXI];
static Inst *find(PP_Instance i) { for (int k = 0; k < MAXI; k++) if (insts[k] && insts[k]->inst == i) return insts[k]; return NULL; }
static const struct PPB_Var_1_2 *var_if;
static const struct PPB_InputEvent_1_0 *in_if;
static const struct PPB_MouseInputEvent_1_1 *mouse_if;
static const struct PPB_KeyboardInputEvent_1_2 *key_if;
static const struct PPB_WheelInputEvent_1_0 *wheel_if;
static const struct PPB_URLUtil_Dev_0_7 *url_if;
static const struct PPB_TCPSocket_Private_0_5 *tcp_if;
static const struct PPB_Instance_Private_0_1 *ipriv;
static const struct PPB_Var_Deprecated *vdep;
static const struct PPB_Flash_MessageLoop_0_1 *fml;


/* ---- ExternalInterface bridge.  The core (host.m hooks) sends: EVAL(js) -> run in the page via PPB_Instance_Private::ExecuteScript, string result back;
   ADDCB(name) -> expose embed[name]() that calls back through the instance object's CallFunction(xml) (PPP_Instance_Private), which we
   forward to the core's registered AS callback.  Direct mode uses shm->ei; broker mode forwards over M_EI_* messages. */
enum { M_HELLO = 1, M_INPUT = 2, M_RESIZE = 3, M_FRAME = 10 };
static void net_send(Inst *S, uint32_t type, const void *p, uint32_t n);
static char *js_quote(const char *s) {
  size_t n = strlen(s); char *o = malloc(n * 6 + 3), *w = o; *w++ = '"';
  for (; *s; s++) { unsigned char c = (unsigned char)*s; if (c == '"' || c == '\\') { *w++ = '\\'; *w++ = (char)c; } else if (c < 32) w += sprintf(w, "\\u%04x", c); else *w++ = (char)c; }
  *w++ = '"'; *w = 0; return o;
}
static char *ei_exec(Inst *S, const char *js) {
  if (!ipriv || !var_if) return NULL;
  struct PP_Var sv = var_if->VarFromUtf8(js, (uint32_t)strlen(js)), ex = PP_MakeUndefined();
  struct PP_Var r = ipriv->ExecuteScript(S->inst, sv, &ex); var_if->Release(sv);
  char *out = NULL;
  if (ex.type != PP_VARTYPE_UNDEFINED) { LOG("ei exec exception"); var_if->Release(ex); }
  else if (r.type == PP_VARTYPE_STRING) { uint32_t n; const char *c = var_if->VarToUtf8(r, &n); if (c) { out = malloc(n + 1); memcpy(out, c, n); out[n] = 0; } }
  var_if->Release(r);
  return out;
}
static const char *EI_HELPERS = "if(!window.__flash__addCallback){window.__flash__addCallback=function(i,n){i[n]=function(){return eval(i.CallFunction(\"<invoke name=\\\"\"+n+\"\\\" returntype=\\\"javascript\\\">\"+__flash__argumentsToXML(arguments,0)+\"</invoke>\"));};};window.__flash__removeCallback=function(i,n){i[n]=null;};}";

#define JSSTR(...) #__VA_ARGS__
/* AS3 callOut: the core hands us the <invoke> XML itself; decode, call the page function, encode the result */
static const char *EI_INVOKE = JSSTR(
(function(xml){
  function esc(t){return String(t).replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;");}
  function enc(v){
    if(v===null)return "<null/>"; if(v===undefined)return "<undefined/>";
    switch(typeof v){case "number":return "<number>"+v+"</number>";case "string":return "<string>"+esc(v)+"</string>";case "boolean":return v?"<true/>":"<false/>";}
    var o="",k;
    if(Array.isArray(v)){for(k=0;k<v.length;k++)o+="<property id=\""+k+"\">"+enc(v[k])+"</property>";return "<array>"+o+"</array>";}
    for(k in v){try{o+="<property id=\""+esc(k).split(String.fromCharCode(34)).join("&quot;")+"\">"+enc(v[k])+"</property>";}catch(e){}}
    return "<object>"+o+"</object>";
  }
  function dec(n){
    switch(n.nodeName){
      case "number":return Number(n.textContent);case "string":return n.textContent;case "true":return true;case "false":return false;
      case "null":return null;case "undefined":return undefined;
      case "array":{var a=[];for(var c=n.firstElementChild;c;c=c.nextElementSibling)a[Number(c.getAttribute("id"))]=dec(c.firstElementChild);return a;}
      case "object":{var o={};for(var c=n.firstElementChild;c;c=c.nextElementSibling)o[c.getAttribute("id")]=dec(c.firstElementChild);return o;}
    }
    return undefined;
  }
  try{
    var d=(new DOMParser()).parseFromString(xml,"text/xml").documentElement, name=d.getAttribute("name"), args=[];
    var ae=d.getElementsByTagName("arguments")[0];
    if(ae)for(var c=ae.firstElementChild;c;c=c.nextElementSibling)args.push(dec(c));
    var parts=name.split("."), ctx=window, f=window;
    for(var i=0;i<parts.length;i++){ctx=f;f=f[parts[i]];}
    return enc(f.apply(ctx,args));
  }catch(e){return "<undefined/>";}
})
);
static char *ei_handle(Inst *S, uint32_t kind, const char *data) {
  if (kind == EIK_EVAL) { LOG("ei eval %.160s", data); char *r = ei_exec(S, data); LOG("ei eval -> %.160s", r ? r : "(null)"); return r; }
  if (kind == EIK_CALLOUT) {
    char *q = js_quote(data); size_t n = strlen(EI_INVOKE) + strlen(q) + 8; char *js = malloc(n);
    snprintf(js, n, "%s(%s)", EI_INVOKE, q); char *r = ei_exec(S, js); LOG("ei callout %.160s -> %.160s", data, r ? r : "(null)"); free(q); free(js); return r;
  }
  if (kind == EIK_OBJID) return S->objid[0] ? strdup(S->objid) : NULL;
  if (kind == EIK_ADDCB) {
    char *qn = js_quote(data), *qi = js_quote(S->objid); char js[4096];
    snprintf(js, sizeof js, "%s;(function(){var id=%s,e=id?(document.getElementById(id)||document.getElementsByName(id)[0]):null;if(!e||!e.CallFunction){var l=document.querySelectorAll('embed,object');for(var k=0;k<l.length;k++)if(l[k].CallFunction){e=l[k];break;}}if(e)__flash__addCallback(e,%s);return e?'ok':'noembed';})()", EI_HELPERS, qi, qn);
    char *r = ei_exec(S, js); LOG("ei addcb %s -> %s", data, r ? r : "(null)"); free(qn); free(qi); free(r); return NULL;
  }
  LOG("ei kind %u unsupported: %.100s", kind, data);
  return NULL;
}
/* direct mode: poll the shared mailbox */
static void ei_poll_direct(Inst *S) {
  if (!S->shm) return;
  EiBox *e = &S->shm->ei; uint32_t q = atomic_load(&e->req_seq);
  if (q == S->ei_handled) return;
  S->ei_handled = q;
  e->req[EI_BUF - 1] = 0; char *req = strdup(e->req); uint32_t kind = e->req_kind;
  char *r = ei_handle(S, kind, req); free(req);
  e->rsp_ok = 0; e->rsp_len = 0;
  if (r) { size_t n = strlen(r); if (n >= EI_BUF) n = EI_BUF - 1; memcpy(e->rsp, r, n); e->rsp[n] = 0; e->rsp_len = (uint32_t)n; e->rsp_ok = 1; free(r); }
  atomic_store(&e->rsp_seq, q);
}
/* broker mode: messages from the broker */
static void ei_net_msg(Inst *S, uint32_t type, const uint8_t *d, size_t n) {
  if (type == M_EI_REQ && n >= 8) {
    uint32_t seq, kind; memcpy(&seq, d, 4); memcpy(&kind, d + 4, 4);
    char *r = ei_handle(S, kind, (const char *)d + 8);
    size_t rl = r ? strlen(r) : 0; uint8_t *m = malloc(8 + rl); uint32_t ok = r != NULL; memcpy(m, &seq, 4); memcpy(m + 4, &ok, 4); if (rl) memcpy(m + 8, r, rl);
    net_send(S, M_EI_RSP, m, (uint32_t)(8 + rl)); free(m); free(r);
  } else if (type == M_EI_INRSP && n >= 8) {
    uint32_t seq, ok; memcpy(&seq, d, 4); memcpy(&ok, d + 4, 4);
    if (seq == S->in_ctr) { free(S->in_rsp); S->in_rsp = ok ? strndup((const char *)d + 8, n - 8) : NULL; S->in_done = 1; if (S->ml_running) fml->Quit(S->ml); }
  }
}
static void ml_timeout(void *u, int32_t r) { Inst *S = u; if (S->active && S->ml_running && !S->in_done) { LOG("ei in-call timeout"); S->in_done = 1; fml->Quit(S->ml); } }
/* page -> core: returns malloc'd response string or NULL */
static char *ei_in(Inst *S, const char *xml) {
  size_t n = strlen(xml); if (n >= EI_BUF) return NULL;
  uint32_t q = ++S->in_ctr; S->in_done = 0; free(S->in_rsp); S->in_rsp = NULL;
  if (S->shm) {
    EiBox *e = &S->shm->ei; memcpy(e->in_req, xml, n + 1); e->in_len = (uint32_t)n; e->in_ok = 0;
    atomic_store(&e->in_seq, q);
    for (int i = 0; i < 20000; i++) {
      if (atomic_load(&e->in_rsp_seq) == q) { return e->in_ok ? strndup(e->in_rsp, e->in_rsp_len) : NULL; }
      ei_poll_direct(S); usleep(500);
    }
    LOG("ei in-call timeout (direct)"); return NULL;
  }
  if (!S->net || !fml) return NULL;
  uint8_t *m = malloc(4 + n); memcpy(m, &q, 4); memcpy(m + 4, xml, n); net_send(S, M_EI_IN, m, (uint32_t)(4 + n)); free(m);
  S->ml = fml->Create(S->inst); S->ml_running = 1;
  core->CallOnMainThread(10000, PP_MakeCompletionCallback(ml_timeout, S), 0);
  if (!S->in_done) fml->Run(S->ml);
  S->ml_running = 0; core->ReleaseResource(S->ml); S->ml = 0;
  char *r = S->in_rsp; S->in_rsp = NULL; return r;
}
static bool c_has_method(void *o, struct PP_Var name, struct PP_Var *ex) {
  if (name.type != PP_VARTYPE_STRING) return 0; uint32_t n; const char *c = var_if->VarToUtf8(name, &n);
  return c && ((n == 12 && !memcmp(c, "CallFunction", 12)) || (n == 14 && !memcmp(c, "SetReturnValue", 14)));
}
static bool c_has_prop(void *o, struct PP_Var name, struct PP_Var *ex) { return 0; }
static struct PP_Var c_get_prop(void *o, struct PP_Var name, struct PP_Var *ex) { return PP_MakeUndefined(); }
static void c_names(void *o, uint32_t *n, struct PP_Var **p, struct PP_Var *ex) { *n = 0; *p = NULL; }
static void c_set_prop(void *o, struct PP_Var name, struct PP_Var v, struct PP_Var *ex) {}
static void c_rm_prop(void *o, struct PP_Var name, struct PP_Var *ex) {}
static struct PP_Var c_call(void *o, struct PP_Var name, uint32_t argc, struct PP_Var *argv, struct PP_Var *ex) {
  Inst *S = o; uint32_t n; const char *c = name.type == PP_VARTYPE_STRING ? var_if->VarToUtf8(name, &n) : NULL;
  if (c && n == 12 && !memcmp(c, "CallFunction", 12) && argc >= 1 && argv[0].type == PP_VARTYPE_STRING && S && S->active) {
    uint32_t xl; const char *x = var_if->VarToUtf8(argv[0], &xl); char *xml = strndup(x, xl);
    LOG("ei CallFunction %.200s", xml); char *r = ei_in(S, xml); free(xml);
    LOG("ei CallFunction -> %.200s", r ? r : "(null)");
    if (!r) return PP_MakeUndefined();
    struct PP_Var v = var_if->VarFromUtf8(r, (uint32_t)strlen(r)); free(r); return v;
  }
  return PP_MakeUndefined();
}
static struct PP_Var c_construct(void *o, uint32_t argc, struct PP_Var *argv, struct PP_Var *ex) { return PP_MakeUndefined(); }
static void c_dealloc(void *o) {}
static const struct PPP_Class_Deprecated ei_class = {c_has_prop, c_has_method, c_get_prop, c_names, c_set_prop, c_rm_prop, c_call, c_construct, c_dealloc};
static struct PP_Var GetInstanceObject(PP_Instance i) {
  Inst *S = find(i); LOG("GetInstanceObject inst=%d S=%p vdep=%p", (int)i, (void *)S, (void *)vdep);
  if (!S || !vdep) return PP_MakeUndefined();
  return vdep->CreateObject(i, &ei_class, S);
}
static struct PPP_Instance_Private_0_1 ppp_priv = {GetInstanceObject};

static void tick(void *u, int32_t r);
static void schedule(Inst *I, int ms) { core->CallOnMainThread(ms, PP_MakeCompletionCallback(tick, I), 0); }
static double now_s(void){ struct timespec t; clock_gettime(CLOCK_MONOTONIC,&t); return t.tv_sec+t.tv_nsec*1e-9; }
static void pump(Inst *S);
static void flushed(void *u, int32_t r) { Inst *S = u; S->a_flush += now_s() - S->ft0; S->n_stat++; S->flushing = 0; if (S->active) pump(S); /* deliver pending frame immediately */ }

static void pump(Inst *S) {
  int have = 0; uint32_t w = 0, h = 0, stride = 0; const uint8_t *src = NULL; int flip = 1;
  if (S->g && !S->flushing) {
    if (S->net) { if (S->have_frame) { have = 1; w = S->pw; h = S->ph; stride = w * 4; src = S->pbuf + 8; flip = 0; S->have_frame = 0; } }
    else if (S->shm) { uint32_t seq = atomic_load(&S->shm->seq);
      if (seq != S->last_seq && S->shm->w && S->shm->h) { S->last_seq = seq; have = 1; w = S->shm->w; h = S->shm->h; stride = S->shm->stride; src = S->shm->pixels[seq & 1]; } }
  }
  if (have) {
    {
      struct PP_Size sz = S->size;
      if (mode_ < 0) { const char *m = getenv("SHIM_MODE"); mode_ = m ? atoi(m) : 1; }
      double ta = now_s();
      PP_Resource im;
      if (mode_ == 1 && S->reuse && S->reuse_sz.width == sz.width && S->reuse_sz.height == sz.height) im = S->reuse;
      else {
        if (S->reuse) { core->ReleaseResource(S->reuse); S->reuse = 0; }
        im = img->Create(S->inst, img->GetNativeImageDataFormat(), &sz, PP_FALSE);
        if (mode_ == 1) { S->reuse = im; S->reuse_sz = sz; }
      }
      double tb = now_s();
      struct PP_ImageDataDesc d;
      if (im && img->Describe(im, &d)) {
        uint8_t *dst = img->Map(im);
        uint32_t cw = w < (uint32_t)sz.width ? w : (uint32_t)sz.width, ch = h < (uint32_t)sz.height ? h : (uint32_t)sz.height;
        for (uint32_t y = 0; y < ch; y++)  // GL is bottom-up
          memcpy(dst + (size_t)y * d.stride, src + (size_t)(flip ? h - 1 - y : y) * stride, (size_t)cw * 4);
        double tc = now_s(); S->a_create += tb - ta; S->a_copy += tc - tb;
        if (mode_ == 1) { struct PP_Point pt = {0, 0}; g2d->PaintImageData(S->g, im, &pt, NULL); }
        else g2d->ReplaceContents(S->g, im);
        S->flushing = 1; S->delivered++; S->ft0 = now_s();
        if (g2d->Flush(S->g, PP_MakeCompletionCallback(flushed, S)) != PP_OK_COMPLETIONPENDING) S->flushing = 0;
      }
      if (mode_ != 1) core->ReleaseResource(im);
    }
  }
}

static void tick(void *u, int32_t r) {
  Inst *S = u;
  if (!S->active) { if (!S->net) free(S); return; }  /* net-mode S outlives pending PPAPI callbacks (small leak) */
  if (S->shm || S->net) { double t=now_s(); if (!S->t0) { S->t0=t; S->seq0=S->net?S->delivered:atomic_load(&S->shm->seq);} else if (t-S->t0>=2) { uint32_t q=S->net?S->delivered:atomic_load(&S->shm->seq); double n = S->n_stat ? S->n_stat : 1; LOG("FPS inst=%d mode=%d core=%.1f delivered=%.1f create=%.2fms copy=%.2fms flushlat=%.1fms", (int)S->inst, mode_, (q-S->seq0)/(t-S->t0), S->delivered/(t-S->t0), S->a_create*1e3/n, S->a_copy*1e3/n, S->a_flush*1e3/n); S->a_create = S->a_copy = S->a_flush = 0; S->n_stat = 0; S->t0=t; S->seq0=q; S->delivered=0; } }
  if (!S->shm && !S->net) {
    int fd = open(S->shmpath, O_RDWR);
    if (fd >= 0) { S->shm = mmap(NULL, sizeof(FrameShm), PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0); close(fd); if (S->shm == MAP_FAILED) S->shm = NULL; else { S->shm->want_w = S->size.width; S->shm->want_h = S->size.height; } }
  }
  ei_poll_direct(S);
  pump(S);
  schedule(S, 4);
}

static void append_q(char *url, size_t n, const char *fv) {
  if (!fv || !*fv) return;
  strncat(url, strchr(url, '?') ? "&" : "?", n - strlen(url) - 1);
  strncat(url, fv, n - strlen(url) - 1);
}
static void bundle_path(char *out) {
  Dl_info di; dladdr((void *)&bundle_path, &di);
  char p[PATH_MAX]; strncpy(p, di.dli_fname, sizeof p - 1); p[sizeof p - 1] = 0;
  snprintf(out, PATH_MAX, "%s/../Resources/host/Flash Player.app/Contents/MacOS", dirname(p));
}


/* ---- broker mode: the Chromium plugin sandbox forbids exec/files/shm/unix sockets, so frames and input travel over loopback TCP
   (PPB_TCPSocket_Private) to flash-broker, which runs outside the sandbox and owns the host process. Messages: u32 type, u32 len, payload. */
static void net_flush(Inst *S);
static void wrote(void *u, int32_t r) {
  Inst *S = u; if (!S->active) return;
  if (r <= 0) { LOG("net write failed %d", (int)r); S->wbusy = 0; return; }
  S->wa_off += (size_t)r; S->wbusy = 0; net_flush(S);
}
static void net_flush(Inst *S) {
  if (S->wbusy || !S->connected) return;
  if (S->wa_off >= S->wa_len) { if (!S->wp_len) return; uint8_t *t = S->wa; S->wa = S->wp; S->wp = t; size_t c = S->wa_cap; S->wa_cap = S->wp_cap; S->wp_cap = c; S->wa_len = S->wp_len; S->wa_off = 0; S->wp_len = 0; }
  S->wbusy = 1;
  int32_t rc = tcp_if->Write(S->sock, (const char *)S->wa + S->wa_off, (int32_t)(S->wa_len - S->wa_off), PP_MakeCompletionCallback(wrote, S));
  if (rc != PP_OK_COMPLETIONPENDING) { if (rc > 0) { S->wa_off += (size_t)rc; S->wbusy = 0; net_flush(S); } else { S->wbusy = 0; LOG("net write rc=%d", (int)rc); } }
}
static void net_send(Inst *S, uint32_t type, const void *p, uint32_t n) {
  size_t need = S->wp_len + 8 + n;
  if (need > S->wp_cap) { S->wp_cap = need * 2 + 4096; S->wp = realloc(S->wp, S->wp_cap); }
  /* swap-by-pointer needs equal capacity semantics: keep both buffers independently sized */
  memcpy(S->wp + S->wp_len, &type, 4); memcpy(S->wp + S->wp_len + 4, &n, 4); if (n) memcpy(S->wp + S->wp_len + 8, p, n);
  S->wp_len += 8 + n; net_flush(S);
}
static void net_read(Inst *S);
static void got(void *u, int32_t r) {
  Inst *S = u; if (!S->active) return;
  if (r <= 0) { LOG("net read ended %d", (int)r); S->connected = 0; return; }
  S->rgot += (size_t)r;
  if (S->rgot < S->rneed) { net_read(S); return; }
  if (S->rphase == 0) {
    uint32_t type, len; memcpy(&type, S->hdr, 4); memcpy(&len, S->hdr + 4, 4); S->rtype = type;
    if (len > 8 + FRAME_MAXW * FRAME_MAXH * 4) { LOG("bad frame len %u", len); S->connected = 0; return; }
    if (len == 0) { S->rgot = 0; S->rneed = 8; net_read(S); return; }
    if (S->rcap < len) { S->rcap = len; S->rbuf = realloc(S->rbuf, len); }
    S->rphase = 1; S->rgot = 0; S->rneed = len; net_read(S); return;
  }
  if (S->rtype != M_FRAME) {  /* ExternalInterface message: copy, reset the reader first (handler may run a nested message loop) */
    size_t n = S->rneed; uint8_t *cp = malloc(n + 1); memcpy(cp, S->rbuf, n); cp[n] = 0; uint32_t t = S->rtype;
    S->rphase = 0; S->rgot = 0; S->rneed = 8; net_read(S); ei_net_msg(S, t, cp, n); free(cp); return;
  }
  /* payload complete: a frame (w,h,pixels) */
  uint32_t w, h; memcpy(&w, S->rbuf, 4); memcpy(&h, S->rbuf + 4, 4);
  if (S->rneed >= 8 + (size_t)w * h * 4) { uint8_t *t = S->pbuf; S->pbuf = S->rbuf; S->rbuf = t; size_t c = S->pcap; S->pcap = S->rcap; S->rcap = c; S->pw = w; S->ph = h; S->have_frame = 1; pump(S); }
  S->rphase = 0; S->rgot = 0; S->rneed = 8; net_read(S);
}
static void net_read(Inst *S) {
  uint8_t *dst = S->rphase == 0 ? S->hdr : S->rbuf; size_t off = S->rgot, want = S->rneed - S->rgot;
  int32_t rc = tcp_if->Read(S->sock, (char *)dst + off, (int32_t)want, PP_MakeCompletionCallback(got, S));
  if (rc != PP_OK_COMPLETIONPENDING) { if (rc > 0) got(S, rc); else { LOG("net read rc=%d", (int)rc); S->connected = 0; } }
}
static void connected_cb(void *u, int32_t r) {
  Inst *S = u; if (!S->active) return;
  LOG("broker connect result=%d", (int)r);
  if (r != PP_OK) return;
  S->connected = 1;
  const char *ck = getenv("FLASH_COOKIE_DIR"); if (!ck) ck = "";
  uint32_t ul = (uint32_t)strlen(S->url), cl = (uint32_t)strlen(ck), hdr[4] = {(uint32_t)S->size.width, (uint32_t)S->size.height, ul, cl};
  uint8_t *m = malloc(16 + ul + cl); memcpy(m, hdr, 16); memcpy(m + 16, S->url, ul); memcpy(m + 16 + ul, ck, cl);
  net_send(S, M_HELLO, m, 16 + ul + cl); free(m);
  S->rphase = 0; S->rgot = 0; S->rneed = 8; net_read(S);
}
static void net_start(Inst *S) {
  const char *pe = getenv("FLASH_BROKER_PORT"); int port = pe ? atoi(pe) : 47625;
  S->net = 1; S->sock = tcp_if->Create(S->inst);
  int32_t rc = tcp_if->Connect(S->sock, "127.0.0.1", (uint16_t)port, PP_MakeCompletionCallback(connected_cb, S));
  LOG("broker mode: connect 127.0.0.1:%d rc=%d", port, (int)rc);
  if (rc != PP_OK_COMPLETIONPENDING) { if (rc == PP_OK) connected_cb(S, PP_OK); else LOG("broker connect failed"); }
}
static void set_want(Inst *S, int w, int h) {
  if (S->shm) { S->shm->want_w = w; S->shm->want_h = h; }
  if (S->net && S->connected) { uint32_t v[2] = {(uint32_t)w, (uint32_t)h}; net_send(S, M_RESIZE, v, 8); }
}

static void start_instance(PP_Instance i, const char *url) {
  if (find(i)) return;
  Inst *S = calloc(1, sizeof *S); S->inst = i; S->active = 1;
  for (int k = 0; k < MAXI; k++) if (!insts[k]) { insts[k] = S; break; }
  snprintf(S->shmpath, sizeof S->shmpath, "/tmp/flashshim-%d-%d", getpid(), (int)i);
  unlink(S->shmpath);
  char mac[PATH_MAX]; bundle_path(mac);
  char exe[PATH_MAX], coreb[PATH_MAX];
  snprintf(exe, sizeof exe, "%s/Flash Player", mac);
  snprintf(coreb, sizeof coreb, "%s/core.bundle", mac);
  char *args[] = {exe, url, NULL};
  size_t ne = 0; while (environ[ne]) ne++;
  char **env = calloc(ne + 3, sizeof *env); memcpy(env, environ, ne * sizeof *env);
  char e1[PATH_MAX + 16], e2[PATH_MAX + 16]; snprintf(e1, sizeof e1, "FLASH_CORE=%s", coreb); snprintf(e2, sizeof e2, "FLASH_SHM=%s", S->shmpath);
  env[ne] = e1; env[ne + 1] = e2;
  snprintf(S->url, sizeof S->url, "%s", url);
  int rc = getenv("FLASH_FORCE_BROKER") ? 1 : posix_spawn(&S->child, exe, NULL, NULL, args, env); free(env);
  LOG("spawn rc=%d pid=%d", rc, (int)S->child);
  if (rc != 0 && tcp_if) { S->child = 0; net_start(S); }
  in_if->RequestInputEvents(i, PP_INPUTEVENT_CLASS_MOUSE | PP_INPUTEVENT_CLASS_WHEEL | PP_INPUTEVENT_CLASS_KEYBOARD);
  schedule(S, 4);
}

static PP_Bool DidCreate(PP_Instance i, uint32_t argc, const char *argn[], const char *argv[]) {
  const char *src = NULL, *fv = NULL; static char oid[128]; oid[0] = 0;
  for (uint32_t k = 0; k < argc; k++) {
    if (!strcasecmp(argn[k], "id") || (!oid[0] && !strcasecmp(argn[k], "name"))) snprintf(oid, sizeof oid, "%s", argv[k]);
    if (!strcasecmp(argn[k], "src")) src = argv[k];
    if (!strcasecmp(argn[k], "flashvars")) fv = argv[k];
  }
  LOG("DidCreate inst=%d src=%s flashvars=%s", (int)i, src ? src : "(null)", fv ? fv : "(null)");
  if (!src || !*src) return PP_TRUE;  // nothing to play (probe instance)
  char url[8192]; snprintf(url, sizeof url, "%s", src);
  if (url_if && var_if) {  // absolute URL of the plugin source
    struct PP_Var v = url_if->GetPluginInstanceURL(i, NULL);
    if (v.type == PP_VARTYPE_STRING) { uint32_t n; const char *c = var_if->VarToUtf8(v, &n); if (c && n && n < sizeof url) { memcpy(url, c, n); url[n] = 0; } var_if->Release(v); }
    else LOG("GetPluginInstanceURL gave type %d", (int)v.type);
  }
  if (!strncmp(url, "file://", 7)) memmove(url, url + 7, strlen(url) - 6);
  else append_q(url, sizeof url, fv);
  LOG("resolved url=%s", url);
  start_instance(i, url);
  { Inst *S = find(i); if (S) snprintf(S->objid, sizeof S->objid, "%s", oid); }
  return PP_TRUE;
}
static void DidDestroy(PP_Instance i) {
  Inst *S = find(i); if (!S) return;
  for (int k = 0; k < MAXI; k++) if (insts[k] == S) insts[k] = NULL;
  S->active = 0; if (S->child > 0) kill(S->child, SIGTERM);
  if (S->net && S->sock) { tcp_if->Disconnect(S->sock); free(S->rbuf); free(S->pbuf); S->rbuf = S->pbuf = NULL; S->rcap = S->pcap = 0; }
  if (S->shm) munmap(S->shm, sizeof(FrameShm));
  unlink(S->shmpath);  // S freed by its next tick
}
static void DidChangeView(PP_Instance i, PP_Resource view) {
  Inst *S = find(i); if (!S) return;
  struct PP_Rect r; if (!view_if->GetRect(view, &r)) return;
  LOG("view inst=%d %dx%d", (int)i, r.size.width, r.size.height);
  set_want(S, r.size.width, r.size.height);
  if (S->g && r.size.width == S->size.width && r.size.height == S->size.height) return;
  if (S->g) core->ReleaseResource(S->g);
  S->size = r.size;
  set_want(S, r.size.width, r.size.height);
  S->g = g2d->Create(i, &S->size, PP_TRUE);
  inst_if->BindGraphics(i, S->g);
}
static void push_ev(Inst *S, int type, int a, int b, int c, int d) {
  if (S->net) { InEv e = {type, a, b, c, d}; net_send(S, M_INPUT, &e, sizeof e); return; }
  if (!S->shm) return;
  uint32_t h = atomic_load(&S->shm->in_head);
  if (h - atomic_load(&S->shm->in_tail) >= RING_N) return;
  S->shm->ring[h % RING_N] = (InEv){type, a, b, c, d};
  atomic_store(&S->shm->in_head, h + 1);
}
static PP_Bool HandleInputEvent(PP_Instance i, PP_Resource ev) {
  Inst *S = find(i); LOG("input inst=%d type=%d S=%p shm=%p", (int)i, (int)in_if->GetType(ev), (void*)S, S ? (void*)S->shm : NULL); if (!S || (!S->shm && !S->net)) return PP_FALSE;
  if (S->shm) { S->shm->view_w = S->size.width; S->shm->view_h = S->size.height; }
  uint32_t m = in_if->GetModifiers(ev);
  switch (in_if->GetType(ev)) {
    case PP_INPUTEVENT_TYPE_MOUSEDOWN: case PP_INPUTEVENT_TYPE_MOUSEUP: case PP_INPUTEVENT_TYPE_MOUSEMOVE: case PP_INPUTEVENT_TYPE_MOUSEENTER: {
      struct PP_Point p = mouse_if->GetPosition(ev); int t = in_if->GetType(ev);
      push_ev(S, t == PP_INPUTEVENT_TYPE_MOUSEDOWN ? EV_MDOWN : t == PP_INPUTEVENT_TYPE_MOUSEUP ? EV_MUP : EV_MMOVE, p.x, p.y, mouse_if->GetButton(ev), m);
      return PP_TRUE; }
    case PP_INPUTEVENT_TYPE_MOUSELEAVE: push_ev(S, EV_MLEAVE, 0, 0, 0, m); return PP_TRUE;
    case PP_INPUTEVENT_TYPE_WHEEL: { struct PP_FloatPoint d = wheel_if->GetDelta(ev); push_ev(S, EV_WHEEL, (int)(d.x * 100), (int)(d.y * 100), 0, m); return PP_TRUE; }
    case PP_INPUTEVENT_TYPE_RAWKEYDOWN: case PP_INPUTEVENT_TYPE_KEYDOWN: {
      /* real keyboards send RAWKEYDOWN then CHAR; synthetic events send KEYDOWN only: accept either, once per press */
      static uint32_t raw_code; uint32_t kc = key_if->GetKeyCode(ev);
      if (in_if->GetType(ev) == PP_INPUTEVENT_TYPE_RAWKEYDOWN) raw_code = kc;
      else if (raw_code == kc) return PP_TRUE;
      push_ev(S, EV_KDOWN, kc, 0, 0, m); return PP_TRUE; }
    case PP_INPUTEVENT_TYPE_KEYUP: push_ev(S, EV_KUP, key_if->GetKeyCode(ev), 0, 0, m); return PP_TRUE;
    case PP_INPUTEVENT_TYPE_CHAR: return PP_TRUE;
    default: return PP_FALSE;
  }
}
static struct PPP_InputEvent_0_1 ppp_input = {HandleInputEvent};
static void DidChangeFocus(PP_Instance i, PP_Bool f) {}
/* a .swf opened as the top-level document: take the URL from the response, the core fetches the SWF itself */
static PP_Bool HandleDocumentLoad(PP_Instance i, PP_Resource l) {
  if (find(i)) return PP_TRUE;
  const struct PPB_URLLoader_1_0 *ul = g_get(PPB_URLLOADER_INTERFACE_1_0); const struct PPB_URLResponseInfo_1_0 *ri = g_get(PPB_URLRESPONSEINFO_INTERFACE_1_0);
  if (!ul || !ri || !var_if) return PP_FALSE;
  PP_Resource resp = ul->GetResponseInfo(l); if (!resp) return PP_FALSE;
  struct PP_Var v = ri->GetProperty(resp, PP_URLRESPONSEPROPERTY_URL);
  char url[8192] = ""; if (v.type == PP_VARTYPE_STRING) { uint32_t n; const char *c = var_if->VarToUtf8(v, &n); if (c && n < sizeof url) { memcpy(url, c, n); url[n] = 0; } var_if->Release(v); }
  core->ReleaseResource(resp);
  LOG("HandleDocumentLoad inst=%d url=%s", (int)i, url);
  if (!*url) return PP_FALSE;
  ul->Close(l);
  if (!strncmp(url, "file://", 7)) memmove(url, url + 7, strlen(url) - 6);
  start_instance(i, url);
  return PP_TRUE;
}
static struct PPP_Instance_1_1 ppp_inst = {DidCreate, DidDestroy, DidChangeView, DidChangeFocus, HandleDocumentLoad};


static void sandbox_probe(void) {
  const char *ifs[] = {"PPB_TCPSocket_Private;0.5", "PPB_TCPSocket_Private;0.4", "PPB_TCPSocket;1.1", "PPB_TCPSocket;1.0", "PPB_UDPSocket;1.2", "PPB_Flash;13.0", "PPB_Flash;12.0", "PPB_Flash_File_ModuleLocal;3", "PPB_FlashFile_ModuleLocal;3", "PPB_Flash_File_FileRef;2", "PPB_Flash_Clipboard;5.0", "PPB_Flash_Menu;0.2", "PPB_Flash_Fullscreen;1.0", "PPB_Instance_Private;0.1", "PPB_HostResolver_Private;0.1", "PPB_NetAddress_Private;1.1", "PPB_Flash_DRM;1.1", "PPB_Flash_MessageLoop;0.1", "PPB_URLLoader;1.0", "PPB_FileIO;1.2", "PPB_FileSystem;1.0", NULL};
  for (int i = 0; ifs[i]; i++) LOG("PROBE iface %s = %p", ifs[i], g_get(ifs[i]));
  int fd = open("/tmp/shimprobe-w", O_CREAT | O_WRONLY, 0600); LOG("PROBE tmp-write fd=%d errno=%d", fd, fd < 0 ? errno : 0); if (fd >= 0) close(fd);
  fd = open("/etc/hosts", O_RDONLY); LOG("PROBE read /etc/hosts fd=%d", fd);
  fd = shm_open("/shimprobe", O_CREAT | O_RDWR, 0600); LOG("PROBE shm_open create fd=%d errno=%d", fd, fd < 0 ? errno : 0);
  fd = shm_open("/shimprobe-nonexist", O_RDWR, 0600); LOG("PROBE shm_open existing-missing errno=%d", errno);
  DIR *d = opendir("/tmp"); LOG("PROBE opendir /tmp=%p", (void *)d);
  int sfd = socket(AF_UNIX, SOCK_STREAM, 0); struct sockaddr_un a = {0}; a.sun_family = AF_UNIX; strcpy(a.sun_path, "/tmp/shimprobe.sock");
  int r = connect(sfd, (struct sockaddr *)&a, sizeof a); LOG("PROBE unix connect r=%d errno=%d (2=ENOENT means allowed-but-absent)", r, errno);
  const char *names[] = {"com.apple.coreservices.launchservicesd", "com.apple.windowserver.active", "com.apple.xpc.launchd.domain.pid.1", "com.apple.system.notification_center", "com.apple.lsd.mapdb", "com.apple.SystemConfiguration.configd", NULL};
  for (int i = 0; names[i]; i++) { mach_port_t p = MACH_PORT_NULL; kern_return_t kr = bootstrap_look_up(bootstrap_port, names[i], &p); LOG("PROBE mach %s kr=%d", names[i], kr); }
  pid_t pid; char *av[] = {"/bin/echo", "x", NULL}; int rc = posix_spawn(&pid, "/bin/echo", NULL, NULL, av, environ); LOG("PROBE spawn /bin/echo rc=%d", rc);
  rc = system("true"); LOG("PROBE system rc=%d", rc);
}
extern char **environ;
__attribute__((visibility("default"))) int32_t PPP_InitializeModule(PP_Module m, PPB_GetInterface g) {
  g_get = g;
  core = g(PPB_CORE_INTERFACE_1_0); g2d = g(PPB_GRAPHICS_2D_INTERFACE_1_1); img = g(PPB_IMAGEDATA_INTERFACE_1_0);
  inst_if = g(PPB_INSTANCE_INTERFACE_1_0); view_if = g(PPB_VIEW_INTERFACE_1_2);
  tcp_if = g(PPB_TCPSOCKET_PRIVATE_INTERFACE_0_5);
  ipriv = g(PPB_INSTANCE_PRIVATE_INTERFACE_0_1); vdep = g(PPB_VAR_DEPRECATED_INTERFACE_0_3); fml = g(PPB_FLASH_MESSAGELOOP_INTERFACE_0_1);
  LOG("ei ifaces: instance_private=%p var_deprecated=%p flash_messageloop=%p", (void *)ipriv, (void *)vdep, (void *)fml);
  var_if = g(PPB_VAR_INTERFACE_1_2); url_if = g(PPB_URLUTIL_DEV_INTERFACE_0_7);
  in_if = g(PPB_INPUT_EVENT_INTERFACE_1_0); mouse_if = g(PPB_MOUSE_INPUT_EVENT_INTERFACE_1_1); key_if = g(PPB_KEYBOARD_INPUT_EVENT_INTERFACE_1_2); wheel_if = g(PPB_WHEEL_INPUT_EVENT_INTERFACE_1_0);
  LOG("url_util=%p var=%p", url_if, var_if); LOG("init core=%p g2d=%p img=%p inst=%p view=%p", core, g2d, img, inst_if, view_if);
  if (getenv("SHIM_PROBE")) sandbox_probe();
  return core && g2d && img && inst_if && view_if ? PP_OK : PP_ERROR_NOINTERFACE;
}
__attribute__((visibility("default"))) void PPP_ShutdownModule(void) {}
__attribute__((visibility("default"))) const void *PPP_GetInterface(const char *n) {
  LOG("GetInterface %s", n);
  if (!strcmp(n, PPP_INSTANCE_INTERFACE_1_1)) return &ppp_inst;
  if (!strcmp(n, PPP_INPUT_EVENT_INTERFACE_0_1)) return &ppp_input;
  if (!strcmp(n, PPP_INSTANCE_PRIVATE_INTERFACE_0_1)) return &ppp_priv;
  return NULL;
}
