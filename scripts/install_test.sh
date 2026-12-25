#!/usr/bin/env bash
# Tests scripts/install with a temporary HOME, a fake blood and a fake
# systemctl. Never touches the real service, the real binary or the real HOME.
set -uo pipefail

dir=$(cd "$(dirname "$0")" && pwd)
script=$dir/install
template=$dir/bring.service
tmp=$(mktemp -d "${TMPDIR:-/tmp}/bring-install-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

fakebin=$tmp/bin
nodedir=$tmp/nodedir
log=$tmp/log
out=$tmp/out
err=$tmp/err
home=$tmp/home
default_path=$fakebin:$nodedir:/usr/bin:/bin
: >"$log"

mkdir -p "$fakebin" "$nodedir"
fake_tool() {
  printf '#!/usr/bin/env bash\nexit 0\n' >"$1"
  chmod +x "$1"
}
for tool in claude codex opencode quotarev git gh bwrap; do fake_tool "$fakebin/$tool"; done
fake_tool "$nodedir/node"

cat >"$fakebin/blood" <<'EOF'
#!/usr/bin/env bash
printf 'blood %s\n' "$*" >>"$FAKE_LOG"
out=
while [ $# -gt 0 ]; do
  case $1 in
    -o) out=${2:-}; shift 2 ;;
    *) shift ;;
  esac
done
if [ -n "$out" ]; then
  printf 'fake-bring-binary\n' >"$out"
  chmod +x "$out"
fi
printf '%s\n' "${FAKE_BLOOD_ERR:-}" >&2
exit "${FAKE_BLOOD_RC:-0}"
EOF
cat >"$fakebin/systemctl" <<'EOF'
#!/usr/bin/env bash
printf 'systemctl %s\n' "$*" >>"$FAKE_LOG"
printf '%s\n' "${FAKE_SYSTEMCTL_ERR:-}" >&2
exit "${FAKE_SYSTEMCTL_RC:-0}"
EOF
chmod +x "$fakebin/blood" "$fakebin/systemctl"

run() {
  : >"$log"
  env HOME="${TEST_HOME:-$home}" PATH="${TEST_PATH:-$default_path}" \
    BRING_BLOOD="$fakebin/blood" BRING_SYSTEMCTL="$fakebin/systemctl" \
    FAKE_LOG="$log" \
    FAKE_BLOOD_RC="${FAKE_BLOOD_RC:-0}" FAKE_BLOOD_ERR="${FAKE_BLOOD_ERR:-}" \
    FAKE_SYSTEMCTL_RC="${FAKE_SYSTEMCTL_RC:-0}" FAKE_SYSTEMCTL_ERR="${FAKE_SYSTEMCTL_ERR:-}" \
    "$script" "$@" >"$out" 2>"$err"
  rc=$?
}

pass=0 fail=0
ok() { pass=$((pass + 1)); printf 'ok   %s\n' "$1"; }
bad() {
  fail=$((fail + 1))
  printf 'FAIL %s\n' "$1"
  printf '     rc=%s\n' "$rc"
  sed 's/^/     out: /' "$out" 2>/dev/null
  sed 's/^/     err: /' "$err" 2>/dev/null
}
expect_rc() { [ "$rc" -eq "$1" ] && ok "$2" || bad "$2 (want rc $1, got $rc)"; }
expect() { grep -qF -- "$2" "$3" && ok "$1" || bad "$1 (missing '$2' in ${3##*/})"; }
expect_not() { ! grep -qF -- "$2" "$3" && ok "$1" || bad "$1 (found '$2' in ${3##*/})"; }
expect_not_re() { ! grep -qE -- "$2" "$3" && ok "$1" || bad "$1 (found /$2/ in ${3##*/})"; }
expect_exists() { [ -e "$2" ] && ok "$1" || bad "$1 (missing $2)"; }
expect_gone() { [ ! -e "$2" ] && ok "$1" || bad "$1 (still there: $2)"; }
expect_clean() {
  local left
  left=$(find "$2" -maxdepth 1 -name "$3" 2>/dev/null)
  [ -z "$left" ] && ok "$1" || bad "$1 (left: $left)"
}

unit=$home/.config/systemd/user/bring.service
target=$home/.local/bin/bring

