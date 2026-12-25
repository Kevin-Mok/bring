# Bring continuation through daily use

Finish Pool B with one eco orchestrator and one eco worker at a time. Verify a
reply, queued messages, a sandboxed change and owner approval before daily use.
Use [the Bring contracts](bring.md) and the local handoff at
`.harness/bring-daemon/progress.md`. This queue replaces the old swarm order.

## Ownership and starting state

- [x] Inspect main at `6bb429b` and the existing checkouts. The installer is on main.
  Keep the untracked handoff local. Check status in each checkout before edits.
- Both use `opendesign/deepseek-v4.1-flash-eco`. The orchestrator owns review,
  integration, progress and pushes. Only the worker edits product code. No other agents.
- Start or resume with `scripts/orchestrate`; its instructions are
  `prompts/orchestrator.md`. It runs as the user unit `bring-orch`, because the first
  orchestrator ran under another agent session and was stopped by a SIGTERM.
- Every card and every retry gets a fresh worker session. This replaces the single
  reused session, which grew to 390k tokens over five cards. This file is the only
  state a new orchestrator needs. Logs stay in `~/.local/state/bring-continuation/`.
- Worker reads `prompts/bring-card.md` and the Blood traps. Preserve existing
  edits in place. Never stash, delete a checkout or branch, install services,
  use real credentials in tests, or access personal-context. Stop on ambiguous
  ownership. Do not push. Use temporary homes, fake agents and local Git remotes.
  Report the failing check first, then changed files, exit codes, counts and risks.

## Ordered work

Run each check in its named checkout under `.worktrees/bring-<card>`. Export
`PATH="$HOME/.blood/bin:$PATH"` and `BLOOD_CC="$PWD/scripts/cc"` there.
Keep the existing interfaces in bring.md. Preserve all assertions and thresholds.

- [x] **daemon-loop** at `597e414`. Keep the unfinished changes to
  `app/bring/{daemon_tests,main,serve}.blood`. Reproduce with
  `scripts/check app/bring/daemon.blood 18` here. Fix the redundant collection,
  join each fork before propagating a stop error, clone reused task IDs and use
  the installed filesystem removal API. For runtime failures fix only the
  responsible daemon or work code after a failing test. Verify chat reply and
  unread count, one queued turn, cancellation, retry, restart, rate limits,
  refused delivery and exactly one approved merge. Require PASS with at least 18.
  Commit as `fix(daemon): finish asynchronous turns and task checks`.
  Done: 9539fd2, PASS 30 of 18 after Claude's three dirty files were kept.
  Both sessions reproduced `6 definition(s) refused` at `597e414` first.
- [x] **tui-join** in the daemon checkout. Commits `597e414` and `eb3df8d`
  have the same stable patch ID. Keep the first and leave the other branch alone.
  Run `scripts/check app/bring/ui.blood 12` and test main routing. In
  `app/bring/main.blood` and its tests cover BRING_PORT for server and clients,
  default 7410, isolated 7419, and invalid values refused before binding.
  Keep loopback only. Commit as `fix(cli): use the same port for clients and server`.
  Review the combined branch including its existing core changes before integration.
  Done: `2be3239` plus `5ab99f5`. `ui.blood` PASS 24, `main.blood` PASS 7,
  `daemon.blood` PASS 30, `blood lint` 0 warnings, `blood test` 369 passed.
  Work stayed in the daemon checkout as written, so the duplicate `eb3df8d`
  branch stays alone.
- [x] **phone-page** at `984f0e8`. Review only the six web files in the card.
  Require `node --test web/page_test.mjs` with at least 14 passes. Check at 412
  and 1200 px using Chrome and fake data. Verify token removal from the URL,
  text-only rendering, same-origin requests, and explicit approval. Preserve
  drafts after failed sends. Any fixes use `fix(web): finish phone chat controls`.
  Done: `4adde6b`, 27 tests (23 before) and 0 fail, 412 px overflow 0 from 48,
  drawer edge 44 px from 10, a second tap sends exactly one approve.
