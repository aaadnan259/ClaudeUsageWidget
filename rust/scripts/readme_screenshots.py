"""README screenshots for Windows (docs/images/windows/), from --demo with made-up Claude Code
logs, so no personal data or real working hours appear. Each shot is its own demo instance with
its own temporary CUW_DATA_DIR (theme, view); nothing of the user's is read or written.
The installed widget holds the single-instance lock, so it is quit first and restarted at the
end, whatever happens. ONLY_SETTINGS=1 retakes just the two settings shots.

Run: python rust/scripts/readme_screenshots.py <built exe> <installed exe> <out dir>
Check every PNG before committing: the card's glass blurs whatever is behind it."""
import ctypes, json, os, random, shutil, subprocess, sys, tempfile, time
from ctypes import wintypes
from datetime import datetime, timedelta, timezone
from PIL import Image, ImageGrab

EXE, INSTALLED, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(OUT, exist_ok=True)
u = ctypes.windll.user32
u.FindWindowW.restype = wintypes.HWND
ctypes.windll.shcore.SetProcessDpiAwareness(2)
HOST = "ClaudeUsageWidgetHost"


def host():
    return u.FindWindowW(HOST, None)


def quit_running(wait=8):
    h = host()
    if h:
        u.PostMessageW(h, 0x10, 0, 0)
        t = time.time()
        while host() and time.time() - t < wait:
            time.sleep(0.2)
    return not host()


def make_logs(root):
    """A plausible week of Claude Code use: weekday working hours, a lighter weekend, and a
    session running right now (for 'tokens/min' and '1 active session')."""
    rnd = random.Random(7)
    proj = os.path.join(root, "C--demo-project")
    os.makedirs(proj)  # Claude Code keeps one folder per project
    now = datetime.now().astimezone()
    lines, n = [], 0

    def ev(t, tok, sess):
        nonlocal n
        n += 1
        inp = int(tok * 0.15); out = int(tok * 0.10); cw = tok - inp - out
        lines.append(json.dumps({
            "timestamp": t.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z",
            "requestId": f"req_{n:06d}", "sessionId": sess,
            "message": {"id": f"msg_{n:06d}", "usage": {"input_tokens": inp, "output_tokens": out,
                         "cache_creation_input_tokens": cw, "cache_read_input_tokens": tok * 4}}}))

    for d in range(6, -1, -1):
        day = (now - timedelta(days=d)).replace(hour=0, minute=0, second=0, microsecond=0)
        weekend = day.weekday() >= 5
        blocks = [(10, 2)] if weekend else [(9, 3), (14, 3), (20, 2)]
        for h0, length in blocks:
            if weekend and rnd.random() < 0.4:
                continue
            for h in range(h0, h0 + length):
                start = day + timedelta(hours=h)
                if start > now - timedelta(minutes=15):
                    continue
                for _ in range(rnd.randint(8, 22)):
                    ev(start + timedelta(minutes=rnd.uniform(0, 59)), rnd.randint(3000, 9000), f"s{d}{h0}")
    for i in range(40):  # the session running now
        ev(now - timedelta(seconds=rnd.uniform(5, 290)), rnd.randint(2000, 6000), "s-now")
    lines.sort(key=lambda l: json.loads(l)["timestamp"])
    open(os.path.join(proj, "demo.jsonl"), "w").write("\n".join(lines) + "\n")


def grab(hwnd, name):
    r = wintypes.RECT()
    u.GetWindowRect(hwnd, ctypes.byref(r))
    im = ImageGrab.grab(bbox=(r.left, r.top, r.right, r.bottom), all_screens=True)
    im.save(os.path.join(OUT, name))
    print("saved", name, im.size)
    return im


