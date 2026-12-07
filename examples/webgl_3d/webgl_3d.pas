library webgl_3d;

// Instanced 3D cubes with perspective camera, directional lighting, backface
// culling, depth buffer, SVG data URL mipmapped texture, and column major
// GLMATH transforms batched into one TGLCmdBuf.Flush per frame.

uses WEB, WEBGL, GLMATH;

const
  GRID_DIM        = 3;
  CUBE_COUNT      = GRID_DIM * GRID_DIM * GRID_DIM;
  FLOATS_PER_INST = 20;
  STYLE_CSS =
    '.gl_wrap{position:relative;width:100%;max-width:720px;min-height:240px;aspect-ratio:4/3;margin:0 auto;border:1px solid #1b2436;border-radius:8px;overflow:hidden;background:#0b1020}' +
    '#stage .gl_wrap canvas{width:100%;height:100%;display:block;outline:none}' +
    '.gl_hud{position:absolute;left:10px;top:10px;padding:4px 8px;border-radius:4px;background:rgba(10,14,23,0.78);color:#cdd7ea;font:12px monospace;pointer-events:none}';

var
  web: TWeb;
  gl: TGLContext;
  cmd: TGLCmdBuf;
  canvasH, wrapH, hudH: Integer;
  prog, vao, vbo, ebo, instVBO, texId: Integer;
  uViewProj, uTex, uLightDir: Integer;
  curW, curH, frameCount: Integer;
  hudInitialized: Boolean;
  startMs, fpsStart, lastFps: Double;
  lightDir, camTarget, camUp: TVec3;
  cubeVerts: array[0..191] of Single;
  cubeIndices: array[0..35] of Word;
  instanceData: array[0..CUBE_COUNT * FLOATS_PER_INST - 1] of Single;

function VertShaderSrc: string;
begin
  VertShaderSrc :=
    '#version 300 es'#10 +
    'layout(location = 0) in vec3 aPos;'#10 +
    'layout(location = 1) in vec3 aNormal;'#10 +
    'layout(location = 2) in vec2 aUV;'#10 +
    'layout(location = 3) in vec4 aModel0;'#10 +
    'layout(location = 4) in vec4 aModel1;'#10 +
    'layout(location = 5) in vec4 aModel2;'#10 +
    'layout(location = 6) in vec4 aModel3;'#10 +
    'layout(location = 7) in vec4 aColor;'#10 +
    'uniform mat4 uViewProj;'#10 +
    'out vec3 vNormal;'#10 +
    'out vec2 vUV;'#10 +
    'out vec4 vColor;'#10 +
    'void main() {'#10 +
    '  mat4 model = mat4(aModel0, aModel1, aModel2, aModel3);'#10 +
    '  vec4 worldPos = model * vec4(aPos, 1.0);'#10 +
    '  gl_Position = uViewProj * worldPos;'#10 +
    '  vNormal = mat3(model) * aNormal;'#10 +
    '  vUV = aUV;'#10 +
    '  vColor = aColor;'#10 +
    '}'#10;
end;

function FragShaderSrc: string;
begin
  FragShaderSrc :=
    '#version 300 es'#10 +
    'precision highp float;'#10 +
    'in vec3 vNormal;'#10 +
    'in vec2 vUV;'#10 +
    'in vec4 vColor;'#10 +
    'uniform sampler2D uTex;'#10 +
    'uniform vec3 uLightDir;'#10 +
    'out vec4 fragColor;'#10 +
    'void main() {'#10 +
    '  vec3 n = normalize(vNormal);'#10 +
    '  float diff = max(dot(n, normalize(uLightDir)), 0.0);'#10 +
    '  vec4 texel = texture(uTex, vUV);'#10 +
    '  vec3 lit = texel.rgb * vColor.rgb * (0.28 + 0.72 * diff);'#10 +
    '  fragColor = vec4(lit, texel.a * vColor.a);'#10 +
    '}'#10;
end;

