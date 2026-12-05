"""Expired sign-in journey with a fake CLAUDE_CONFIG_DIR and a local mock server (no real sign-in):
the usage request is rejected and renewal is refused -> "expired", no further requests while
nothing changes; Claude Code rewrites the credentials file -> noticed without a restart.

Run (quit the installed widget first): python rust/scripts/expired_signin_test.py <exe>
"""
import ctypes, json, os, subprocess, sys, tempfile, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

exe = sys.argv[1]
u = ctypes.windll.user32
REQS = []


class H(BaseHTTPRequestHandler):
    def do_POST(self):  # token renewal always fails -> "expired"
        REQS.append((time.time(), "POST"))
        self.rfile.read(int(self.headers.get("Content-Length", 0)))
        self.send_response(400); self.end_headers()

    def do_GET(self):
        REQS.append((time.time(), self.path))
        if "old-at" in self.headers.get("Authorization", ""):
            self.send_response(401); self.end_headers(); return
        body = json.dumps({"five_hour": {"utilization": 12.0, "resets_at": None},
                           "seven_day": {"utilization": 34.0, "resets_at": None}}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


srv = ThreadingHTTPServer(("127.0.0.1", 0), H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
port = srv.server_address[1]

tmp = tempfile.mkdtemp(prefix="cuw-firstrun-")
data = os.path.join(tmp, "data"); os.makedirs(data)
cc = os.path.join(tmp, "claude-config")  # doesn't exist yet
proj = os.path.join(tmp, "projects"); os.makedirs(proj)
json.dump({"autostart_initialized": True}, open(os.path.join(data, "state.json"), "w"))
env = dict(os.environ, CUW_DATA_DIR=data, CLAUDE_CONFIG_DIR=cc, CUW_PROJECTS_DIR=proj,
           CUW_USAGE_URL=f"http://127.0.0.1:{port}/usage")
for k in ("CUW_CREDS_PATH", "CUW_TOKEN_URL", "CUW_DEMO_SCENARIO"):
    env.pop(k, None)


def log():
    p = os.path.join(data, "widget.log")
    return open(p, encoding="utf-8").read() if os.path.exists(p) else ""


def tooltip_status():
    # the tray tooltip / taskbar title isn't scriptable; read the log and request count instead
    return log()


res = []
env["CUW_TOKEN_URL"] = f"http://127.0.0.1:{port}/token"
os.makedirs(cc)
exp = int((time.time() + 3600) * 1000)
def creds(at):
    json.dump({"claudeAiOauth": {"accessToken": at, "refreshToken": "rt-x", "expiresAt": exp,
                                 "subscriptionType": "pro"}}, open(os.path.join(cc, ".credentials.json"), "w"))
creds("old-at")
p = subprocess.Popen([exe], env=env)
time.sleep(6)
n0 = len(REQS)
res.append(("rejected sign-in -> renewal tried and failed", n0 >= 2, f"{n0} req"))
time.sleep(25)  # past MIN_GAP; nothing changed, so no new request (interval is 120 s)
res.append(("no retries while nothing changes", len(REQS) == n0, f"{len(REQS)-n0} new"))
creds("new-at")  # what `claude` does when it renews
t0 = time.time()
while time.time() - t0 < 15 and not any(r[1] == "/usage" and r[0] > t0 for r in REQS):
    time.sleep(0.25)
dt = time.time() - t0
ok = any(r[1] == "/usage" and r[0] > t0 for r in REQS)
res.append(("renewed file noticed without restart", ok, f"{dt:.1f} s"))
lg = log()
res.append(("log says the file changed", "credentials file changed" in lg, ""))
res.append(("token never in the log", "old-at" not in lg and "new-at" not in lg and "rt-x" not in lg, ""))
u.PostMessageW(u.FindWindowW("ClaudeUsageWidgetHost", None), 0x10, 0, 0)
try:
    p.wait(6)
except subprocess.TimeoutExpired:
    p.kill()
srv.shutdown()
for n, ok, d in res:
    print(("PASS " if ok else "FAIL ") + n + (f"  [{d}]" if d else ""))
print(f"{sum(ok for _, ok, _ in res)}/{len(res)} passed; files in {tmp}")
