![bring — however many plans you bring, one ring musters them, written in Blood 0.0.22](assets/bring.svg)

# bring

> **a stupidly simple way to run every coding agent you own.** one log. one keypress. no babysitting.

### Bring your ideas. Rule your whole AI army with one ring.

*However many plans you bring, one ring musters them — spent to the last drop on work that ships. And that ring is a file.*

![The bring phone page: a CTO chat with a project badge, streamed replies, a tool call, the model menu and the composer](assets/bring-phone-chat.png)
*The ring in your pocket: same chats, same ring, same approvals — one HTML page, no app store.*

**You are the scheduler. That is the bug.** A quota of lanes, four agent CLIs, a dozen worktrees,
as many chats, projects and tasks as you care to bring — and one human deciding what runs next,
which session said what, and whether to merge on vibes.
**bring** takes that job: it summons Claude, Codex, OpenCode and agy into sandboxed worktrees, keeps
one short CTO chat per topic, and folds every action into a single append-only log — the ring — so
the terminal, the window and your phone can never disagree. It spends the quota you already pay for
on work that ships, instead of on a supervisor watching it.

Every layer is [Blood](https://github.com/anomalyco/blood) 0.0.22 — a language with four releases
in its first three days, effect rows, linear values and its own renderer. That is why the suites
replay recorded agent output instead of burning your quota on a model, every turn runs inside
`bwrap`, and nothing merges without your keypress. The ink and crimson on this page are Blood's
own palette, not a mood board.

- **One ring, many clients.** The truth is one file, `~/.local/state/bring/events.jsonl`. State folds
  from it on every start, every change is `append` then `apply`, and a failed write changes nothing —
  so a kill -9 costs a restart, not a story.
- **Sandboxed by default, not by policy.** Each turn gets its own worktree in `bwrap`: logins, the
  owner token and `/run` are masked, background jobs die with the turn, and `opencode` is pinned to
  `--standalone` so its tools cannot escape into a shared server.
- **An army, not a queue.** Every 30 seconds the ring re-reads what is left on each
  lane (`quotarev --json`) and launches on every one that still has power while work is waiting —
  an idle ring is wasted power. A drained ring rests, a 429 rests a lane instead of burning a retry,
  and the work moves to the next. `bring brain` switches a chat's lane for its next turn,
  `bring pause` holds the queue, `bring task stop` ends a running turn, `bring resume` sends work
  again.
- **Your keypress before merge.** A task passes its own `check` first, becomes **Ready**, then waits
  for `bring approve TASK` — unless you set a project to `--merge auto`.

## Table of contents

- [Tech Stack And Why Chosen](#tech-stack-and-why-chosen)
- [The ring: one truth, many clients](#the-ring-one-truth-many-clients)
- [Build and install](#build-and-install)
- [Summoning, day to day](#summoning-day-to-day)
- [Commands, nothing hidden](#commands-nothing-hidden)
- [Proof it holds](#proof-it-holds)
- [What is not done yet](#what-is-not-done-yet)
- [License](#license)

## Tech Stack And Why Chosen

| Layer | Where it lives | Why it was chosen |
|---|---|---|
| **Blood 0.0.22** — language, toolchain, `tui`/`ui`/`http` packages | `workspace.blood`, `core/`, `app/`, `pkg/` (vendored by `scripts/vendor`) | One toolchain for daemon, CLI, terminal UI and GUI parts; effect rows mean a pure decision cannot quietly gain I/O, and every layer is small enough to read in an afternoon. |
| **Event log as the only truth** | `core/log.blood`, `core/state.blood` | State folds from `events.jsonl` on every start, so a crash loses nothing and the TUI, API, GUI and phone read identical numbers. `append` then `apply` makes a failed write a no-op instead of a half-truth. |
| **`bwrap` sandbox per turn** | `core/launch.blood` | Agents get a worktree, not the machine: logins and the owner token hidden, `/run` masked, jobs dying with the turn, each lane's CLI flags pinned so tools cannot escape into a shared server. |
| **One runner, four parsers** | `app/bring/runner.blood`, `core/parse_*.blood` | Claude, Codex and OpenCode print one JSON object per line when headless and agy prints plain text, so streaming, stop and "20 stderr lines on failure" live in one runner behind four small parsers instead of four copies. |
| **Lane quotas via `quotarev`** | `core/quota`, `app/bring/work.blood` | Quota is spent per real remaining amount on each lane (`od`, `codex`, `zai`, `free`, `claude`, `agy`, `go`): a lane with power launches, a drained one rests, and tokens go to work instead of to a supervisor watching it. |
| **Local HTTP API, no framework** | `app/bring/api.blood` | Token roles (owner vs agent) compared in constant time, 1 MiB body cap, and a `/v1` contract small enough to audit — the phone page, the CLI and the GUI all speak it. |
| **Terminal UI, GUI parts, phone page** | `app/bring/ui*.blood`, `app/gui/parts.blood`, `web/` | Keyboard-first at 160/90/50 columns, shared drawing parts for the window, and a framework-free phone page (one JS module, no build step, no outside request, `default-src 'self'`). |
| **Bash harness scripts** | `scripts/` | `check`, `vendor`, `install`, `phone`, `prove` are plain bash with temporary homes and fake binaries: no service installed in tests, no real credentials, no network. |
| **systemd user service** | `scripts/install`, `scripts/bring.service` | `Restart=on-failure` with `KillMode=mixed` keeps one daemon alive across crashes without `sudo` and without sandbox flags that would break the agents' own `bwrap`. |

## The ring: one truth, many clients

`bring` is the verb, the ring is the log, and you are the lord of the host. You bring the idea,
and the one ring reads which lane still has power, spends it on that idea, switches it when you say
so, stops it when it must, and sends it again — then one keypress lands the result. Every part of
that loop is a line in one file: `core/quota` reads the power, `core/log` keeps the ring.

![Architecture: four agent CLIs feed a sandboxed runner that appends to one event log, while the terminal, window and phone read it](assets/bring-ring.svg)
*Every arrow is a real code path: `core/launch.blood`, `app/bring/work.blood`, `app/bring/api.blood`.*

Turns are `append`, never edit: the daemon folds `ChatMade`/`UserSaid`/`AgentText`/`TaskStarted`/
`TaskPassed`/`TaskMerged` into state, decides what to launch from lane quota, runs the agent inside
the sandbox, then runs the task's `check` in the same sandbox. A passing task becomes **Ready**; a
merge waits for `bring approve TASK` unless a project is set to `--merge auto`.

![The same page on a wide window: the chat list as a fixed sidebar beside the chat column](assets/bring-phone-wide.png)
*Same log, wider glass: the sidebar is the chat list, the lanes sit at its foot.*

## Build and install

Prerequisites, verified against this repository's own scripts:

- Blood **0.0.22** toolchain (`blood` on `PATH`) — see `workspace.blood`; `scripts/vendor` refuses any other version.
- **Clang 19 or later** (`scripts/cc` looks for `clang-19`, `clang-20`, `clang-21`, then `clang`; override with `BRING_CLANG=/path/to/clang`; it suggests `sudo apt install clang-19 lld-19`).
- **`bwrap`**, `git`, `gh`, `quotarev` for the lanes you use; `curl` and `jq` to exercise the HTTP API.
- Blood's packages are vendored from a tag, not fetched by the build:

```bash
git clone https://github.com/anomalyco/blood.git .ref/blood   # scripts/vendor wants tag v0.0.22
git -C .ref/blood checkout v0.0.22
scripts/vendor                                                # copies pkg/ from that tag
export PATH="$HOME/.blood/bin:$PATH" BLOOD_CC="$PWD/scripts/cc"
blood build app/bring --release -o bring                      # the binary this repo's scripts expect
```

Install as a user service (never `sudo`), then start it:

```bash
scripts/install            # build, place ~/.local/bin/bring, write the unit, enable it
scripts/install --start    # install, then restart the service
scripts/install --dry-run  # print every step and change nothing
scripts/install --off      # stop, disable, remove the unit; keeps state, config and the binary
```

`scripts/install` accepts `--start`, `--off` and `--dry-run` and nothing else; `--start` with `--off`
is an error. There are no other flags.

## Summoning, day to day

```bash
bring                       # the terminal UI (needs a daemon; it says so when there is none)
bring serve                 # the daemon; BRING_PORT picks the port (default 7410)
bring status                # counts, lanes and what is waiting; --json for the raw snapshot
bring chat new --project atlas "watch the failing check and fix it"
bring task add atlas --title "fix flaky login check" --brief "..." --check "pytest -q tests/test_login.py"
bring approve t-12          # owner-only: merges the task's worktree once
```

`BRING_PORT` resolves once and drives both the server and every client base, so an isolated daemon
(`BRING_PORT=7419 bring serve`) is reachable by `BRING_PORT=7419 bring status`; anything outside
`1..65535` is refused before a socket is bound.

Put the ring on your phone over your tailnet (only port 8443 is touched):

```bash
scripts/phone              # prints the link and a QR code for https://<host>:8443
scripts/phone --plain      # ASCII only: no emoji, ASCII QR
scripts/phone --dry-run    # show what would run, change nothing
scripts/phone --off        # remove only port 8443; the 443 serve stays alone
```

Every owner action (`approve`, `archive`, `brain`, `pause`, `project add/remove`) is refused for an
agent token — that is the whole point of the two-token design. Switch a chat between lanes with
`bring brain CHAT LANE`; idle lanes ask for work on their own when a project has autopilot on and
fewer than three tasks waiting.

![The phone home screen: Inbox 2 and Archived 1 with the recents list, a Ready task and a running task](assets/bring-phone-home.png)
*Inbox 2, Archived 1, one Ready task waiting for the keypress.*

## Commands, nothing hidden

`bring` prints this list itself (`bring help`); these are exactly the flags it accepts.

| Command | Flags that exist | Who may run it |
|---|---|---|
| `bring` | none — opens the terminal UI when both ends are a terminal; prints `status` when piped | owner |
| `bring serve` | `BRING_PORT` (default `7410`) | owner |
| `bring status` | `--json` | any token |
| `bring chat new` | `--project P`, then optional `TEXT` | any token |
| `bring chat list` | `--json` | any token |
| `bring chat title` | `CHAT TITLE` (no flags) | any token |
| `bring chat archive` | `--restore` | owner |
| `bring say` | `--wait` | any token |
| `bring task add` | `--title`, `--brief`, `--check`, `--chat` | any token |
| `bring task list` / `task show` / `task stop` | `--json` on `list` only | any token |
| `bring approve TASK` | none | owner |
| `bring brain CHAT LANE` | lane is one of `od codex zai free claude agy go` | owner |
| `bring pause` / `bring resume` | none | owner |
| `bring project add` | `NAME PATH`, `--mode local\|pr`, `--merge ask\|auto`, `--autopilot true\|false` | owner |
| `bring project list` / `project remove` | `--json` on `list` only | owner |

Exit codes are part of the contract: `0` done, `1` failed, `2` bad usage, `3` daemon not running.

Harness scripts and their flags: `scripts/check FILE.blood MIN` (type-check, lint, then that file's
tests), `scripts/install --start --off --dry-run`, `scripts/phone --off --dry-run --plain`;
`scripts/vendor` takes no flags.

## Proof it holds

```bash
export PATH="$HOME/.blood/bin:$PATH" BLOOD_CC="$PWD/scripts/cc"
blood check core app/bring app/gui           # 0: types and effects
blood test core app/bring app/gui            # 389 tests, 0 failed (last measured on main)
node --test web/page_test.mjs                # 27 tests for the phone page's decisions
scripts/check app/bring/daemon.blood 18      # one file: check + lint + its tests, PASS at 30
```

Agent behaviour is tested against recorded fixtures in `tests/fixtures/` (`claude.jsonl`,
`codex.jsonl`, `opencode.jsonl`, `agy.jsonl`, `quotarev.json`), so a runner change is proved without
a model, a network or a token. `scripts/check FILE.blood MIN` is the per-card gate: `blood check`,
`blood lint`, then that file's tests — non-zero unless every run passes and at least `MIN` ran.
Suites write only to `TempDir`s and fake homes.

## What is not done yet

Early is a feature only if it is said out loud:

- Blood 0.0.22 is pre-alpha, so the toolchain is pinned and packages are vendored from that tag.
- Implemented and covered above: terminal app, HTTP API, daemon loop, shared GUI parts, phone page.
  Still open in [`plans/bring.md`](plans/bring.md): the desktop window (`app/gui/main.blood`, not
  written yet), the daemon serving `web/` at `/`, and the release checklist runner (`scripts/prove`)
  that measures status median, idle CPU and memory, kill -9 restart, token modes, `401`/`403`,
  loopback refusal and a second daemon.
- Screenshots are real states of the phone page against fixture data, never a mockup, at 412 × 915
  and 1200 × 900. No terminal shot yet: it needs a built binary plus a fake-agent daemon at once.
- GitHub's language bar still calls this *JavaScript*: Linguist has never heard of Blood, and new
  languages are not in its list. The orchestrator is `core/`, `app/bring/` and `app/gui/`; the JS
  is the phone page's one module.
- Only `127.0.0.1` is ever listened on. No account, no telemetry, no cloud: remote access is the
  tailnet link above, not a public port.

## License

MIT — see [LICENSE](LICENSE). Copyright (c) 2026 Kevin Mok.
