"""Faux Internet pour les essais : service de messages (comme ntfy) et deux services STUN."""
import json, os, socket, struct, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ip_a, ip_b = sys.argv[1], sys.argv[2]
store, lock = {}, threading.Condition()

class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        if len(body) > 4096:
            self.send_response(413); self.send_header("Content-Length", "0"); self.end_headers(); return
        topic = self.path.strip("/")
        row = {"id": os.urandom(6).hex(), "time": int(time.time()), "event": "message", "topic": topic, "message": body.decode()}
        with lock:
            store.setdefault(topic, []).append(row); lock.notify_all()
        out = (json.dumps(row) + "\n").encode()
        self.send_response(200); self.send_header("Content-Length", str(len(out))); self.end_headers(); self.wfile.write(out)
        print("POST", topic[:8], len(body), "octets", flush=True)
    def do_GET(self):
        path, _, query = self.path.partition("?")
        q = dict(p.split("=", 1) for p in query.split("&") if "=" in p)
        topic = path.strip("/").split("/")[0]
        with lock: rows = list(store.get(topic, []))
        since = q.get("since", "")
        def after(rows):
            ids = [r["id"] for r in rows]
            return rows if since == "all" else (rows[ids.index(since) + 1:] if since in ids else [])
        if q.get("poll"):
            out = "".join(json.dumps(r) + "\n" for r in after(rows)).encode()
            self.send_response(200); self.send_header("Content-Length", str(len(out))); self.end_headers(); self.wfile.write(out); return
        self.send_response(200); self.send_header("Transfer-Encoding", "chunked"); self.end_headers()
        def push(o):
            b = (json.dumps(o) + "\n").encode()
            self.wfile.write(b"%x\r\n%s\r\n" % (len(b), b)); self.wfile.flush()
        try:
            push({"id": "x", "event": "open", "topic": topic})
            for r in after(rows): push(r)
            sent = len(rows)
            while True:
                with lock:
                    lock.wait(5)
                    fresh = store.get(topic, [])[sent:]; sent += len(fresh)
                for r in fresh: push(r)
                if not fresh: push({"id": "k", "event": "keepalive", "topic": topic})
        except OSError: pass

def stun(ip):
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.bind((ip, 3478))
    while True:
        b, who = s.recvfrom(2048)
        if len(b) < 20 or b[:2] != b"\0\1": continue
        a = bytes(x ^ y for x, y in zip(socket.inet_aton(who[0]), b[4:8]))
        attr = struct.pack("!HHBBH", 0x20, 8, 0, 1, who[1] ^ 0x2112) + a
        soft = struct.pack("!HH", 0x8022, 5) + b"essai\0\0\0"
        s.sendto(b"\1\1" + struct.pack("!H", len(attr) + len(soft)) + b[4:20] + soft + attr, who)

for ip in {ip_a, ip_b}: threading.Thread(target=stun, args=(ip,), daemon=True).start()
class Server(ThreadingHTTPServer):
    def server_bind(self):                      # sans chercher de nom de domaine : il n'y en a pas ici
        socket.socket.bind(self.socket, self.server_address); self.server_name = ip_a; self.server_port = 8080
    allow_reuse_address = True
Server((ip_a, 8080), H).serve_forever()
