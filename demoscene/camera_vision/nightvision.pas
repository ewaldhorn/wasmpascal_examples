// nightvision.pas — Camera Night Vision: the whole pixel pipeline.
//
// The runtime's dom_camera_grab does exactly one thing per frame: it drops
// RGBA bytes into srcPixels. Everything after that is Pascal — luminance,
// gain, a cheap bloom, phosphor palettes, grain, scanlines and the vignette.
//
// Two full framebuffers, because the effects read neighbours: srcPixels is
// what the camera wrote, outPixels is what gets rendered.
unit nightvision;

interface

const
  WIDTH = 320;
  HEIGHT = 200;
  PIXEL_COUNT = WIDTH * HEIGHT;
  PIXEL_BUFFER_SIZE = PIXEL_COUNT * 4;

  PAL_GREEN = 0;
  PAL_THERMAL = 1;
  PAL_AMBER = 2;
  PALETTE_COUNT = 3;

  GAIN_MIN = 40;
  GAIN_MAX = 400;
  GAIN_STEP = 10;

var
  // Camera frame in, finished frame out.
  srcPixels: array[0..PIXEL_COUNT - 1] of Integer;
  outPixels: array[0..PIXEL_COUNT - 1] of Integer;

  // 256-entry colour ramps, one per palette, packed RGBA.
  paletteTable: array[0..PALETTE_COUNT * 256 - 1] of Integer;

  // Per-pixel vignette factor (0..255), computed once at startup.
  vignetteMap: array[0..PIXEL_COUNT - 1] of Byte;

  paletteIdx: Integer;
  gainPct: Integer;
  grainAmt: Integer;        // 0 = off, otherwise noise amplitude in luma levels
  bloomOn: Boolean;
  grainOn: Boolean;
  vignetteOn: Boolean;
  scanlinesOn: Boolean;

  fxSeed: Integer;          // carried between frames so the grain animates

function PackRGBA(r, g, b: Byte): Integer;
function ClampInt(v, lo, hi: Integer): Integer;
function PaletteLabel: String[16];

procedure SetPalette(idx: Integer);
procedure CyclePalette;
procedure AdjustGain(delta: Integer);
procedure ApplyNightVision;

procedure InitNightVision;

implementation

function PackRGBA(r, g, b: Byte): Integer;
begin
  PackRGBA := Integer(r) or (Integer(g) shl 8) or (Integer(b) shl 16) or (Integer(255) shl 24);
end;

function ClampInt(v, lo, hi: Integer): Integer;
begin
  if v < lo then
    ClampInt := lo
  else if v > hi then
    ClampInt := hi
  else
    ClampInt := v;
end;

function PaletteLabel: String[16];
begin
  if paletteIdx = PAL_THERMAL then
    PaletteLabel := 'THERMAL'
  else if paletteIdx = PAL_AMBER then
    PaletteLabel := 'AMBER'
  else
    PaletteLabel := 'GREEN';
end;

// ---------------------------------------------------------------------------
// Palette ramps
// ---------------------------------------------------------------------------

// Green phosphor: a squared response crushes the shadows the way a real
// intensifier tube does, with a little blue in the highlights so it reads
// as green-white rather than pure green.
procedure BuildGreenPalette;
var
  i, l, r, g, b: Integer;
begin
  for i := 0 to 255 do
  begin
    l := (i * i) div 255;
    r := (l * 18) div 255;
    g := l;
    b := (l * 46) div 255;
    paletteTable[PAL_GREEN * 256 + i] := PackRGBA(Byte(r), Byte(g), Byte(b));
  end;
end;

// White-hot thermal: purple-black shadows, red midtones, yellow highlights,
// near-white peaks. Piecewise so the ramp keeps its punch.
procedure BuildThermalPalette;
var
  i, t, r, g, b: Integer;
begin
  for i := 0 to 255 do
  begin
    if i < 64 then
    begin
      t := i;
      r := (t * 90) div 64;
      g := (t * 18) div 64;
      b := 34 + (t * 150) div 64;
    end
    else if i < 128 then
    begin
      t := i - 64;
      r := 90 + (t * 130) div 64;
      g := 18 + (t * 26) div 64;
      b := 184 - (t * 134) div 64;
    end
    else if i < 192 then
    begin
      t := i - 128;
      r := 220 + (t * 35) div 64;
      g := 44 + (t * 146) div 64;
      b := 50 - (t * 40) div 64;
    end
    else
    begin
      t := i - 192;
      r := 255;
      g := 190 + (t * 65) div 64;
      b := 10 + (t * 235) div 64;
    end;
    paletteTable[PAL_THERMAL * 256 + i] := PackRGBA(Byte(r), Byte(g), Byte(b));
  end;
end;

