// hud.pas — Camera Night Vision: the on-screen overlay, drawn in Pascal
// straight into the framebuffer. No DOM, no canvas text, no CSS filters.
//
// Everything here runs after the night-vision pass, so the overlay is blended
// over the finished frame and shares its palette. When the camera is not up
// yet (permission prompt, no device, blocked), DrawNoSignal takes over the
// whole framebuffer instead.
unit hud;

interface

uses
  nightvision,
  font;

var
  hudOn: Boolean;
  crosshairOn: Boolean;

procedure InitHUD;
procedure DrawHUD(animTime: Double; fps: Integer);
procedure DrawNoSignal(animTime: Double; camState: Integer);
procedure ToggleHUD;
procedure ToggleCrosshair;

implementation

var
  hudCol: Integer;

// ---------------------------------------------------------------------------
// Low-level buffer helpers
// ---------------------------------------------------------------------------

// Alpha-blend one pixel: alpha 0 = frame only, 255 = solid overlay.
procedure BlendPixel(x, y, col: Integer; alpha: Integer);
var
  idx, p, r, g, b, tr, tg, tb, inv: Integer;
begin
  if (x < 0) or (x >= WIDTH) or (y < 0) or (y >= HEIGHT) then exit;
  if alpha <= 0 then exit;
  idx := y * WIDTH + x;
  p := outPixels[idx];
  if alpha >= 255 then
  begin
    outPixels[idx] := col;
    exit;
  end;
  inv := 255 - alpha;
  r := p and $FF;
  g := (p shr 8) and $FF;
  b := (p shr 16) and $FF;
  tr := col and $FF;
  tg := (col shr 8) and $FF;
  tb := (col shr 16) and $FF;
  r := (r * inv + tr * alpha) div 255;
  g := (g * inv + tg * alpha) div 255;
  b := (b * inv + tb * alpha) div 255;
  outPixels[idx] := PackRGBA(Byte(r), Byte(g), Byte(b));
end;

procedure BlendBlock(x, y, w, h, col, alpha: Integer);
var
  ix, iy: Integer;
begin
  for iy := y to y + h - 1 do
    for ix := x to x + w - 1 do
      BlendPixel(ix, iy, col, alpha);
end;

procedure BlendRect(x0, y0, x1, y1, col, alpha: Integer);
var
  ix, iy: Integer;
begin
  for iy := y0 to y1 do
    for ix := x0 to x1 do
      BlendPixel(ix, iy, col, alpha);
end;

// ---------------------------------------------------------------------------
// Text: the 8x8 font from font.pas, integer scaled
// ---------------------------------------------------------------------------
//
// These helpers take open `string` parameters on purpose. A fixed-length
// String[N] parameter is a copy of its declared size, so passing a shorter
// fixed-length variable into it makes the compiler copy past the source, which
// can trap the module (seen as a wasm "memory access out of bounds" on the
// first frame). Open strings copy what the argument actually holds.

procedure DrawText(x, y: Integer; s: string; scale, col, alpha: Integer);
var
  i, gx, gy, px, py, gIdx: Integer;
  bitMask: Byte;
begin
  if scale < 1 then scale := 1;
  for i := 0 to Length(s) - 1 do
  begin
    gIdx := GlyphIndex(s[i + 1]);
    if gIdx < 0 then continue;
    for gx := 0 to 7 do
    begin
      bitMask := Byte(1 shl (7 - gx));
      for gy := 0 to 7 do
      begin
        if (FONT_8X8[gIdx][gy] and bitMask) = 0 then continue;
        for py := 0 to scale - 1 do
          for px := 0 to scale - 1 do
            BlendPixel(x + (i * 8 + gx) * scale + px,
                       y + gy * scale + py, col, alpha);
      end;
    end;
  end;
end;

function TextWidth(s: string; scale: Integer): Integer;
begin
  if scale < 1 then scale := 1;
  TextWidth := Length(s) * 8 * scale;
end;

procedure DrawTextRight(rightX, y: Integer; s: string; scale, col, alpha: Integer);
begin
  DrawText(rightX - TextWidth(s, scale), y, s, scale, col, alpha);
end;

procedure DrawTextCenter(y: Integer; s: string; scale, col, alpha: Integer);
begin
  DrawText((WIDTH - TextWidth(s, scale)) div 2, y, s, scale, col, alpha);
end;

// ---------------------------------------------------------------------------
// Overlay furniture
// ---------------------------------------------------------------------------

// Four L-brackets, like a viewfinder frame.
procedure DrawFrameBrackets;
const
  M = 5;
  L = 16;
  T = 2;
begin
  // top-left
  BlendRect(M, M, M + L - 1, M + T - 1, hudCol, 220);
  BlendRect(M, M, M + T - 1, M + L - 1, hudCol, 220);
  // top-right
  BlendRect(WIDTH - M - L, M, WIDTH - M - 1, M + T - 1, hudCol, 220);
  BlendRect(WIDTH - M - T, M, WIDTH - M - 1, M + L - 1, hudCol, 220);
  // bottom-left
  BlendRect(M, HEIGHT - M - T, M + L - 1, HEIGHT - M - 1, hudCol, 220);
  BlendRect(M, HEIGHT - M - L, M + T - 1, HEIGHT - M - 1, hudCol, 220);
  // bottom-right
  BlendRect(WIDTH - M - L, HEIGHT - M - T, WIDTH - M - 1, HEIGHT - M - 1, hudCol, 220);
  BlendRect(WIDTH - M - T, HEIGHT - M - L, WIDTH - M - 1, HEIGHT - M - 1, hudCol, 220);
