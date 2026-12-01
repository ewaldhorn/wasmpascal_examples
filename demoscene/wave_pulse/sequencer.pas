// sequencer.pas — Wave Pulse step sequencer.
unit sequencer;

interface

uses
  core,
  audio;

const
  STEPS = 16;
  PATTERN_COUNT = 3;
  PATTERN_LEN = PATTERN_COUNT * STEPS;

  NO_NOTE = -1;

  BPM_MIN = 48;
  BPM_MAX = 176;
  BPM_STEP = 4;

const
  // Kick trigger table: 0 = silent, 1 = normal kick, 2 = accented downbeat kick.
  KICK_PAT: array[0..PATTERN_LEN - 1] of Integer = (
    // Pattern 0: Warehouse (136 BPM)
    2, 0, 0, 0,  1, 0, 0, 0,  1, 0, 0, 0,  1, 0, 0, 0,
    // Pattern 1: Acid Runner (142 BPM)
    2, 0, 0, 0,  1, 0, 0, 0,  1, 0, 0, 1,  1, 0, 0, 0,
    // Pattern 2: Neon Rave (132 BPM)
    2, 0, 0, 1,  1, 0, 0, 0,  2, 0, 0, 0,  1, 0, 1, 0
  );

  // Snare and clap trigger table: 0 = silent, 1 = snare hit.
  SNARE_PAT: array[0..PATTERN_LEN - 1] of Integer = (
    0, 0, 0, 0,  1, 0, 0, 0,  0, 0, 0, 0,  1, 0, 0, 0,
    0, 0, 0, 0,  1, 0, 0, 0,  0, 0, 0, 0,  1, 0, 0, 1,
    0, 0, 0, 0,  1, 0, 0, 1,  0, 0, 0, 0,  1, 0, 0, 0
  );

  // Hihat trigger table: 0 = silent, 1 = closed hat, 2 = open offbeat hat.
  HAT_PAT: array[0..PATTERN_LEN - 1] of Integer = (
    1, 1, 2, 1,  1, 1, 2, 1,  1, 1, 2, 1,  1, 1, 2, 1,
    1, 0, 2, 1,  1, 0, 2, 1,  1, 0, 2, 1,  1, 1, 2, 1,
    1, 1, 2, 0,  1, 1, 2, 0,  1, 1, 2, 0,  1, 1, 2, 1
  );

  // Rolling techno bassline (MIDI note numbers, NO_NOTE = rest).
  BASS_PAT: array[0..PATTERN_LEN - 1] of Integer = (
    // Pattern 0: rolling A minor offbeat techno bass
    33, -1, 45, 33,  33, -1, 45, 33,  33, -1, 45, 36,  33, -1, 40, 43,
    // Pattern 1: relentless acid sixteenth line
    33, 33, 45, 33,  36, 33, 45, 33,  40, 33, 45, 48,  43, 40, 36, 33,
    // Pattern 2: bouncy electro techno octave bass
    33, -1, 45, -1,  33, -1, 45, 36,  33, -1, 45, -1,  40, -1, 43, -1
  );

  // Bass accent map (1 = resonant filter sweep accent).
  BASS_ACCENT: array[0..PATTERN_LEN - 1] of Integer = (
    0, 0, 1, 0,  0, 0, 1, 0,  0, 0, 1, 0,  0, 0, 1, 1,
    1, 0, 1, 0,  0, 0, 1, 0,  1, 0, 1, 1,  0, 0, 1, 0,
    0, 0, 1, 0,  0, 0, 1, 0,  0, 0, 1, 0,  1, 0, 1, 0
  );

  // Synth lead stabs and rave arpeggio (MIDI note numbers, NO_NOTE = rest).
  LEAD_PAT: array[0..PATTERN_LEN - 1] of Integer = (
    // Pattern 0: hypnotic stabs
    69, -1, -1, 72,  -1, -1, 76, -1,  67, -1, -1, 71,  -1, 69, -1, 64,
    // Pattern 1: sharp staccato hook
    69, -1, 72, -1,  76, -1, 72, 79,  76, -1, 74, -1,  72, -1, 71, -1,
    // Pattern 2: bright rave arp
    69, 72, 76, 81,  76, 72, 69, -1,  67, 71, 74, 79,  74, 71, 69, -1
  );

  // Four bar root transposition offsets in semitones.
  BAR_SHIFT: array[0..3] of Integer = (0, 0, -4, -2);

var
  patternIdx: Integer;
  step: Integer;
  barCount: Integer;
  bpm: Integer;
  stepSec: Double;
  nextStepMs: Double;

procedure FireStep;
procedure AdvanceSequencer(nowMs: Double);

