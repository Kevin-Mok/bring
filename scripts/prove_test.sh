#!/usr/bin/env bash
# Tests scripts/prove with a small fake `bring`, so every row is shown to pass and to fail.
# The fake daemon and the fake binary live only in the TempDir made here.
# usage: scripts/prove_test.sh
set -uo pipefail

dir=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/bring-prove-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/tmpdir"
out=$tmp/out
err=$tmp/err
slow=0

command -v python3 >/dev/null 2>&1 || { echo "SKIP: python3 is needed for the fake bring"; exit 1; }

cat >"$tmp/fake.py" <<'PY'
#!/usr/bin/env python3
"""A small fake `bring serve` for scripts/prove_test.sh. It is not the real daemon.

It keeps the same shape the proof reads: token files, the state JSON, an event log,
chats, tasks, worktrees and the 401/403 answers. FAKE_PROVE breaks exactly one row.
"""
import json
import os
import secrets
import shutil
import signal
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOME = os.environ.get("HOME") or sys.exit("HOME is not set")
PORT = int(os.environ.get("BRING_PORT") or "7419")
MODE = os.environ.get("FAKE_PROVE", "")
STATE = os.path.join(HOME, ".local/state/bring")
OWNER_DIR = os.path.join(STATE, "owner")
LOG = os.path.join(STATE, "events.jsonl")
WORKTREES = os.path.join(STATE, "worktrees")
TMP = os.path.join(STATE, "state.json")
LOCK = threading.Lock()

os.makedirs(OWNER_DIR, exist_ok=True)
os.chmod(OWNER_DIR, 0o700)
os.makedirs(WORKTREES, exist_ok=True)


def now_ms():
    return int(time.time() * 1000)


def token_file(path):
    if os.path.exists(path):
        with open(path) as f:
            return f.read().strip()
    value = secrets.token_hex(32)
    with open(path, "w") as f:
        f.write(value + "\n")
    os.chmod(path, 0o644 if MODE == "loose" else 0o600)
    return value


OWNER = token_file(os.path.join(OWNER_DIR, "token"))
AGENT = token_file(os.path.join(STATE, "agent.token"))

seq = 0
events = []
chats = {}
tasks = {}
projects = []


def append(kind, chat="", task="", text=""):
    global seq
    seq += 1
    event = {"seq": seq, "at_ms": now_ms(), "kind": kind, "chat": chat, "task": task, "text": text}
    events.append(event)
    with open(LOG, "a") as f:
        f.write(json.dumps(event) + "\n")
        f.flush()
        os.fsync(f.fileno())


def chat_obj(cid):
    if cid not in chats:
        chats[cid] = {
            "id": cid, "title": "", "project": "", "archived": False, "last_ms": 0,
            "brain": {"lane": "Claude", "model": "sonnet", "effort": "low"},
            "session": "", "context_tokens": 0, "busy": False, "unread": 0, "turns": [],
        }
    return chats[cid]


def fold(event):
    kind, chat, task, text = event["kind"], event["chat"], event["task"], event["text"]
    if kind == "ChatMade":
        c = chat_obj(chat)
        c["project"] = text
        c["last_ms"] = event["at_ms"]
    elif kind == "ChatTitled":
        chat_obj(chat)["title"] = text
    elif kind in ("UserSaid", "AgentText"):
        c = chat_obj(chat)
        c["turns"].append(event)
        c["last_ms"] = event["at_ms"]
        if kind == "UserSaid" and not c["title"]:
            c["title"] = text[:40]
    elif kind == "TaskAdded":
        t = json.loads(text)
        tasks[t["id"]] = t
    elif kind == "TaskStarted":
        if task in tasks:
            tasks[task]["state"] = "Running"
            tasks[task]["started_ms"] = event["at_ms"]
    elif kind == "TaskRequeued":
        if task in tasks:
            tasks[task]["state"] = "Queued"