end;

// Centre reticle: crosshair ticks plus a tracking box.
procedure DrawReticle;
const
  CX = WIDTH div 2;
  CY = HEIGHT div 2;
begin
  // crosshair, with a gap in the middle
  BlendRect(CX, CY - 11, CX, CY - 4, hudCol, 200);
  BlendRect(CX, CY + 4, CX, CY + 11, hudCol, 200);
  BlendRect(CX - 11, CY, CX - 4, CY, hudCol, 200);
  BlendRect(CX + 4, CY, CX + 11, CY, hudCol, 200);

  // tracking box corners
  BlendRect(CX - 24, CY - 16, CX - 18, CY - 16, hudCol, 150);
  BlendRect(CX - 24, CY - 16, CX - 24, CY - 10, hudCol, 150);
  BlendRect(CX + 18, CY - 16, CX + 24, CY - 16, hudCol, 150);
  BlendRect(CX + 24, CY - 16, CX + 24, CY - 10, hudCol, 150);
  BlendRect(CX - 24, CY + 16, CX - 18, CY + 16, hudCol, 150);
  BlendRect(CX - 24, CY + 10, CX - 24, CY + 16, hudCol, 150);
  BlendRect(CX + 18, CY + 16, CX + 24, CY + 16, hudCol, 150);
  BlendRect(CX + 24, CY + 10, CX + 24, CY + 16, hudCol, 150);

  // centre dot
  BlendBlock(CX - 1, CY - 1, 2, 2, hudCol, 230);
end;

function HudTint: Integer;
begin
  if paletteIdx = PAL_THERMAL then
    HudTint := PackRGBA(255, 226, 140)
  else if paletteIdx = PAL_AMBER then
    HudTint := PackRGBA(255, 214, 132)
  else
    HudTint := PackRGBA(140, 255, 170);
end;

// ---------------------------------------------------------------------------
// Public drawing entry points
// ---------------------------------------------------------------------------

procedure DrawHUD(animTime: Double; fps: Integer);
var
  num: String[16];
  gainText: String[32];
  fpsText: String[32];
  dotX, dotOn: Integer;
begin
  hudCol := HudTint;

  DrawFrameBrackets;
  if crosshairOn then DrawReticle;

  DrawText(24, 10, 'NV320', 1, hudCol, 220);
  Str(fps, num);
  fpsText := 'FPS ' + num;
  DrawText(24, 21, fpsText, 1, hudCol, 130);

  DrawTextRight(WIDTH - 24, 10, 'REC', 1, hudCol, 230);
  // blinking record dot to the left of the REC label
  dotX := WIDTH - 24 - TextWidth('REC', 1) - 9;
  if (Trunc(animTime * 2.0) mod 2) = 0 then dotOn := 255 else dotOn := 60;
  BlendBlock(dotX, 13, 4, 4, hudCol, dotOn);

  Str(gainPct, num);
  gainText := 'GAIN ' + num;
  DrawText(24, HEIGHT - 17, gainText, 1, hudCol, 200);
  DrawTextRight(WIDTH - 24, HEIGHT - 17, PaletteLabel, 1, hudCol, 200);
end;

procedure DrawNoSignal(animTime: Double; camState: Integer);
var
  x, y, i, n, l, seed, scanY: Integer;
  msg: String[32];
  tint: Integer;
begin
  // Static snow over a dim green background; the seed changes each frame so
  // it actually crawls rather than sitting still.
  seed := Trunc(animTime * 997.0) + 1337;
  tint := PackRGBA(80, 255, 130);
  i := 0;
  for y := 0 to HEIGHT - 1 do
  begin
    for x := 0 to WIDTH - 1 do
    begin
      seed := seed * 1103515245 + 12345;
      n := (seed shr 16) and 255;
      if n > 148 then
        l := (n - 148) * 2
      else
        l := 4 + ((seed shr 24) and 7);
      if (y and 1) = 1 then l := (l * 3) div 4;
      outPixels[i] := PackRGBA(Byte(l div 3), Byte(l), Byte((l * 2) div 3));
      i := i + 1;
    end;
  end;

  // scan bar
  scanY := Trunc(animTime * 46.0) mod HEIGHT;
  BlendRect(0, scanY, WIDTH - 1, scanY + 2, tint, 26);

  if (Trunc(animTime * 1.6) mod 2) = 0 then
    DrawTextCenter(68, 'NO SIGNAL', 3, tint, 245)
  else
    DrawTextCenter(68, 'NO SIGNAL', 3, tint, 150);

  if camState = 2 then
    msg := 'CAMERA BLOCKED'
  else
    msg := 'WAITING FOR CAMERA';
  DrawTextCenter(104, msg, 1, tint, 230);
  DrawTextCenter(118, 'ALLOW CAMERA ACCESS', 1, tint, 170);
  DrawTextCenter(132, 'PRESS CAMERA TO RETRY', 1, tint, 170);
end;

procedure ToggleHUD;
begin
  hudOn := not hudOn;
end;

procedure ToggleCrosshair;
begin
  crosshairOn := not crosshairOn;
end;

procedure InitHUD;
begin
  hudOn := True;
  crosshairOn := True;
  hudCol := PackRGBA(140, 255, 170);
end;

begin
end.
