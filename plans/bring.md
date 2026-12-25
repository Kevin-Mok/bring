# bring: one place to run every coding agent

Workers: read `prompts/bring-card.md` first. Your card ID is in your launch message.

## Context

Kevin runs agents on seven quota lanes and coordinates them by hand. Firstmate does part of this, but it is bash plus tmux and its December tasks are parked. quotarev already knows which lane has quota left; nothing acts on it.

`bring` is a small Blood program that does. Kevin is the CEO and keeps many short chats with the CTO, one per topic. The CTO runs project leads, and leads launch workers. A daemon keeps lanes busy using quotarev, without spending tokens on supervision.

**Done means:** `bring` opens a terminal UI with a sidebar of chats; idle lanes pick up work on their own; the same chats open in a desktop window and on the Pixel 9 over Tailscale; Firstmate is retired.

**Decided by Kevin**
- Replace Firstmate, not wrap it.
- CTO starts on Claude and can switch to Codex, 1214 or Z.ai in any chat.
- Fully automatic: the CTO invents and launches work across projects.
- Blood's own `tui`, not OpenTUI.
- Name and command: `bring`.
- Many CTO chats, one per topic, so none grows long enough to lose track. The phone home screen follows the OpenCode Android app.

**Defaults I chose (say so if one is wrong)**
- "Fully automatic" covers inventing, launching, testing and retrying. **Merging to main waits for one keypress from Kevin**, unless a project is set to `merge = "auto"`.
- New repo `/home/kevin/coding/bring`. quotarev is public, and this holds private project names, so it stays separate and private.
- Autopilot projects at the start: `quotarev`, `fondly`, `ranger-tui`, `ranger-blood`, `portfolio-site`, `ai-blog`, `twitter-cap-bot`, `job-search-discord-mvp`. Never `personal-context`. Others join with `bring project add`.

## Facts checked (2026-12-24)

| Fact | Effect |
|---|---|
| Blood 0.0.22 and Clang 19 are installed. Blood is pre-alpha, with four releases (0.0.19 to 0.0.22) between Dec 22 and 24 | Pin `0.0.22`. Update only as its own task |
| Blood ships `tui`, `ui`, `ui.web`, `http`, `pty`, and `std.sys.spawn_io` (two-way child pipes) | No FFI of our own |
| `ranger-blood` is Kevin's, with working `scripts/{cc,vendor,check,card,merge-card}` and a `blood-tui` skill | Copy and rename them |
| Claude, Codex, OpenCode and agy all print one JSON object per line when headless | One runner, four small parsers |
| `opencode run` uses the background server by default, so its tools would run outside a sandbox | Always pass `--standalone` |
| Worker sessions fill Recents in Kevin's OpenCode app today. `opencode run --archived` keeps a session out of the lists | Always pass `--archived` |
| `bwrap` 0.9.0 works here without root | Every agent runs sandboxed |
| Blood's web renderer falls back from WebGPU to Canvas 2D, and handles touch pointers | One UI for desktop and phone is plausible. Not proven on a phone |
| Crypt, Anomaly's own Blood mail app, uses a TypeScript page for browsers instead of `ui.web` | Prove `ui.web` with a spike before building on it |
| Tailscale HTTPS works. Port 443 already serves `127.0.0.1:8787` | Use 8443. Leave 443 alone |
| 9 eco workers are running and load is about 14 on 12 cores | Launch limits must count other sessions |
| Firstmate has 16 task records with worktrees, some unfinished | Retiring it deletes nothing |

## Prior art

| Project | License | Borrow | Avoid |
|---|---|---|---|
| `kunchenguid/firstmate` | MIT | Task briefs, "a status line is an event, not the truth", never discard unlanded work | tmux scraping, 6,000-line spawn script |
| `himkt/cafleet` | MIT | Durable messages between agents | tmux or herdr dependency |
| `anomalyco/opencode-rune` | MIT | Session timeline and sidebar layout | Rust/Rune code |
| `anomalyco/crypt` | none stated | Idea only: one server, native window, browser page | Its code |
| `Kevin-Mok/ranger-blood` | MIT | Build scripts, Blood skill, card workflow | - |

## Design

```text
 bring (terminal)   bring-gui (window)   phone browser
        \                 |                /  https :8443 (tailnet only)
         +----- bring serve (daemon, 127.0.0.1:7410) ------+
         | event log -> state -> autopilot -> runner       |
         +---- quotarev --json (every 30 s) ---------------+
              |          |          |         |
           claude     codex     opencode     agy      each in bwrap + its own worktree
                             (zai, od, go, free)
```

- **Event log is the truth.** Everything is one line in `~/.local/state/bring/events.jsonl`. State is rebuilt by replaying it, so a restart loses nothing.
- **Agents drive the daemon with the `bring` command**, not MCP. Every harness has a shell, so switching brains needs no setup.
- **Switching brain:** the daemon owns the transcript. A switch starts a new session on the new lane, opened with the last 20 turns and the open tasks. The same step runs by itself when a chat passes 50k context tokens.
- **Chats are cheap and separate.** Each has its own transcript, session and brain, a title, and a project or "all projects". A chat tied to a project is that project's lead. A lead's final reply goes to the chat that messaged it.
- **Chats agree without sharing transcripts.** Each turn starts with a brief of at most 1,000 tokens, built by the daemon: running and waiting tasks, lanes, and the last 30 notes. The CTO records a decision with `bring note`, and every other chat sees it on its next turn.
- **Results come back to the chat that asked.** A task remembers its chat. Autopilot planning uses a fresh chat each time, archived when it ends, so it never fills yours.
- **Clients poll** `GET /v1/events?since=N` every 100 ms while something is streaming, otherwise every second. No SSE or WebSocket code. Typing is handled locally, so it never waits for this.

**Terminal**