def note_project(data):
    """Record the Git shape scripts/prove made, for prove_test.sh to check."""
    dest = os.environ.get("FAKE_PROJECT_OBS", "")
    if not dest:
        return
    path = data.get("path", "")
    checks = []
    for args in (["symbolic-ref", "--short", "HEAD"],
                 ["rev-parse", "--verify", "main"],
                 ["rev-list", "--count", "main..HEAD"]):
        done = subprocess.run(["git", "-C", path] + args,
                              capture_output=True, text=True)
        checks.append("%s rc=%d out=%s" % (" ".join(args), done.returncode,
                                           done.stdout.strip()))
    with open(dest, "a") as f:
        f.write("%s %s\n" % (path, " | ".join(checks)))
        f.flush()
        os.fsync(f.fileno())


def note_setup():
    """Record the harness state scripts/prove put in the throwaway HOME."""
    dest = os.environ.get("FAKE_PROJECT_OBS", "")
    if not dest:
        return
    paths = [
        ("claude", os.path.join(HOME, ".claude/.credentials.json")),
        ("codex", os.path.join(HOME, ".codex/auth.json")),
        ("opencode-auth", os.path.join(HOME, ".local/share/opencode/auth.json")),
        ("opencode-config", os.path.join(HOME, ".config/opencode/opencode.json")),
    ]
    with open(dest, "a") as f:
        for name, path in paths:
            f.write("harness %s exists=%d\n" % (name, 1 if os.path.exists(path) else 0))
        f.flush()
        os.fsync(f.fileno())


def write_state():
    snapshot = {
        "state": {"seq": seq, "paused": False, "notes": [], "chats": list(chats.values()),
                  "tasks": [t for t in tasks.values()]},
        "lanes": [],
        "projects": projects,
    }
    with open(TMP + ".new", "w") as f:
        f.write(json.dumps(snapshot))
    os.replace(TMP + ".new", TMP)


def load():
    if MODE == "forget":
        open(LOG, "w").close()
        shutil.rmtree(WORKTREES, ignore_errors=True)
        os.makedirs(WORKTREES, exist_ok=True)
        return
    if not os.path.exists(LOG):
        return
    with open(LOG) as f:
        for line in f:
            line = line.strip()
            if line:
                fold(json.loads(line))


def requeue():
    for tid, t in tasks.items():
        if t["state"] in ("Running", "Checking"):
            t["state"] = "Queued"
            append("TaskRequeued", task=tid)


def start_task(tid):
    with LOCK:
        t = tasks.get(tid)
        if not t or t["state"] != "Queued":
            return
        t["state"] = "Running"
        t["started_ms"] = now_ms()
        os.makedirs(os.path.join(WORKTREES, tid), exist_ok=True)
        append("TaskStarted", task=tid, text=json.dumps({"lane": "Od", "model": "m", "effort": ""}))
        write_state()


load()
requeue()
write_state()
note_setup()

if MODE == "fat":
    BALLAST = bytearray(80 * 1024 * 1024)
    BALLAST[0] = 1
if MODE == "busy":
    def burn():
        while True:
            pass
    threading.Thread(target=burn, daemon=True).start()

