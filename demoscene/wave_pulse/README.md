# Wave Pulse

Basically, everything and the kitchen sink. Building on the colour canvas, star field and copper bars demos, this one takes things just a step further. Some say, a step too far even.

Copper bars, sine-waved text, starfield and then, of course, noise. Lots of NOISE! As if that's not enough, the noise is also tied into the algorithms for the various visual effects. So depending on the beat, math changes which, in turn, changes the animation. Just for giggles, I threw in a pseudo-spectrum visualizer as well, to match the old school synth style music.

Like all the other examples, it's driving a pixel buffer for the visual effects, and uses web audio to create the music. Well, noise, I'm not sure you can call it music, as such, but noise it definitely is.

## Visual Effects

- Reactive sine-wave text: The wavy text from the copper bars demo is now interweaved with the characteristic of the music, making the text react to the change in the beat.
- Copper bars and starfield: The bars and starfield also morph a bit, depending on the beat. It's just math, but it actually looks alright!
- Spectrum visualiser: This one is new, it's just fake LED bars that react to the music properties.

## Code Layout

The demo is split into Pascal units:

| File | Contents |
|---|---|
| `wave_pulse.pas` | Main program: bootstrap, per tick handling, frame rendering |
| `core.pas` | Screen constants, pixel buffer, pixel helpers, beat tracker |
| `font.pas` | Old school 8x8 bitmap font |
| `audio.pas` | Web Audio interface |
| `sequencer.pas` | Pattern tables and noise, all the noise |
| `starfield.pas` | Parallax starfield implementation |
| `copper.pas` | Copper bars has the copper bars, believe it or not |
| `equalizer.pas` | Cheaty Spectrum visualizer |
| `scroller.pas` | Sine-wave text scroller |
| `ui.pas` | Canvas, UI elements, keyboard input |

## How to Run

1. Open [wasmpascal.com](https://wasmpascal.com/), load **all ten** `.pas` files into the project (Upload files, or paste the root and add the units via Files… → + File). Then make sure `wave_pulse.pas` is the root: select it in the file dropdown and use Files… → **Set as root** — after an upload the IDE picks the root alphabetically (a unit wins), which compiles fine but produces nothing runnable. Then click **Run**.
2. Or compile from the repository root with the CLI compiler if you wish. I've provided a `build.sh` script to get you started, which shows how to call the CLI compiler and have it output to a specified directory. This needs some runtime files to work, of course, but it's possible to compile and run this offline, without using the online editor or compiler.

```bash
./build.sh
```

Once you've compiled it, there should be a directory called `dist` that contains the wasm binary and supporting html and js files to be able to run it. The `web` dir contains a minimal HTML file to host the wasm app. Serve that folder using your favourite http server and you should see this:

![Local Run](local_run.png)

## Controls

* **Click canvas**, **Start Sound**, or press `Space` or `M`: Enable or mute live Web Audio synthesis, web audio is not available until user interaction.
* **Pattern buttons** or keys `1`, `2`, `3`: Switch between `Warehouse` (136 BPM), `Acid Runner` (142 BPM), and `Neon Rave` (132 BPM).
* **Slow / Fast**: Adjust tempo in 4 BPM increments.
* **25% / 50% / 75% / 100%**: Set master audio output level.