```text
 RECENTS          | Sidebar polish   claude sonnet low | LANES
 F Sidebar polish | you   get fondly's sidebar done    | od      push  4/10
 Q Reload bug   o | cto   Two tasks queued. sidebar-   | codex   push  1/2
 * Plan next week |       fix is running on od.        | zai     use   0/1
   Archived 12    |                                    | claude  pace  1/1
 TASKS            |                                    | go      stop  0
 > sidebar-fix 2m |                                    |
 ! merge-me       | > _                                | INBOX 1
 n new  / find  e archive  b brain  a approve  x stop  p pause  ? help
```

The letter is the chat's project; `*` means all projects. Below 100 columns the right panel hides; below 60 only one pane shows.

**Phone**, following the OpenCode Android drawer: "Home" title with a search button; an Inbox row and an Archived row, each with a count; then Recents, newest first, one line each with the project's letter badge, a title that fades out, and a dot when unread. "New chat" sits bottom left and settings bottom right, both always in reach. Tapping a chat opens it full screen; swiping from the left edge brings the drawer back. It installs to the home screen from Chrome. The window shows the same drawer as a fixed sidebar.

**Which lane gets a job:** drop lanes marked THROTTLE or with no free slot, then prefer `USE NOW`, then `SURPLUS`, then `ON PACE`.

| Lane | Model | Slots | Extra rule |
|---|---|---|---|
| `od` | `opendesign/deepseek-v4.1-flash-eco` | 10 | Subtract eco workers from other sessions |
| `codex` | `codex.model` from quotarev | 2 | - |
| `zai` | `zai-coding-plan/glm-5.4`, variant `low` | 1 | Only when `zai_eligible` |
| `free` | `opencode/deepseek-v4.1-flash-free` | 2 | Only when `free_pool.status` is `FREE` |
| `claude` | `sonnet`, effort `low` | 1 | Chats come first |
| `agy` | `gemini-helium-low` | 0 | Its login lives in the desktop keyring, which the sandbox hides on purpose. Never picked in this version |
| `go` | `opencode-go/deepseek-v4.1-flash` | 1 | Last resort |

No launch when 1-minute load is above 12, when quota data is older than 10 minutes, or while paused. At most 5 workers when any is not `od`.

**Autopilot:** every 5 seconds, fill free slots from the queue. If the queue is shorter than the free slots, ask the CTO for more tasks, at most once per 30 minutes. A task needs a `check` command, or it is refused. A failed check gets one retry with the failure text, then goes to the inbox.

**Safety**

| Risk | Guard |
|---|---|
| An unattended agent damages files | `bwrap`: whole disk read-only except its worktree, the repo's `.git` and the harness's own state |
| An agent pushes or publishes | `~/.ssh`, `~/.config/gh`, `/run/user` and `SSH_AUTH_SOCK` are hidden. Only the daemon pushes |
| An agent approves its own merge | Two tokens. The one that can approve is hidden from the sandbox |
| An agent leaves something your own tools run later, or reads another login | It gets its own `~/.claude`, `~/.codex`, OpenCode folders and `~/.cache`, kept in `~/.local/state/bring/agents`, with a login copy that cannot be renewed |
| An agent plants Git config that the daemon's own `git` obeys | `.git` is read-only except objects, `bring/*` branches and the task's own worktree entry; nested repositories are refused |
| An agent moves `main` through the shared `.git` | The daemon compares `main` before and after. If it moved, the task fails and goes to the inbox |
| A web page calls the daemon | Loopback only, and every request needs a token |
| An agent uses Docker to write anywhere (this account is in the `docker` group) | The Docker and libvirt sockets are covered |
| An agent edits its harness settings so a hook runs outside the sandbox | Settings, hooks, plugins and skills are read-only |
| Runaway usage | Slots above, 45 minutes per task, `p` pauses everything |

The sandbox does not block the network, so an agent can still send project text to its own provider, as it does today.

## Contract

Bootstrap writes these to `core/types.blood`, makes them compile, and commits before any card starts. If the compiler refuses a derive, bootstrap changes the type, never a card.

```blood
namespace bringcore

pub enum Lane { Od, Codex, Zai, Free, Claude, Agy, Go }
pub enum Status { UseNow, Surplus, OnPace, Throttle, Unknown }
pub enum TaskState { Queued, Running, Checking, Ready, Failed, Stopped, Merged }
pub enum Merge { Ask, Auto }
pub enum Mode { Local, Pr }
pub enum Kind { ChatMade, ChatTitled, ChatArchived, ChatRestored, NoteAdded, UserSaid, AgentText, AgentTool, SessionSet, Usage, TurnDone, TurnFailed, BrainSet,
                TaskAdded, TaskStarted, TaskPassed, TaskFailed, TaskStopped, TaskMerged, Paused, Resumed }

pub struct Brain { pub lane: Lane, pub model: str, pub effort: str }
pub struct Event { pub seq: u64, pub at_ms: i64, pub kind: Kind, pub chat: str, pub task: str, pub text: str }
pub struct Task { pub id: str, pub chat: str, pub project: str, pub title: str, pub brief: str, pub check: str,
                  pub state: TaskState, pub lane: Option<Lane>, pub tries: u64, pub started_ms: i64, pub note: str }
pub struct Chat { pub id: str, pub title: str, pub project: str, pub archived: bool, pub last_ms: i64,
                  pub brain: Brain, pub session: str, pub context_tokens: u64,
                  pub busy: bool, pub unread: u64, pub turns: Vec<Event> }
pub struct Project { pub name: str, pub path: str, pub mode: Mode, pub merge: Merge, pub autopilot: bool }
pub struct State { pub seq: u64, pub paused: bool, pub notes: Vec<str>, pub chats: Vec<Chat>, pub tasks: Vec<Task> }
pub struct LaneQuota { pub lane: Lane, pub status: Status, pub five_hour_left: f64, pub week_left: f64, pub model: str }
pub enum Out { Session(str), Text(str), Tool(str), Usage(u64), Done, Failed(str) }
pub enum Act { Launch { task: str, brain: Brain }, AskForWork { slots: u64 }, TimeOut { task: str } }
```