OWNER_ONLY = {"/v1/approve", "/v1/archive", "/v1/read", "/v1/brain", "/v1/pause",
              "/v1/project", "/v1/project/remove"}


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        return

    def reply(self, code, payload=None):
        body = b"" if payload is None else json.dumps(payload).encode()
        self.send_response(code)
        if body:
            self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if body:
            self.wfile.write(body)

    def allowed(self, path):
        if MODE == "open":
            return True
        header = self.headers.get("Authorization", "")
        if not header.startswith("Bearer "):
            return 401
        token = header[len("Bearer "):].strip()
        if token not in (OWNER, AGENT):
            return 401
        if path in OWNER_ONLY and token != OWNER:
            return 403
        return True

    def body(self):
        try:
            raw = self.rfile.read(int(self.headers.get("Content-Length", "0")))
            return json.loads(raw) if raw else {}
        except (ValueError, json.JSONDecodeError):
            return None

    def do_GET(self):
        path = self.path.split("?")[0]
        ok = self.allowed(path)
        if ok is not True:
            return self.reply(ok, {"error": "refused"})
        if path == "/v1/state":
            with LOCK:
                with open(TMP) as f:
                    return self.reply(200, json.load(f))
        if path == "/v1/events":
            since = 0
            query = self.path.split("?", 1)[1] if "?" in self.path else ""
            for part in query.split("&"):
                if part.startswith("since="):
                    try:
                        since = int(part[6:])
                    except ValueError:
                        since = 0
            with LOCK:
                return self.reply(200, [e for e in events if e["seq"] > since][:500])
        return self.reply(404, {"error": "not found"})

    def do_POST(self):
        path = self.path.split("?")[0]
        ok = self.allowed(path)
        if ok is not True:
            return self.reply(ok, {"error": "refused"})
        data = self.body()
        if data is None:
            return self.reply(422, {"error": "bad json"})
        with LOCK:
            if path == "/v1/chat":
                cid = "c%d" % (len(chats) + 1)
                append("ChatMade", chat=cid, text=data.get("project", ""))
                append("UserSaid", chat=cid, text=data.get("text", ""))
                append("AgentText", chat=cid, text="fake reply")
                write_state()
                return self.reply(200, {"id": cid})
            if path == "/v1/task":
                if not data.get("check"):
                    return self.reply(422, {"error": "a task needs a check"})
                if data.get("project") not in [p["name"] for p in projects]:
                    return self.reply(422, {"error": "no such project"})
                tid = "t%d" % (len(tasks) + 1)
                task = {"id": tid, "chat": data.get("chat", ""), "project": data["project"],
                        "title": data.get("title", ""), "brief": data.get("brief", ""),
                        "check": data["check"], "state": "Queued", "lane": None, "tries": 0,
                        "started_ms": 0, "note": ""}
                tasks[tid] = task
                append("TaskAdded", task=tid, text=json.dumps(task))
                write_state()
                threading.Timer(0.4, start_task, args=(tid,)).start()
                return self.reply(200, {"id": tid})
            if path == "/v1/project":
                note_project(data)
                projects.append(data)
                return self.reply(200, {"id": ""})
            if path == "/v1/approve":
                return self.reply(200, {"id": ""})
            if path in OWNER_ONLY:
                return self.reply(200, {"id": ""})
            return self.reply(404, {"error": "not found"})


class Server(ThreadingHTTPServer):
    allow_reuse_address = True
    allow_reuse_port = MODE == "second"
    daemon_threads = True


address = "0.0.0.0" if MODE == "wide" else "127.0.0.1"
try:
    server = Server((address, PORT), Handler)
except OSError as error:
    print("fake bring: cannot listen on %s:%d: %s" % (address, PORT, error), file=sys.stderr)
    sys.exit(1)


def bye(*args):
    os._exit(0)


signal.signal(signal.SIGTERM, bye)
signal.signal(signal.SIGINT, bye)
server.serve_forever()
PY

cat >"$tmp/bin/bring" <<'SH'
#!/bin/sh
set -eu
state=${HOME:?}/.local/state/bring
case "${1:-}" in
  serve) exec python3 "${FAKE_DAEMON:?}" ;;
  status)
    [ "${2:-}" = "--json" ] || exit 2
    if [ "${FAKE_SLOW_STATUS:-0}" = 1 ]; then sleep 0.08; fi
    exec cat "$state/state.json"
    ;;
  *) exit 2 ;;
esac
SH
chmod +x "$tmp/bin/bring"

port=$(python3 - <<'PY'
import socket
s = socket.socket()
s.bind(("127.0.0.1", 0))
print(s.getsockname()[1])
s.close()
PY
) || { echo "FAIL cannot find a free port"; exit 1; }

rc=0
run() {
  local mode=$1
  shift
  : >"$out"
  : >"$err"
  : >"$tmp/project.obs"
  env TMPDIR="$tmp/tmpdir" \
    BRING_BIN="$tmp/bin/bring" FAKE_DAEMON="$tmp/fake.py" \
    FAKE_PROVE="$mode" FAKE_SLOW_STATUS="$slow" \
    FAKE_PROJECT_OBS="$tmp/project.obs" \
    "$dir/prove" --port "$port" --idle-seconds 3 "$@" >"$out" 2>"$err"
  rc=$?
}

