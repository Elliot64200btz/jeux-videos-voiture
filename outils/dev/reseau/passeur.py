"""Fait suivre http local -> https://ntfy.sh (l'atelier ne sort qu'à travers un proxy)."""
import urllib.request, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def go(self, body=None):
        r = urllib.request.Request("https://ntfy.sh" + self.path, data=body, method=self.command)
        for h in ("Firebase", "Priority", "Accept"):
            if self.headers.get(h): r.add_header(h, self.headers[h])
        try:
            a = urllib.request.urlopen(r, timeout=60)
        except urllib.error.HTTPError as e:
            a = e
        self.send_response(a.status if hasattr(a, "status") else a.code); self.send_header("Transfer-Encoding", "chunked"); self.end_headers()
        print(self.command, self.path[1:9], self.path[33:], a.status if hasattr(a, "status") else a.code, flush=True)
        while True:
            line = a.readline()
            if not line: break
            try: self.wfile.write(b"%x\r\n%s\r\n" % (len(line), line)); self.wfile.flush()
            except OSError: return
        self.wfile.write(b"0\r\n\r\n")
    def do_GET(self): self.go()
    def do_POST(self): self.go(self.rfile.read(int(self.headers.get("Content-Length", 0))))
ThreadingHTTPServer(("127.0.0.1", 8090), H).serve_forever()