JSON field names match the Blood names. An empty `project` on a chat means all projects. `TaskAdded.text` holds the task as JSON; `BrainSet.text` holds the brain as JSON; `Usage.text` holds the context token count.

**HTTP**, JSON in and out, `Authorization: Bearer TOKEN`:

| Call | Token | Does |
|---|---|---|
| `GET /v1/state` | either | Full state plus lanes |
| `GET /v1/events?since=N` | either | Events after N, at most 500 |
| `POST /v1/chat {project,text}` | either | Start a chat, returns its ID |
| `POST /v1/title {chat,title}` | either | Rename a chat |
| `POST /v1/archive {chat,on}` | owner | Archive or restore a chat |
| `POST /v1/read {chat}` | owner | Clear a chat's unread dot |
| `POST /v1/note {text}` | either | Record a decision for all chats |
| `POST /v1/say {chat,text}` | either | Send a message |
| `POST /v1/task {chat,project,title,brief,check}` | either | Queue a task |
| `POST /v1/stop {task}` | either | Stop a task |
| `POST /v1/brain {chat,lane}` | owner | Switch brain |
| `POST /v1/approve {task}` | owner | Merge |
| `POST /v1/pause {on}` | owner | Pause or resume launches |

Every accepted POST answers `{"id":"..."}`, empty when there is no new ID. A refused one answers 404 or 422 with `{"error":"..."}`. 401, 403 and 413 may have no body.

**Commands:** `bring` (UI), `bring serve`, `bring status [--json]`, `bring chat new|list|title|archive`, `bring say CHAT TEXT [--wait]`, `bring note TEXT`, `bring task add PROJECT --title T --brief B --check CMD`, `bring task list|show|stop`, `bring approve TASK`, `bring brain CHAT LANE`, `bring pause|resume`, `bring project add|list|remove`. Exit codes: 0 done, 1 failed, 2 bad usage, 3 daemon not running.

**Files:** `~/.config/bring/projects.json`; state in `~/.local/state/bring/` (`events.jsonl`, `agent.token`, `owner/token` mode 0600, `worktrees/TASK`). Branches are named `bring/TASK`.

## Bootstrap (orchestrator, before any worker)

1. `git init` in `/home/kevin/coding/bring`; copy this plan to `plans/bring.md`; write `prompts/bring-card.md` from ranger-blood's; commit `docs(plan): add bring`. Create the **private** GitHub repo `Kevin-Mok/bring` and push. *Approving this plan approves that.*
2. Copy ranger-blood's five scripts and the `blood-tui` skill, rename paths, add `http`, `tls`, `schedule`, `html` and their dependencies to `scripts/vendor`.
3. Write the workspace: `core` (`bringcore`), `app/bring`, `app/gui`; types above; one stub per card; MIT `LICENSE`.
4. Record `tests/fixtures/{claude,codex,opencode,agy}.jsonl` by sending each CLI one tiny prompt that uses one tool, plus one failed run each. Save a trimmed `quotarev.json`. *This uses a little quota on each lane.*
5. **Spikes. Stop and report if one of the first three fails after 3 attempts.**
   - `spawn_io` streams 10 children at once while the HTTP server still answers.
   - A `tui` chat with 5,000 messages stays responsive while text streams in.
   - Claude, Codex and `opencode run --standalone` each finish a turn inside `bwrap`.
   - `ui.web` on the Pixel 9: scroll, type with the on-screen keyboard, send. **If this one fails, `phone-page` replaces `gui-web`.**

## Cards

**The committed stubs are the contract.** `core/types.blood`, `app/bring/types.blood` and the signatures in your stub file win over any wording below. Helpers you add are `priv` and start with your file's name, because all files in a folder share one namespace.

Rules: edit only the listed file and its `_tests.blood`. Write the tests first and see them fail against the stub. Done-check is `scripts/check FILE MIN`, expecting `PASS`. Report status, files, commands with exit codes, risks. Workers never push.

### Swarm order (Kevin: "zerg 10 eco")

Bootstrap commits every signature first, so cards build against stubs instead of waiting for each other. Never assert another card's output. Slots refill as soon as one frees.

| Pool | Cards | Starts |
|---|---|---|
| A, 19 cards | all of wave 1, `runner`, `deliver`, `http-api`, `commands`, `tui-sidebar`, `tui-chat`, `tui-lanes`, `phone-link` | After bootstrap |
| B | `turn-text`, `daemon-loop`, `tui-join`, `gui-parts`, `phone-page`, `install-service`, `live-proof` | When pool A is merged |
| C | `gui-window`, `gui-web` or `phone-page`, `discord-route` | After Kevin's daily-use checkpoint |

`cto-rules` and `firstmate-retire` are the orchestrator's. `http-api` talks to a `Core` service (`send`, `snapshot`, `since`) that `daemon-loop` implements, so its tests use a fake one.

### Wave 1: pure logic, all parallel

**`event-log`** `core/log.blood`, min 5. `append(dir: str, e: Event)`, `load(dir: str) -> Vec<Event>`. Both need `Fs` and fail `IoError`. Append writes one line and syncs. Tests: round trip; missing file gives an empty list; a cut-off last line is dropped; a bad middle line fails with its line number; newlines in text survive. Commit `feat(core): add event log`.

**`state-fold`** `core/state.blood`, min 13. `apply(mut s: State, e: Event)`, `replay(es: Vec<Event>) -> State`. An event with `seq <= s.seq` is ignored. `ChatMade` creates a chat with Claude `sonnet` `low`; its title is the first 40 characters of its first message until `ChatTitled`. A new message restores an archived chat. `BrainSet` clears `session`. `notes` keeps the last 30. `brief(s: State, chat: str) -> str` builds the shared brief, at most 4,000 bytes, dropping the oldest notes first. `turns` keeps the last 5,000. Tests: each task transition; a finished task ignores a late `TaskStarted`; duplicates; unread counts; pause and resume; archive and restore; the brief's size limit; one chat's text never appears in another's brief. Commit `feat(core): fold events into state`.