pass=0 fail=0
ok() { pass=$((pass + 1)); printf 'ok   %s\n' "$1"; }
bad() {
  fail=$((fail + 1))
  printf 'FAIL %s\n' "$1"
  printf '     rc=%s\n' "$rc"
  sed 's/^/     out: /' "$out"
  sed 's/^/     err: /' "$err"
}
expect_rc() { [ "$rc" -eq "$1" ] && ok "$2" || bad "$2 (want rc $1, got $rc)"; }
expect() { grep -qF -- "$2" "$3" && ok "$1" || bad "$1 (missing '$2' in ${3##*/})"; }
expect_not() { ! grep -qF -- "$2" "$3" && ok "$1" || bad "$1 (found '$2' in ${3##*/})"; }
expect_re() { grep -qE -- "$2" "$3" && ok "$1" || bad "$1 (no match '$2' in ${3##*/})"; }
count_re() { grep -cE -- "$1" "$2" 2>/dev/null || true; }

port_open_of() {
  python3 - "$1" <<'PY'
import socket, sys
s = socket.socket()
s.settimeout(0.3)
try:
    s.connect(("127.0.0.1", int(sys.argv[1])))
except OSError:
    sys.exit(1)
sys.exit(0)
PY
}

port_open() { port_open_of "$port"; }

no_leftovers() {
  local what=$1
  if port_open; then bad "$what: port $port is still open"; else ok "$what: port $port is free"; fi
  if compgen -G "$tmp/tmpdir/bring-prove.*" >/dev/null; then
    bad "$what: a throwaway HOME was left behind"
  else
    ok "$what: no throwaway HOME left behind"
  fi
}

# 1. Help and bad usage never touch a daemon.
run "" --help
expect_rc 0 "--help exits 0"
expect "help names the script" "usage: scripts/prove" "$out"
expect "help lists the rows" "kill-restart" "$out"
expect "help documents --port" "--port N" "$out"
[ -s "$err" ] && bad "help wrote to stderr" || ok "help is quiet on stderr"

run "" --nope
expect_rc 2 "unknown flag exits 2"
expect "unknown flag is named" "unknown option --nope" "$err"
expect_not "bad usage proves nothing" "PASS " "$out"

# 2. Every row passes against a good fake.
slow=0
run ""
expect_rc 0 "a clean run exits 0"
expect_re "status row prints its median" '^PASS status [0-9]+\.[0-9]+ms median of 30, max [0-9]+\.[0-9]+ms$' "$out"
expect_re "idle row prints CPU and memory" '^PASS idle [0-9.]+% CPU, [0-9.]+MB over 3s$' "$out"
expect_re "kill-restart row prints what survived" '^PASS kill-restart [0-9]+ chat turn\(s\) intact, task queued, worktree kept$' "$out"
expect "tokens row prints both modes" "PASS tokens 600/600" "$out"
expect "auth row prints both codes" "PASS auth 401/403" "$out"
expect "second daemon exited 1" "PASS second-daemon exit 1" "$out"
[ "$(count_re '^(PASS|FAIL|SKIP) ' "$out")" -eq 7 ] && ok "one line per row" || bad "wrong number of row lines"
expect_not "a clean run has no FAIL" "FAIL " "$out"
if hostname -I 2>/dev/null | tr ' ' '\n' | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; then
  expect_re "loopback row names a refused address" '^PASS loopback refused on [0-9.]+$' "$out"
else
  expect "loopback row skips without an address" "SKIP loopback" "$out"
