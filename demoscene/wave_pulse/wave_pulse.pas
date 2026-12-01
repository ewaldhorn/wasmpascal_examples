{$M 16M}
program wave_pulse;

// Wave Pulse: beat-reactive demoscene demo. All state, rules and rendering
// live in the units; this root is just bootstrap, tick dispatch and frame
// orchestration:
//   core       screen consts, pixel buffer, pixel helpers, beat pulses + EQ
//   font       reusable 8x8 bitmap font (no dependencies)
//   audio      Web Audio graph + kick/bass/lead/snare/hat voices
//   sequencer  drum/bass/lead pattern tables + 16th-note engine
//   starfield  parallax starfield visual
//   copper     copper bars + horizon glow visuals
//   equalizer  spectrum visualizer bars
//   scroller   sine-wave text scroller
//   ui         canvas, LEDs, control deck, input handling

uses
  WEB,
  core,
  font,
  audio,
  sequencer,
  starfield,
  copper,
  equalizer,
  scroller,
  ui;

var
  lastFrameMs: Double;

procedure RenderFrame(dt: Double);
var
  bgR, bgG, bgB: Byte;
begin
  animTime := animTime + dt;
  scrollX := scrollX + dt * (64.0 + kickSmooth * 18.0);
  if scrollX >= totalScrollPx then
    scrollX := scrollX - totalScrollPx;

  bgR := ClampByte(BG_R + beatFlash * 10.0 + snareSmooth * 8.0);
  bgG := ClampByte(BG_G + beatFlash * 5.0);
  bgB := ClampByte(BG_B + beatFlash * 20.0 + kickSmooth * 14.0);
  ClearScreen(bgR, bgG, bgB);

  DrawHorizonGlow;
  UpdateAndDrawStars(dt);
  DrawCopperBars;
  DrawEqualizer;
  DrawScroller;
  web.RenderCanvas(Integer(@pixels[0]), PIXEL_BUFFER_SIZE);
end;

procedure HandleTick(id: Integer);
var
  nowMs, dt: Double;
begin
  nowMs := web.NowMs;
  dt := (nowMs - lastFrameMs) * 0.001;
  lastFrameMs := nowMs;
  if dt < 0.001 then dt := 0.001
  else if dt > 0.05 then dt := 0.05;

  AdvanceSequencer(nowMs);
  SyncStepLed(step);
  UpdatePulses(dt);
  RenderFrame(dt);
end;

begin
  web := TWeb.Create;
  Randomize;

  InitCore;
  InitAudio;
  InitSequencer;
  InitStars;
  InitScroller;
  InitUI;

  BuildUI;
  BuildAudio;
  BindAudioEvents;

  lastFrameMs := web.NowMs;
  nextStepMs := lastFrameMs;

  SelectPattern(0);
  HighlightPattern(0);
  UpdateBpmText;
  SetVolumeLevel(volIdx);
  HighlightVolume(volIdx);
  UpdateAudioUI;

  FireStep;
  nextStepMs := web.NowMs + stepSec * 1000.0;

  web.On(web.Doc, 'keydown', OnKeyDown);
  web.OnTick(HandleTick);
end.
