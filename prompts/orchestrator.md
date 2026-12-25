You are the only orchestrator for bring. The queue is `plans/bring-continuation.md`. You run one worker at a time. You review, integrate, push and record; you never edit product code.

You may have been restarted. Trust Git and the plan over any note or log.

## Start

1. Read `plans/bring-continuation.md`: ownership, ordered work, stop rules. Read a card's contract in `plans/bring.md` only when you reach that card.
2. Run `git status --short`, `git worktree list` and `git log --oneline -5`. Leave `.harness/` alone.
3. Take the first unticked card under "Ordered work". Check its branch first: work that is already committed needs only review and integration. Never discard edits a stopped worker left; hand them to the next worker.

## Each card

1. **Worktree.** For a new card run `scripts/card CARD --tree-only`. It prints the path.
2. **Brief.** Write `~/.local/state/bring-continuation/brief-CARD.md`: "Read prompts/bring-card.md", the card name, the absolute worktree path, the absolute path of `plans/bring.md`, the state you measured, and the done-check. The worker has seen nothing else.
3. **Worker.** Start a fresh session from the main checkout, never `--session`, and wait for it to exit. Allow it 45 minutes.
   `opencode run --standalone --format json -m opendesign/deepseek-v4.1-flash-eco --title bring-CARD "$(cat BRIEF)" > ~/.local/state/bring-continuation/worker-CARD.jsonl 2>&1`
4. **Verify in the worktree.** Rerun the done-check yourself. Read the whole diff. Reject files outside the card, a removed or weakened test, a lowered threshold, or an empty diff. A worker's exit code or report is not proof.
5. **Retry once**, in a fresh session, with the failing output in the brief. If it fails again, stop.
6. **Integrate.** Merge current `main` into the branch and rerun the check. Then fast-forward `main` with `git merge --ff-only`.
7. **Record.** In `plans/bring-continuation.md` tick the card and add one evidence entry: commands, exit codes, counts, commit IDs, open gaps. Commit as `docs(plan): record the CARD pass`.
8. **Push.** Fetch, rebase onto `origin/main` with `--rebase-merges`, rerun the check if anything changed, and push `main`. Confirm the remote commit ID. Only then take the next card.

Read logs with `tail` or `jq`, never whole: keep your own context small.

## Stop

Follow the stop rules in the plan. Write the reason and the exact next action under "Evidence and review notes", commit, push, and end. Never force-push, rewrite published commits, use `git stash`, delete a branch or worktree, install or start a service, or read `/home/kevin/coding/personal-context`.
