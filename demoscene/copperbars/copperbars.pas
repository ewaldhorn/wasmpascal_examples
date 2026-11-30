library copperbars;

uses WEB;

const
  WIDTH = 320;
  HEIGHT = 200;
  PIXEL_BUFFER_SIZE = WIDTH * HEIGHT * 4;
  ROW_BYTES = WIDTH * 4;
  STYLE_CANVAS = '#stage canvas{border:1px solid #101010;cursor:crosshair;image-rendering:pixelated}';
  NUM_STARS = 120;
  NUM_BARS = 6;
  BAR_HEIGHT = 21;
  FONT_SCALE = 2;
  GLYPH_W = 8 * FONT_SCALE;
  GLYPH_ADVANCE = GLYPH_W + 2;
  NUM_GLYPHS = 41;
  BG_R = 6;
  BG_G = 6;
  BG_B = 14;
  SCROLL_MSG = '       GREETINGS FROM WASMPASCAL AND WEBASSEMBLY!        OLD SCHOOL RETRO COPPER BARS + SINE SCROLLER RUNNING IN WASMPASCAL...     ';

type
  TStar = record
    x, y, speed: Double;
    shade: Byte;
  end;

  TBarPalette = record
    r, g, b: Byte;
  end;

  TGlyph = array[0..7] of Byte;

const
  BAR_COLORS: array[0..NUM_BARS - 1] of TBarPalette = (
    (r: 255; g: 30;  b: 60),
    (r: 255; g: 140; b: 0),
    (r: 255; g: 230; b: 20),
    (r: 40;  g: 230; b: 90),
    (r: 30;  g: 170; b: 255),
    (r: 180; g: 60;  b: 255)
  );

  // Classic 8x8 bitmap font (stored as 8 rows of 8-bit masks)
  FONT_8X8: array[0..NUM_GLYPHS - 1] of TGlyph = (
    ($00, $00, $00, $00, $00, $00, $00, $00), // ' ' (0)
    ($18, $3C, $3C, $18, $18, $00, $18, $00), // '!' (1)
    ($00, $00, $00, $00, $00, $18, $18, $00), // '.' (2)
    ($00, $00, $00, $7E, $7E, $00, $00, $00), // '-' (3)
    ($3C, $66, $6E, $76, $66, $66, $3C, $00), // '0' (4)
    ($18, $38, $18, $18, $18, $18, $7E, $00), // '1' (5)
    ($3C, $66, $06, $1C, $30, $66, $7E, $00), // '2' (6)
    ($3C, $66, $06, $1C, $06, $66, $3C, $00), // '3' (7)
    ($0E, $1E, $36, $66, $7F, $06, $0F, $00), // '4' (8)
    ($7E, $60, $7C, $06, $06, $66, $3C, $00), // '5' (9)
    ($1C, $30, $60, $7C, $66, $66, $3C, $00), // '6' (10)
    ($7E, $66, $0C, $18, $18, $18, $18, $00), // '7' (11)
    ($3C, $66, $66, $3C, $66, $66, $3C, $00), // '8' (12)
    ($3C, $66, $66, $3E, $06, $0C, $38, $00), // '9' (13)
    ($18, $3C, $66, $66, $7E, $66, $66, $00), // 'A' (14)
    ($7C, $66, $66, $7C, $66, $66, $7C, $00), // 'B' (15)
    ($3C, $66, $60, $60, $60, $66, $3C, $00), // 'C' (16)
    ($78, $6C, $66, $66, $66, $6C, $78, $00), // 'D' (17)
    ($7E, $60, $60, $78, $60, $60, $7E, $00), // 'E' (18)
    ($7E, $60, $60, $78, $60, $60, $60, $00), // 'F' (19)
    ($3C, $66, $60, $6E, $66, $66, $3E, $00), // 'G' (20)
    ($66, $66, $66, $7E, $66, $66, $66, $00), // 'H' (21)
    ($3C, $18, $18, $18, $18, $18, $3C, $00), // 'I' (22)
    ($1E, $0C, $0C, $0C, $0C, $6C, $38, $00), // 'J' (23)
    ($66, $6C, $78, $70, $78, $6C, $66, $00), // 'K' (24)
    ($60, $60, $60, $60, $60, $60, $7E, $00), // 'L' (25)
    ($63, $77, $7F, $6B, $63, $63, $63, $00), // 'M' (26)
    ($66, $76, $7E, $7E, $6E, $66, $66, $00), // 'N' (27)
    ($3C, $66, $66, $66, $66, $66, $3C, $00), // 'O' (28)
    ($7C, $66, $66, $7C, $60, $60, $60, $00), // 'P' (29)
    ($3C, $66, $66, $66, $6A, $6C, $36, $00), // 'Q' (30)
    ($7C, $66, $66, $7C, $6C, $66, $66, $00), // 'R' (31)
    ($3C, $66, $60, $3C, $06, $66, $3C, $00), // 'S' (32)
    ($7E, $18, $18, $18, $18, $18, $18, $00), // 'T' (33)
    ($66, $66, $66, $66, $66, $66, $3C, $00), // 'U' (34)
    ($66, $66, $66, $66, $66, $3C, $18, $00), // 'V' (35)
    ($63, $63, $63, $6B, $7F, $77, $63, $00), // 'W' (36)
    ($66, $66, $3C, $18, $3C, $66, $66, $00), // 'X' (37)
    ($66, $66, $66, $3C, $18, $18, $18, $00), // 'Y' (38)
    ($7E, $06, $0C, $18, $30, $60, $7E, $00), // 'Z' (39)
    ($00, $18, $18, $7E, $18, $18, $00, $00)  // '+' (40)
  );