def run(name_card=None, theme="dark", view="rings", scenario=None, settings=False, pill=None):
    data = tempfile.mkdtemp(prefix="cuw-shot-")
    json.dump({"theme": theme, **({"show_only_when_using": False} if pill else {})}, open(os.path.join(data, "config.json"), "w"))
    json.dump({"view": view, "autostart_initialized": True}, open(os.path.join(data, "state.json"), "w"))
    env = dict(os.environ, CUW_DATA_DIR=data, CUW_PROJECTS_DIR=LOGS, CUW_DEMO_STILL="1")
    for k in ("CUW_DEMO_SCENARIO", "CUW_DEMO_OFFLINE", "CUW_CREDS_PATH", "CUW_USAGE_URL", "CUW_TOKEN_URL"):
        env.pop(k, None)
    if scenario:
        env["CUW_DEMO_SCENARIO"] = scenario
    p = subprocess.Popen([EXE, "--demo"], env=env)
    try:
        time.sleep(9)
        if pill:
            return grab(u.FindWindowW(None, "ClaudeUsagePill"), pill)
        u.PostMessageW(host(), 0x8003, 0, 0)
        time.sleep(3)
        card = u.FindWindowW(None, "ClaudeUsageCard")
        if settings:
            r = wintypes.RECT(); u.GetWindowRect(card, ctypes.byref(r))
            k = (r.right - r.left) / 360.0
            x, y = int((360 - 20 - 15) * k), int((18 + 15) * k)
            lp = (y << 16) | x
            u.PostMessageW(card, 0x0200, 0, lp); time.sleep(0.2)   # move
            u.PostMessageW(card, 0x0201, 1, lp); time.sleep(0.05)  # down
            u.PostMessageW(card, 0x0202, 0, lp); time.sleep(1.5)   # up
            # move the pointer state off the controls so nothing shows hovered
            u.PostMessageW(card, 0x0200, 0, (5 << 16) | 5); time.sleep(0.6)
        grab(card, name_card)
    finally:
        h = host()
        if h:
            u.PostMessageW(h, 0x10, 0, 0)
        try:
            p.wait(8)
        except subprocess.TimeoutExpired:
            p.kill()
        shutil.rmtree(data, ignore_errors=True)
        time.sleep(1)


LOGS = tempfile.mkdtemp(prefix="cuw-shot-logs-")
was_running = bool(host())
if was_running and not quit_running():
    sys.exit("the installed widget didn't quit; nothing done")
try:
    make_logs(LOGS)
    if os.environ.get("ONLY_SETTINGS"):
        for theme, sfx in (("dark", ""), ("light", "-light")):
            run(f"card-settings{sfx}.png", theme, "rings", settings=True)
        raise SystemExit
    for theme, sfx in (("dark", ""), ("light", "-light")):
        run(f"card-rings{sfx}.png", theme, "rings")
        run(f"card-bars{sfx}.png", theme, "bars")
        run(f"card-settings{sfx}.png", theme, "rings", settings=True)
    for sc in ("setup", "signin", "expired"):
        run(f"first-run-{sc}.png", "dark", "rings", scenario=sc)
    pills = [run(theme="dark", pill=f"_pill-{sc or 'ok'}.png", scenario=sc) for sc in (None, "warn", "crit")]
    shutil.copy(os.path.join(OUT, "_pill-ok.png"), os.path.join(OUT, "pill.png"))
    gap = 24
    w = sum(p.width for p in pills) + gap * (len(pills) - 1)
    strip = Image.new("RGBA", (w, max(p.height for p in pills)), (0, 0, 0, 0))
    x = 0
    for p in pills:
        strip.paste(p, (x, 0)); x += p.width + gap
    strip.save(os.path.join(OUT, "pill-states.png"))
    print("saved pill-states.png", strip.size)
    for f in os.listdir(OUT):
        if f.startswith("_pill-"):
            os.remove(os.path.join(OUT, f))
finally:
    shutil.rmtree(LOGS, ignore_errors=True)
    if was_running:
        subprocess.Popen([INSTALLED], creationflags=0x00000008)  # DETACHED_PROCESS
        time.sleep(3)
        print("installed widget restarted:", bool(host()))