**`quota-read`** `core/quota.blood`, min 6. `parse(json: str) -> Vec<LaneQuota>` fails `std.json.Bad`. Providers map `claude`, `zai`, `opencode-go` to `Go`, `opendesign` to `Od`, `codex`, `agy`; `free_pool` becomes `Free`. `zai_eligible: false` or an unavailable lane becomes `Throttle`. A status starting with `USE NOW` is `UseNow`; an unrecognised one is `Unknown`. A missing window reads 0. Tests use the fixture and each rule. Commit `feat(core): read quotarev state`.

**`lane-pick`** `core/pick.blood`, min 10. `pick(q: Vec<LaneQuota>, running: Vec<Lane>, outside_od: u64, load1: f64, quota_age_ms: i64) -> Option<Brain>`, `free_slots(...same...) -> u64`. Rules are the lane table and limits above. Ties go to table order. `Unknown` is never picked. Tests: each limit, each status order, `go` only when nothing else fits, all throttled gives `.None`. Commit `feat(core): pick the lane for a job`.

**`parse-claude`** `core/parse_claude.blood`, min 5. See "All parsers".

**`parse-codex`** `core/parse_codex.blood`, min 5. See "All parsers".

**`parse-opencode`** `core/parse_opencode.blood`, min 5. See "All parsers".

**`parse-agy`** `core/parse_agy.blood`, min 5. See "All parsers".

*All parsers:* one function, `NAME_line(s: str) -> Vec<Out>`. Never fails: text that is not JSON, or an unknown event type, gives an empty list.

| Parser | Session | Text and tools | Usage | Done / Failed |
|---|---|---|---|---|
| claude | `system`/`init` `.session_id` | `assistant` `.message.content[]`: `text`, `tool_use` | `assistant` `.message.usage`: input + cache_read + cache_creation, skipped when 0 | `result`: `is_error` false or true (`.result`) |
| codex | `thread.started` `.thread_id` | `item.completed`: `agent_message`; `command_execution` as the tool. Ignore `item.type` `error` (warnings) and `tool_call` | `turn.completed` `.usage.input_tokens` | `turn.completed` / `turn.failed` `.error.message`. Ignore the bare `error` line, which repeats it |
| opencode | `step_start` `.sessionID` | `text` `.part.text`; `tool_use` `.part.tool` + input | `step_finish` tokens: input + cache.read + cache.write | `step_finish` with `reason` `stop` / `error` `.error.message` |
| agy | none | **Prints plain text, not JSON:** every non-blank line is `Text`. No tools | none | none; the runner uses the exit code |

 A tool call becomes one short line such as `edit src/main.rs`. Tests use the recorded fixture, the failed run, a half line and an unknown type. Commit `feat(core): parse NAME output`.

**`launch-line`** `core/launch.blood`, min 9. `command(b: Brain, prompt: str, session: str, cwd: str, git_dir: str, home: str, worker: bool) -> std.sys.Command`. Builds `bwrap --die-with-parent --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --tmpfs /run/user`, hides `~/.ssh`, `~/.config/gh` and `~/.local/state/bring/owner`, unsets `SSH_AUTH_SOCK`, covers `/run/docker.sock` and `/run/libvirt` (`--ro-bind-try /dev/null /run/docker.sock`, `--tmpfs /run/libvirt` only if it exists), and binds the harness's own state read-write. After those, bind these back read-only, so an agent cannot change its own settings: `~/.claude/{settings.json,CLAUDE.md,plugins,skills}`, `~/.codex/{config.toml,hooks.json,skills}` (`--ro-bind-try`). `cwd` and `git_dir` are writable only when `worker`. The prompt goes in as one argument, never through a shell. Then the harness: `claude -p --output-format stream-json --verbose`, `codex exec --json`, `opencode run --standalone --archived --auto --format json`, or `agy-runner --output-format stream-json`, with these flags, all checked on this machine:

| Lane | Model and effort | Unattended | Resume | Writable state |
|---|---|---|---|---|
| Claude | `--model M --effort E` | `--permission-mode bypassPermissions` | `--resume ID` | `~/.claude`, `~/.claude.json` |
| Codex | `-m M` | `--dangerously-bypass-approvals-and-sandbox --skip-git-repo-check` | `codex exec resume --json [flags] ID PROMPT` | `~/.codex` |
| Od, Zai, Free, Go | `-m M`, or `-m M#E` when effort is set | `--auto` | `--session ID` | `~/.local/share/opencode`, `~/.local/state/opencode` |
| Agy | `--model M` | `--no-fallback` | none: the session is ignored | `~/.gemini` |

Every lane also gets `~/.cache`. Put `--` before the prompt when the prompt starts with a dash. Tests: every lane; resume and fresh; a prompt with quotes and a leading dash; a chat gets no writable project path; the Docker socket is covered; settings are bound read-only after the writable state. Commit `feat(core): build sandboxed launch commands`.

**`autopilot-step`** `core/autopilot.blood`, min 9. `next(s: State, q: Vec<LaneQuota>, outside_od: u64, load1: f64, quota_age_ms: i64, now_ms: i64, last_ask_ms: i64) -> Vec<Act>`. Oldest queued task first, at most 2 running per project, `TimeOut` after 45 minutes, `AskForWork` at most every 30 minutes. Paused returns only `TimeOut`. Tests: each rule and an empty queue. Commit `feat(core): decide what to launch next`.

