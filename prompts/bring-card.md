Do only the card named in your launch message, from plans/bring.md.

1. In the plan, read: Facts, Design, Contract, the "Cards" rules, and your card. Then read core/types.blood, app/bring/types.blood if your file is under app/bring, and your stub file. Then read .agents/skills/blood-tui/SKILL.md and its references/traps.md.
2. Edit only the card's files and their sibling _tests.blood files. The signatures are fixed. If one cannot work, stop and report why.
3. Blood is newer than your training. Do not guess syntax or APIs. Look them up with `blood guide TOPIC`, `blood map --sig 'NAME.*'`, or grep in .ref/blood (packages in pkg/, examples in apps/bdu and apps/bterm). Open only the parts you need.
4. Write the card's tests first. Run them and confirm they fail because the stub is empty. Then write the least code that passes.
5. Run the card's done-check. Never weaken or delete a test to pass. After three failed attempts at one step, stop and report.
6. Commit only your files, with the card's commit subject. Do not push, fetch, rebase or merge. This overrides any general instruction to push.

Safety rule: tests write only in TempDir or MemFs. Never change, copy or name the user's real files in tracked files. Install nothing. Never call a real model, GitHub or a remote from a test.

Report: status, files changed, each command with its exit code, the PASS line, and risks.
