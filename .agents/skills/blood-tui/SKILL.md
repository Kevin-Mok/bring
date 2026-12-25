---
name: blood-tui
description: Use whenever a command-line tool or terminal UI is written in the Blood language (.blood files, package.blood, workspace.blood, the blood compiler), including new apps, features, tests, reviews and fixes, and for showing images in kitty from Blood. Starts from a tested starter and lists the traps models hit when they write Blood from memory.
---

# Blood CLI and TUI apps

Blood is newer than any model's training. Code written from memory comes out as Rust and is refused.
The compiler ships its own short guides and a signature search, so look things up instead of guessing.

## Look up before writing

| Need | Command |
|---|---|
| Syntax | `blood guide language` |
| Strings, `Vec`, `Map`, files | `blood guide std` |
| `needs`, `fails`, `try`, `catch` | `blood guide effects` |
| Moves and borrows | `blood guide ownership` |
| Threads, channels, cancelling | `blood guide concurrency` |
| Tests, `TempDir`, `MemFs` | `blood guide testing` |
| One function's signature | `blood map --sig 'std.sys.Fs.*'` |
| How real code does it | grep the Blood source: `apps/bdu` (files and TUI), `apps/bterm` (keymaps), `pkg/tui/README.md` |

Read [references/traps.md](references/traps.md) before the first edit. It is short, and each line cost someone a failed build.

## Workflow

1. **New app:** copy `assets/starter/`. It has arguments, `--json`, plain output when piped, a TUI and tests. Rename the package, then replace `load`. Run `blood pkg lock` after any change to dependencies.
2. **Split the work into three layers.** Pure functions hold the logic, functions with `needs` touch the system, and `main` wires them. Pure code needs no setup in tests, so most tests stay fast.
3. **Write the test first** in `NAME_tests.blood`, next to `NAME.blood`. See it fail for the right reason.
4. **Run `blood check` after each function.** Errors name the replacement, so small steps are quicker than one large rewrite.
5. **Finish with** `blood check && blood lint FILE && blood test`. Without a file, `blood lint` also lists advice about Blood's own packages.

## Terminal UI rules

- Draw names, paths and command output with `v.text_untrusted`. File names can contain escape codes.
- Draw only visible rows. `draw` may run up to 4 times for one frame, so it must not change state or read files.
- Load slow data in a task. Number each request and drop answers that are not the newest, or old results overwrite new ones.
- Use `tui.run` unless you must write your own bytes after a frame. For that, see the loop in [references/kitty-images.md](references/kitty-images.md).
- Close the host before starting a child such as `$EDITOR`. Afterwards open a new `Host` and a new `Runtime`.
- The default theme paints its own background. To keep the terminal's background and colors, call `rt.set_theme(tui.Theme {})` and use `tui.Color.ansi(n)`.
- Test screens with `tui.TestApp`. It draws into memory and needs no terminal.

## Before you call it done

Run the app in a real terminal once. `xvfb-run` with `kitty`, `xdotool key` and `import -window root shot.png` does this without touching the user's screen. After quitting, `stty -a` must show `icanon` and `echo`.
