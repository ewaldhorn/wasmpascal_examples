# Camera Night Vision

A live camera feed pushed through a night-vision pipeline written in Pascal. The
page does one thing: hand over an RGBA frame. Everything after that — luminance,
gain, bloom, phosphor palettes, grain, scanlines, vignette and the viewfinder
HUD — happens in `nightvision.pas` and `hud.pas`, pixel by pixel, and is blitted
to the canvas with the same `RenderCanvas` call the other demos use.

![Night Vision](night_vision.png)

## The camera bridge

The example ships no camera JavaScript of its own. The stock runtime provides
three imports and the program names them:

```text
dom_camera_start()          begin (or retry) the permission request
dom_camera_status()         0 = starting, 1 = streaming, 2 = blocked/unavailable
dom_camera_grab(dst, w, h)  write one RGBA frame at `dst`, return 1 on success
```

`pascaldom.js` owns the whole camera lifecycle: one hidden `<video>` and one
offscreen 2D canvas per running program. A grab cover-fits the current frame
into the requested size and copies the bytes into wasm memory; it does no colour
work and makes no presentation decisions. Nothing is requested at import time,
so a program that never calls `dom_camera_start` never prompts. `__shutdown`
stops the tracks, which is what turns the browser's camera indicator off when
the program stops or the page starts another one.

## Files

| File | Contents |
|---|---|
| `camera_vision.pas` | Main program: bootstrap, control deck, keyboard, frame loop |
| `nightvision.pas` | Pixel pipeline: palettes, gain, bloom, grain, scanlines, vignette |
| `hud.pas` | Viewfinder overlay, text, reticle, no-signal screen |
| `font.pas` | The 8x8 bitmap font used for HUD text |
| `web/index.html` | Page shell (stock, unmodified runtime) |

## Controls

- `1`, `2`, `3` — green phosphor, white-hot thermal, amber
- `G` — cycle palette
- `+` / `-` — gain (40% to 400%)
- `N` — film grain
- `B` — bloom around bright sources
- `S` — scanlines
- `V` — goggle vignette
- `C` — reticle
- `H` — HUD overlay
- `R` — retry camera access (also the **CAMERA** button)

Every control has a button in the deck as well, so it works on touch.

## How to Run

```bash
./build.sh
python3 -m http.server 8000 -d dist
```

Open <http://localhost:8000/> and allow camera access. The camera API needs a
secure context: `http://localhost` counts, `file://` does not. If access was
denied, change the browser permission and press **CAMERA** to retry without
reloading.

The demo needs a `pascaldom.js` that carries `dom_camera_start`,
`dom_camera_status` and `dom_camera_grab`. The copy in `../../docs/pascaldom.js`
does, so the same build runs in the hosted wasmpascal.com editor, from the
standalone zip it exports, and from this folder's `dist`. Against a runtime
without them the module fails to link, which is easy to recognise:

```text
WebAssembly.instantiate(): Import #0 "pascaldom_env" "dom_camera_start":
function import requires a callable
```

## Notes on the Implementation

- The pipeline runs at 320x200 in two `Integer` framebuffers (`srcPixels`,
  `outPixels`). The camera is captured at up to 640x480 and cover-fit down.
- The frame is mirrored in Pascal, not in the runtime: `ApplyNightVision` walks
  each row backwards while sampling luma. The runtime hands over exactly what
  the camera saw, which keeps the bridge neutral and the presentation choice in
  the program.
- Luminance is Rec.601 integer math (`77R + 150G + 29B >> 8`), then gain. Grain
  and vignette are applied to luma before the palette lookup, so the phosphor
  tint stays in the 256-entry ramp rather than fighting the noise.
- Bloom is deliberately cheap: for pixels above a brightness threshold, two
  horizontal neighbours two pixels away are pulled in. No second buffer.
- The vignette map is precomputed once at startup, one factor per pixel.
- The no-signal screen (permission prompt, denied, no device) is drawn by
  Pascal too: crawling snow, a scan bar, and the reason.
- A frame the runtime cannot deliver is not treated as a lost camera: the last
  frame stays on screen and the overlay holds with it, and the no-signal page
  appears only when the camera *status* says the stream is gone. Redrawing into
  a held buffer would alpha-composite the HUD onto itself and saturate it, so
  both the effects pass and the overlay wait for a fresh frame.
- The HUD is blended into the framebuffer, not drawn with canvas text or CSS.
- To change resolution, change `WIDTH`/`HEIGHT` in `nightvision.pas`. The JS
  shim takes the size as arguments, so nothing else needs to know.
