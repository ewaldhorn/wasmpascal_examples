library colour_canvas;

uses WEB; // this is how we get all the web goodies

(*
We set up some constants we need.
First, the canvas width and height, then how many bytes we need to store all the pixels.
Pixels consist of 4 bytes each, RGBA, so we need to provide a buffer that is at least that big.
And then of course we need to set some HTML styles for our canvas. Our style gives our canvas
a border, a crosshair cursor and a pixelated old-school look.
*)
const
  W = 320;
  H = 200;
  PIXEL_BUFFER_SIZE = W * H * 4;
  STYLE_CANVAS = '#stage canvas{border:1px solid #FF3030;cursor:crosshair;image-rendering:pixelated}';

var
  web: TWeb; // need a TWeb object to get to the web goodies
  pixels: array[0..PIXEL_BUFFER_SIZE - 1] of Byte; // this is the pixel buffer

// Paints each pixel, one at a time, using the position to control the RGB values.
// All the pixels are set to alpha 255 in this demo.
procedure FillPixels;
var
  i, x, y: Integer;
begin
  i := 0;
  for y := 0 to H - 1 do
  begin
    for x := 0 to W - 1 do
    begin
      pixels[i] := Byte(x * 255 div W);              // R: left to right
      pixels[i + 1] := Byte(y * 255 div H);          // G: top to bottom
      pixels[i + 2] := 48;
      pixels[i + 3] := 255;                          // opaque
      i := i + 4;
    end;
  end;

  web.RenderCanvas(Integer(@pixels), PIXEL_BUFFER_SIZE); // tells the browser we're ready to render our buffer
end;

// The animation loop hanler gets called by the browser when it needs a new frame.
procedure HandleTick(id: Integer);
begin
  begin
    FillPixels;
  end;
end;

(*
The WasmPascal environment gives us a few things. So we can be sure there's a STAGE element that we
can attach our content to.

We create a new instance of TWeb, the add our preferred canvas style. Because we want to override
the default style, we specify #stage canvas in our style. This is how we get the bright red border
around our canvas.

Next we create a canvas and and give it the environment's STAGE element as parent, so it knows where
to attach itself to. And then we register the OnTick handler, which can be called anything, really.

That's it. Done.
*)
begin
  web := TWeb.Create;
  web.AddStyle(STYLE_CANVAS);
  web.MakeCanvas(web.GetElementById('stage'), W, H);
  web.OnTick(HandleTick);
end.