function CheckerSVGDataURL: string;
begin
  CheckerSVGDataURL :=
    'data:image/svg+xml;utf8,' +
    '<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">' +
    '<rect width="128" height="128" fill="%23f1f5f9"/>' +
    '<rect width="64" height="64" fill="%233b82f6"/>' +
    '<rect x="64" y="64" width="64" height="64" fill="%233b82f6"/>' +
    '<rect x="8" y="8" width="48" height="48" fill="none" stroke="%23bfdbfe" stroke-width="4"/>' +
    '<rect x="72" y="72" width="48" height="48" fill="none" stroke="%23bfdbfe" stroke-width="4"/>' +
    '</svg>';
end;

procedure SetVert(idx: Integer; px, py, pz, nx, ny, nz, u, v: Single);
var
  k: Integer;
begin
  k := idx * 8;
  cubeVerts[k + 0] := px; cubeVerts[k + 1] := py; cubeVerts[k + 2] := pz;
  cubeVerts[k + 3] := nx; cubeVerts[k + 4] := ny; cubeVerts[k + 5] := nz;
  cubeVerts[k + 6] := u;  cubeVerts[k + 7] := v;
end;

procedure InitCubeGeometry;
var
  face, base, ii: Integer;
begin
  // Front (+Z)
  SetVert(0,  -0.5, -0.5,  0.5,  0.0,  0.0,  1.0,  0.0, 0.0);
  SetVert(1,   0.5, -0.5,  0.5,  0.0,  0.0,  1.0,  1.0, 0.0);
  SetVert(2,   0.5,  0.5,  0.5,  0.0,  0.0,  1.0,  1.0, 1.0);
  SetVert(3,  -0.5,  0.5,  0.5,  0.0,  0.0,  1.0,  0.0, 1.0);
  // Back (-Z)
  SetVert(4,   0.5, -0.5, -0.5,  0.0,  0.0, -1.0,  0.0, 0.0);
  SetVert(5,  -0.5, -0.5, -0.5,  0.0,  0.0, -1.0,  1.0, 0.0);
  SetVert(6,  -0.5,  0.5, -0.5,  0.0,  0.0, -1.0,  1.0, 1.0);
  SetVert(7,   0.5,  0.5, -0.5,  0.0,  0.0, -1.0,  0.0, 1.0);
  // Right (+X)
  SetVert(8,   0.5, -0.5,  0.5,  1.0,  0.0,  0.0,  0.0, 0.0);
  SetVert(9,   0.5, -0.5, -0.5,  1.0,  0.0,  0.0,  1.0, 0.0);
  SetVert(10,  0.5,  0.5, -0.5,  1.0,  0.0,  0.0,  1.0, 1.0);
  SetVert(11,  0.5,  0.5,  0.5,  1.0,  0.0,  0.0,  0.0, 1.0);
  // Left (-X)
  SetVert(12, -0.5, -0.5, -0.5, -1.0,  0.0,  0.0,  0.0, 0.0);
  SetVert(13, -0.5, -0.5,  0.5, -1.0,  0.0,  0.0,  1.0, 0.0);
  SetVert(14, -0.5,  0.5,  0.5, -1.0,  0.0,  0.0,  1.0, 1.0);
  SetVert(15, -0.5,  0.5, -0.5, -1.0,  0.0,  0.0,  0.0, 1.0);
  // Top (+Y)
  SetVert(16, -0.5,  0.5,  0.5,  0.0,  1.0,  0.0,  0.0, 0.0);
  SetVert(17,  0.5,  0.5,  0.5,  0.0,  1.0,  0.0,  1.0, 0.0);
  SetVert(18,  0.5,  0.5, -0.5,  0.0,  1.0,  0.0,  1.0, 1.0);
  SetVert(19, -0.5,  0.5, -0.5,  0.0,  1.0,  0.0,  0.0, 1.0);
  // Bottom (-Y)
  SetVert(20, -0.5, -0.5, -0.5,  0.0, -1.0,  0.0,  0.0, 0.0);
  SetVert(21,  0.5, -0.5, -0.5,  0.0, -1.0,  0.0,  1.0, 0.0);
  SetVert(22,  0.5, -0.5,  0.5,  0.0, -1.0,  0.0,  1.0, 1.0);
  SetVert(23, -0.5, -0.5,  0.5,  0.0, -1.0,  0.0,  0.0, 1.0);

  for face := 0 to 5 do
  begin
    base := face * 4;
    ii := face * 6;
    cubeIndices[ii + 0] := Word(base);
    cubeIndices[ii + 1] := Word(base + 1);
    cubeIndices[ii + 2] := Word(base + 2);
    cubeIndices[ii + 3] := Word(base);
    cubeIndices[ii + 4] := Word(base + 2);
    cubeIndices[ii + 5] := Word(base + 3);
  end;
