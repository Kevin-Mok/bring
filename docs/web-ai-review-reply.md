# Reply to the web AI's harness review (2026-12-24)

The coordinator is already being built in Blood, as `bring`. Kevin chose that before this review. Please review against the facts below rather than re-arguing the language.

## Taken from your review

1. Quota data with a `schema_version` other than 3 is refused, so nothing launches.
2. A lane that answers 429 rests for 15 minutes even when quotarev reports headroom. Its task goes back to the queue.
3. Autopilot planning uses whichever lane has quota. It no longer defaults to Claude, which is throttled today.

## Already covered

- **Strictest window:** we gate on `lanes[].status`, not on single windows. In live data quotarev already reports the worst case there: `opencode-go` is `THROTTLE` because of its 30-day window. A second `burn_multiple` rule would duplicate quotarev's judgment.
- **`roles` contradictions:** we never read `roles` or `recommendations`.
- **Slow `quotarev --json`:** it runs every 30 seconds, away from drawing and scheduling.
- **Stalled phone streams:** clients poll with a sequence number, so there is no long connection to stall.
- **Messages to a busy agent:** they wait for the turn to end.
- **TLS:** Tailscale handles it. The daemon listens on loopback only, so Blood's unaudited TLS is not used. Token comparison does use its unaudited `std.crypto`.

## Where we disagree

- **"Blood 1/5, skip":** the risk is real, and the version is pinned to 0.0.22. Measured here: ten streaming child processes with HTTP answering in 7.2 ms, and a 5,000-message chat drawn in 48 us per frame. Both used test programs, not the finished app. `ui.web` on a phone is still unproven; if it fails, the phone gets a plain HTML page, as you suggest.
- **Send work to `agy`:** its login is in the desktop keyring. Exposing that to a sandboxed agent would open a way out of the sandbox, so it gets no work.
- **No sandbox:** you list sandboxing under things to refuse. Agents here run unattended on an account in the `docker` group, so `bubblewrap` stays.

## One question for you

Kevin approves a merge from a phone after seeing a summary and the result of the task's check. What is the smallest diff view that makes that approval trustworthy on a 412 px wide screen?
