library webgl_stencil;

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
  prog, vao, vbo, uAngle, uTime, uMode: Integer;
  curW, curH: Integer;
  startMs: Double;
  vertices: array[0..23] of Single;

function VertShaderSrc: string;
begin
  VertShaderSrc :=
    '#version 300 es'#10 +
    'layout(location = 0) in vec2 aPos;'#10 +
    'uniform float uAngle;'#10 +
    'uniform int uMode;'#10 +
    'out vec2 vPos;'#10 +
    'void main() {'#10 +
    '  vec2 p = aPos;'#10 +
    '  if (uMode == 0) {'#10 +
    '    float c = cos(uAngle);'#10 +
    '    float s = sin(uAngle);'#10 +
    '    p = vec2(aPos.x * c - aPos.y * s, aPos.x * s + aPos.y * c);'#10 +
    '  }'#10 +
    '  vPos = p;'#10 +
    '  gl_Position = vec4(p, 0.0, 1.0);'#10 +
    '}'#10;
end;

function FragShaderSrc: string;
begin
  FragShaderSrc :=
    '#version 300 es'#10 +
    'precision highp float;'#10 +
    'precision highp int;'#10 +
    'uniform float uTime;'#10 +
    'uniform int uMode;'#10 +
    'in vec2 vPos;'#10 +
    'out vec4 outColor;'#10 +
    'void main() {'#10 +
    '  if (uMode == 0) { outColor = vec4(1.0); }'#10 +
    '  else if (uMode == 1) {'#10 +
    '    float t = uTime;'#10 +
    '    vec3 col = vec3('#10 +
    '      0.5 + 0.5 * sin(t * 1.3 + vPos.x * 3.0),'#10 +
    '      0.5 + 0.5 * sin(t * 1.7 + vPos.y * 3.0),'#10 +
    '      0.5 + 0.5 * sin(t * 1.1 + (vPos.x + vPos.y) * 2.0));'#10 +
    '    outColor = vec4(col, 1.0);'#10 +
    '  } else {'#10 +
    '    float pulse = 0.55 + 0.45 * sin(uTime * 4.0);'#10 +
    '    outColor = vec4(pulse, 0.95 * pulse, 0.75 * pulse, 1.0);'#10 +
    '  }'#10 +
    '}'#10;
end;

procedure InitVertices;
begin
  // Triangle A (verts 0..2)
  vertices[0] := 0.0;   vertices[1] := 0.75;
  vertices[2] := -0.75; vertices[3] := -0.55;
  vertices[4] := 0.75;  vertices[5] := -0.55;
  // Triangle B (verts 3..5)
  vertices[6] := 0.0;   vertices[7] := -0.75;
  vertices[8] := 0.75;  vertices[9] := 0.55;
  vertices[10] := -0.75; vertices[11] := 0.55;
  // Triangle C (verts 6..8)
  vertices[12] := 0.62; vertices[13] := 0.10;
  vertices[14] := 0.74; vertices[15] := -0.06;
  vertices[16] := 0.52; vertices[17] := -0.08;
  // Fullscreen triangle (verts 9..11)
  vertices[18] := -1.0; vertices[19] := -1.0;
  vertices[20] := 3.0;  vertices[21] := -1.0;
  vertices[22] := -1.0; vertices[23] := 3.0;
end;

procedure Tick(id: Integer);
var
  nw, nh: Integer;
  t: Single;