end;

procedure Tick(id: Integer);
var
  nw, nh, gx, gy, gz, idx, base, m: Integer;
  t, aspect, px, py, pz, phase: Single;
  nowMs: Double;
  proj, view, viewProj, model: TMat4;
  camPos: TVec3;
  fpsText, cubeStr: string;
begin
  if id < 0 then Exit;
  if web.CanvasResizeToDisplaySize(canvasH, nw, nh) then
  begin
    if nw > 0 then curW := nw;
    if nh > 0 then curH := nh;
  end;
  if (curW <= 0) or (curH <= 0) then Exit;

  nowMs := web.NowMs;
  t := Single((nowMs - startMs) * 0.001);
  frameCount := frameCount + 1;
  if (not hudInitialized) or (nowMs - fpsStart >= 500.0) then
  begin
    if hudInitialized then
    begin
      lastFps := Double(frameCount) * 1000.0 / (nowMs - fpsStart);
      fpsStart := nowMs;
      frameCount := 0;
    end
    else
      hudInitialized := True;
    Str(lastFps:0:1, fpsText);
    Str(CUBE_COUNT, cubeStr);
    web.SetInnerText(hudH,
      'WebGL2 3D Instanced Cubes: ' + cubeStr + ' cubes | ' + fpsText + ' FPS');
  end;

  if curH > 1 then aspect := Single(curW) / Single(curH) else aspect := Single(curW);
  proj := Mat4Perspective(DegToRad(48.0), aspect, 0.1, 100.0);
  camPos := Vec3(
    Single(Sin(Double(t) * 0.35)) * 7.2,
    2.6 + Single(Sin(Double(t) * 0.5)) * 0.9,
    Single(Cos(Double(t) * 0.35)) * 7.2
  );
  view := Mat4LookAt(camPos, camTarget, camUp);
  viewProj := Mat4Mul(proj, view);

  idx := 0;
  for gx := 0 to GRID_DIM - 1 do
    for gy := 0 to GRID_DIM - 1 do
      for gz := 0 to GRID_DIM - 1 do
      begin
        px := Single(gx - 1) * 1.65;
        py := Single(gy - 1) * 1.65;
        pz := Single(gz - 1) * 1.65;
        phase := Single(gx * 3 + gy * 5 + gz * 7) * 0.25;

        model := Mat4Mul(
          Mat4Mul(
            Mat4Mul(Mat4Translate(px, py, pz), Mat4RotateY(t * 0.9 + phase)),
            Mat4RotateX(t * 0.6 + phase * 0.5)
          ),
          Mat4Scale(0.85, 0.85, 0.85)
        );

        base := idx * FLOATS_PER_INST;
        for m := 0 to 15 do instanceData[base + m] := model[m];
        instanceData[base + 16] := 0.45 + 0.25 * Single(gx);
        instanceData[base + 17] := 0.50 + 0.22 * Single(gy);
        instanceData[base + 18] := 0.55 + 0.20 * Single(gz);
        instanceData[base + 19] := 1.0;
        idx := idx + 1;
      end;

  cmd.Reset;
  cmd.Viewport(0, 0, curW, curH);
  cmd.ClearColor(0.043, 0.063, 0.125, 1.0);
  cmd.Clear(GL_COLOR_BUFFER_BIT or GL_DEPTH_BUFFER_BIT);

  cmd.UseProgram(prog);
  cmd.UniformMatrix4fv(uViewProj, False, @viewProj[0]);
  cmd.Uniform3f(uLightDir, lightDir.X, lightDir.Y, lightDir.Z);

  cmd.ActiveTexture(GL_TEXTURE0);
  cmd.BindTexture(GL_TEXTURE_2D, texId);
  cmd.Uniform1i(uTex, 0);

  cmd.BindVertexArray(vao);
  cmd.BindBuffer(GL_ARRAY_BUFFER, instVBO);
  cmd.BufferSubDataFloats(GL_ARRAY_BUFFER, 0, @instanceData[0], CUBE_COUNT * FLOATS_PER_INST);
  cmd.DrawElementsInstanced(GL_TRIANGLES, 36, GL_UNSIGNED_SHORT, 0, CUBE_COUNT);
  cmd.Flush(gl);