# 1. Help runs and shows every flag.
run --help
expect_rc 0 "--help exits 0"
expect "help shows usage" "usage: scripts/install" "$out"
expect "help documents --start" "--start" "$out"
expect "help documents --off" "--off" "$out"
expect "help documents --dry-run" "--dry-run" "$out"
[ -s "$log" ] && bad "help called nothing" || ok "help called nothing"

# 2. Bad usage exits 2 and names the problem.
run --nope
expect_rc 2 "unknown flag exits 2"
expect "unknown flag is named" "unknown option --nope" "$err"

run extra
expect_rc 2 "stray argument exits 2"
expect "stray argument is named" "unexpected argument: extra" "$err"

run --start --off
expect_rc 2 "conflicting flags exit 2"
expect "conflict is named" "cannot combine --start with --off" "$err"

# 3. Dry run previews every step and changes nothing.
run --dry-run
expect_rc 0 "dry run exits 0"
expect "dry run names the release build" "blood build app/bring --release" "$out"
expect "dry run names the binary" "would install it at $target" "$out"
expect "dry run names the unit" "would write $unit" "$out"
expect "dry run names the enable step" "systemctl --user enable bring.service" "$out"
expect "dry run prints how to start" "systemctl --user start bring" "$out"
expect_not "dry run does not restart" "restart bring.service" "$out"
[ -s "$log" ] && bad "dry run called nothing" || ok "dry run called nothing"
expect_gone "dry run made no binary" "$target"
expect_gone "dry run made no unit" "$unit"
[ -s "$err" ] && bad "dry run warned about nothing" || ok "dry run warned about nothing"

# 4. Install builds, renames the binary into place, writes and enables the unit.
run
expect_rc 0 "install exits 0"
expect "install builds the release binary" "blood build app/bring --release" "$log"
expect "build output goes beside the target" " -o $home/.local/bin/.bring.new." "$log"
expect_not_re "binary is renamed, not built in place" "-o $home/.local/bin/bring\$" "$log"
expect "install reports the binary" "installed $target" "$out"
expect "install reports the unit" "wrote $unit" "$out"
expect "install calls daemon-reload" "systemctl --user daemon-reload" "$log"
expect "install enables the service" "systemctl --user enable bring.service" "$log"
expect_not "install does not start without --start" "restart bring.service" "$log"
expect_not "install does not use enable --now" "--now" "$log"
expect "install says how to start" "start it with: systemctl --user start bring" "$out"
expect_exists "binary exists" "$target"
[ -x "$target" ] && ok "binary is executable" || bad "binary is executable"
expect "binary is the build output" "fake-bring-binary" "$target"
expect_clean "no build temp files are left" "$home/.local/bin" ".bring*"
expect_exists "unit exists" "$unit"

# 5. The unit follows the contract and carries no systemd sandbox options.
expect "unit runs the installed binary" "ExecStart=%h/.local/bin/bring serve" "$unit"
expect "unit restarts on failure" "Restart=on-failure" "$unit"
expect "unit waits 5 seconds to restart" "RestartSec=5" "$unit"
expect "unit stops the whole group" "KillMode=mixed" "$unit"
expect "unit stops within 20 seconds" "TimeoutStopSec=20" "$unit"
expect "unit starts at login" "WantedBy=default.target" "$unit"
expect "unit PATH finds the tools" "PATH=$fakebin" "$unit"
expect "unit PATH finds node" "PATH=$fakebin:$nodedir" "$unit"
expect_not "unit placeholder is replaced" "@PATH@" "$unit"
expect_not_re "unit adds no systemd sandbox options" 'Protect(Home|System|Kernel|Control)|Private(Tmp|Devices|Network|Users)|NoNewPrivileges|CapabilityBoundingSet|DynamicUser|Restrict(AddressFamilies|Namespaces)|SystemCallFilter|ReadOnlyPaths|InaccessiblePaths' "$template"

# 6. --start restarts only when asked.
run --start
expect_rc 0 "--start exits 0"
expect "--start enables the service" "enable bring.service" "$log"
expect "--start restarts the service" "restart bring.service" "$log"
expect "--start reports the restart" "restarted bring.service" "$out"

