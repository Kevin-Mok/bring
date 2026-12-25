#!/usr/bin/env bash
# Tests scripts/phone with fake tailscale and qrencode binaries. Writes only in a TempDir.
set -uo pipefail

dir=$(cd "$(dirname "$0")" && pwd)
script=$dir/phone
tmp=$(mktemp -d "${TMPDIR:-/tmp}/bring-phone-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"
log=$tmp/log
out=$tmp/out
err=$tmp/err
status_json=$tmp/status.json
: >"$log"
cat >"$status_json" <<'EOF'
{"Self":{"DNSName":"test-host.example-tailnet.ts.net.","Online":true},"Peer":{}}
EOF
cat >"$tmp/bin/tailscale" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FAKE_LOG"
case "$*" in
status\ --json) cat "$FAKE_STATUS_FILE"; exit "${FAKE_STATUS_RC:-0}" ;;
esac
if [[ "$*" == *" off"* ]]; then
  printf '%s\n' "${FAKE_OFF_ERR:-}"
  exit "${FAKE_OFF_RC:-0}"
fi
printf '%s\n' "${FAKE_SERVE_ERR:-}"
exit "${FAKE_SERVE_RC:-0}"
EOF
cat >"$tmp/bin/qrencode" <<'EOF'
#!/usr/bin/env bash
printf 'qrencode %s\n' "$*" >>"$FAKE_LOG"
printf 'FAKEQR\n'
EOF
chmod +x "$tmp/bin/tailscale" "$tmp/bin/qrencode"

rc=0
run() {
  : >"$log"
  env PATH="$tmp/bin:/usr/bin:/bin" \
    FAKE_LOG="$log" FAKE_STATUS_FILE="$status_json" \
    BRING_TAILSCALE="${TEST_TAILSCALE:-$tmp/bin/tailscale}" \
    BRING_QRENCODE="${TEST_QRENCODE:-$tmp/bin/qrencode}" \
    FAKE_STATUS_RC="${FAKE_STATUS_RC:-0}" \
    FAKE_SERVE_RC="${FAKE_SERVE_RC:-0}" FAKE_SERVE_ERR="${FAKE_SERVE_ERR:-}" \
    FAKE_OFF_RC="${FAKE_OFF_RC:-0}" FAKE_OFF_ERR="${FAKE_OFF_ERR:-}" \
    "$script" "$@" >"$out" 2>"$err"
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
expect() {
  grep -qF -- "$2" "$3" && ok "$1" || bad "$1 (missing '$2' in ${3##*/})"
}
expect_not() {
  ! grep -qF -- "$2" "$3" && ok "$1" || bad "$1 (found '$2' in ${3##*/})"
}
expect_ascii() {
  ! LC_ALL=C grep -q '[^[:print:][:space:]]' "$2" && ok "$1" || bad "$1 (non-ASCII bytes)"
}

# 1. Help runs and names the command the user types.
run --help
expect_rc 0 "--help exits 0"
expect "help shows usage" "usage: scripts/phone" "$out"
expect "help documents --off" "--off" "$out"
[ -s "$log" ] && bad "help called tailscale" || ok "help called nothing"

# 2. Bad flags exit 2 and name the flag.
run --nope
expect_rc 2 "unknown flag exits 2"
expect "unknown flag is named" "unknown option --nope" "$err"

run extra
expect_rc 2 "stray argument exits 2"
expect "stray argument is named" "unexpected argument: extra" "$err"

# 3. Enable: exact serve command, link, QR, and 443 untouched.
run
expect_rc 0 "enable exits 0"
expect "enable reads status" "status --json" "$log"
expect "serve command matches the plan" "serve --bg --https=8443 http://127.0.0.1:7410" "$log"
expect_not "enable never touches 443" "--https=443" "$log"
expect "link names port 8443" "https://test-host.example-tailnet.ts.net:8443" "$out"
expect "QR is drawn for the link" "qrencode -t UTF8 -m 1 -o - https://test-host.example-tailnet.ts.net:8443" "$log"
expect "QR output appears" "FAKEQR" "$out"
expect "emoji header" "📱 bring is on your phone" "$out"

# 4. --plain keeps it ASCII.
run --plain
expect_rc 0 "--plain exits 0"
expect "plain link" "https://test-host.example-tailnet.ts.net:8443" "$out"
expect "plain QR type" "qrencode -t ASCII" "$log"
expect_not "plain has no emoji" "📱" "$out"
expect_ascii "--plain is ASCII only" "$out"

# 5. Off removes only 8443, and missing is still success.
run --off
expect_rc 0 "--off exits 0"
expect "off command is scoped to 8443" "serve --https=8443 off" "$log"
expect_not "--off never resets 443" "--https=443" "$log"
expect_not "--off runs no serve add" "--bg" "$log"
expect_not "--off draws no QR" "qrencode" "$log"
expect "off reports the port" "removed https port 8443" "$out"

FAKE_OFF_RC=1 FAKE_OFF_ERR="error: failed to remove web serve: handler does not exist" run --off
expect_rc 0 "--off on absent port exits 0"
expect "off says already off" "port 8443 was already off" "$out"

# 6. Denied serve config names the one-time fix.
FAKE_OFF_RC=1 FAKE_OFF_ERR="Access denied: serve config denied" run --off
expect_rc 1 "denied --off fails"
expect "--off denied names the fix" "sudo tailscale set --operator=" "$err"

FAKE_SERVE_RC=1 FAKE_SERVE_ERR="Access denied: serve config denied" run
expect_rc 1 "denied enable fails"
expect "enable denied names the fix" "sudo tailscale set --operator=" "$err"
expect_not "denied enable prints no link" "https://test-host" "$out"
expect_not "denied enable draws no QR" "qrencode" "$log"

FAKE_SERVE_RC=1 FAKE_SERVE_ERR="boom" run
expect_rc 1 "other serve failure fails"
expect "serve failure reason is shown" "boom" "$err"

# 7. Missing commands fail with an install hint, before touching Tailscale.
TEST_QRENCODE=/nonexistent/qrencode run
expect_rc 1 "missing qrencode fails"
expect "missing qrencode hint" "qrencode is not installed" "$err"
expect_not "missing qrencode calls no tailscale" "status --json" "$log"

TEST_TAILSCALE=/nonexistent/tailscale run
expect_rc 1 "missing tailscale fails"
expect "missing tailscale hint" "tailscale is not installed" "$err"

# 8. Dry run previews without changing anything.
run --dry-run
expect_rc 0 "dry run exits 0"
expect "dry run reads status" "status --json" "$log"
expect_not "dry run does not serve" "serve --bg" "$log"
expect "dry run prints the command" "would serve http://127.0.0.1:7410 on https port 8443" "$out"
expect "dry run prints the link" "https://test-host.example-tailnet.ts.net:8443" "$out"

run --dry-run --off
expect_rc 0 "dry run off exits 0"
expect "dry run off prints the command" "would remove https port 8443" "$out"
[ -s "$log" ] && bad "dry run off called tailscale" || ok "dry run off called nothing"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