- [x] **gui-parts** at `2a3711f`. Continue the modified `app/gui/parts.blood`
  and untracked `parts_tests.blood` there. Verify the 412 and 1200 px layouts,
  keyboard focus, approval sheet and long history. Require
  `scripts/check app/gui/parts.blood 12`. Commit as `feat(gui): add shared parts`.
  Done: `7f9f8f1`, PASS 20 of 12, lint 0 warnings, 18 tests became 20.
- [x] **live-proof** at `249bb76`, with main merged at `4375bc3`. The worker is done;
  only review and integration remain. Merge current main, read the diff, and require
  `scripts/prove_test.sh` to exit 0 with at least 62 passed. Ensure cleanup stops only
  processes started by the harness.
- [x] **phone-serve**. Contract in bring.md, wave 4. The daemon has only `/v1/*` routes,
  so nothing serves `web/` yet. Require `scripts/check app/bring/api.blood 15` with no
  fewer tests than before the card, and `scripts/check app/bring/pages.blood 3`.
- [x] **status**. Found by the integrated-gate live proof, not by unit tests.
  `scripts/prove` status row already fails on main at `8bb6a7c`: `bring status
  --json` exits 3 because `app/bring/main.blood` provides `http.Client.Host`,
  whose `http.Client.Live` uses fail-closed `ClientReactorConfig.default()`
  (`allow_http: false`, `allow_private_ips: false`), so no client reaches the
  daemon's cleartext loopback base. Reproduce first with the release binary:
  `blood build app/bring --release -o bring`, then `BRING_BIN="$PWD/bring"
  scripts/prove --port 7419` and read `FAIL status 0 (run 1 exited 3)`.
  Fix only the client wiring in `app/bring/main.blood` and its tests, with the
  configured layers available in `pkg/http` (`ClientReactorConfig` has
  `with_allow_http` and `with_allow_private_ips`). Require cleartext and private
  addresses allowed only for the loopback base in use, and every other refusal
  kept: cleartext to a non-loopback host, a non-loopback dial, and a refused
  login still behave as today. Require
  `scripts/check app/bring/main.blood 7` and the status row to pass in
  `BRING_BIN="$PWD/bring" scripts/prove --port 7419`. Commit as
  `fix(bring): reach the loopback daemon`. A worker, not the orchestrator,
  writes this code.
- [x] **kill-restart**. The other real failure from the integrated gate. The
  proof's throwaway repo is `git init` on an unborn `master`, so
  `bringcore.unfinished` (`git rev-list --count main..HEAD`) and `main_sha`
  (`git rev-parse main`) cannot resolve `main`; the task fails after its fake
  turns instead of staying Queued, and the row wants chat turns intact, a
  queued task and its worktree kept. Fix `scripts/prove` to create the project
  as `git init -q -b main` with one base commit, keeping every row assertion
  and threshold as written. Add a `prove_test.sh` check if the setup can be
  observed there. Require `scripts/prove_test.sh` exit 0 with at least 62
  passed and a real `BRING_BIN="$PWD/bring" scripts/prove --port 7419` run at
  load under 12 with `PASS kill-restart`; record the load. Commit as
  `test(prove): give the proof project a main commit`.
- [x] **integrated-gate**. Orchestrator only, on main: the commands under "Verification
  and delivery", plus `node --test web/page_test.mjs` and `scripts/phone_test.sh`.
  `scripts/prove` must show 7 PASS, no FAIL and no SKIP. Rerun once when the machine was
  busy. A real failure becomes one worker card named after the failing row.
- [x] **terminal-check**. Orchestrator only: the release binary in tmux at 160, 90 and
  50 columns, with a throwaway HOME and port 7419. The layout adapts at each width. After
  quitting, `stty -a` shows `icanon` and `echo`. Record what each width showed.

## Stop rules

Stop, and write the reason and next action here, when a card fails its check twice, a
429 persists after one 15-minute wait, ownership of a file is unclear, or every card
above is ticked. After the last card Kevin takes over: `scripts/install --start`,
`scripts/phone`, then the Pixel 9 check. Pool C waits for that checkpoint.

## Verification and delivery

- [ ] For each card the orchestrator checks the diff against the recorded base,
  reruns the check, and returns any failure to a fresh worker once with its
  output. On second failure stop that integration and report evidence. Never
  count an empty diff, skipped check or worker exit alone as a pass.