fi
expect "summary counts the row lines" "7 PASS, 0 FAIL, 0 SKIP" "$out"
# The daemon read main with `git rev-parse main` and `git rev-list --count main..HEAD`, so the
# proof's project must carry a real main and a commit, not a bare `git init`'s unborn master.
expect "the proof project is on main" "symbolic-ref --short HEAD rc=0 out=main" "$tmp/project.obs"
expect "the proof project has a main commit" "rev-parse --verify main rc=0 out=" "$tmp/project.obs"
expect "the proof project's main..HEAD counts" "rev-list --count main..HEAD rc=0 out=0" "$tmp/project.obs"
# A worker turn binds these login files read-only; a missing source makes bwrap fail the task.
expect "the proof HOME has a fake Claude login" "harness claude exists=1" "$tmp/project.obs"
expect "the proof HOME has a fake Codex login" "harness codex exists=1" "$tmp/project.obs"
expect "the proof HOME has a fake opencode login" "harness opencode-auth exists=1" "$tmp/project.obs"
expect "the proof HOME has a fake opencode config" "harness opencode-config exists=1" "$tmp/project.obs"
no_leftovers "after a clean run"

# 3. Each broken fake fails exactly the row that watches it.
# status: slow CLI runs.
slow=1
run ""
slow=0
expect_rc 1 "slow status fails the run"
expect_re "status failure prints its median" '^FAIL status [0-9]+\.[0-9]+ms median of 30 over 20ms' "$out"
[ "$(count_re '^FAIL ' "$out")" -eq 1 ] && ok "only status failed" || bad "more than status failed"

# idle: a busy daemon.
run busy
expect_rc 1 "a busy daemon fails the run"
expect "busy daemon line names CPU" "FAIL idle" "$out"
expect "busy daemon line says what was wanted" "want under 1% and 50MB" "$out"
cpu=$(sed -n 's/^FAIL idle \([0-9.]*\)% CPU.*/\1/p' "$out")
awk -v c="${cpu:-0}" 'BEGIN{exit (c > 1.0) ? 0 : 1}' && ok "measured CPU is above the limit" || bad "measured CPU is not above 1%"
[ "$(count_re '^FAIL ' "$out")" -eq 1 ] && ok "only idle failed" || bad "more than idle failed"

# idle: a fat daemon.
run fat
expect_rc 1 "a fat daemon fails the run"
rss=$(sed -n 's/^FAIL idle [0-9.]*% CPU, \([0-9.]*\)MB.*/\1/p' "$out")
awk -v m="${rss:-0}" 'BEGIN{exit (m > 50.0) ? 0 : 1}' && ok "measured memory is above the limit" || bad "measured memory is not above 50MB"

# tokens: loose modes.
run loose
expect_rc 1 "loose token modes fail the run"
expect "tokens failure prints both modes" "FAIL tokens 644/644 (want 600/600)" "$out"
[ "$(count_re '^FAIL ' "$out")" -eq 1 ] && ok "only tokens failed" || bad "more than tokens failed"

# auth: a daemon that answers without a token.
run open
expect_rc 1 "an open daemon fails the run"
expect "auth failure prints both codes" "FAIL auth 200/200 (want 401/403)" "$out"
[ "$(count_re '^FAIL ' "$out")" -eq 1 ] && ok "only auth failed" || bad "more than auth failed"

# loopback: a daemon on every address.
if hostname -I 2>/dev/null | tr ' ' '\n' | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; then
  run wide
  expect_rc 1 "a wide listener fails the run"
  expect "loopback failure names the address" "FAIL loopback not refused on" "$out"
  [ "$(count_re '^FAIL ' "$out")" -eq 1 ] && ok "only loopback failed" || bad "more than loopback failed"
fi

# kill-restart: a daemon that forgets its log and worktrees.
run forget
expect_rc 1 "a forgetful daemon fails the run"
expect "kill-restart failure prints what is missing" "FAIL kill-restart 0 chat turn(s)" "$out"
[ "$(count_re '^FAIL ' "$out")" -eq 1 ] && ok "only kill-restart failed" || bad "more than kill-restart failed"

# second-daemon: a second daemon that stays up.
run second
expect_rc 1 "a second daemon that stays up fails the run"
expect "second-daemon failure says it is running" "FAIL second-daemon still running after 5s" "$out"
[ "$(count_re '^FAIL ' "$out")" -eq 1 ] && ok "only second-daemon failed" || bad "more than second-daemon failed"
no_leftovers "after the broken runs"