procedure SelectPattern(p: Integer);
procedure AdjustBpm(delta: Integer);

procedure InitSequencer;

implementation

function PatternBpm(p: Integer): Integer;
begin
  if p = 1 then PatternBpm := 142
  else if p = 2 then PatternBpm := 132
  else PatternBpm := 136;
end;

procedure FireStep;
var
  idx, kHit, sHit, hHit, bNote, bAcc, lNote, shift, eqBand: Integer;
  turnaround, canPlay: Boolean;
begin
  idx := patternIdx * STEPS + step;
  shift := BAR_SHIFT[barCount mod 4];
  turnaround := (barCount mod 4) = 3;

  kHit := KICK_PAT[idx];
  sHit := SNARE_PAT[idx];
  hHit := HAT_PAT[idx];
  bNote := BASS_PAT[idx];
  bAcc := BASS_ACCENT[idx];
  lNote := LEAD_PAT[idx];

  if turnaround and (step = 14) and (kHit = 0) then kHit := 1;
  if turnaround and (step = 15) and (sHit = 0) then sHit := 1;

  canPlay := soundEnabled and audioRunning and (audioH <> 0);
  if canPlay then
    audioNow := AudioClock;

  if kHit > 0 then
  begin
    if canPlay then EmitKick(kHit > 1);
    if kHit > 1 then
    begin
      kickPulse := 1.0;
      waveVel := waveVel + 410.0;
    end
    else
    begin
      if kickPulse < 0.85 then kickPulse := 0.85;
      waveVel := waveVel + 340.0;
    end;
    if waveVel > 460.0 then waveVel := 460.0;
    beatFlash := 1.0;
    shockPhase := 0.0;
    BoostEq(0, 1.0);
    BoostEq(1, 0.92);
    BoostEq(2, 0.72);
  end;

  if sHit > 0 then
  begin
    if canPlay then EmitSnare;
    snarePulse := 1.0;
    waveVel := waveVel + 105.0;
    if waveVel > 460.0 then waveVel := 460.0;
    if beatFlash < 0.55 then beatFlash := 0.55;
    BoostEq(7, 0.92);
    BoostEq(8, 0.95);
    BoostEq(9, 0.85);
  end;

  if hHit > 0 then
  begin
    if canPlay then EmitHat(hHit > 1);
    if hHit > 1 then hatPulse := 0.85 else hatPulse := 0.45;
    if hHit > 1 then
    begin
      BoostEq(13, 0.85);
      BoostEq(14, 0.95);
      BoostEq(15, 0.90);
    end
    else
    begin
      BoostEq(14, 0.55);
      BoostEq(15, 0.62);
    end;
  end;

  if bNote <> NO_NOTE then
  begin
    if canPlay then EmitBass(bNote + shift, bAcc > 0, stepSec);
    if bAcc > 0 then acidPulse := 1.0
    else if acidPulse < 0.55 then acidPulse := 0.55;
    eqBand := 3 + ((bNote - 30) mod 4);
    if bAcc > 0 then BoostEq(eqBand, 0.92) else BoostEq(eqBand, 0.70);
  end;

  if lNote <> NO_NOTE then
  begin
    if canPlay then EmitLead(lNote + shift, patternIdx = 1, stepSec);
    leadPulse := 0.90;
    eqBand := 9 + ((lNote - 60) mod 5);
    BoostEq(eqBand, 0.88);
  end;
end;

procedure AdvanceSequencer(nowMs: Double);
begin
  if nowMs < nextStepMs then exit;
  // Prevent burst catchup if the browser throttled a background tab. This was annoying to find.
  if nowMs > nextStepMs + stepSec * 4000.0 then
    nextStepMs := nowMs;

  step := step + 1;
  if step >= STEPS then
  begin
    step := 0;
    barCount := barCount + 1;
  end;
  FireStep;
  nextStepMs := nextStepMs + stepSec * 1000.0;
end;

procedure SelectPattern(p: Integer);
begin
  if (p < 0) or (p >= PATTERN_COUNT) then exit;
  patternIdx := p;
  bpm := PatternBpm(p);
  stepSec := 60.0 / (Double(bpm) * 4.0);
end;

procedure AdjustBpm(delta: Integer);
begin
  bpm := bpm + delta;
  if bpm < BPM_MIN then bpm := BPM_MIN;
  if bpm > BPM_MAX then bpm := BPM_MAX;
  stepSec := 60.0 / (Double(bpm) * 4.0);
end;

procedure InitSequencer;
begin
  patternIdx := 0;
  step := 0;
  barCount := 0;
  bpm := 136;
  stepSec := 60.0 / (Double(bpm) * 4.0);
  nextStepMs := 0.0;
end;

begin
end.
