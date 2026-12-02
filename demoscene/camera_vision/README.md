# Camera Night Vision

We can use the camera feed to drive our program too! Read from the camera, process the pixels and
then push a new frame to the browser. 

![Night Vision](night_vision.png)

## The camera bridge

The runtime provides three functions for us to grab onto the camera with:

```text
dom_camera_start()          begin (or retry) the permission request
dom_camera_status()         0 = starting, 1 = streaming, 2 = blocked/unavailable
dom_camera_grab(dst, w, h)  write one RGBA frame at `dst`, return 1 on success
```

## Files

| File | Contents |
|---|---|
| `camera_vision.pas` | Main program: bootstrap, control deck, keyboard, frame loop |
| `nightvision.pas` | Pixel pipeline: palettes, gain, bloom, grain, scanlines, vignette |
| `hud.pas` | Viewfinder overlay, text, reticle, no-signal screen |
| `font.pas` | The 8x8 bitmap font used for HUD text |
| `web/index.html` | Runtime container |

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

## How to Run

```bash
./build.sh
python3 -m http.server 8000 -d dist
```

Open <http://localhost:8000/> and allow camera access. The camera API needs a
secure context: `http://localhost` counts, `file://` does not. If access was
denied, change the browser permission and press **CAMERA** to retry without
reloading.
