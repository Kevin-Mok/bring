#!/usr/bin/env bash
# Tests scripts/orchestrate with fake systemd commands and a temporary HOME. Starts nothing.
# usage: scripts/orchestrate_test.sh
set -uo pipefail
script=$(cd "$(dirname "$0")" && pwd)/orchestrate
tmp=$(mktemp -d "${TMPDIR:-/tmp}/bring-orch-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/home"
cat >"$tmp/systemctl" <<'END'
#!/usr/bin/env bash
echo "systemctl $*" >>"$FAKE_LOG"
[ "$2" != is-active ] || echo "$FAKE_STATE"
END
cat >"$tmp/systemd-run" <<'END'
#!/usr/bin/env bash
echo "systemd-run $*" >>"$FAKE_LOG"
exit "$FAKE_RC"
END
printf '#!/bin/sh\nexit 0\n' >"$tmp/opencode"
chmod +x "$tmp"/systemctl "$tmp"/systemd-run "$tmp"/opencode

passed=0 failed=0
ok() { if eval "$2"; then passed=$((passed + 1)); echo "ok   $1"; else failed=$((failed + 1)); echo "FAIL $1"; cat "$tmp/out"; fi; }
run() { # STATE SYSTEMD_RUN_RC ARGS...
  local state=$1 frc=$2; shift 2
  : >"$tmp/log"
  env HOME="$tmp/home" FAKE_LOG="$tmp/log" FAKE_STATE="$state" FAKE_RC="$frc" \
    OPENDESIGN_API_KEY="${TEST_KEY-secret-value}" \
    BRING_SYSTEMCTL="$tmp/systemctl" BRING_SYSTEMD_RUN="$tmp/systemd-run" BRING_OPENCODE="$tmp/opencode" \
    "$script" "$@" >"$tmp/out" 2>&1
  rc=$?
}
has() { grep -qF -- "$1" "$tmp/$2"; }

run inactive 0 --help;    ok "help exits 0" '[ $rc -eq 0 ] && has usage: out'
run inactive 0 --nope;    ok "unknown flag exits 2" '[ $rc -eq 2 ]'
run inactive 0 --stop x;  ok "extra argument exits 2" '[ $rc -eq 2 ]'
run inactive 0 --dry-run; ok "dry run prints the command" '[ $rc -eq 0 ] && has deepseek-v4.1-flash-eco out && has --standalone out'
ok "dry run starts and writes nothing" '! has systemd-run log && [ ! -e "$tmp/home/.local" ]'
run inactive 0;           ok "start launches the unit" '[ $rc -eq 0 ] && has --unit=bring-orch log'
ok "start limits restarts and restarts after SIGTERM" 'has StartLimitBurst=4 log && has RestartForceExitStatus=SIGTERM log'
ok "passes the key by name, never its value" 'grep -qE -- "--setenv=OPENDESIGN_API_KEY( |$)" "$tmp/log" && ! has secret-value log && ! has secret-value out'
ok "log folder is private" '[ "$(stat -c %a "$tmp/home/.local/state/bring-continuation")" = 700 ]'
TEST_KEY='' run inactive 0; ok "a missing key exits 1 and starts nothing" '[ $rc -eq 1 ] && has OPENDESIGN_API_KEY out && ! has systemd-run log'
for state in active activating; do
  run $state 0;           ok "refuses a second one while $state" '[ $rc -eq 1 ] && ! has systemd-run log && has "already running" out'
done
run failed 0;             ok "starts again after a failed run" '[ $rc -eq 0 ] && has reset-failed log && has systemd-run log'
run inactive 1;           ok "a failed start exits 1" '[ $rc -eq 1 ] && has "could not start" out'
run active 0 --stop;      ok "stop stops the unit" '[ $rc -eq 0 ] && has "stop bring-orch" log'
run inactive 0 --stop;    ok "stop with nothing running exits 0" '[ $rc -eq 0 ] && ! has "stop bring-orch" log'
run active 0 --status;    ok "status names the state" '[ $rc -eq 0 ] && has "(active)" out'

printf '%s passed, %s failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
