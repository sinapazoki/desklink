#!/usr/bin/env python3
"""DeskLink remote wake (Wake-on-LAN through a helper on the same network).

Devices that may be woken register their MAC addresses; "waker" devices (a PC or phone
left on in the same network) poll for jobs and send the magic packet on their LAN.
Devices count as the same network when they reach this server from the same public IP.

Listens on 127.0.0.1:21130 behind nginx (/wol/). Stdlib only. State: /var/lib/desklink-wol.
"""
import hashlib, json, os, re, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

STATE = os.environ.get("WOL_STATE", "/var/lib/desklink-wol/state.json")
LISTEN = ("127.0.0.1", int(os.environ.get("WOL_PORT", "21130")))
WAKER_ALIVE = 90          # a waker that polled within this many seconds is usable
WAKE_GAP = 20             # at most one wake request per target per this many seconds
FORGET = 120 * 86400      # forget devices not seen for 120 days

ID_RE = re.compile(r"^[0-9A-Za-z_-]{3,40}$")
MAC_RE = re.compile(r"^[0-9A-F]{2}(:[0-9A-F]{2}){5}$")
TOKEN_RE = re.compile(r"^[0-9A-Za-z_-]{16,80}$")

lock = threading.Lock()
db = {"dev": {}}  # id -> {tok, ip, seen, macs, target, waker, wseen, jobs, last_wake}


def load():
    global db
    try:
        with open(STATE) as f:
            db = json.load(f)
    except Exception:
        db = {"dev": {}}


def save():
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    tmp = STATE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(db, f)
    os.replace(tmp, STATE)


def h(tok):
    return hashlib.sha256(tok.encode()).hexdigest()


def auth(d, body):
    """Return the device record if id/token are valid (first use claims the id)."""
    i, tok = str(body.get("id", "")), str(body.get("token", ""))
    if not ID_RE.match(i) or not TOKEN_RE.match(tok):
        return None, None
    rec = d.get(i)
    if rec is None:
        rec = d[i] = {"tok": h(tok), "macs": [], "target": False, "waker": False,
                      "jobs": [], "seen": 0, "wseen": 0, "ip": "", "last_wake": 0}
    elif rec["tok"] != h(tok):
        return None, None
    return i, rec


def wakers_for(d, tid, now):
    t = d.get(tid)
    if not t or not t.get("target") or not t.get("macs"):
        return []
    return [i for i, r in d.items()
            if i != tid and r.get("waker") and r.get("ip") == t.get("ip")
            and now - r.get("wseen", 0) <= WAKER_ALIVE]


class H(BaseHTTPRequestHandler):
    server_version = "desklink-wol"

    def log_message(self, *a):
        pass

    def reply(self, code, obj):
        b = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def do_POST(self):
        try:
            n = int(self.headers.get("Content-Length", "0"))
            if n <= 0 or n > 4096:
                return self.reply(413, {"error": "size"})
            body = json.loads(self.rfile.read(n))
            if not isinstance(body, dict):
                raise ValueError
        except Exception:
            return self.reply(400, {"error": "bad request"})
        ip = self.headers.get("X-Real-IP", "") or self.client_address[0]
        path = self.path.rstrip("/").rsplit("/", 1)[-1]
        now = int(time.time())
        with lock:
            d = db["dev"]
            if path == "register":
                i, rec = auth(d, body)
                if not i:
                    return self.reply(403, {"error": "auth"})
                macs = [str(m).upper().replace("-", ":") for m in (body.get("macs") or [])][:8]
                rec["macs"] = [m for m in macs if MAC_RE.match(m) and m != "00:00:00:00:00:00"]
                rec["target"] = bool(body.get("target")) and bool(rec["macs"])
                rec["waker"] = bool(body.get("waker"))
                rec["ip"], rec["seen"] = ip, now
                if rec["waker"]:
                    rec["wseen"] = now
                save()
                return self.reply(200, {"ok": True})
            if path == "poll":
                i, rec = auth(d, body)
                if not i:
                    return self.reply(403, {"error": "auth"})
                rec["ip"], rec["seen"] = ip, now
                jobs = rec.get("jobs", []) if rec.get("waker") else []
                rec["jobs"] = []
                if rec.get("waker"):
                    rec["wseen"] = now
                group = [x for x, r in d.items() if x != i and r.get("target")
                         and r.get("ip") == ip]
                return self.reply(200, {"macs": jobs, "targets": group})
            if path == "status":
                ids = [str(x) for x in (body.get("ids") or [])][:200]
                return self.reply(200, {"ready": [x for x in ids if wakers_for(d, x, now)]})
            if path == "wake":
                tid = str(body.get("id", ""))
                t = d.get(tid)
                ws = wakers_for(d, tid, now)
                if not ws:
                    return self.reply(409, {"error": "nowaker"})
                if now - t.get("last_wake", 0) < WAKE_GAP:
                    return self.reply(200, {"ok": True, "via": ws[0], "again": True})
                t["last_wake"] = now
                for w in ws:
                    jobs = d[w].setdefault("jobs", [])
                    for m in t["macs"]:
                        if m not in jobs:
                            jobs.append(m)
                    d[w]["jobs"] = jobs[-16:]
                return self.reply(200, {"ok": True, "via": ws[0]})
        return self.reply(404, {"error": "not found"})


def gc():
    while True:
        time.sleep(3600)
        with lock:
            now = int(time.time())
            for i in [i for i, r in db["dev"].items() if now - r.get("seen", 0) > FORGET]:
                del db["dev"][i]
            save()


if __name__ == "__main__":
    load()
    threading.Thread(target=gc, daemon=True).start()
    ThreadingHTTPServer(LISTEN, H).serve_forever()