# 4. A missing binary is a SKIP, not a false pass.
env TMPDIR="$tmp/tmpdir" BRING_BIN="$tmp/absent" "$dir/prove" --port "$port" >"$out" 2>"$err"
rc=$?
expect_rc 1 "a missing binary exits 1"
[ "$(count_re '^SKIP ' "$out")" -eq 7 ] && ok "every row is skipped" || bad "not every row was skipped"
expect "the skip names BRING_BIN" "set BRING_BIN" "$out"

# 5. Ctrl+C stops the daemon it started. A background job in a non-interactive shell
# inherits SIGINT ignored, so the sub-shell resets it before exec.
(
  trap - INT
  exec env TMPDIR="$tmp/tmpdir" BRING_BIN="$tmp/bin/bring" FAKE_DAEMON="$tmp/fake.py" \
    FAKE_PROVE="" "$dir/prove" --port "$port" --idle-seconds 60
) >"$out" 2>"$err" &
pid=$!
opened=0
i=0
while [ $i -lt 100 ]; do
  i=$((i + 1))
  if port_open; then opened=1; break; fi
  kill -0 "$pid" 2>/dev/null || break
  sleep 0.1
done
if [ "$opened" -eq 1 ]; then
  kill -INT "$pid" 2>/dev/null
  wait "$pid" 2>/dev/null
  rc=$?
  expect_rc 130 "Ctrl+C exits 130"
  no_leftovers "after Ctrl+C"
else
  kill -KILL "$pid" 2>/dev/null
  wait "$pid" 2>/dev/null
  bad "the daemon never opened the port for the Ctrl+C check"
fi

# 6. A machine without python3 gets a loud skip, never a silent pass. prove only uses it to
# notice it is missing: the fake agents it writes itself are plain sh.
farm=$tmp/farm
mkdir -p "$farm"
farm_whole=1
for tool in curl jq mktemp stat getconf sort awk git dirname wc; do
  found=$(command -v "$tool" 2>/dev/null) || { farm_whole=0; continue; }
  ln -sf "$found" "$farm/$tool"
done
bash_bin=$(command -v bash)
: >"$out"
: >"$err"
env -i PATH="$farm" TMPDIR="$tmp/tmpdir" BRING_BIN="$tmp/bin/bring" \
  "$bash_bin" "$dir/prove" --port "$port" >"$out" 2>"$err"
rc=$?
expect_rc 1 "a run without python3 exits 1"
[ "$(count_re '^SKIP ' "$out")" -eq 7 ] && ok "a run without python3 skips every row" || bad "not every row was skipped without python3"
expect_not "a run without python3 proves nothing" "PASS " "$out"
if [ "$farm_whole" -eq 1 ]; then
  expect "the python3 skip says why" "python3 is needed" "$out"
fi

# 7. Cleanup stops only the daemon this run started: a daemon on another port keeps running.
port2=$(python3 - <<'PY'
import socket
s = socket.socket()
s.bind(("127.0.0.1", 0))
print(s.getsockname()[1])
s.close()
PY
) || { echo "FAIL cannot find a second free port"; exit 1; }
env HOME="$tmp/decoy-home" BRING_PORT="$port2" FAKE_DAEMON="$tmp/fake.py" \
  TMPDIR="$tmp/tmpdir" "$tmp/bin/bring" serve >"$tmp/decoy.log" 2>&1 &
decoy=$!
decoy_open=0
i=0
while [ $i -lt 100 ]; do
  i=$((i + 1))
  if port_open_of "$port2"; then decoy_open=1; break; fi
  kill -0 "$decoy" 2>/dev/null || break
  sleep 0.1
done
if [ "$decoy_open" -eq 1 ]; then
  slow=0
  run ""
  expect_rc 0 "a run beside another daemon exits 0"
  port_open_of "$port2" && ok "the daemon on $port2 survived the run" || bad "the daemon on $port2 was stopped"
  no_leftovers "after a run beside another daemon"
else
  bad "the decoy daemon never opened port $port2"
fi
if kill -0 "$decoy" 2>/dev/null; then
  kill -TERM "$decoy" 2>/dev/null
  wait "$decoy" 2>/dev/null
fi

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
