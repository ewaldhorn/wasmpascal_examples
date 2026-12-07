library webgl_basic;

// A minimal WebGL2 demo for WasmPascal: the classic rotating RGB
// vertex colored triangle. Clear, bind, uniform, and draw travel to
// JavaScript as one command buffer via TGLCmdBuf.Flush per frame.

uses WEB, WEBGL;

const
  STYLE_CSS =
    '.gl_wrap{position:relative;width:100%;max-width:720px;min-height:240px;aspect-ratio:4/3;margin:0 auto;border:1px solid #1b2436;border-radius:8px;overflow:hidden;background:#0d1017}' +
    '#stage .gl_wrap canvas{width:100%;height:100%;display:block;outline:none}' +
    '.gl_hud{position:absolute;left:10px;top:10px;padding:4px 8px;border-radius:4px;background:rgba(10,14,23,0.78);color:#cdd7ea;font:12px monospace;pointer-events:none}';

var
  web: TWeb;
  gl: TGLContext;
  cmd: TGLCmdBuf;
  canvasH, wrapH, hudH: Integer;
  prog, vao, vbo, uAngle: Integer;
  curW, curH: Integer;
  startMs: Double;
  vertices: array[0..14] of Single;

function VertShaderSrc: string;
begin
  VertShaderSrc :=
    '#version 300 es'#10 +
    'layout(location = 0) in vec2 aPos;'#10 +
    'layout(location = 1) in vec3 aColor;'#10 +
    'uniform float uAngle;'#10 +
    'out vec3 vColor;'#10 +
    'void main() {'#10 +
    '  float c = cos(uAngle);'#10 +
    '  float s = sin(uAngle);'#10 +
    '  vec2 p = vec2(aPos.x * c - aPos.y * s, aPos.x * s + aPos.y * c);'#10 +
    '  gl_Position = vec4(p, 0.0, 1.0);'#10 +
    '  vColor = aColor;'#10 +
    '}'#10;
end;

function FragShaderSrc: string;
begin
  FragShaderSrc :=
    '#version 300 es'#10 +
    'precision highp float;'#10 +
    'in vec3 vColor;'#10 +
    'out vec4 outColor;'#10 +
    'void main() {'#10 +
    '  outColor = vec4(vColor, 1.0);'#10 +
    '}'#10;
end;

procedure InitVertices;
begin
  // Top vertex (red)
  vertices[0] := 0.0;   vertices[1] := 0.65;
  vertices[2] := 1.0;   vertices[3] := 0.0;   vertices[4] := 0.0;
  // Bottom left vertex (green)
  vertices[5] := -0.65; vertices[6] := -0.45;
  vertices[7] := 0.0;   vertices[8] := 1.0;   vertices[9] := 0.0;
  // Bottom right vertex (blue)
  vertices[10] := 0.65; vertices[11] := -0.45;
  vertices[12] := 0.0;  vertices[13] := 0.0;  vertices[14] := 1.0;
end;

procedure Tick(id: Integer);
var
  nw, nh: Integer;
  angle: Single;
begin
  if id < 0 then Exit;
  if web.CanvasResizeToDisplaySize(canvasH, nw, nh) then
  begin
    if nw > 0 then curW := nw;
    if nh > 0 then curH := nh;
  end;
  if (curW <= 0) or (curH <= 0) then Exit;

  angle := (web.NowMs - startMs) * 0.001;

  cmd.Reset;
  cmd.Viewport(0, 0, curW, curH);
  cmd.ClearColor(0.05, 0.06, 0.09, 1.0);
  cmd.Clear(GL_COLOR_BUFFER_BIT);
  cmd.UseProgram(prog);
  cmd.BindVertexArray(vao);
  cmd.Uniform1f(uAngle, angle);
  cmd.DrawArrays(GL_TRIANGLES, 0, 3);
  cmd.Flush(gl);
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

  curW := 640;
  curH := 480;
  canvasH := web.CanvasCreate(wrapH, curW, curH);
  hudH := web.CreateElement('div');
  web.SetClassName(hudH, 'gl_hud');
  web.SetInnerText(hudH, 'WebGL2 Rotating Triangle (1 batched flush/frame)');
  web.AppendChild(wrapH, hudH);

  gl := TGLContext.Create(canvasH, GL_OPT_DEFAULT);
  if not gl.IsValid then
  begin
    web.SetInnerText(hudH, 'WebGL2 is not available in this browser.');
    Exit;
  end;

  cmd := TGLCmdBuf.Create(4096);
  prog := gl.CompileProgram(VertShaderSrc, FragShaderSrc);
  if prog = 0 then
  begin
    web.SetInnerText(hudH, 'Shader error: ' + gl.LastError);
    web.Log(gl.LastError);
    Exit;
  end;

  vao := gl.AllocVertexArray;
  vbo := gl.AllocBuffer;
  uAngle := gl.AllocUniform;
  InitVertices;

  cmd.CreateVertexArray(vao);
  cmd.BindVertexArray(vao);
  cmd.CreateBuffer(vbo);
  cmd.BindBuffer(GL_ARRAY_BUFFER, vbo);
  cmd.BufferDataFloats(GL_ARRAY_BUFFER, @vertices[0], 15, GL_STATIC_DRAW);
  cmd.EnableVertexAttribArray(0);
  cmd.VertexAttribPointer(0, 2, GL_FLOAT, False, 5 * 4, 0);
  cmd.EnableVertexAttribArray(1);
  cmd.VertexAttribPointer(1, 3, GL_FLOAT, False, 5 * 4, 2 * 4);
  cmd.CacheUniformLocation(uAngle, prog, 'uAngle');
  cmd.Flush(gl);

  web.CanvasResizeToDisplaySize(canvasH, curW, curH);
  if curW <= 0 then curW := 640;
  if curH <= 0 then curH := 480;
  startMs := web.NowMs;
  web.OnTick(Tick);
end.