- [ ] Integrate one reviewed branch at a time. Keep dirty work intact until its
  owner finishes it. On a clean candidate incorporate current main, rerun checks,
  then fast-forward main. Include this plan's progress and evidence in the
  corresponding implementation or integration commit. Record actual results,
  exit codes, source SHAs and review notes. Fetch, rebase onto origin/main,
  recheck and push main. Verify remote SHA. For rollback revert only the affected
  integration on main after review. Never force-push or rewrite published work.
- [x] On the integrated candidate run `scripts/vendor`, `blood check core app/bring app/gui`,
  `blood lint core app/bring app/gui`, `blood test core app/bring app/gui`,
  `scripts/install_test.sh`, and `blood build app/bring --release -o bring`.
  Run `BRING_BIN="$PWD/bring" scripts/prove --port 7419` with a free port.
  Require status median ≤20 ms, idle CPU <1%, RSS <50 MB, restart recovery,
  token modes 0600, 401/403 denials and second-daemon refusal. Check that the
  daemon serves the phone assets before claiming phone readiness. Report gaps.
- [ ] Daily use requires terminal checks at 160, 90 and 50 columns, terminal
  restoration, plus Pixel 9 over mobile data opening three chats and approving
  a sandbox task. Record unperformed physical checks as open. Stop for Kevin's
  daily-use checkpoint before Pool C, Discord routing or Firstmate retirement.

## Evidence and review notes

Initial inspection confirmed the duplicate patch and both interrupted workers'
files. The previous session reported six compile refusals. Its final check ran
from the wrong directory. All execution checks above await fresh results.

- daemon-loop, 2026-12-24. Orchestrator reproduced the failure in the right
  checkout: `./scripts/check app/bring/daemon.blood 18` exit 1, `error: 6
  definition(s) refused` (`.collect` :171, `turn` not consumed :589 and :617,
  `tid` moved twice :643 and :675, `Fs.remove_file` :786). Worker session
  `ses_d54d5fe4cffeizWu4JxYxi9G9F` fixed each site in place, plus a runtime
  failure found by test: the event log folder did not exist before `start()`,
  so `daemon_put` now makes it first, and a worker-thread write failure counts
  `DaemonState.dropped` instead of swallowing it. Orchestrator review: diff is
  four files, no test removed or weakened, 21 tests became 30, and the old
  "each message gets its own answer" expectation was replaced by the contract's
  single queued turn (asserts exactly 2 `TurnDone` and one shared prompt).
  Merge, then check: `PASS app/bring/daemon.blood 30 tests` exit 0. Integrated
  candidate: `scripts/vendor` 0, `blood check core app/bring app/gui` 0,
  `blood test core app/bring app/gui` 0 (367 passed, 0 failed). Gap: `blood
  lint core app/bring app/gui` exit 1 with 12 warnings and 0 errors (advice
  level is tolerated by `scripts/check`), mostly `sleep_in_test` in this card's
  own tests and `unused_closure_param` plus `empty_catch_swallow` in Claude's
  `serve.blood`. Held open for the lint gate before daily use.
- tui-join and the lint gate, 2026-12-24, same worker session. Lint first,
  separately: `blood lint core app/bring app/gui` was exit 1 with 12 warnings;
  `2be3239` makes the load reading an `Option` instead of an empty fallback,
  underscores the unused closures, drops two last-use clones, and replaces
  guessed sleeps with bounded 10 s waits on the real observable (prompt file,
  check marker, pidfile). Orchestrator review: every assertion and time bound
  kept, including the 4 s to 9 s SIGKILL window, and `sleep 30` only gained
  a `touch` marker. Then `5ab99f5`: `MainPorts { port, base }` resolved once
  before `read_token` and any route, so `serve(ports.port)` and every client
  use one value, default 7410, `BRING_PORT=7419` isolated, and `""`, `0`,
  `70000`, `7410x`, `-1`, `port` all refused naming BRING_PORT; base is the
  loopback literal only. Fresh orchestrator rerun on the rebased main: lint 0,
  `blood test` 369 passed 0 failed, ui 24, main 7, daemon 30.
