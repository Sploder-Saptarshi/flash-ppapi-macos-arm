#!/usr/bin/env python3
"""Tiny server for the cookie test. /t.swf (the SWF), /page.html (embeds it), /check (ok=1 iff Cookie has sid=electron123;
always answers Set-Cookie fromflash=yes), /log (prints requests' Cookie headers)."""
import http.server, sys, os
SWF = open(sys.argv[1], 'rb').read()
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, f, *a): sys.stderr.write('[srv] ' + (f % a) + '\n')
    def do_GET(self):
        ck = self.headers.get('Cookie', '')
        sys.stderr.write('[srv] %s Cookie: %s\n' % (self.path, ck)); sys.stderr.flush()
        if self.path.startswith('/t.swf'): b, t, extra = SWF, 'application/x-shockwave-flash', []
        elif self.path.startswith('/page.html'):
            b = b"<html><body style='margin:0'><embed type='application/x-shockwave-flash' src='/t.swf' width=400 height=300></body></html>"; t = 'text/html'; extra = []
        elif self.path.startswith('/check'): b = b'ok=1&' if 'sid=electron123' in ck else b'ok=0&'; t = 'application/x-www-form-urlencoded'; extra = [('Set-Cookie', 'fromflash=yes; Path=/')]
        else: b, t, extra = b'', 'text/plain', []
        self.send_response(200); self.send_header('Content-Type', t); self.send_header('Content-Length', str(len(b)))
        for k, v in extra: self.send_header(k, v)
        self.end_headers(); self.wfile.write(b)
http.server.ThreadingHTTPServer(('127.0.0.1', 8099), H).serve_forever()
