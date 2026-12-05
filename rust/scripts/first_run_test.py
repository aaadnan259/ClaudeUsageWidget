"""First-run journey with a fake CLAUDE_CONFIG_DIR and a local mock server (no real sign-in):
no Claude Code folder -> "setup", no request; folder without a sign-in -> "signin", no request;
a sign-in appears -> picked up within ~10 s without a restart, one request, token never logged.

Run (quit the installed widget first): python rust/scripts/first_run_test.py <exe>
"""
import ctypes, json, os, subprocess, sys, tempfile, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

exe = sys.argv[1]
u = ctypes.windll.user32
REQS = []


class H(BaseHTTPRequestHandler):
    def do_GET(self):
        REQS.append((time.time(), self.path))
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
p = subprocess.Popen([exe], env=env)
time.sleep(5)
res.append(("no folder: no requests", len(REQS) == 0, f"{len(REQS)} req"))
os.makedirs(cc)
time.sleep(12)
res.append(("folder, no sign-in: still no requests", len(REQS) == 0, f"{len(REQS)} req"))
exp = int((time.time() + 3600) * 1000)
json.dump({"claudeAiOauth": {"accessToken": "fake-at", "refreshToken": "fake-rt", "expiresAt": exp,
                             "subscriptionType": "pro"}}, open(os.path.join(cc, ".credentials.json"), "w"))
t0 = time.time()
while time.time() - t0 < 15 and not REQS:
    time.sleep(0.25)
dt = time.time() - t0
res.append(("fake sign-in picked up without restart", bool(REQS), f"{dt:.1f} s"))
res.append(("picked up within 11 s", bool(REQS) and dt <= 11, f"{dt:.1f} s"))
time.sleep(3)
res.append(("one request, not a burst", len(REQS) == 1, f"{len(REQS)} req"))
lg = log()
res.append(("token never in the log", "fake-at" not in lg and "fake-rt" not in lg, ""))
u.PostMessageW(u.FindWindowW("ClaudeUsageWidgetHost", None), 0x10, 0, 0)
try:
    p.wait(6)
except subprocess.TimeoutExpired:
    p.kill()
srv.shutdown()
for n, ok, d in res:
    print(("PASS " if ok else "FAIL ") + n + (f"  [{d}]" if d else ""))
print(f"{sum(ok for _, ok, _ in res)}/{len(res)} passed; files in {tmp}")
