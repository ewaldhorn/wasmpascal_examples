library webgl_demo;

// Instanced signed distance field rounded quad shower for WasmPascal:
// 256 animated, rotating, radius morphing, HSL colored quads batched into one
// DrawElementsInstanced call and one TGLCmdBuf.Flush per frame.

uses WEB, WEBGL;

const
  NUM_QUADS = 256;
  STYLE_CSS =
    '.gl_wrap{position:relative;width:100%;max-width:720px;min-height:240px;aspect-ratio:4/3;margin:0 auto;border:1px solid #1b2436;border-radius:8px;overflow:hidden;background:#0a0d17}' +
    '#stage .gl_wrap canvas{width:100%;height:100%;display:block;outline:none}' +
    '.gl_hud{position:absolute;left:10px;top:10px;padding:4px 8px;border-radius:4px;background:rgba(10,14,23,0.78);color:#cdd7ea;font:12px monospace;pointer-events:none}';

var
  web: TWeb;
  gl: TGLContext;
  cmd: TGLCmdBuf;
  canvasH, wrapH, hudH: Integer;
  prog, vao, quadVBO, quadEBO, instVBO, uRes: Integer;
  curW, curH, frameCount: Integer;
  startMs: Double;
  unitVerts: array[0..7] of Single;
  indices: array[0..5] of Word;
  instanceData: array[0..NUM_QUADS * 10 - 1] of Single;

function VertShaderSrc: string;
begin
  VertShaderSrc :=
    '#version 300 es'#10 +
    'layout(location = 0) in vec2 aUnitPos;'#10 +
    'layout(location = 1) in vec4 aRect;'#10 +
    'layout(location = 2) in vec2 aRotRadius;'#10 +
    'layout(location = 3) in vec4 aColor;'#10 +
    'uniform vec2 uResolution;'#10 +
    'out vec2 vLocalPos;'#10 +
    'out vec2 vHalfSize;'#10 +
    'out float vRadius;'#10 +
    'out vec4 vColor;'#10 +
    'void main() {'#10 +
    '  vec2 halfSize = aRect.zw * 0.5;'#10 +
    '  vec2 local = aUnitPos * (aRect.zw + vec2(2.0));'#10 +
    '  float c = cos(aRotRadius.x);'#10 +
    '  float s = sin(aRotRadius.x);'#10 +
    '  vec2 rotated = vec2(local.x * c - local.y * s, local.x * s + local.y * c);'#10 +
    '  vec2 pixelPos = aRect.xy + rotated;'#10 +
    '  vec2 ndc = (pixelPos / uResolution) * 2.0 - 1.0;'#10 +
    '  ndc.y = -ndc.y;'#10 +
    '  gl_Position = vec4(ndc, 0.0, 1.0);'#10 +
    '  vLocalPos = local;'#10 +
    '  vHalfSize = halfSize;'#10 +
    '  vRadius = aRotRadius.y;'#10 +
    '  vColor = aColor;'#10 +
    '}'#10;
end;

function FragShaderSrc: string;
begin
  FragShaderSrc :=
    '#version 300 es'#10 +
    'precision highp float;'#10 +
    'in vec2 vLocalPos;'#10 +
    'in vec2 vHalfSize;'#10 +
    'in float vRadius;'#10 +
    'in vec4 vColor;'#10 +
    'out vec4 fragColor;'#10 +
    'void main() {'#10 +
    '  float r = min(vRadius, min(vHalfSize.x, vHalfSize.y));'#10 +
    '  vec2 q = abs(vLocalPos) - (vHalfSize - vec2(r));'#10 +
    '  float dist = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;'#10 +
    '  float alpha = 1.0 - smoothstep(-0.75, 0.75, dist);'#10 +
    '  if (alpha <= 0.0) discard;'#10 +
    '  fragColor = vec4(vColor.rgb, vColor.a * alpha);'#10 +
    '}'#10;
end;

procedure HslToRgb(h, s, l: Double; var rOut, gOut, bOut: Single);
var
  c, x, m, h6, hMod, r, g, b: Double;
  sector: Integer;
