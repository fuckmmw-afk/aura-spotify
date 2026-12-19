"""Aura's SHARP scenes: the phone sends a cover, GitHub Actions (.github/workflows/sharp-scenes.yml) turns it into a
3D Gaussian scene with Apple's SHARP, this server hands the file out.

  POST /aura/sharp/api/request?key=<40 hex>   body: the cover, JPEG or PNG (≤ 4 MB)
  GET  /aura/sharp/api/status?key=<40 hex>    {"state": "none|queued|running|done|failed", ...}
  GET  /aura/sharp/g/<key>.gsz                the scene (nginx, static)
  GET  /aura/sharp/in/<key>.jpg               the cover while its run fetches it (nginx, static)

Stdlib only. Runs as aura-sharp.service; the worker thread dispatches the workflow with `gh` and fetches its
artifacts when it ends.
"""
import calendar, json, os, re, shutil, subprocess, sys, tempfile, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

PORT = int(os.environ.get("SHARP_PORT", "8815"))
REPO = os.environ.get("SHARP_REPO", "fuckmmw-afk/aura-spotify")
WORKFLOW = "sharp-scenes.yml"
WWW = Path(os.environ.get("SHARP_WWW", "/var/www/aura/sharp"))
STATE = Path(os.environ.get("SHARP_STATE", "/var/lib/aura-sharp/state.json"))
BATCH = 8            # covers a run takes (one runner each)
RUNS = 2             # runs at once
QUEUE_MAX = 60
RUN_TIMEOUT = 40 * 60
KEEP_DAYS = 60       # scenes nobody asked for again are dropped
KEY = re.compile(r"^[0-9a-f]{40}$")

lock = threading.Lock()
jobs = {}            # key -> {"state", "since", "run", "tries"}
runs = {}            # run id (or "pending-<t>") -> {"keys", "started"}


def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)


def save():
    STATE.parent.mkdir(parents=True, exist_ok=True)
    tmp = STATE.with_suffix(".tmp")
    tmp.write_text(json.dumps({"jobs": jobs, "runs": runs}))
    tmp.replace(STATE)


def load():
    global jobs, runs
    try:
        d = json.loads(STATE.read_text())
        jobs, runs = d.get("jobs", {}), d.get("runs", {})
    except Exception:
        jobs, runs = {}, {}


def scene(key):
    return WWW / "g" / f"{key}.gsz"


def status_of(key):
    if scene(key).exists():
        os.utime(scene(key))
        return {"state": "done", "bytes": scene(key).stat().st_size}
    j = jobs.get(key)
    if not j:
        return {"state": "none"}
    out = {"state": j["state"], "since": int(time.time() - j["since"])}
    if j["state"] == "queued":
        queued = sorted((v["since"], k) for k, v in jobs.items() if v["state"] == "queued")
        out["position"] = [k for _, k in queued].index(key) + 1
    return out


class Handler(BaseHTTPRequestHandler):
    def reply(self, code, body):
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def key(self):
        k = parse_qs(urlparse(self.path).query).get("key", [""])[0].lower()
        return k if KEY.match(k) else None

    def do_GET(self):
        if not urlparse(self.path).path.endswith("/status"):
            return self.reply(404, {"error": "not found"})
        k = self.key()
        if not k:
            return self.reply(400, {"error": "key"})
        with lock:
            return self.reply(200, status_of(k))

    def do_POST(self):
        if not urlparse(self.path).path.endswith("/request"):
            return self.reply(404, {"error": "not found"})
        k = self.key()
        n = int(self.headers.get("Content-Length") or 0)
        if not k or n < 1000 or n > 4 << 20:
            return self.reply(400, {"error": "key or size"})
        body = self.rfile.read(n)
        if not (body[:3] == b"\xff\xd8\xff" or body[:8] == b"\x89PNG\r\n\x1a\n"):
            return self.reply(400, {"error": "not a picture"})
        with lock:
            st = status_of(k)
            if st["state"] in ("done", "queued", "running"):
                return self.reply(200, st)
            if st["state"] == "failed" and jobs[k].get("tries", 0) >= 2:
                return self.reply(200, st)
            if sum(1 for v in jobs.values() if v["state"] == "queued") >= QUEUE_MAX:
                return self.reply(503, {"state": "busy"})
            (WWW / "in").mkdir(parents=True, exist_ok=True)
            ext = "jpg" if body[:3] == b"\xff\xd8\xff" else "png"
            (WWW / "in" / f"{k}.{ext}").write_bytes(body)
            tries = jobs.get(k, {}).get("tries", 0)
            jobs[k] = {"state": "queued", "since": time.time(), "tries": tries, "ext": ext}
            save()
            log("queued", k[:10], len(body))
            return self.reply(202, status_of(k))

    def log_message(self, *a):
        pass


