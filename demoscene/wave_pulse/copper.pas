// copper.pas — Wave Pulse copper bars and horizon glow.
// Nothing much to say here, these are good old fashioned copper bars, just like Grandma made.
unit copper;

interface

uses
  core;

const
  NUM_BARS = 6;

type
  TBarPalette = record
    r, g, b: Byte;
  end;

const
  BAR_COLORS: array[0..NUM_BARS - 1] of TBarPalette = (
    (r: 255; g: 30;  b: 90),
    (r: 255; g: 130; b: 10),
    (r: 255; g: 225; b: 35),
    (r: 40;  g: 235; b: 140),
    (r: 35;  g: 185; b: 255),
    (r: 190; g: 65;  b: 255)
  );

procedure DrawHorizonGlow;
procedure DrawCopperBars;

implementation

procedure DrawHorizonGlow;
var
  y, topDist, botDist: Integer;
  glow: Double;
  r, g, b: Byte;
begin
  for y := 0 to 13 do
  begin
    topDist := y;
    glow := (1.0 - (topDist / 14.0)) * (0.28 + kickSmooth * 0.55 + snareSmooth * 0.25);
    r := ClampByte(BG_R + glow * 40.0);
    g := ClampByte(BG_G + glow * 130.0);
    b := ClampByte(BG_B + glow * 210.0);
    FillScanline(y, r, g, b);
  end;

  for y := 158 to 165 do
  begin
    botDist := Abs(y - 161);
    glow := (1.0 - (botDist / 5.0)) * (0.35 + snareSmooth * 0.45 + beatFlash * 0.35);
    r := ClampByte(BG_R + glow * 170.0);
    g := ClampByte(BG_G + glow * 55.0);
    b := ClampByte(BG_B + glow * 190.0);
    FillScanline(y, r, g, b);
  end;
end;

procedure DrawCopperBars;
var
  barH, bIdx, row, topY, y: Integer;
  phase, centerY, k, k2, spec, boost: Double;
  r, g, b: Byte;
begin
  barH := 17 + Round(kickSmooth * 9.0);
  if barH < 9 then barH := 9;
  boost := 0.85 + kickSmooth * 0.42 + snareSmooth * 0.22;

  for bIdx := 0 to NUM_BARS - 1 do
  begin
    phase := animTime * 1.45 + bIdx * 0.52;
    centerY := 82.0 + Sin(phase) * (54.0 + kickSmooth * 10.0);
    topY := Round(centerY) - (barH div 2);

    for row := 0 to barH - 1 do
    begin
      y := topY + row;
      if (y < 0) or (y >= 162) then continue;

      k := Sin((row / (barH - 1)) * Pi);
      k2 := k * k;
      spec := k2 * k2 * (120.0 + beatFlash * 95.0);
      r := ClampByte(BAR_COLORS[bIdx].r * k * boost + spec);
      g := ClampByte(BAR_COLORS[bIdx].g * k * boost + spec);
      b := ClampByte(BAR_COLORS[bIdx].b * k * boost + spec);
      FillScanline(y, r, g, b);
    end;
  end;
end;

begin
end.