begin
  if id < 0 then Exit;
  if web.CanvasResizeToDisplaySize(canvasH, nw, nh) then
  begin
    if nw > 0 then curW := nw;
    if nh > 0 then curH := nh;
  end;
  if (curW <= 0) or (curH <= 0) then Exit;

  t := (web.NowMs - startMs) * 0.001;

  cmd.Reset;
  cmd.Viewport(0, 0, curW, curH);
  cmd.ClearColor(0.04, 0.05, 0.08, 1.0);
  cmd.StencilMask($FF);
  cmd.ClearStencil(0);
  cmd.Clear(GL_COLOR_BUFFER_BIT or GL_STENCIL_BUFFER_BIT);
  cmd.UseProgram(prog);
  cmd.BindVertexArray(vao);
  cmd.Enable(GL_STENCIL_TEST);

  cmd.Uniform1i(uMode, 0);
  cmd.ColorMask(False, False, False, False);

  cmd.StencilFuncSeparate(GL_FRONT, GL_ALWAYS, 1, $FF);
  cmd.StencilFuncSeparate(GL_BACK, GL_ALWAYS, 1, $FF);
  cmd.StencilOpSeparate(GL_FRONT, GL_KEEP, GL_KEEP, GL_REPLACE);
  cmd.StencilOpSeparate(GL_BACK, GL_KEEP, GL_KEEP, GL_REPLACE);
  cmd.StencilMaskSeparate(GL_FRONT_AND_BACK, $FF);
  cmd.Uniform1f(uAngle, t);
  cmd.DrawArrays(GL_TRIANGLES, 0, 3);

  cmd.StencilFunc(GL_ALWAYS, 0, $FF);
  cmd.StencilOp(GL_KEEP, GL_KEEP, GL_INCR_WRAP);
  cmd.StencilMask($FF);
  cmd.Uniform1f(uAngle, -t * 0.7 + 1.0);
  cmd.DrawArrays(GL_TRIANGLES, 3, 3);

  cmd.StencilFunc(GL_NOTEQUAL, 0, $FF);
  cmd.StencilOp(GL_KEEP, GL_KEEP, GL_DECR_WRAP);
  cmd.Uniform1f(uAngle, t * 1.9);
  cmd.DrawArrays(GL_TRIANGLES, 6, 3);

  cmd.ColorMask(True, True, True, True);
  cmd.Uniform1f(uTime, t);
  cmd.Uniform1i(uMode, 1);
  cmd.StencilFunc(GL_NOTEQUAL, 0, $FF);
  cmd.StencilOp(GL_KEEP, GL_KEEP, GL_KEEP);
  cmd.StencilMask($00);
  cmd.DrawArrays(GL_TRIANGLES, 9, 3);
  cmd.Uniform1i(uMode, 2);
  cmd.StencilFunc(GL_EQUAL, 2, $FF);
  cmd.DrawArrays(GL_TRIANGLES, 9, 3);

  cmd.StencilMask($FF);
  cmd.Disable(GL_STENCIL_TEST);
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
  web.SetInnerText(hudH, 'WebGL2 Stencil: REPLACE + INCR_WRAP/DECR_WRAP mask, NOTEQUAL reveal');
  web.AppendChild(wrapH, hudH);

  gl := TGLContext.Create(canvasH, GL_OPT_DEFAULT or GL_OPT_STENCIL);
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
  uTime := gl.AllocUniform;
  uMode := gl.AllocUniform;
  InitVertices;

  cmd.CreateVertexArray(vao);
  cmd.BindVertexArray(vao);
  cmd.CreateBuffer(vbo);
  cmd.BindBuffer(GL_ARRAY_BUFFER, vbo);
  cmd.BufferDataFloats(GL_ARRAY_BUFFER, @vertices[0], 24, GL_STATIC_DRAW);
  cmd.EnableVertexAttribArray(0);
  cmd.VertexAttribPointer(0, 2, GL_FLOAT, False, 2 * 4, 0);
  cmd.CacheUniformLocation(uAngle, prog, 'uAngle');
  cmd.CacheUniformLocation(uTime, prog, 'uTime');
  cmd.CacheUniformLocation(uMode, prog, 'uMode');
  cmd.Flush(gl);

  web.CanvasResizeToDisplaySize(canvasH, curW, curH);
  if curW <= 0 then curW := 640;
  if curH <= 0 then curH := 480;
  startMs := web.NowMs;
  web.OnTick(Tick);
end.