**`worktree`** `core/tree.blood`, min 7. `add(repo: str, task: str, root: str) -> str`, `main_sha(repo: str) -> str`, `diff_stat(tree: str) -> str`, `land(repo: str, task: str)`, `drop_if_landed(repo: str, tree: str) -> bool`. `land` rebases, then fast-forwards; a conflict aborts and fails with the file names; it refuses if the main checkout has changes to the same files. `drop_if_landed` never uses `--force`. Tests use real Git in `TempDir`. Commit `feat(core): manage task worktrees`.

### Wave 2: the daemon

**`runner`** `app/bring/runner.blood`, min 7. `run_turn(...)` spawns with `spawn_io`, sends each parsed `Out` to one channel, and on stop sends SIGTERM then SIGKILL after 5 seconds to the whole process group. A turn that exits 0 on the `Agy` lane without `Done` sends `Done`. Any other exit without `Done` or `Failed` sends `Failed` with the last 20 stderr lines. Tests use a shell script that replays fixtures. Commit `feat(bring): run agent turns`.

**`turn-text`** `app/bring/turns.blood`, min 12. Pure text. `chat_prompt` joins, in this order: `rules`, `bringcore.brief(s, chat)`, one line per lane (`od surplus`), then the messages. With a session, the messages are the `UserSaid` turns with a number above `since`; `since` 0 means unknown, and then only those after the last `AgentText` or `AgentTool`. The same byte limit applies. Without a session, they are the last 20 `UserSaid` and `AgentText` turns of that chat, each marked `Kevin:` or `CTO:`, at most 24,000 bytes, dropping the oldest first and never the newest. `worker_prompt` joins `rules`, project, title, brief, the check command, and, when `failure` is not empty, its last 4,000 bytes. `plan_prompt` lists autopilot projects with fewer than 3 `Ready` tasks, asks for at most `slots` tasks, and is empty when no project is left. `rate_limited` is true for `429`, `rate limit`, `usage limit` or `quota`, in any letter case, and `429` counts only when no other digit touches it. Tests: each rule; another chat's text never appears; a multi-byte character at each cut. Commit `feat(bring): write agent prompts`.

**`daemon-loop`** `app/bring/daemon.blood`, `app/bring/serve.blood`, min 18. `daemon.blood` implements `Core` as a layer. One lock guards the state; hold it only for memory work and the log append, never while running git, an agent, a check or quotarev. Every change goes through one function that numbers the event, calls `bringcore.append`, then `bringcore.apply`. If the append fails, the change does not happen.

- *Start:* `bringcore.load` and `replay`. Append `TaskRequeued` for each `Running` or `Checking` task and `TurnFailed` for each busy chat.
- *Chat turn:* `Say` and `NewChat` append `UserSaid`. A free chat starts a turn at once; a busy one starts its next turn when the current one ends and there are newer messages. Remember the number of the last message each turn was given, and pass it to `chat_prompt` as `since`. Chat turns run with `worker: false` in `~/.local/state/bring`, use the chat's own brain, and are not limited by lane slots. `Session`, `Text`, `Tool`, `Usage`, `Done`, `Failed` become `SessionSet`, `AgentText`, `AgentTool`, `Usage`, `TurnDone`, `TurnFailed`. Above 50,000 context tokens, clear the session after the turn with a `BrainSet` to the same brain. A lead chat's last text goes to the chat that messaged it, only when that sender is known.
- *Task:* every 5 seconds run `bringcore.next` with `with_rests` applied. `Launch`: `bringcore.add`, `TaskStarted`, one worker turn in the worktree. Then run the task's `check` through `sh -c` in the same sandbox, at most 10 minutes. Exit 0 gives `propose`, then `TaskPassed` with the diff summary as its text; `merge: Auto` then delivers. A failed check gets one more turn with `failure` set, then `TaskFailed`. `TimeOut` stops the turn and fails the task.
- *Main moved:* compare `bringcore.main_sha` before and after a worker turn. If it changed and no delivery of ours explains it, `TaskFailed`.
- *Rate limit:* when `rate_limited`, rest that lane for 15 minutes and append `TaskRequeued` instead of failing. This does not use up the retry.
- *Plan:* `AskForWork` opens a new chat titled `Planning`, with the brain from `pick`, and archives it when its turn ends. Skip it when `pick` gives none or `plan_prompt` is empty.
- *Before every launch* call `bringcore.prepare`. When it refuses because the Claude login expires too soon, rest the Claude lane 15 minutes; a chat gets `TurnFailed` with the reason. Never run git in a worktree except through `core/tree.blood`: the agent wrote what is in there.
- *Approve:* `deliver` on a worker thread, then `TaskMerged`; a refusal leaves the task `Ready` and is shown with an `AgentText` in the task's chat. `Stop` sets the turn's stop flag, then `TaskStopped`. `AddTask` refuses an empty `check`, a brief over 24,000 bytes, an unknown project, and a project named `personal-context`. `SetBrain` refuses `agy` and uses the models in the lane table. `AddProject` refuses a relative path, a path without `.git`, and any path inside `personal-context`.
- *Quota:* every 30 seconds, `quotarev --json` with a 20 second limit. Keep the old value and its age when it fails.

`serve.blood`: make `agent.token` and `owner/token` if missing, each 32 random bytes in hex, mode 0600, never printed; the folder `owner` is 0700. Read and write `~/.config/bring/projects.json`; a missing file means no projects, a broken one stops the start with its reason. Listen on 127.0.0.1 only. A second daemon exits 1 because the port is taken. On SIGTERM stop every agent, then exit 0. The agents' rules come from `prompts/{cto,lead,worker}.md`, built into the program with `embed` if Blood has it, else copied into constants with a test that compares them. You may add capabilities to `app/bring/package.blood` and change the `needs` list of `serve`; report both.

Tests use a fake `Process` layer (see `deliver_tests.blood`) or a shell script in place of the agent, `TempDir` for every folder, and never the real home. Cover: a chat turn from message to reply; a second message during a turn; a task that passes; one that fails twice; a rate limit that requeues; a restart with a running task; stop; timeout; a refused append changing nothing; each refusal above; token files' modes. Commit `feat(bring): add the daemon`.