var
  web: TWeb;
  pixels: array[0..PIXEL_BUFFER_SIZE - 1] of Byte;
  stars: array[0..NUM_STARS - 1] of TStar;
  intensity: array[0..BAR_HEIGHT - 1] of Double;
  scrollText: String[255];
  scrollLen: Integer;
  totalScrollPx: Double;
  scrollX, t: Double;

function ClampByte(v: Double): Byte;
begin
  if v <= 0.0 then
    ClampByte := 0
  else if v >= 255.0 then
    ClampByte := 255
  else
    ClampByte := Byte(Trunc(v));
end;

function GlyphIndex(ch: Char): Integer;
begin
  case ch of
    ' ': GlyphIndex := 0;
    '!': GlyphIndex := 1;
    '.': GlyphIndex := 2;
    '-': GlyphIndex := 3;
    '0'..'9': GlyphIndex := 4 + Ord(ch) - Ord('0');
    'A'..'Z': GlyphIndex := 14 + Ord(ch) - Ord('A');
    '+': GlyphIndex := 40;
  else
    GlyphIndex := -1;
  end;
end;

procedure ClearScreen(r, g, b: Byte);
var
  colorValue: Integer;
begin
  // Pack the RGBA bytes into a single 32-bit DWord.
  colorValue := Integer(r) or (Integer(g) shl 8) or (Integer(b) shl 16) or (Integer(255) shl 24);
  // Fill the entire buffer with this 4-byte value in one call.
  FillDWord(pixels[0], PIXEL_BUFFER_SIZE div SizeOf(Integer), colorValue);
end;

procedure FillScanline(y: Integer; r, g, b: Byte);
var
  colorValue: Integer;
begin
  colorValue := Integer(r) or (Integer(g) shl 8) or (Integer(b) shl 16) or (Integer(255) shl 24);
  FillDWord(pixels[y * ROW_BYTES], ROW_BYTES div SizeOf(Integer), colorValue);
end;

procedure InitDemo;
var
  i, layer: Integer;
begin
  Randomize;
  for i := 0 to NUM_STARS - 1 do
  begin
    layer := i mod 3;
    stars[i].x := Random * WIDTH;
    stars[i].y := Random * HEIGHT;
    stars[i].speed := (layer + 1) * 0.65;
    stars[i].shade := Byte(90 + layer * 80);
  end;

  for i := 0 to BAR_HEIGHT - 1 do
    intensity[i] := Sin((i / (BAR_HEIGHT - 1)) * Pi);

  scrollText := SCROLL_MSG;
  scrollLen := Length(scrollText);
  totalScrollPx := scrollLen * GLYPH_ADVANCE;
  scrollX := 0.0;
  t := 0.0;
end;

procedure UpdateAndDrawStars;
var
  i, sx, sy, idx, blueVal: Integer;
begin
  for i := 0 to NUM_STARS - 1 do
  begin
    stars[i].x := stars[i].x - stars[i].speed;
    if stars[i].x < 0.0 then
    begin
      stars[i].x := stars[i].x + WIDTH;
      stars[i].y := Random * HEIGHT;
    end;

    sx := Trunc(stars[i].x);
    sy := Trunc(stars[i].y);
    if (sx >= 0) and (sx < WIDTH) and (sy >= 0) and (sy < HEIGHT) then
    begin
      idx := (sy * WIDTH + sx) * 4;
      blueVal := stars[i].shade + 20;
      if blueVal > 255 then
        blueVal := 255;
      pixels[idx] := stars[i].shade;
      pixels[idx + 1] := stars[i].shade;
      pixels[idx + 2] := Byte(blueVal);
      pixels[idx + 3] := 255;
    end;
  end;
