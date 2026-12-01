// starfield.pas — Wave Pulse parallax starfield.
unit starfield;

interface

uses
  core;

const
  NUM_STARS = 110;

type
  TStar = record
    x, y, speed: Double;
    shade: Byte;
  end;

var
  stars: array[0..NUM_STARS - 1] of TStar;

procedure InitStars;
procedure UpdateAndDrawStars(dt: Double);

implementation

procedure InitStars;
var
  i, layer: Integer;
begin
  for i := 0 to NUM_STARS - 1 do
  begin
    layer := i mod 3;
    stars[i].x := Random * WIDTH;
    stars[i].y := Random * HEIGHT;
    stars[i].speed := (layer + 1) * 0.65;
    stars[i].shade := Byte(85 + layer * 75);
  end;
end;

procedure UpdateAndDrawStars(dt: Double);
var
  i, sx, sy, idx: Integer;
  boost, lum: Double;
  r, g, b: Byte;
begin
  boost := 1.0 + kickSmooth * 2.0 + snareSmooth * 0.7;
  for i := 0 to NUM_STARS - 1 do
  begin
    stars[i].x := stars[i].x - stars[i].speed * boost * (dt * 60.0);
    if stars[i].x < 0.0 then
    begin
      stars[i].x := stars[i].x + WIDTH;
      stars[i].y := Random * (HEIGHT - 36);
    end;

    sx := Trunc(stars[i].x);
    sy := Trunc(stars[i].y);
    if (sx >= 0) and (sx < WIDTH) and (sy >= 0) and (sy < HEIGHT) then
    begin
      lum := Double(stars[i].shade) + hatPulse * 40.0 + kickSmooth * 35.0;
      r := ClampByte(lum);
      g := ClampByte(lum * 0.96);
      b := ClampByte(lum + 30.0);
      idx := sy * WIDTH + sx;
      pixels[idx] := PackRGBA(r, g, b);
    end;
  end;
end;

begin
end.