- phone-page, 2026-12-24, same worker session. It measured first: 412 px had
  `scrollWidth 460` against `clientWidth 412`, the drawer edge was 10 px wide,
  and going back to a `#token` address showed the token again because a link
  tapped while the page was already loaded is only a `hashchange`. `4adde6b`
  adds `takeToken` plus a `hashchange` step, `approveReady(state, sending)` with
  a fresh task re-check and a disabled button while in flight, `keepsDraft`
  clearing the composer only on 2xx, `minmax(0, 1fr)` and `min-width: 0` on the
  chat header rows, and a 44 px drawer edge painted under the header and
  composer. Orchestrator review: four new tests and no deleted or weakened
  assertion, 23 became 27, and the worker's Chrome numbers at 412 px, 1200 px,
  412 x 430 and 320 px never overflow. Merge, then `node --test` 27 pass on
  main. Physical Pixel 9 over mobile data stays open for the daily-use check.
- gui-parts, 2026-12-24, same worker session. Baseline in that checkout: it
  compiled, `parts_tests.blood` was 17 passed and 1 failed, and the check
  stopped at the lint gate. The failing sheet assert had no real cause in the
  test: a stack hands its `.Fill` children no size, so the modal row, the sheet
  and the `.Fill` Approve button measured 0 wide and the engine refused a
  zero-width route. `7f9f8f1` sizes the shade and centring row to `v.vp()`,
  giving Approve 528 x 48, adds `focus_for` styles so keyboard focus draws
  its own ring rather than an ink change alone, lets the phone brain lanes
  share one `Fill` row after the sixth ran past 412 px, and clears every
  `needless_clone` advice. Orchestrator review: 20 tests, and the ready-sheet
  test now also asserts exactly one delivered Approve; the long-history test
  still caps drawn nodes under 400. On main after the merge: `PASS
  app/gui/parts.blood 20 tests`, `blood test core app/bring app/gui` 389
  passed and 0 failed.
- live-proof, 2026-12-25. Worker done at `249bb76`; orchestrator merged current
  main (c73f934) into the branch as `c45d108` and fast-forwarded main to it.
  The card's whole diff is two new executable files, `scripts/prove` (431
  lines) and `scripts/prove_test.sh` (566 lines); no product file changed
  (`git diff main..HEAD -- app core web` was empty), so nothing was removed or
  weakened. Review: `prove` runs seven rows against a throwaway `HOME`, a fake
  `PATH` and a fake `quotarev`; cleanup kills only the `daemon_pid` and
  `second_pid` it started and relies on `bwrap --die-with-parent` for its fake
  agents, and test 7 starts a decoy daemon on another port and proves it
  survives. `prove_test.sh` proves each row can pass and fail, Ctrl+C exits 130
  with the port free, a missing binary or python3 skips every row, and no
  throwaway HOME is left behind. Orchestrator rerun on the merged branch:
  `scripts/prove_test.sh` exit 0, `62 passed, 0 failed` (minimum 62).
  Integrated rerun on main: same script exit 0, 62 passed. Open gap: the
  kill-restart row adds a project in a fresh `git init` repo with no commit and
  a task with `check: "true"`, so the real daemon's worktree add may refuse;
  `scripts/prove` on the release binary in integrated-gate must settle it.
- phone-serve, 2026-12-25, fresh worker session. Baseline measured in the new
  checkout at `b916795`: `scripts/check app/bring/api.blood 15` PASS 24,
  `scripts/check app/bring/pages.blood 3` exit 1 because the file did not exist.
  `706c30a` adds `app/bring/pages.blood` holding the five `web/` files as raw
  string constants with their content types, a `page(path)` lookup that answers
  only the five exact paths and never reads disk, five unauthenticated GET
  routes in `app/bring/api.blood`, and page requests handled before the token
  and body checks. Orchestrator review: only the card's four files changed,
  `web/` untouched, the three new API tests cover unauthenticated page bytes,
  a still-refused `/v1/state` 401 and agent 403, and unknown or disk-looking
  paths 404 even with the owner token. No test removed or weakened; api tests
  went 24 to 27, pages 0 to 4. Merge, then on main: `PASS app/bring/api.blood
  27 tests` exit 0 and `PASS app/bring/pages.blood 4 tests` exit 0; the branch
  ran `blood test core app/bring app/gui` exit 0, 396 passed 0 failed (389
  before). Open gap: phone bytes over the real daemon and Safe-area behaviour
  stay for integrated-gate and the Pixel check.