end;

procedure DrawCopperBars;
var
  bIdx, row, topY, y: Integer;
  phase, centerY, k, k2, spec: Double;
  r, g, b: Byte;
begin
  for bIdx := 0 to NUM_BARS - 1 do
  begin
    phase := t + bIdx * 0.45;
    centerY := (HEIGHT / 2.0) + Sin(phase) * 68.0;
    topY := Trunc(centerY) - (BAR_HEIGHT div 2);

    for row := 0 to BAR_HEIGHT - 1 do
    begin
      y := topY + row;
      if (y < 0) or (y >= HEIGHT) then
        continue;

      k := intensity[row];
      k2 := k * k;
      spec := k2 * k2 * 140.0;
      r := ClampByte(BAR_COLORS[bIdx].r * k + spec);
      g := ClampByte(BAR_COLORS[bIdx].g * k + spec);
      b := ClampByte(BAR_COLORS[bIdx].b * k + spec);
      FillScanline(y, r, g, b);
    end;
  end;
end;

procedure DrawScroller;
var
  firstChar, subOffset, visibleChars: Integer;
  i, gIdx, baseX, gx, sx, px, waveY, gy, sy, py: Integer;
  shX, shY, sIdx, idx: Integer;
  ch: Char;
  bitMask, r, g, b: Byte;
begin
  firstChar := Trunc(scrollX) div GLYPH_ADVANCE;
  subOffset := Trunc(scrollX) mod GLYPH_ADVANCE;
  visibleChars := (WIDTH div GLYPH_ADVANCE) + 2;

  for i := 0 to visibleChars - 1 do
  begin
    ch := scrollText[((firstChar + i) mod scrollLen) + 1];
    gIdx := GlyphIndex(ch);
    if gIdx < 0 then
      continue;

    baseX := i * GLYPH_ADVANCE - subOffset;

    for gx := 0 to 7 do
    begin
      bitMask := Byte(1 shl (7 - gx));
      for sx := 0 to FONT_SCALE - 1 do
      begin
        px := baseX + gx * FONT_SCALE + sx;
        if (px < 0) or (px >= WIDTH) then
          continue;

        waveY := Trunc(152.0 + Sin(px * 0.032 + t * 1.6) * 22.0);

        for gy := 0 to 7 do
        begin
          if (FONT_8X8[gIdx][gy] and bitMask) = 0 then
            continue;

          r := 255;
          g := Byte(160 + gy * 13);
          b := Byte(40 + (7 - gy) * 28);

          for sy := 0 to FONT_SCALE - 1 do
          begin
            py := waveY + gy * FONT_SCALE + sy;

            shX := px + 2;
            shY := py + 2;
            if (shX >= 0) and (shX < WIDTH) and (shY >= 0) and (shY < HEIGHT) then
            begin
              sIdx := (shY * WIDTH + shX) * 4;
              pixels[sIdx] := 10;
              pixels[sIdx + 1] := 10;
              pixels[sIdx + 2] := 20;
              pixels[sIdx + 3] := 255;
            end;

            if (py >= 0) and (py < HEIGHT) then
            begin
              idx := (py * WIDTH + px) * 4;
              pixels[idx] := r;
              pixels[idx + 1] := g;
              pixels[idx + 2] := b;
              pixels[idx + 3] := 255;
            end;
          end;
        end;
      end;
    end;
  end;
end;

procedure RenderFrame;
begin
  t := t + 0.009;
  scrollX := scrollX + 0.8;
  if scrollX >= totalScrollPx then
    scrollX := scrollX - totalScrollPx;

  ClearScreen(BG_R, BG_G, BG_B);
  UpdateAndDrawStars;
  DrawCopperBars;
  DrawScroller;
  web.RenderCanvas(Integer(@pixels), PIXEL_BUFFER_SIZE);
end;

procedure HandleTick(id: Integer);
begin
  RenderFrame;
end;

begin
  web := TWeb.Create;
  web.AddStyle(STYLE_CANVAS);
  web.MakeCanvas(web.GetElementById('stage'), WIDTH, HEIGHT);
  InitDemo;
  web.OnTick(HandleTick);
end.