begin
  c := (1.0 - Abs(2.0 * l - 1.0)) * s;
  h6 := h * 6.0;
  hMod := h6 - Int(h6 * 0.5) * 2.0;
  x := c * (1.0 - Abs(hMod - 1.0));
  m := l - c * 0.5;
  sector := Trunc(h6) mod 6;
  case sector of
    0: begin r := c; g := x; b := 0.0; end;
    1: begin r := x; g := c; b := 0.0; end;
    2: begin r := 0.0; g := c; b := x; end;
    3: begin r := 0.0; g := x; b := c; end;
    4: begin r := x; g := 0.0; b := c; end;
  else
    begin r := c; g := 0.0; b := x; end;
  end;
  rOut := Single(r + m);
  gOut := Single(g + m);
  bOut := Single(b + m);
end;

function IntStr(v: Integer): string;
var
  s: string;
begin
  Str(v, s);
  IntStr := s;
end;

procedure InitUnitQuad;
begin
  unitVerts[0] := -0.5; unitVerts[1] := -0.5;
  unitVerts[2] :=  0.5; unitVerts[3] := -0.5;
  unitVerts[4] :=  0.5; unitVerts[5] :=  0.5;
  unitVerts[6] := -0.5; unitVerts[7] :=  0.5;
  indices[0] := 0; indices[1] := 1; indices[2] := 2;
  indices[3] := 0; indices[4] := 2; indices[5] := 3;
end;

procedure Tick(id: Integer);
var
  nw, nh, i, base, ops, bufBytes: Integer;
  dpr, fw, fh, cx, cy, maxR, px, py, size, rot, radius, hue: Single;
  t, fi, frac, angle, ring, hueRaw: Double;
  cr, cg, cb: Single;
begin
  if id < 0 then Exit;
  if web.CanvasResizeToDisplaySize(canvasH, nw, nh) then
  begin
    if nw > 0 then curW := nw;
    if nh > 0 then curH := nh;
  end;
  if (curW <= 0) or (curH <= 0) then Exit;

  dpr := Single(web.DevicePixelRatio);
  t := (web.NowMs - startMs) * 0.001;
  fw := Single(curW);
  fh := Single(curH);
  cx := fw * 0.5;
  cy := fh * 0.5;
  if fw < fh then maxR := fw * 0.42 else maxR := fh * 0.42;

  for i := 0 to NUM_QUADS - 1 do
  begin
    fi := Double(i);
    frac := fi / Double(NUM_QUADS);
    angle := t * (0.35 + frac * 0.8) + fi * 0.24;
    ring := (0.12 + 0.88 * frac) * Double(maxR);
    px := cx + Single(Cos(angle) * ring);
    py := cy + Single(Sin(angle * 1.15) * ring * 0.82);
    size := (16.0 + 18.0 * Single(0.5 + 0.5 * Sin(t * 2.0 + fi * 0.15))) * dpr;
    rot := Single(angle + t * 1.2);
    radius := size * Single(0.15 + 0.35 * (0.5 + 0.5 * Cos(t * 1.5 + fi * 0.1)));
    hueRaw := frac + t * 0.05;
    hue := Single(hueRaw - Int(hueRaw));
    HslToRgb(Double(hue), 0.78, 0.58, cr, cg, cb);

    base := i * 10;
    instanceData[base + 0] := px;
    instanceData[base + 1] := py;
    instanceData[base + 2] := size;
    instanceData[base + 3] := size;
    instanceData[base + 4] := rot;
    instanceData[base + 5] := radius;
    instanceData[base + 6] := cr;
    instanceData[base + 7] := cg;
    instanceData[base + 8] := cb;
    instanceData[base + 9] := 0.86;
  end;

  cmd.Reset;
  cmd.Viewport(0, 0, curW, curH);
  cmd.ClearColor(0.04, 0.05, 0.09, 1.0);
  cmd.Clear(GL_COLOR_BUFFER_BIT);
  cmd.UseProgram(prog);
  cmd.Uniform2f(uRes, fw, fh);
  cmd.BindVertexArray(vao);
  cmd.BindBuffer(GL_ARRAY_BUFFER, instVBO);
  cmd.BufferSubDataFloats(GL_ARRAY_BUFFER, 0, @instanceData[0], NUM_QUADS * 10);
  cmd.DrawElementsInstanced(GL_TRIANGLES, 6, GL_UNSIGNED_SHORT, 0, NUM_QUADS);

  ops := cmd.OpCount;
  bufBytes := cmd.ByteLen;
  cmd.Flush(gl);

  frameCount := frameCount + 1;
  if (frameCount mod 10) = 1 then
    web.SetInnerText(hudH,
      '256 instanced quads | ' + IntStr(ops) + ' WebGL2 ops (' + IntStr(bufBytes) + ' bytes) in 1 flush');