- integrated-gate, 2026-12-25, first run on main `8bb6a7c`. Passed: `scripts/
  vendor` 0, `blood check core app/bring app/gui` 0, `blood lint` 0 (advice
  only), `blood test` 0 with 396 passed 0 failed, `scripts/install_test.sh` 0
  with 92 passed, `node --test web/page_test.mjs` 0 with 27 pass 0 fail,
  `scripts/phone_test.sh` 0 with 50 passed, `blood build app/bring --release
  -o bring` 0 in 33 s. `BRING_BIN="$PWD/bring" scripts/prove --port 7419`
  exited 1 with `5 PASS, 2 FAIL, 0 SKIP`: `FAIL status 0 (run 1 exited 3)` and
  `FAIL kill-restart 0 (task did not reach Running with a worktree within
  20 s; state "Failed")`. PASS idle, tokens, auth, loopback and second-daemon.
  The status failure is real and not load: `main.blood` provides
  `http.Client.Host`, and `http.Client.Live` hardcodes fail-closed
  `ClientReactorConfig.default()`, so `status` refuses its own cleartext
  loopback daemon. Card `status` added above. The kill-restart failure needs
  read-before-write: the first run launched and failed fast (a throwaway
  `HOME` has no `.claude/.credentials.json`, so `bringcore.prepare` refuses a
  Claude task), and a kept-home rerun stayed `Queued` because 1-minute load was
  12.50, above the 12 launch limit. Diagnosis continues at lower load before
  its card is written.
- status, 2026-12-25, fresh worker session. Baseline in the new checkout at
  `57bfe5c`: `scripts/check app/bring/main.blood 7` PASS 7; a release build
  reproduced `FAIL status 0 (run 1 exited 3)`, and a manual daemon answered
  curl 200 on `/v1/state` while `bring status` still said it was not running.
  `3ddd28c` replaces the root `http.Client.Host` bundle with `std.sys.Host`,
  `std.tasks.PoolTasks`, `http.DnsLookup` and
  `http.Client.Reactor(main_client_config(base))`; the config turns on
  cleartext and private addresses only when `base` is exactly
  `http://127.0.0.1:<port>` that round-trips through `main_base`, and every
  other base keeps `ClientReactorConfig.default()`. Orchestrator review: two
  card files only, three new tests (7 to 10) and none removed or loosened; the
  refused list covers private and public cleartext, https, `localhost`, port 0,
  a leading zero, a trailing slash, a query and `74190`. Rerun: check exit 0,
  `PASS app/bring/main.blood 10 tests`; release build 0; proof
  `PASS status 1.57ms median of 30, max 1.97ms`; broad
  `blood test core app/bring app/gui` 399 passed 0 failed (396 before). Merge
  and fast-forward, then on main: build 0 and `PASS status 2.42ms median of 30,
  max 10.05ms`. `kill-restart` still fails at 1-minute load 5.57, proving it is
  not load; its card is next. An `--idle-seconds 1` shortcut read 1.0% CPU,
  which is rounding noise; the gate measures the row at 60 s.
- kill-restart, 2026-12-25, fresh worker session. Baseline in the new checkout
  at `6093cb1`: `scripts/prove_test.sh` 62 passed 0 failed; release build 0;
  a proof run at 1-minute load 5.09 still failed the row, so it was not load.
  `566b728` init'd the project as `git init -q -b main` with one empty base
  commit and 18 setup lines that give the throwaway HOME the fake harness login
  and config files `launch_state` binds read-only. The worker found the second
  cause itself: after the git fix, bwrap still failed the task with
  `Can't find source path .../.local/share/opencode/auth.json`. Orchestrator
  review: two card files, +70/-1; no row, assertion or threshold changed; the
  fake logins hold literal placeholder text under `$tmp/home` only, and no real
  HOME, login or model is touched. `prove_test.sh` grew from 62 to 69 checks
  and now observes the project's `main` HEAD, `rev-parse main`,
  `rev-list --count main..HEAD` and all four fake files through
  `FAKE_PROJECT_OBS`. Orchestrator rerun at 1-minute load 3.67:
  `prove_test.sh` exit 0, `69 passed, 0 failed`; release build 0; proof exit 0
  with `7 PASS, 0 FAIL, 0 SKIP`, including `PASS kill-restart 2 chat turn(s)
  intact, task queued, worktree kept`. Merge and fast-forward. Open gap: the
  60 s idle row, phone assets served by the daemon and the terminal and Pixel
  checks remain for the rerun of the gate and daily use.
