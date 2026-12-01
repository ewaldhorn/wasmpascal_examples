// core.pas — Wave Pulse shared core:
// - screen constants
// - pixel buffer
// - pixel helpers
// - beat state
//
// This is what brings everything together at the end of the day.
unit core;

interface

uses
  WEB;

const
  WIDTH = 320;
  HEIGHT = 200;
  PIXEL_COUNT = WIDTH * HEIGHT;
  PIXEL_BUFFER_SIZE = PIXEL_COUNT * 4;

  NUM_EQ_BANDS = 16;

  BG_R = 5;
  BG_G = 6;
  BG_B = 16;

var
  web: TWeb;
  pixels: array[0..PIXEL_COUNT - 1] of Integer;

  animTime: Double;

  // Beat pulse envelopes driven by sequencer hits and smoothed each frame.
  kickPulse: Double;
  snarePulse: Double;
  hatPulse: Double;
  acidPulse: Double;
  leadPulse: Double;
  beatFlash: Double;
  shockPhase: Double;

  // Dual stage followers and damped spring for smooth wave motion.
  kickSmooth: Double;
  snareSmooth: Double;
  acidSmooth: Double;
  leadSmooth: Double;
  waveBounce: Double;
  waveVel: Double;

  eqLevels: array[0..NUM_EQ_BANDS - 1] of Double;

function ClampByte(v: Double): Byte;
function PackRGBA(r, g, b: Byte): Integer;

procedure ClearScreen(r, g, b: Byte);
procedure FillScanline(y: Integer; r, g, b: Byte);
procedure FillRect(x0, y0, w, h, col: Integer);

procedure BoostEq(band: Integer; amount: Double);
procedure UpdatePulses(dt: Double);

procedure InitCore;

implementation

function ClampByte(v: Double): Byte;
begin
  if v <= 0.0 then
    ClampByte := 0
  else if v >= 255.0 then
    ClampByte := 255
  else
    ClampByte := Byte(Trunc(v));
end;

function PackRGBA(r, g, b: Byte): Integer;
begin
  PackRGBA := Integer(r) or (Integer(g) shl 8) or (Integer(b) shl 16) or (Integer(255) shl 24);
end;

procedure ClearScreen(r, g, b: Byte);
var
  col : Integer;
begin
  col := PackRGBA(r, g, b);
  FillDWord(pixels[0], PIXEL_BUFFER_SIZE div SizeOf(Integer), col);
end;

procedure FillScanline(y: Integer; r, g, b: Byte);
var
  col, rowStart, x: Integer;
begin
  if (y < 0) or (y >= HEIGHT) then exit;
  col := PackRGBA(r, g, b);
  rowStart := y * WIDTH;
  for x := 0 to WIDTH - 1 do
    pixels[rowStart + x] := col;
end;

procedure FillRect(x0, y0, w, h, col: Integer);
var
  x1, y1, x, y, rowStart: Integer;
begin
  if (w <= 0) or (h <= 0) then exit;
  x1 := x0 + w - 1;
  y1 := y0 + h - 1;
  if x0 < 0 then x0 := 0;
  if y0 < 0 then y0 := 0;
  if x1 >= WIDTH then x1 := WIDTH - 1;
  if y1 >= HEIGHT then y1 := HEIGHT - 1;
  if (x0 > x1) or (y0 > y1) then exit;
  for y := y0 to y1 do
  begin
    rowStart := y * WIDTH;
    for x := x0 to x1 do
      pixels[rowStart + x] := col;
  end;
end;

procedure BoostEq(band: Integer; amount: Double);
begin
  if (band < 0) or (band >= NUM_EQ_BANDS) then exit;
  if amount > eqLevels[band] then eqLevels[band] := amount;
  if (band > 0) and (amount * 0.62 > eqLevels[band - 1]) then
    eqLevels[band - 1] := amount * 0.62;
  if (band + 1 < NUM_EQ_BANDS) and (amount * 0.62 > eqLevels[band + 1]) then
    eqLevels[band + 1] := amount * 0.62;
end;

function FollowSmooth(cur, target, attackRate, releaseRate, dt: Double): Double;
var
  rate, alpha: Double;
begin
  if target > cur then rate := attackRate
  else rate := releaseRate;
  alpha := 1.0 - Exp(-dt * rate);
  FollowSmooth := cur + (target - cur) * alpha;
end;

procedure UpdatePulses(dt: Double);
const
  SPRING_STIFFNESS = 56.0;
  SPRING_DAMPING = 11.2;
var
  kDecay, mDecay, fDecay, eqDecay, subDt, accel: Double;
  i, s: Integer;
begin
  kDecay := Exp(-dt * 4.2);
  mDecay := Exp(-dt * 5.4);
  fDecay := Exp(-dt * 7.5);
  eqDecay := Exp(-dt * 5.2);

  kickPulse := kickPulse * kDecay;
  snarePulse := snarePulse * mDecay;
  hatPulse := hatPulse * fDecay;
  acidPulse := acidPulse * mDecay;
  leadPulse := leadPulse * mDecay;
  beatFlash := beatFlash * fDecay;

  kickSmooth := FollowSmooth(kickSmooth, kickPulse, 22.0, 5.5, dt);
  snareSmooth := FollowSmooth(snareSmooth, snarePulse, 24.0, 6.5, dt);
  acidSmooth := FollowSmooth(acidSmooth, acidPulse, 18.0, 5.5, dt);
  leadSmooth := FollowSmooth(leadSmooth, leadPulse, 18.0, 5.5, dt);

  subDt := dt * 0.5;
  for s := 0 to 1 do
  begin
    accel := -SPRING_STIFFNESS * waveBounce - SPRING_DAMPING * waveVel;
    waveVel := waveVel + accel * subDt;
    waveBounce := waveBounce + waveVel * subDt;
  end;
  if waveBounce > 26.0 then
  begin
    waveBounce := 26.0;
    if waveVel > 0.0 then waveVel := 0.0;
  end
  else if waveBounce < -4.0 then
  begin
    waveBounce := -4.0;
    if waveVel < 0.0 then waveVel := 0.0;
  end;

  for i := 0 to NUM_EQ_BANDS - 1 do
    eqLevels[i] := eqLevels[i] * eqDecay;

  if shockPhase < 340.0 then
    shockPhase := shockPhase + dt * 320.0;
end;

procedure InitCore;
var
  i: Integer;
begin
  animTime := 0.0;

  kickPulse := 0.0;
  snarePulse := 0.0;
  hatPulse := 0.0;
  acidPulse := 0.0;
  leadPulse := 0.0;
  beatFlash := 0.0;
  shockPhase := 400.0;

  kickSmooth := 0.0;
  snareSmooth := 0.0;
  acidSmooth := 0.0;
  leadSmooth := 0.0;
  waveBounce := 0.0;
  waveVel := 0.0;

  for i := 0 to NUM_EQ_BANDS - 1 do
    eqLevels[i] := 0.0;
end;

begin
end.