end;

var
  stageH, col: Integer;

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
  web.SetInnerText(hudH, 'Initializing WebGL2 3D scene...');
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

  texId := gl.LoadImageTexture(CheckerSVGDataURL, GL_TEX_DEFAULT, -1);

  vao := gl.AllocVertexArray;
  vbo := gl.AllocBuffer;
  ebo := gl.AllocBuffer;
  instVBO := gl.AllocBuffer;
  uViewProj := gl.AllocUniform;
  uTex := gl.AllocUniform;
  uLightDir := gl.AllocUniform;
  InitCubeGeometry;

  cmd.CreateVertexArray(vao);
  cmd.BindVertexArray(vao);

  cmd.CreateBuffer(vbo);
  cmd.BindBuffer(GL_ARRAY_BUFFER, vbo);
  cmd.BufferDataFloats(GL_ARRAY_BUFFER, @cubeVerts[0], 192, GL_STATIC_DRAW);

  cmd.EnableVertexAttribArray(0);
  cmd.VertexAttribPointer(0, 3, GL_FLOAT, False, 32, 0);
  cmd.EnableVertexAttribArray(1);
  cmd.VertexAttribPointer(1, 3, GL_FLOAT, False, 32, 12);
  cmd.EnableVertexAttribArray(2);
  cmd.VertexAttribPointer(2, 2, GL_FLOAT, False, 32, 24);

  cmd.CreateBuffer(ebo);
  cmd.BindBuffer(GL_ELEMENT_ARRAY_BUFFER, ebo);
  cmd.BufferDataU16(GL_ELEMENT_ARRAY_BUFFER, @cubeIndices[0], 36, GL_STATIC_DRAW);

  cmd.CreateBuffer(instVBO);
  cmd.BindBuffer(GL_ARRAY_BUFFER, instVBO);
  cmd.BufferDataAlloc(GL_ARRAY_BUFFER, CUBE_COUNT * FLOATS_PER_INST * 4, GL_DYNAMIC_DRAW);

  for col := 0 to 3 do
  begin
    cmd.EnableVertexAttribArray(3 + col);
    cmd.VertexAttribPointer(3 + col, 4, GL_FLOAT, False, FLOATS_PER_INST * 4, col * 16);
    cmd.VertexAttribDivisor(3 + col, 1);
  end;
  cmd.EnableVertexAttribArray(7);
  cmd.VertexAttribPointer(7, 4, GL_FLOAT, False, FLOATS_PER_INST * 4, 64);
  cmd.VertexAttribDivisor(7, 1);

  cmd.CacheUniformLocation(uViewProj, prog, 'uViewProj');
  cmd.CacheUniformLocation(uTex, prog, 'uTex');
  cmd.CacheUniformLocation(uLightDir, prog, 'uLightDir');
  cmd.Enable(GL_DEPTH_TEST);
  cmd.Enable(GL_CULL_FACE);
  cmd.CullFace(GL_BACK);
  cmd.Flush(gl);

  web.CanvasResizeToDisplaySize(canvasH, curW, curH);
  if curW <= 0 then curW := 800;
  if curH <= 0 then curH := 600;

  lightDir := Vec3Normalize(Vec3(0.55, 0.85, 0.65));
  camTarget := Vec3(0.0, 0.0, 0.0);
  camUp := Vec3(0.0, 1.0, 0.0);
  startMs := web.NowMs;
  fpsStart := startMs;
  lastFps := 0.0;
  frameCount := 0;
  hudInitialized := False;
  web.OnTick(Tick);
end.