- integrated-gate, 2026-12-25, second run on main `a14ae0a` after both fix cards.
  1-minute load 5.58 at the start and 3.87 at the proof. All exit 0:
  `scripts/vendor`; `blood check core app/bring app/gui`; `blood lint core
  app/bring app/gui` with 134 advice lines and 0 warnings; `blood test core
  app/bring app/gui` 399 passed, 0 failed, 0 refused; `scripts/install_test.sh`
  92 passed; `node --test web/page_test.mjs` 27 pass, 0 fail;
  `scripts/phone_test.sh` 50 passed; `blood build app/bring --release -o bring`.
  `BRING_BIN="$PWD/bring" scripts/prove --port 7419` exit 0 with `7 PASS, 0 FAIL,
  0 SKIP`: status 1.95 ms median, 3.01 ms max; idle 0.2% CPU and 6.2 MB over 60
  s; kill-restart 2 chat turns intact with task queued and worktree kept; tokens
  600/600; auth 401/403; loopback refused on 192.168.0.185; second daemon exit
  1. A throwaway-HOME daemon on 7419 then answered `GET /` 200 with bytes equal
  to `web/index.html`, `GET /app.js` 200 with `text/javascript; charset=utf-8`
  and bytes equal to `web/app.js`, and 200 for `style.css`, `manifest.json` and
  `icon.svg`, while `/v1/state` without a token answered 401; that daemon and
  its temporary folders were stopped and removed. Open: the terminal check at
  three widths, the Pixel 9 physical check, and daily use as a whole.
- terminal-check, 2026-12-25, on main `525d9dc` (product code unchanged since
  the gate's `a14ae0a`). Release build exit 0 (`blood build app/bring --release
  -o bring`). tmux 3.4 on a private socket `bring-check`, 45 rows, a throwaway
  HOME and a daemon on 7419. At 160 columns the pane showed `SIDEBAR` with
  `RECENTS` and `TASKS`, the `CHAT` column and a `LANES` panel with `INBOX 0`;
  empty states read `no chats`, `no tasks` and `no lane data`. At 90 columns the
  `LANES` panel was gone, leaving `SIDEBAR` and `CHAT`. At 50 columns only the
  `SIDEBAR` pane remained, with `RECENTS`, `Archived 0` and `TASKS`. Pressing
  `q` returned the shell prompt in the pane, and `stty -a` then showed
  `isig icanon iexten echo echoe echok -echonl`, so `icanon` and `echo` were
  restored. Cleanup: the tmux server was killed, the daemon stopped, port 7419
  is free and the throwaway HOME is gone.

## Stop, 2026-12-25

Every ordered card above is ticked and the integrated gate passed. The one
remaining delivery requirement is physical: Pixel 9 over mobile data, plus
Kevin's daily-use checkpoint. The orchestrator stops here and starts no Pool C,
Discord routing or Firstmate retirement work.

Exact next action for Kevin, in this order:

1. `scripts/install --start` to install the release binary at `~/.local/bin/bring`
   and start the user service.
2. `scripts/phone` to print the tailnet link for port 8443.
3. Open that link on the Pixel 9 over mobile data: install it to the home
   screen, open three chats, and approve a sandbox task that passed its check.
   The three terminal widths and their `stty` restoration are already recorded
   above.

Then Pool C waits for Kevin's verdict on that checkpoint. If he wants the queue
resumed, the next card is Pool C's `gui-window` / `gui-web` or `phone-page`
follow-up, then `discord-route`, then `firstmate-retire`.