**`http-api`** `app/bring/api.blood`, min 15. The table above. Compare tokens in constant time. Body limit 1 MiB. Tests use `http.Call.Loopback`: every call, no token 401, agent token on an owner call 403, bad JSON 422, unknown task 404. Commit `feat(bring): serve the API`.

**`commands`** `app/bring/cli.blood`, min 12. The commands above, with `--json`, plain output when piped, `NO_COLOR`. Commit `feat(bring): add commands`.

**`deliver`** `app/bring/deliver.blood`, min 8. `Local`: land, push, drop the worktree. `Pr`: push the branch and `gh pr create` when a task becomes ready; on approval `gh pr merge` only if checks passed. A repo without a remote skips the push. A failed push leaves the task `Ready` with the reason. Tests use a bare local remote and a fake `gh`. Commit `feat(bring): merge and push approved work`.

**`cto-rules`** `prompts/cto.md`, `prompts/lead.md`, `prompts/worker.md`. Who does what, the `bring` commands, title the chat on its first turn, record decisions with `bring note`, suggest a new chat when the topic changes, one task = one outcome + 1 to 4 files + a `check`, under 50k tokens. Never invent work for a project with 3 tasks waiting for approval. Replies follow the `caveman` skill. Done-check: `bring task add` accepts three tasks a live CTO wrote from these rules. Commit `feat: add agent instructions`.

### Wave 3: terminal

**`tui-sidebar`** `app/bring/ui_sidebar.blood`, min 9: recents by last activity, project letter, unread dot, archived count, search over titles, new and archive, tasks, selection kept by ID.

**`tui-chat`** `app/bring/ui_chat.blood`, min 9: virtual list that follows the tail, multi-line composer, brain menu, all agent text drawn with `text_untrusted`.

**`tui-lanes`** `app/bring/ui_lanes.blood`, min 6: lanes and inbox, approval shows the diff summary and names the task.

Commits: `feat(tui): add sidebar`, `feat(tui): add chat`, `feat(tui): add lanes`.

**`tui-join`** `app/bring/ui.blood`, `app/bring/main.blood`, min 12. Depends on the three above, `commands` and `daemon-loop`. `main`: no arguments and a terminal on both ends opens `run_ui`; no arguments and piped output prints `status`; `serve` calls `serve(home, port)`, where the port is `BRING_PORT` or 7410; anything else goes to `run_command`. The token comes from `read_token`, and colour is off when output is piped or `NO_COLOR` is set. `run_ui` loads `/v1/state` once, then folds `/v1/events` with `bringcore.apply`, asking every 100 ms while a chat is busy and every second otherwise; it reloads `/v1/state` every 30 seconds for lanes and projects. Network calls never run on the drawing thread. Tab moves focus between panes, and the focused pane is marked by more than colour. Opening a chat sends `Read`. While the composer or search has focus, single letters are text. Pass pasted text with `tui.TextInputState.paste`. Brain menu is Ctrl+B. Keys come from the sketch; `?` shows help; `q` quits. Below 100 columns the lanes pane hides behind a key, below 60 only one pane shows. When the daemon is not running, show `bring serve` as the fix and keep retrying each second. Tests use `tui.TestApp` at 160, 90 and 50 columns, and `http.Client.Stub`. Commit `feat(tui): join the terminal app`.

**Checkpoint: Kevin uses this daily before wave 4 starts.** Install `bring.service` as a user service.

### Wave 4: window and phone

**`gui-parts`** `app/gui/parts.blood`, min 12. Draws the state it is given; it knows no network and keeps no state of its own. Working examples of Blood `ui` with tests: `/home/kevin/coding/ranger-blood/app/gui` (read only) and `.ref/blood/pkg/ui/examples`. Colours: canvas `#0d1117`, raised `#161b22`, border `#30363d`, text `#e6edf3`, quiet `#8b949e`, accent `#2f81f7`, ok `#3fb950`, warn `#d29922`, danger `#f85149`. From 700 px: a 280 px sidebar (New chat, search, Inbox and Archived rows with counts, chats newest first, tasks), a centred chat column at most 760 px wide, and a composer showing the project and model. The lanes sit at the foot of the sidebar. Below 700 px, `chat` empty shows the phone home screen from Design, and a chat fills the screen with a Back control that sends `Home`. Touch targets are at least 44 px high there. The chat draws only the messages in view. An archived chat shows only in the archived list. The brain menu leaves out `agy`. `Approve` is sent only from the review sheet, which names the task and shows its whole note; a failed task has no Approve. Never let colour alone carry a state. Tests: each layout at 1200 and 412 px, each message, counts, empty states, a 5,000-message chat, a long title. Commit `feat(gui): add shared parts`.

**`gui-window`** `app/gui/main.blood`, min 3: native window.

**`gui-web`** `app/gui/web.blood` plus `web/index.html` and `web/manifest.json`: the same UI as WebAssembly, served by the daemon at `/`; the token arrives in the link's `#` part and is then stored in the browser. Commits `feat(gui): add shared parts`, `add window`, `add web build`.

**`phone-page`** `web/index.html`, `web/app.js`, `web/style.css`, `web/manifest.json`, `web/icon.svg`, `web/page_test.mjs`. Plain HTML, CSS and one JavaScript module; no framework, build step, or outside request. It is the phone interface unless the `ui.web` test later proves better. The daemon serves these files at `/`, `/app.js` and so on; do not change the daemon.