# 7. A second install replaces the binary without an error.
run
expect_rc 0 "second install exits 0"
expect "second install reports the binary" "installed $target" "$out"
expect_exists "second install kept the binary" "$target"

# 8. A missing tool is a warning, not a failure.
mkdir -p "$tmp/minbin"
for c in bash dirname mkdir rm mv chmod; do ln -s "$(command -v "$c")" "$tmp/minbin/$c"; done
for tool in claude codex opencode quotarev git bwrap node; do fake_tool "$tmp/minbin/$tool"; done
TEST_HOME="$tmp/home-missing" TEST_PATH="$tmp/minbin" run
expect_rc 0 "missing gh still installs"
expect "missing gh is named" "warning: gh is not on PATH" "$err"
expect_exists "missing gh still installs the binary" "$tmp/home-missing/.local/bin/bring"
expect_exists "missing gh still installs the unit" "$tmp/home-missing/.config/systemd/user/bring.service"

# 9. A failed build exits 1 and leaves nothing behind.
TEST_HOME="$tmp/home-fail" FAKE_BLOOD_RC=1 FAKE_BLOOD_ERR="boom" run
expect_rc 1 "failed build exits 1"
expect "failed build names the step" "blood build failed" "$err"
expect "failed build shows the reason" "boom" "$err"
expect_gone "failed build installs no binary" "$tmp/home-fail/.local/bin/bring"
expect_gone "failed build installs no unit" "$tmp/home-fail/.config/systemd/user/bring.service"
expect_clean "failed build leaves no temp binary" "$tmp/home-fail/.local/bin" ".bring*"
grep -qF "systemctl" "$log" && bad "failed build calls no systemctl" || ok "failed build calls no systemctl"

# 10. A failed daemon-reload exits 1 and names the call.
TEST_HOME="$tmp/home-sys" FAKE_SYSTEMCTL_RC=1 FAKE_SYSTEMCTL_ERR="daemon boom" run
expect_rc 1 "failed daemon-reload exits 1"
expect "failed daemon-reload names the call" "daemon-reload failed" "$err"
expect "failed daemon-reload shows the reason" "daemon boom" "$err"

# 11. --off --dry-run previews removal and changes nothing.
run --off --dry-run
expect_rc 0 "--off --dry-run exits 0"
expect "off dry run names stop" "--user stop bring.service" "$out"
expect "off dry run names disable" "--user disable bring.service" "$out"
expect "off dry run names removal" "would remove $unit" "$out"
expect "off dry run says what is kept" "would keep $home/.local/state/bring" "$out"
[ -s "$log" ] && bad "off dry run called nothing" || ok "off dry run called nothing"
expect_exists "off dry run leaves the unit" "$unit"
expect_exists "off dry run leaves the binary" "$target"

# 12. --off stops, disables, removes the unit, and keeps everything else.
mkdir -p "$home/.local/state/bring" "$home/.config/bring"
printf 'events\n' >"$home/.local/state/bring/events.jsonl"
printf '{}\n' >"$home/.config/bring/projects.json"
run --off
expect_rc 0 "--off exits 0"
expect "off stops the service" "systemctl --user stop bring.service" "$log"
expect "off disables the service" "systemctl --user disable bring.service" "$log"
expect "off reloads systemd" "systemctl --user daemon-reload" "$log"
expect "off reports the removal" "removed $unit" "$out"
expect_gone "off removes the unit" "$unit"
expect_exists "off keeps the binary" "$target"
expect_exists "off keeps the event log" "$home/.local/state/bring/events.jsonl"
expect_exists "off keeps the project config" "$home/.config/bring/projects.json"
expect "off reports what it kept" "kept $home/.local/state/bring, $home/.config/bring and $target" "$out"

# 13. --off with nothing installed is still success.
run --off
expect_rc 0 "second --off exits 0"
expect "second --off says nothing to remove" "nothing to remove" "$out"
[ -s "$log" ] && bad "second --off called nothing" || ok "second --off called nothing"

# 14. The installer never escalates or weakens the unit on its own.
grep -v '^[[:space:]]*#' "$script" >"$tmp/no-comments"
expect_not "install never uses sudo" "sudo" "$tmp/no-comments"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