def gh(*args, check=True, capture=True):
    r = subprocess.run(["gh", *args], capture_output=capture, text=True, timeout=600)
    if check and r.returncode:
        raise RuntimeError(f"gh {' '.join(args[:3])}: {r.stderr.strip()[:300]}")
    return r.stdout


def dispatch(keys):
    started = time.time()
    # Only keys go into the run's inputs (public in the run's page): the run finds the covers beside the models
    # (the AURA_MODELS_URL secret), at /aura/sharp/in.
    covers = [{"key": k, "ext": jobs[k].get("ext", "jpg")} for k in keys]
    gh("workflow", "run", WORKFLOW, "-R", REPO, "-f", f"covers={json.dumps(covers)}")
    # The run the dispatch made: the newest of this workflow created after it.
    for _ in range(20):
        time.sleep(4)
        out = gh("run", "list", "-R", REPO, "-w", WORKFLOW, "-e", "workflow_dispatch", "-L", "10",
                 "--json", "databaseId,createdAt")
        for r in json.loads(out):
            t = calendar.timegm(time.strptime(r["createdAt"], "%Y-%m-%dT%H:%M:%SZ"))
            if t >= started - 5 and str(r["databaseId"]) not in runs:
                return str(r["databaseId"])
    raise RuntimeError("the dispatched run did not show up")


def collect(run_id, keys):
    with tempfile.TemporaryDirectory() as tmp:
        gh("run", "download", run_id, "-R", REPO, "-D", tmp, check=False)
        (WWW / "g").mkdir(parents=True, exist_ok=True)
        for k in keys:
            found = list(Path(tmp).rglob(f"{k}.gsz"))
            if found and found[0].stat().st_size > 1000 and found[0].read_bytes()[:4] == b"AGS1":
                shutil.move(str(found[0]), scene(k))
                os.chmod(scene(k), 0o644)
                jobs.pop(k, None)
                log("done", k[:10], scene(k).stat().st_size)
            else:
                j = jobs.get(k)
                if j:
                    j["state"] = "failed"
                    j["tries"] = j.get("tries", 0) + 1
                    j["since"] = time.time()
                    log("failed", k[:10])
            for ext in ("jpg", "png"):
                (WWW / "in" / f"{k}.{ext}").unlink(missing_ok=True)


def tick():
    with lock:
        # runs that ended
        for rid, r in list(runs.items()):
            if rid.startswith("pending"):
                continue
            try:
                out = json.loads(gh("run", "view", rid, "-R", REPO, "--json", "status,conclusion"))
            except Exception as e:
                log("view", rid, e)
                continue
            late = time.time() - r["started"] > RUN_TIMEOUT
            if out["status"] == "completed" or late:
                if late and out["status"] != "completed":
                    gh("run", "cancel", rid, "-R", REPO, check=False)
                collect(rid, r["keys"])
                runs.pop(rid)
                log("run", rid, out.get("conclusion") or "timeout")
                save()
        # failed covers may be asked again; stale queued ones (phone gone) are dropped after a day
        for k, j in list(jobs.items()):
            if j["state"] == "queued" and time.time() - j["since"] > 86400:
                jobs.pop(k)
        # new runs
        while len(runs) < RUNS:
            queued = sorted((v["since"], k) for k, v in jobs.items() if v["state"] == "queued")
            if not queued:
                break
            keys = [k for _, k in queued[:BATCH]]
            for k in keys:
                jobs[k]["state"] = "running"
                jobs[k]["since"] = time.time()
            save()
            try:
                rid = dispatch(keys)
            except Exception as e:
                log("dispatch", e)
                for k in keys:
                    jobs[k]["state"] = "queued"
                save()
                break
            runs[rid] = {"keys": keys, "started": time.time()}
            log("run", rid, "for", len(keys))
            save()


def sweep():
    cutoff = time.time() - KEEP_DAYS * 86400
    for f in (WWW / "g").glob("*.gsz"):
        if f.stat().st_mtime < cutoff:
            f.unlink(missing_ok=True)


def worker():
    last_sweep = 0
    while True:
        try:
            tick()
            if time.time() - last_sweep > 3600:
                sweep()
                last_sweep = time.time()
        except Exception as e:
            log("worker", e)
        time.sleep(15)


if __name__ == "__main__":
    load()
    for d in ("g", "in"):
        (WWW / d).mkdir(parents=True, exist_ok=True)
    threading.Thread(target=worker, daemon=True).start()
    log("listening on", PORT, "repo", REPO)
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
