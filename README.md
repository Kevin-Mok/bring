# bring

> *One ring to rule them all:* one daemon, one event log, every agent you run.

![The bring phone page: a CTO chat with a project badge, streamed replies, a tool call, the model menu and the composer](assets/bring-phone-chat.png)

**bring** is one place to run a room full of coding agents. It keeps many short CTO chats,
one per topic; project leads that invent and queue work; sandboxed workers on Claude, Codex,
OpenCode and agy; and an approval gate before anything reaches `main`. It is for anyone who
already drives several agent CLIs by hand and is tired of babysitting terminals, losing track
of which session said what, and merging on a hunch.

The whole stack is written in [Blood](https://github.com/anomalyco/blood), a pre-alpha systems
language with effect rows, linear values and its own renderer: daemon, HTTP API, CLI, terminal
UI, shared GUI parts and a plain-HTML phone page. What makes it worth reading is not the feature
list but the shape underneath — an append-only event log is the only truth, every agent runs
inside `bwrap`, merges wait for one keypress, and the test suites replay recorded agent output
instead of spending quota, so the orchestration itself is verifiable.

## Table of contents

- [Tech stack and why chosen](#tech-stack-and-why-chosen)
- [How it fits together](#how-it-fits-together)
- [Build and install](#build-and-install)
- [Use it day to day](#use-it-day-to-day)
- [Commands and flags](#commands-and-flags)
- [Tests](#tests)
- [Status and limits](#status-and-limits)
- [License](#license)

## Tech stack and why chosen

| Layer | Where it lives | Why it was chosen |
|---|---|---|
| **Blood 0.0.22** — the language, toolchain and `tui`/`ui`/`http` packages | `workspace.blood`, `core/`, `app/`, `pkg/` (vendored by `scripts/vendor`) | One toolchain for daemon, CLI, terminal UI and GUI parts: effect rows make “which capability does this touch” explicit, so a pure decision cannot accidentally do I/O, and the same code style carries from `core` to `app/gui`. |
| **Event log as the source of truth** | `core/log.blood`, `core/state.blood` | State is folded from `events.jsonl` on every start, so a crash or restart loses nothing and every surface (TUI, API, phone) reads the same numbers. `append` then `apply` means a failed write changes nothing. |
| **`bwrap` sandbox per agent turn** | `core/launch.blood` | Agent CLIs get a worktree, not the machine: logins and the owner token are hidden, `/run` is masked, and background jobs die with the turn. Each lane's own CLI flags are pinned (`opencode run --standalone`, `--archived`) so tools cannot escape into a shared server. |
| **One runner, four parsers** | `app/bring/runner.blood`, `core/parse_*.blood` | Claude, Codex and OpenCode print one JSON object per line when headless and agy prints plain text, so streaming, stop and “20 stderr lines on failure” live in one runner behind four small parsers instead of four copies. |
| **Lane quotas via `quotarev`** | `core/quota`, `app/bring/work.blood` | Launches follow real remaining quota per lane (`od`, `codex`, `zai`, `free`, `claude`, `agy`, `go`), so idle lanes pick up work without spending tokens on a supervisor, and a 429 rests a lane instead of burning a retry. |
| **Local HTTP API, no framework** | `app/bring/api.blood` | Token-role checks (owner vs agent), constant-time comparison and a 1 MiB body limit are small enough to audit; the phone page, CLI and GUI all speak the same `/v1` contract. |
| **Terminal UI, GUI parts, phone page** | `app/bring/ui*.blood`, `app/gui/parts.blood`, `web/` | Keyboard-first at 160/90/50 columns for the terminal, shared drawing parts for the window, and a framework-free phone page (one JS module, no build step, no outside request) for the Pixel. |
| **Bash harness scripts** | `scripts/` | `check`, `vendor`, `install`, `phone`, `prove` and their tests are plain bash with temporary homes and fake binaries: no service install in tests, no real credentials, no network. |
| **systemd user service** | `scripts/install`, `scripts/bring.service` | `Restart=on-failure` with `KillMode=mixed` keeps one daemon alive across crashes without `sudo` and without sandbox options that would break the agents' own `bwrap`. |

## How it fits together

```text
 bring (terminal)        bring-gui (window)        phone browser (web/)
         \                      |                        /
          +----- bring serve (daemon, 127.0.0.1:7410) -----+
          |   event log -> state fold -> autopilot -> runner
          +---- quotarev --json (every 30 s) ---------------+
               |        |         |        |
            claude   codex   opencode   agy-runner     each in bwrap + its own worktree
```

A chat is a conversation with the CTO; a task is one outcome with a `check` command. The daemon
folds `ChatMade`/`UserSaid`/`AgentText`/`TaskStarted`/`TaskPassed`/`TaskMerged` events into state,
decides what to launch from lane quota, runs the agent inside the sandbox, then runs the task's
check in the same sandbox. A passing task becomes **Ready**; a merge happens only after
`bring approve TASK`, unless a project is set to `--merge auto`.

![The same page on a wide window: the chat list as a fixed sidebar beside the chat column](assets/bring-phone-wide.png)

## Build and install

Prerequisites, all verified against this repository's scripts:

- Blood **0.0.22** toolchain (`blood` on `PATH`, or point `blood` at it) — see
  `workspace.blood`; `scripts/vendor` refuses any other version.
- **Clang 19 or later** (`scripts/cc` looks for `clang-19`, `clang-20`, `clang-21`, then `clang`;
  override with `BRING_CLANG=/path/to/clang`). `sudo apt install clang-19 lld-19` is what
  `scripts/cc` suggests.
- **`bwrap`**, `git`, `gh`, `quotarev` for the lanes you use; `curl` and `jq` to exercise the HTTP API.
- Blood's packages are vendored, not fetched by the build:

```bash
git clone https://github.com/anomalyco/blood.git .ref/blood   # scripts/vendor wants tag v0.0.22
git -C .ref/blood checkout v0.0.22
scripts/vendor                                                # copies pkg/ from that tag
export PATH="$HOME/.blood/bin:$PATH" BLOOD_CC="$PWD/scripts/cc"
blood build app/bring --release -o bring                      # the binary this repo's scripts expect
```

Install it as a user service (never `sudo`), then start it:

```bash
scripts/install            # build, place ~/.local/bin/bring, write the unit, enable it
scripts/install --start    # install, then restart the service
scripts/install --dry-run  # print every step and change nothing
scripts/install --off      # stop, disable, remove the unit; keeps state, config and the binary
```

`scripts/install` accepts `--start`, `--off` and `--dry-run` and nothing else; combining
`--start` with `--off` is an error. There are no other flags.

## Use it day to day

```bash
bring                       # the terminal UI (needs a daemon; it says so when there is none)
bring serve                 # the daemon; BRING_PORT picks the port (default 7410)
bring status                # counts, lanes and what is waiting; --json for the raw snapshot
bring chat new --project atlas "watch the failing check and fix it"
bring task add atlas --title "fix flaky login check" --brief "..." --check "pytest -q tests/test_login.py"
bring approve t-12          # owner-only: merges the task's worktree once
```

`BRING_PORT` sets both the server's port and every client's base in one resolved value, so an
isolated daemon (`BRING_PORT=7419 bring serve`) is reachable by `BRING_PORT=7419 bring status`;
anything outside `1..65535` is refused before a socket is bound.

Put it on the phone over your tailnet (only port 8443 is touched):

```bash
scripts/phone              # prints the link and a QR code for https://<host>:8443
scripts/phone --plain      # ASCII only: no emoji, ASCII QR
scripts/phone --dry-run    # show what would run, change nothing
scripts/phone --off        # remove only port 8443; the 443 serve stays alone
```

Every owner action (`approve`, `archive`, `brain`, `pause`, `project add/remove`) is refused for
an agent token: that is the point of the two-token design. A chat can be switched between lanes
with `bring brain CHAT LANE`, and idle lanes will ask for work on their own when a project has
autopilot on and fewer than three tasks waiting.

## Commands and flags

`bring` prints this list itself (`bring help`); the flags below are exactly what it accepts.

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

Harness scripts and their flags: `scripts/check FILE.blood MIN` (type-check, lint, run one file's
tests), `scripts/prove --port N --idle-seconds N --status-ms N --keep` (the live proof below),
`scripts/install --start --off --dry-run`, `scripts/phone --off --dry-run --plain`.
`scripts/vendor` takes no flags.

## Tests

```bash
export PATH="$HOME/.blood/bin:$PATH" BLOOD_CC="$PWD/scripts/cc"
blood check core app/bring app/gui           # 0: types and effects
blood test core app/bring app/gui            # 389 tests, 0 failed (last measured on main)
node --test web/page_test.mjs                # 27 tests for the phone page's decisions
scripts/check app/bring/daemon.blood 18      # one file: check + lint + its tests, PASS at 30
```

Agent behaviour is tested against recorded fixtures in `tests/fixtures/` (`claude.jsonl`,
`codex.jsonl`, `opencode.jsonl`, `agy.jsonl`, `quotarev.json`), so a runner change is proved
without a model, a network or a token. The suites write only to `TempDir`s and fake homes.
`scripts/check FILE.blood MIN` is the per-card gate: `blood check`, `blood lint`, then that
file's tests, exiting non-zero unless every run passes and at least `MIN` tests ran.

![The phone home screen: Inbox 2 and Archived 1 with the recents list, a Ready task and a running task](assets/bring-phone-home.png)

## Status and limits

This is a working pre-alpha, not a finished product, and the README says so on purpose:

- Blood itself is pre-alpha; the toolchain is pinned to `0.0.22` because packages are vendored
  from that tag.
- The terminal app, HTTP API, daemon loop, shared GUI parts and the phone page are implemented
  and covered by the suites above. Still open in [`plans/bring.md`](plans/bring.md): the desktop
  window (`app/gui/main.blood`, not written yet), the daemon serving `web/` at `/`, and the
  release checklist runner (`scripts/prove`) that measures the status median, idle CPU and
  memory, `kill -9` restart, token modes, `401`/`403`, loopback refusal and a second daemon.
- The screenshots are real states of the phone page against fixture data (never a mockup), at
  412 × 915 and 1200 × 900. A terminal screenshot is not included because it needs a built
  binary plus a fake-agent daemon in one session; the page is the surface proved here.
- Only `127.0.0.1` is ever listened on; remote access is the tailnet link above, not a public port.

## License

MIT — see [LICENSE](LICENSE). Copyright (c) 2026 Kevin Mok.