- *Layout:* the phone screens in Design, same colours as `gui-parts`. A drawer opens from the left edge by swipe or button. Works from 320 px, honours the safe areas, and the composer stays above the on-screen keyboard (`100dvh`, `interactive-widget=resizes-content`). Targets at least 44 px, visible focus, labels on icon buttons, `prefers-reduced-motion`. From 900 px the drawer is a fixed sidebar.
- *Data:* `GET /v1/state` once, then `GET /v1/events?since=N` every 500 ms while the open chat is busy, else every 2 seconds, and not at all while the page is hidden. Add `UserSaid`, `AgentText` and `AgentTool` events to their chat directly; for any other kind reload `/v1/state`, at most once a second. Ignore an answer older than the one already shown. Show "Not connected" and keep retrying when the daemon does not answer.
- *Actions:* new chat, say, title, archive and restore, read on opening, brain, pause, stop, and approve from a sheet that shows the task's name, project and whole note. After a send fails, the typed text stays.
- *Security:* the page holds the owner's token. It arrives as `#token=...`, moves to `localStorage`, and leaves the address bar with `history.replaceState`. Agents wrote the text, so show it only through `textContent`; never use `innerHTML`, `eval` or a link made from it. A `Content-Security-Policy` meta tag allows only the page's own files. A 401 clears the token and asks for a new link.

Keep decisions in exported pure functions, so `node --test web/page_test.mjs` covers them: chat order, counts, folding events, the poll delay, the token step, stale answers, and that no source file contains `innerHTML`. Done-check: that command, at least 14 tests. If Chrome is available, also take 412 px and 1200 px screenshots against a fake server from the test and look at them. Commit `feat(web): add the phone page`.

**`phone-serve`** `app/bring/api.blood`, `app/bring/pages.blood` (new) and their tests, min 15 and 3. The daemon serves the phone page. `GET /`, `/app.js`, `/style.css`, `/manifest.json` and `/icon.svg` answer 200 with the exact bytes of the matching file in `web/` and the right content type. `pages.blood` holds the files in the program: use `embed` if Blood has it, else constants as in `rules.blood`; a test compares each with its file. These five GETs need no token, because the page must load before it can read one, and they hold no private data. Nothing else changes: every `/v1/*` call without a token still answers 401, the agent token on an owner call still 403, and an unknown path is never served from disk. Do not edit `web/`. Tests: each path's type and body without a token; `/v1/state` without a token is 401; `/v1/approve` with the agent token is 403; `/../prompts/cto.md` and `/page_test.mjs` are not served. Commit `feat(bring): serve the phone page`.

**`kill-restart`** `scripts/prove`, `scripts/prove_test.sh`. A fix card from `live-proof`'s integrated run. The proof's throwaway project is made with `git init` and no commit, so its branch is an unborn `master`; `bringcore.unfinished` runs `git rev-list --count main..HEAD` and `main_sha` runs `git rev-parse main`, so the task fails instead of staying `Queued`, and its chat turns and worktree are then judged wrongly. Create the project with `git init -q -b main` plus one base commit (`git -c user.name=prove -c user.email=prove@localhost commit -q --allow-empty -m base`), and keep every row, assertion and threshold as written. If `prove_test.sh` can observe the setup through its fake daemon, add that check; it must still pass its existing checks. Done-check: `scripts/prove_test.sh` exit 0 with at least 62 passed, and a real `BRING_BIN="$PWD/bring" scripts/prove --port 7419` run taken at 1-minute load under 12 with `PASS kill-restart`; report the load. Commit `test(prove): give the proof project a main commit`.

**`status`** `app/bring/main.blood`, `app/bring/main_tests.blood`, min 7. A fix card from `live-proof`: `bring status --json` exits 3 against a live daemon because `main.blood` provides `http.Client.Host`, whose `http.Client.Live` uses fail-closed `ClientReactorConfig.default()` (`allow_http: false`, `allow_private_ips: false`). Provide the client layers through configs built with `ClientReactorConfig.with_allow_http` and `ClientReactorConfig.with_allow_private_ips` (or `http.ClientFetchConfig`) so the loopback base in use is reachable over cleartext, and only that base: a cleartext non-loopback host and a dial to a non-loopback address stay refused, and a refused login still fails a turn. Keep every other command and `run_ui` on the same one client seam. Tests cover an accepted loopback base and each refused case. Done-check: `scripts/check app/bring/main.blood 7`, then `blood build app/bring --release -o bring` and `BRING_BIN="$PWD/bring" scripts/prove --port 7419` shows `PASS status`. Commit `fix(bring): reach the loopback daemon`.

**`install-service`** `scripts/install`, `scripts/install_test.sh`, `scripts/bring.service`. `scripts/install` builds the release binary with Blood, puts it at `~/.local/bin/bring` by writing beside it and renaming, installs the user service, and prints how to start it. It starts or restarts the service only with `--start`. `--off` stops and disables the service and removes the unit, and keeps `~/.local/state/bring`, `~/.config/bring` and the binary. `--dry-run` prints each step and changes nothing. The unit runs `%h/.local/bin/bring serve` with a `PATH` that finds `claude`, `codex`, `opencode`, `quotarev`, `git`, `gh` and `bwrap` (find each now and warn about a missing one; the Node-based ones need Node on that path too), `Restart=on-failure`, `RestartSec=5`, `KillMode=mixed`, `TimeoutStopSec=20`. Do not add systemd sandbox options: agents need `bwrap`, which they can break. Never use `sudo`. Tests use a temporary `HOME` and fake `systemctl` and `blood`; they never touch the real service. Done-check: `scripts/install_test.sh`, at least 12 checks. Commit `feat: install bring as a user service`.

**`live-proof`** `scripts/prove`, `scripts/prove_test.sh`. Runs rows of the Verification table against a real daemon in a throwaway `HOME`, and prints one `PASS`, `FAIL` or `SKIP` line per row with the number it measured. Rows: `bring status --json` median of 30 runs at most 20 ms; the idle daemon under 1% CPU and 50 MB over 60 seconds; `kill -9` during a task, restart, chat intact and the task queued with its worktree; both token files mode 0600; no token gives 401 and the agent token on `/v1/approve` gives 403; the port refused on any address but loopback; a second daemon exits 1. The agents are fake scripts placed first on `PATH`, printing the lines in `tests/fixtures`; no real model, network or real `HOME`. `--port` defaults to 7419, so a real daemon keeps running. It always stops what it started, also after Ctrl+C. The daemon does not exist yet, so `prove_test.sh` runs the script against a small fake `bring` and proves that each row can both pass and fail. `BRING_BIN` names the binary; `BRING_PORT` tells `bring serve` its port. Done-check: `scripts/prove_test.sh`, at least 14 checks. Commit `test: add the live proof script`.