// Amber monochrome: old-school CRT terminal look.
procedure BuildAmberPalette;
var
  i, l, r, g, b: Integer;
begin
  for i := 0 to 255 do
  begin
    l := (i * i) div 255;
    r := l;
    g := (l * 178) div 255;
    b := (l * 58) div 255;
    paletteTable[PAL_AMBER * 256 + i] := PackRGBA(Byte(r), Byte(g), Byte(b));
  end;
end;

// Goggle optics: bright centre, hard falloff at the edges. The exponent is
// gentle in the middle and steep at the rim, so it looks like a tube rather
// than a flat ND filter.
procedure BuildVignette;
var
  x, y: Integer;
  dx, dy, d, f: Double;
begin
  for y := 0 to HEIGHT - 1 do
  begin
    for x := 0 to WIDTH - 1 do
    begin
      dx := (x - (WIDTH - 1) * 0.5) / (WIDTH * 0.5);
      dy := (y - (HEIGHT - 1) * 0.5) / (HEIGHT * 0.5);
      d := Sqrt(dx * dx + dy * dy * 0.82);
      f := 1.06 - 0.66 * d * d * d;
      if f > 1.0 then f := 1.0;
      if f < 0.10 then f := 0.10;
      vignetteMap[y * WIDTH + x] := Byte(Trunc(f * 255.0));
    end;
  end;
end;

procedure SetPalette(idx: Integer);
begin
  if (idx < 0) or (idx >= PALETTE_COUNT) then exit;
  paletteIdx := idx;
end;

procedure CyclePalette;
begin
  paletteIdx := (paletteIdx + 1) mod PALETTE_COUNT;
end;

procedure AdjustGain(delta: Integer);
begin
  gainPct := ClampInt(gainPct + delta, GAIN_MIN, GAIN_MAX);
end;

// Rec.601 luma of one source pixel.
function SourceLuma(idx: Integer): Integer;
var
  p, r, g, b: Integer;
begin
  p := srcPixels[idx];
  r := p and $FF;
  g := (p shr 8) and $FF;
  b := (p shr 16) and $FF;
  SourceLuma := (77 * r + 150 * g + 29 * b) shr 8;
end;

// ---------------------------------------------------------------------------
// The frame pass
// ---------------------------------------------------------------------------
// Order matters: luma -> gain -> bloom -> grain -> scanlines -> vignette ->
// palette. Grain and vignette are applied to luminance, not RGB, so the
// phosphor tint stays in the palette where it belongs.
procedure ApplyNightVision;
var
  x, y, i, rowStart, sx, inten, glow, lx1, lx2, n, v, base: Integer;
begin
  base := paletteIdx * 256;
  i := 0;
  for y := 0 to HEIGHT - 1 do
  begin
    rowStart := y * WIDTH;
    for x := 0 to WIDTH - 1 do
    begin
      // The camera hands the frame over exactly as it sees it; mirroring is a
      // display decision, so it is made here. Reading the row backwards costs
      // nothing, and it keeps the runtime free of presentation choices.
      sx := WIDTH - 1 - x;

      inten := SourceLuma(rowStart + sx);
      inten := (inten * gainPct) div 100;

      // Cheap bloom: on bright pixels, pull in the luma two pixels either
      // side. No extra buffer, no blur kernel, just enough halo to sell the
      // tube glow.
      if bloomOn and (inten > 148) then
      begin
        lx1 := sx - 2;
        if lx1 < 0 then lx1 := 0;
        lx2 := sx + 2;
        if lx2 >= WIDTH then lx2 := WIDTH - 1;
        glow := (SourceLuma(rowStart + lx1) + inten + SourceLuma(rowStart + lx2)) div 3;
        if glow > inten then
          inten := inten + (glow - inten) div 2;
      end;

      if inten > 255 then inten := 255;

      if grainOn then
      begin
        fxSeed := fxSeed * 1103515245 + 12345;
        n := (fxSeed shr 16) and 255;
        inten := inten + ((n - 128) * grainAmt) div 128;
        if inten < 0 then inten := 0;
        if inten > 255 then inten := 255;
      end;

      if scanlinesOn and ((y and 1) = 1) then
        inten := (inten * 190) div 255;

      if vignetteOn then
      begin
        v := vignetteMap[i];
        inten := (inten * v) div 255;
      end;

      outPixels[i] := paletteTable[base + inten];
      i := i + 1;
    end;
  end;
end;

procedure InitNightVision;
begin
  paletteIdx := PAL_GREEN;
  gainPct := 180;
  grainAmt := 26;
  bloomOn := True;
  grainOn := True;
  vignetteOn := True;
  scanlinesOn := True;
  fxSeed := 22222;

  BuildGreenPalette;
  BuildThermalPalette;
  BuildAmberPalette;
  BuildVignette;
end;

begin
end.
