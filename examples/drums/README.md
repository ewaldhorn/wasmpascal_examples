# Retro Drum Machine

A 6 track, 16 step drum machine sequencer compiled with [WasmPascal](https://wasmpascal.com/). Originally contributed by Nico van Zyl and ported to Pascal by Ewald Horn.

Six instrument rows (kick, snare, closed hat, open hat, clap, and rim) across sixteen steps are drawn as a neon grid on a 512x320 pixel canvas using `uses WEB`. Pitched drum voices use Web Audio oscillators and gain envelopes via `web.NewAudioContext`, while clap and rim synthesize noise through `web.AudioNoise`.