end;

var
  stageH: Integer;

begin
  web := TWeb.Create;
  web.AddStyle(STYLE_CSS);

  stageH := web.GetElementById('stage');
  wrapH := web.CreateElement('div');
  web.SetClassName(wrapH, 'gl_wrap');
  web.AppendChild(stageH, wrapH);

  curW := 800;
  curH := 600;
  canvasH := web.CanvasCreate(wrapH, curW, curH);
  hudH := web.CreateElement('div');
  web.SetClassName(hudH, 'gl_hud');
  web.SetInnerText(hudH, 'Initializing WebGL2 instanced quads...');
  web.AppendChild(wrapH, hudH);

  gl := TGLContext.Create(canvasH, GL_OPT_DEFAULT);
  if not gl.IsValid then
  begin
    web.SetInnerText(hudH, 'WebGL2 is not available in this browser.');
    Exit;
  end;

  cmd := TGLCmdBuf.Create(16384);
  prog := gl.CompileProgram(VertShaderSrc, FragShaderSrc);
  if prog = 0 then
  begin
    web.SetInnerText(hudH, 'Shader error: ' + gl.LastError);
    web.Log(gl.LastError);
    Exit;
  end;

  vao := gl.AllocVertexArray;
  quadVBO := gl.AllocBuffer;
  quadEBO := gl.AllocBuffer;
  instVBO := gl.AllocBuffer;
  uRes := gl.AllocUniform;
  InitUnitQuad;

  cmd.CreateVertexArray(vao);
  cmd.BindVertexArray(vao);

  cmd.CreateBuffer(quadVBO);
  cmd.BindBuffer(GL_ARRAY_BUFFER, quadVBO);
  cmd.BufferDataFloats(GL_ARRAY_BUFFER, @unitVerts[0], 8, GL_STATIC_DRAW);
  cmd.EnableVertexAttribArray(0);
  cmd.VertexAttribPointer(0, 2, GL_FLOAT, False, 8, 0);

  cmd.CreateBuffer(quadEBO);
  cmd.BindBuffer(GL_ELEMENT_ARRAY_BUFFER, quadEBO);
  cmd.BufferDataU16(GL_ELEMENT_ARRAY_BUFFER, @indices[0], 6, GL_STATIC_DRAW);

  cmd.CreateBuffer(instVBO);
  cmd.BindBuffer(GL_ARRAY_BUFFER, instVBO);
  cmd.BufferDataAlloc(GL_ARRAY_BUFFER, NUM_QUADS * 10 * 4, GL_DYNAMIC_DRAW);

  cmd.EnableVertexAttribArray(1);
  cmd.VertexAttribPointer(1, 4, GL_FLOAT, False, 40, 0);
  cmd.VertexAttribDivisor(1, 1);

  cmd.EnableVertexAttribArray(2);
  cmd.VertexAttribPointer(2, 2, GL_FLOAT, False, 40, 16);
  cmd.VertexAttribDivisor(2, 1);

  cmd.EnableVertexAttribArray(3);
  cmd.VertexAttribPointer(3, 4, GL_FLOAT, False, 40, 24);
  cmd.VertexAttribDivisor(3, 1);

  cmd.CacheUniformLocation(uRes, prog, 'uResolution');
  cmd.Enable(GL_BLEND);
  cmd.BlendFuncSeparate(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA, GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
  cmd.Flush(gl);

  web.CanvasResizeToDisplaySize(canvasH, curW, curH);
  if curW <= 0 then curW := 800;
  if curH <= 0 then curH := 600;
  frameCount := 0;
  startMs := web.NowMs;
  web.OnTick(Tick);
end.
