// scroller.pas — Wave Pulse sine-wave text scroller.
unit scroller;

interface

uses
  core,
  font;

const
  FONT_SCALE = 2;
  GLYPH_W = 8 * FONT_SCALE;
  GLYPH_ADVANCE = GLYPH_W + 2;

  SCROLL_MSG = '       WELCOME TO WAVE PULSE!   PURE WASMPASCAL AND WEBASSEMBLY DEMO...   OLD SCHOOL TECHNO BEAT SINE WAVE SCROLLER...   GREETINGS TO ALL RETRO CODERS!   CLICK CANVAS OR PRESS SPACE FOR SOUND...       ';

var
  scrollText: String[255];
  scrollLen: Integer;
  totalScrollPx: Double;
  scrollX: Double;

procedure InitScroller;
procedure DrawScroller;

implementation

procedure InitScroller;
begin
  scrollText := SCROLL_MSG;
  scrollLen := Length(scrollText);
  totalScrollPx := scrollLen * GLYPH_ADVANCE;
  scrollX := 0.0;
end;

procedure DrawScroller;
var
  firstChar, subOffset, visibleChars: Integer;
  i, gIdx, baseX, gx, sx, px, gy, py, pyStart, pyEnd: Integer;
  shX, shY: Integer;
  ch: Char;
  bitMask: Byte;
  waveAmp, glyphH, waveYf, topYf, dist, waveRing, flashAmt: Double;
  r, g, b: Byte;
  shadowCol, fgCol: Integer;
begin
  firstChar := Trunc(scrollX) div GLYPH_ADVANCE;
  subOffset := Trunc(scrollX) mod GLYPH_ADVANCE;
  visibleChars := (WIDTH div GLYPH_ADVANCE) + 2;

  waveAmp := 12.0 + waveBounce;
  if waveAmp < 8.0 then waveAmp := 8.0;
  glyphH := 16.0 + kickSmooth * 7.0 + leadSmooth * 2.5;
  shadowCol := PackRGBA(8, 8, 18);

  for i := 0 to visibleChars - 1 do
  begin
    ch := scrollText[((firstChar + i) mod scrollLen) + 1];
    gIdx := GlyphIndex(ch);
    if gIdx < 0 then continue;

    baseX := i * GLYPH_ADVANCE - subOffset;

    for gx := 0 to 7 do
    begin
      bitMask := Byte(1 shl (7 - gx));
      for sx := 0 to FONT_SCALE - 1 do
      begin
        px := baseX + gx * FONT_SCALE + sx;
        if (px < 0) or (px >= WIDTH) then continue;

        waveYf := 86.0 + Sin(px * 0.031 + animTime * 2.8) * waveAmp
          + Cos(px * 0.017 - animTime * 1.7) * (3.5 + acidSmooth * 6.5);
        topYf := waveYf - glyphH * 0.5;

        // Radial shockwave emitted from screen center on each kick drum hit.
        dist := Abs(Double(px) - 160.0);
        if Abs(dist - shockPhase) < 24.0 then
          waveRing := 1.0 - (Abs(dist - shockPhase) / 24.0)
        else
          waveRing := 0.0;

        flashAmt := waveRing * 110.0 + beatFlash * 40.0 + kickSmooth * 25.0;

        for gy := 0 to 7 do
        begin
          if (FONT_8X8[gIdx][gy] and bitMask) = 0 then continue;

          pyStart := Round(topYf + (gy * glyphH) / 8.0);
          pyEnd := Round(topYf + ((gy + 1) * glyphH) / 8.0) - 1;
          if pyEnd < pyStart then pyEnd := pyStart;

          r := ClampByte(245.0 + flashAmt * 0.4);
          g := ClampByte(115.0 + gy * 18.0 + flashAmt * 0.85);
          b := ClampByte(45.0 + (7 - gy) * 28.0 + waveRing * 165.0);
          fgCol := PackRGBA(r, g, b);

          for py := pyStart to pyEnd do
          begin
            shX := px + 2;
            shY := py + 2;
            if (shX >= 0) and (shX < WIDTH) and (shY >= 0) and (shY < HEIGHT) then
              pixels[shY * WIDTH + shX] := shadowCol;

            if (py >= 0) and (py < HEIGHT) then
              pixels[py * WIDTH + px] := fgCol;
          end;
        end;
      end;
    end;
  end;
end;

begin
end.
