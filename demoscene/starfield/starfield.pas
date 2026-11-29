library colour_canvas;

uses WEB;

(*
We set up some constants we need.
First, the canvas width and height, then how many bytes we need to store all the pixels.
Pixels consist of 4 bytes each, RGBA, so we need to provide a buffer that is at least that big.
And then of course we need to set some HTML styles for our canvas. Our style gives our canvas
a border, a crosshair cursor and a pixelated old-school look.
Lastly, we need a const for the number of stars we want to display.
*)
const
  WIDTH = 320;
  HEIGHT = 200;
  PIXEL_BUFFER_SIZE = WIDTH * HEIGHT * 4;
  STYLE_CANVAS = '#stage canvas{border:1px solid #101010;cursor:crosshair;image-rendering:pixelated}';
  NUM_STARS = 200;

var
  web: TWeb; // need a TWeb object to get to the web goodies
  pixels: array[0..PIXEL_BUFFER_SIZE - 1] of Byte; // this is the pixel buffer
  StarX, StarY, StarZ: array[1..NUM_STARS] of Integer; // hey gotta keep track of the star positions

procedure PutPixel(x, y, shade: Integer);
var
  i: Integer;
begin
  if (x >= 0) and (x < WIDTH) and (y >= 0) and (y < HEIGHT) then
  begin
    i := (y * WIDTH + x) * 4;
    pixels[i] := shade;
    pixels[i + 1] := shade;
    pixels[i + 2] := shade;
    pixels[i + 3] := 255;
  end;
end;

procedure InitStars;
var
  i: Integer;
begin
  Randomize;
  for i := 1 to NUM_STARS do
  begin
    StarX[i] := Random(WIDTH) - (WIDTH div 2);
    StarY[i] := Random(HEIGHT) - (HEIGHT div 2);
    StarZ[i] := Random(254) + 1;
  end;
end;

procedure UpdateAndDrawStars;
var
  i, sx, sy, shade, size: Integer;
begin
  FillChar(@pixels, PIXEL_BUFFER_SIZE, 0); // clears the screen

  for i := 1 to NUM_STARS do
  begin
    Dec(StarZ[i], 3);
    if StarZ[i] <= 1 then
    begin
      StarX[i] := Random(WIDTH) - (WIDTH div 2);
      StarY[i] := Random(HEIGHT) - (HEIGHT div 2);
      StarZ[i] := 255;
    end;

    sx := (WIDTH div 2) + (StarX[i] * 128) div StarZ[i];
    sy := (HEIGHT div 2) + (StarY[i] * 128) div StarZ[i];

    if (sx >= 0) and (sx < WIDTH) and (sy >= 0) and (sy < HEIGHT) then
    begin
      shade := 255 - StarZ[i];
      if StarZ[i] < 90 then size := 2 else size := 1;
      PutPixel(sx, sy, shade)
    end;
  end;

  web.RenderCanvas(Integer(@pixels), PIXEL_BUFFER_SIZE); // remember to blit the buffer
  end;

procedure HandleTick(id: Integer);
begin
  begin
    UpdateAndDrawStars;
  end;
end;

(*
The WasmPascal environment gives us a few things. So we can be sure there's a STAGE element that we
can attach our content to.

We create a new instance of TWeb, the add our preferred canvas style. Because we want to override
the default style, we specify #stage canvas in our style. This is how we get the dull border
around our canvas.

Next we create a canvas and and give it the environment's STAGE element as parent, so it knows where
to attach itself to. And then we register the OnTick handler, which can be called anything, really.

That's it. Done.
*)
begin
  web := TWeb.Create;
  web.AddStyle(STYLE_CANVAS);
  web.MakeCanvas(web.GetElementById('stage'), WIDTH, HEIGHT);
  InitStars;
  web.OnTick(HandleTick);
end.
