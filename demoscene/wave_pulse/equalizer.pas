// equalizer.pas — Wave Pulse pseudo-spectrum visualizer
// - segmented LED bars
//
// The LED bars are affected by the beat of the music
unit equalizer;

interface

uses
  core;

procedure DrawEqualizer;

implementation

procedure DrawEqualizer;
var
  i, x0, barW, maxH, h, segY, segTop, col: Integer;
  ratio, pulseGlow: Double;
  r, g, b: Byte;
begin
  barW := 16;
  maxH := 30;
  for i := 0 to NUM_EQ_BANDS - 1 do
  begin
    x0 := 8 + i * 19;
    h := Trunc(eqLevels[i] * maxH);
    if h < 2 then h := 2;

    // Draw 2px tall segmented LED blocks up to height h.
    segY := 0;
    while segY < h do
    begin
      ratio := segY / Double(maxH);
      pulseGlow := beatFlash * 32.0;
      if ratio < 0.45 then
      begin
        r := ClampByte(45.0 + ratio * 180.0 + pulseGlow);
        g := ClampByte(170.0 + ratio * 150.0 + pulseGlow);
        b := ClampByte(245.0);
      end
      else if ratio < 0.78 then
      begin
        r := ClampByte(240.0);
        g := ClampByte(110.0 + (1.0 - ratio) * 140.0 + pulseGlow);
        b := ClampByte(230.0);
      end
      else
      begin
        r := 255;
        g := ClampByte(220.0 + pulseGlow);
        b := ClampByte(110.0 + pulseGlow);
      end;

      segTop := 196 - segY - 2;
      col := PackRGBA(r, g, b);
      FillRect(x0, segTop, barW, 2, col);
      segY := segY + 3;
    end;
  end;
end;

begin
end.
