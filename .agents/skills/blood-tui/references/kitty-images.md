# Images in kitty from Blood

`tui` has no image output. Send the bytes yourself after each frame. Tested with kitty 0.49.2.

## Bytes

```blood
/// Kitty reads the PNG itself, so nothing is decoded here. Use an absolute path.
fn send(mut out: std.bytes.Bytes, id: u32, png: str) {
    out.push_str("\x1b_Ga=t,f=100,t=f,q=2,i=$id;")
    out.push_str(std.enc.base64_str(std.bytes.of_str(png).view_of(), .Standard))
    out.push_str("\x1b\\")
}

/// `C=1` keeps the cursor still. Give `c` only, and kitty keeps the shape of the image.
fn show(mut out: std.bytes.Bytes, id: u32, col: u16, row: u16, cols: u16) {
    out.push_str("\x1b7\x1b[${row + 1};${col + 1}H\x1b_Ga=p,i=$id,p=1,c=$cols,C=1,q=2\x1b\\\x1b8")
}

/// `d=i` hides and keeps the data. `d=I` also frees it.
fn hide(mut out: std.bytes.Bytes, id: u32) { out.push_str("\x1b_Ga=d,d=i,i=$id,q=2\x1b\\") }
```

`q=2` stops kitty from answering. Without it, replies arrive as key presses.

## Loop

`tui.run` flushes and waits in one step, so there is no place to add bytes. Use the parts it is made of:

```blood
if rt.is_dirty() {
    rt.paint_with_canvas(h.now(), { mut v => draw(state, mut v) }, { _, _, mut _ => () })
    let _ = rt.commit()
    if !rt.flush(mut h) { break }
    if !h.write(out.view_of()) { break }   // image bytes, after the text
    out.clear()
}
let ready = rt.poll_host(mut h, wake, rt.keys.wait_deadline(0), mut scratch)
if ready < 0 { break }
events.clear()
rt.step_bytes(b"", h.now(), mut events)
for ev in events { /* change state, then rt.mark_dirty() */ }
```

## Speed and cleanup

- Send the next and previous images early. Moving is then one `hide` and one `show`, about 100 bytes.
- Keep few images loaded and free the oldest with `d=I`. Kitty limits the total size.
- Before closing the host, send `\x1b_Ga=d,d=A,q=2\x1b\\`. Otherwise images stay on the screen.
- tmux drops these codes. Show text there instead.
