# Traps in Blood 0.0.22

Each line was refused by the compiler or failed on a real machine.

## Written from memory, refused

| Wrong | Right |
|---|---|
| `@test fn name() {}` | `test "name" { assert x == y }` |
| `std.sys.args()` | `std.os.args()`, without the program name |
| `for (i, x) in xs.enumerate()` | `for i in 0..xs.len() { xs[i] }` |
| `s.bytes()`, `s.as_bytes()` | `std.bytes.of_str(s).view_of()` for `[u8]`, or `s.byte(i)` |
| `Some(x)`, `Ok(x)` | `.Some(x)`, `.Ok(x)` |
| `a::b` | `a.b` |
| `x as u32` | `x.to_u32()` |
| `s1 + s2` | `"$s1$s2"`, or `s.push(t)` |
| `let mut x` | `let x`; every `let` can change |
| `use a.b` | no imports; write the full name |
| `std.test.TempDir` | `std.r#test.TempDir`, because `test` is a keyword |
| `std.HashMap`, `std.collections` | `Map`, `Set`, `Vec` |

`mut` and `move` are written at the call too: `f(mut x, move y)`. A method's receiver does not need it.

## Tests

- `*_tests.blood` files may use `provide` and `?`.
- `--engine vm` refuses anything that touches the system. Those tests need Clang.
- `blood test` exits 2 when no test matched. That is not a pass.

## Building

- Blood keeps compiled C objects per compiler *path*. If the compiler behind that path changes, the old objects stay. Use a new wrapper path, or remove the project's `.blood` folder.
- A Clang from conda ignores `/usr/include`. Window builds then compile, but print `built without Wayland/XCB/xkbcommon headers` when run. Use the system's Clang 19 or later.
- A package you name in `deps` gets its permissions on that `Dep` line. Adding a `Grant` for it as well is refused.
- After changing `package.blood`, run `blood pkg lock`.
