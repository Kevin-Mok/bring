# Bring continuation through daily use

Finish Pool B with one eco orchestrator and one reusable eco worker. Verify a
reply, queued messages, a sandboxed change and owner approval before daily use.
Use [the Bring contracts](bring.md) and the local handoff at
`.harness/bring-daemon/progress.md`. This queue replaces the old swarm order.

## Ownership and starting state

- [x] Inspect main at `6bb429b` and the existing checkouts. The installer is on main.
  Keep the untracked handoff local. Check status in each checkout before edits.
- Both sessions use `opendesign/deepseek-v4.1-flash-eco`. The orchestrator owns
  review, integration, progress and pushes. Only the worker edits product code.
  No other agents. Keep a single worker session across cards and retries.
- From the main checkout start the worker using `opencode run --standalone
  --format json -m opendesign/deepseek-v4.1-flash-eco --title bring-worker`
  with one card brief. Capture its sessionID from JSON, then use `--session ID`
  without the title for every subsequent brief. Always launch from the same root.
  Pass the absolute target directory and this plan's absolute path to the worker.
  Keep logs private under `~/.local/state/bring-continuation/`. Wait for each exit.
  Do not run the swarm, merge-card cleanup, or fresh per-card sessions.
- Worker reads `prompts/bring-card.md` and the Blood traps. Preserve existing
  edits in place. Never stash, delete a checkout or branch, install services,
  use real credentials in tests, or access personal-context. Stop on ambiguous
  ownership. Do not push. Use temporary homes, fake agents and local Git remotes.
  Report the failing check first, then changed files, exit codes, counts and risks.

## Ordered work

Run each check in its named checkout under `.worktrees/bring-<card>`. Export
`PATH="$HOME/.blood/bin:$PATH"` and `BLOOD_CC="$PWD/scripts/cc"` there.
Keep the existing interfaces in bring.md. Preserve all assertions and thresholds.

- [ ] **daemon-loop** at `597e414`. Keep the unfinished changes to
  `app/bring/{daemon_tests,main,serve}.blood`. Reproduce with
  `scripts/check app/bring/daemon.blood 18` here. Fix the redundant collection,
  join each fork before propagating a stop error, clone reused task IDs and use
  the installed filesystem removal API. For runtime failures fix only the
  responsible daemon or work code after a failing test. Verify chat reply and
  unread count, one queued turn, cancellation, retry, restart, rate limits,
  refused delivery and exactly one approved merge. Require PASS with at least 18.
  Commit as `fix(daemon): finish asynchronous turns and task checks`.
- [ ] **tui-join** in the daemon checkout. Commits `597e414` and `eb3df8d`
  have the same stable patch ID. Keep the first and leave the other branch alone.
  Run `scripts/check app/bring/ui.blood 12` and test main routing. In
  `app/bring/main.blood` and its tests cover BRING_PORT for server and clients,
  default 7410, isolated 7419, and invalid values refused before binding.
  Keep loopback only. Commit as `fix(cli): use the same port for clients and server`.
  Review the combined branch including its existing core changes before integration.
- [ ] **phone-page** at `984f0e8`. Review only the six web files in the card.
  Require `node --test web/page_test.mjs` with at least 14 passes. Check at 412
  and 1200 px using Chrome and fake data. Verify token removal from the URL,
  text-only rendering, same-origin requests, and explicit approval. Preserve
  drafts after failed sends. Any fixes use `fix(web): finish phone chat controls`.
- [ ] **gui-parts** at `2a3711f`. Continue the modified `app/gui/parts.blood`
  and untracked `parts_tests.blood` there. Verify the 412 and 1200 px layouts,
  keyboard focus, approval sheet and long history. Require
  `scripts/check app/gui/parts.blood 12`. Commit as `feat(gui): add shared parts`.
- [ ] **live-proof** at `2a3711f`. Recover untracked `scripts/prove` and
  `scripts/prove_test.sh`. Require `scripts/prove_test.sh` with at least 14 checks
  covering both outcomes. Ensure cleanup stops only processes started by the
  harness. Commit as `test: add the live proof script`.

## Verification and delivery

- [ ] For each card the orchestrator checks the diff against the recorded base,
  reruns the check, and returns any failure to the same worker once with its
  output. On second failure stop that integration and report evidence. Never
  count an empty diff, skipped check or worker exit alone as a pass.
- [ ] Integrate one reviewed branch at a time. Keep dirty work intact until its
  owner finishes it. On a clean candidate incorporate current main, rerun checks,
  then fast-forward main. Include this plan's progress and evidence in the
  corresponding implementation or integration commit. Record actual results,
  exit codes, source SHAs and review notes. Fetch, rebase onto origin/main,
  recheck and push main. Verify remote SHA. For rollback revert only the affected
  integration on main after review. Never force-push or rewrite published work.
- [ ] On the integrated candidate run `scripts/vendor`, `blood check core app/bring app/gui`,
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