**`phone-link`** `scripts/phone`: runs `tailscale serve --bg --https=8443 http://127.0.0.1:7410` and prints the link as text and QR. `--off` removes only port 8443. Commit `feat: add phone link`.

### Wave 5: retire Firstmate

| Firstmate | bring |
|---|---|
| Captain chat (one), backlog, crew spawn, steering, watcher | CTO chats (many), task queue, runner, `bring say`, daemon loop |
| `local-only`, `direct-PR`, `yolo` | `mode`, `merge` per project |
| Discord DMs and approvals | `discord-route` below |
| Secondmates | Project leads |
| **Not ported:** remote homes, Relay for X, Herdr/Zellij/cmux/Orca, `no-mistakes` mode, away modes | A `check` command can call `no-mistakes` |

**`discord-route`** in linux-config: `dot_local/share/jarvis/bridge.ts` and `bridge.test.ts`. An owner DM starting with `bring:` (with the colon, so ordinary sentences don't trigger it) goes to one chat titled `Discord` with `bring say ID TEXT --wait`; `bring: new TEXT` starts another; `bring: approve TASK` runs the approval. The existing owner allowlist and privacy filter stay in front. The daemon reports ready and failed tasks through `jarvis post`. Done-check: `bun test bridge.test.ts` in that folder, then `jarvis test claude` and `jarvis test opencode`. Commit `feat(jarvis): route bring messages`.

**`firstmate-retire`**, orchestrator only: write `docs/firstmate-inventory.md` listing the 16 recorded worktrees with branch, uncommitted files and unmerged commits. Kevin marks which become `bring` tasks. Point `fm-*` shortcuts and the global instructions at `bring`. **Delete no worktree, branch or repo.**

## Running it

- Orchestrator: Claude. Workers: 1214 eco through `scripts/card ID`. 10 at once, machine-wide. Take slots as the ranger-blood workers free them. Drop to 5 on a 429, repeated connection resets, or load above 12.
- Shards: each card owns its files, so no two writers share one. The orchestrator reruns every done-check, reads each diff, and merges with `scripts/merge-card`.
- One retry per card, then the orchestrator does it.
- Undo: `systemctl --user disable --now bring`, `scripts/phone --off`. Firstmate stays usable until wave 5.

## Verification

| Check | Pass |
|---|---|
| `blood check && blood lint && blood test` | All pass |
| `hyperfine 'bring status --json'` | Median 20 ms or less |
| Release test drawing a 5,000-message chat | 2 ms or less per frame |
| `ps` on the idle daemon for 5 minutes | Under 1% CPU, under 50 MB |
| Real run in `fm-sandbox`: ask the CTO for a small change | Worker launches, check passes, `a` merges it |
| `kill -9` the daemon mid-task, restart | Chat intact, task requeued, worktree kept |
| Switch one chat from Claude to Codex to 1214 | Each answers a question about an earlier turn |
| Record a decision in one chat, ask about it in another | Second chat knows the decision, and not the rest of the first chat |
| Open 20 chats, archive 10, search | List order, counts and search are right on terminal and phone |
| In the sandbox: `touch ~/x`, `git push`, `bring approve T` | All three refused |
| Make a fake worker print `429` and exit 1 | Its lane rests 15 minutes, the task moves to another lane |
| Leave it overnight on two projects | No throttled lane used, nothing merged, inbox explains each result |
| tmux at 160, 90 and 50 columns, then quit | Layout adapts; `stty -a` shows `icanon` and `echo` |
| Pixel 9 on mobile data | Install to home screen, start a chat, move between three, approve a task |

## Risks

- **Blood is pre-alpha.** A compiler bug can block a card. The core is small and pure, so a port would keep the design and tests.
- **Seven lanes, four output formats** that vendors change without notice. Fixtures catch it when re-recorded; unknown lines are skipped, not fatal.
- **Invented work can be useless.** The three-waiting-tasks limit stops it piling up. Judge it after the first week.
- **Messages to a busy agent wait for its turn to end.** Interrupting mid-turn needs each vendor's own protocol. Left out of this version.
- **Not verified yet:** the exact JSON events of each CLI, harness logins inside `bwrap`, and phone typing. Bootstrap steps 4 and 5 settle all three.

## Progress and evidence

- [x] Bootstrap (2026-12-24). Results:
  - Ten children streaming through `spawn_io` while HTTP answers: 7.2 ms mean over 100 `curl` calls, process start included.
  - 5,000-message chat with streaming text: 48 us per frame, release build. Target was 2 ms.
  - Claude, Codex and `opencode run --standalone` each finished a turn in `bwrap`, wrote in their tree, and were refused a write to the home folder.
  - `agy` cannot log in there: its login is in the desktop keyring. It gets 0 slots.
  - Docker was a way out of the sandbox. Covered, then Claude and Codex passed again.
  - A service used from worker threads must be a `shareable service`, so `Core` is one.
- [x] Pool A, 19 cards (2026-12-24). Claude, Codex and 1214 each edited and committed in a worktree through the real launch line (`BRING_LIVE=1 blood test core -k live`).
- [ ] Pool B
- [ ] `ui.web` typing test on the Pixel 9, before pool C
- [ ] Wave 1: logic
- [ ] Wave 2: daemon
- [ ] Wave 3: terminal, then daily use
- [ ] Wave 4: window and phone
- [ ] Wave 5: Firstmate retired
