library webgl_mouselook;

uses WEB, WEBGL, GLMATH;

const
  FLOOR_DIM       = 9;
  CUBE_COUNT      = 114;
  FLOATS_PER_INST = 20;
  LOOK_SENS       = 0.0028;
  PITCH_LIMIT     = 1.48;
  MAX_DELTA       = 250.0;
  TWO_PI          = 6.283185307179586;
  STYLE_CSS =
    '.gl_wrap{position:relative;width:100%;max-width:760px;min-height:260px;aspect-ratio:4/3;margin:0 auto;border:1px solid #1b2436;border-radius:8px;overflow:hidden;background:#0a1020}' +
    '#stage .gl_wrap canvas{width:100%;height:100%;display:block;outline:none;cursor:crosshair}' +
    '.gl_hud{position:absolute;left:10px;top:10px;padding:5px 10px;border-radius:5px;background:rgba(10,14,23,0.82);color:#d7e2f5;font:12px monospace;pointer-events:none}' +
    '.gl_prompt{position:absolute;left:50%;bottom:12px;transform:translateX(-50%);padding:5px 12px;border-radius:999px;background:rgba(10,14,23,0.82);border:1px solid rgba(148,163,184,0.28);color:#e2e8f0;font:12px sans-serif;white-space:nowrap;pointer-events:none}' +
    '.gl_xhair{position:absolute;left:50%;top:50%;width:16px;height:16px;margin:-8px 0 0 -8px;pointer-events:none}' +
    '.gl_xhair_h{position:absolute;left:0;top:7px;width:16px;height:2px;background:rgba(248,250,252,0.85);border-radius:1px}' +
    '.gl_xhair_v{position:absolute;left:7px;top:0;width:2px;height:16px;background:rgba(248,250,252,0.85);border-radius:1px}';

var
  web: TWeb;
  gl: TGLContext;
  cmd: TGLCmdBuf;
  canvasH, wrapH, hudH, promptH: Integer;
  prog, vao, vbo, ebo, instVBO: Integer;
  uViewProj, uLightDir, uEyePos: Integer;
  curW, curH, frameCount, instCount: Integer;
  hudInitialized, hudDirty, isLocked, isDragging: Boolean;
  promptInitialized, lastPromptLocked: Boolean;
  startMs, fpsStart, lastFps: Double;
  yaw, pitch: Double;
  lightDir, eyePos, worldUp: TVec3;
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
    'out vec3 vWorldPos;'#10 +
    'void main() {'#10 +
    '  mat4 model = mat4(aModel0, aModel1, aModel2, aModel3);'#10 +
    '  vec4 worldPos = model * vec4(aPos, 1.0);'#10 +
    '  gl_Position = uViewProj * worldPos;'#10 +
    '  vWorldPos = worldPos.xyz;'#10 +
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
    'in vec3 vWorldPos;'#10 +
    'uniform vec3 uLightDir;'#10 +
    'uniform vec3 uEyePos;'#10 +
    'out vec4 fragColor;'#10 +
    'void main() {'#10 +
    '  vec3 n = normalize(vNormal);'#10 +
    '  vec3 l = normalize(uLightDir);'#10 +
    '  float diff = max(dot(n, l), 0.0);'#10 +
    '  float hemi = 0.5 + 0.5 * n.y;'#10 +
    '  vec3 ambient = mix(vec3(0.14, 0.16, 0.22), vec3(0.32, 0.40, 0.56), hemi);'#10 +
    '  vec2 edge = abs(vUV - vec2(0.5));'#10 +
    '  float bevel = smoothstep(0.43, 0.49, max(edge.x, edge.y));'#10 +
    '  vec3 albedo = mix(vColor.rgb, vColor.rgb * 0.72, bevel * 0.55);'#10 +
    '  vec3 lit = albedo * (ambient + vec3(0.85, 0.82, 0.76) * diff);'#10 +
    '  float dist = length(vWorldPos - uEyePos);'#10 +
    '  float fog = clamp((dist - 10.0) / 34.0, 0.0, 0.85);'#10 +
    '  vec3 sky = vec3(0.06, 0.10, 0.19);'#10 +
    '  fragColor = vec4(mix(lit, sky, fog), vColor.a);'#10 +
    '}'#10;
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
  // Back (negative Z)
  SetVert(4,   0.5, -0.5, -0.5,  0.0,  0.0, -1.0,  0.0, 0.0);
  SetVert(5,  -0.5, -0.5, -0.5,  0.0,  0.0, -1.0,  1.0, 0.0);
  SetVert(6,  -0.5,  0.5, -0.5,  0.0,  0.0, -1.0,  1.0, 1.0);
  SetVert(7,   0.5,  0.5, -0.5,  0.0,  0.0, -1.0,  0.0, 1.0);
  // Right (+X)
  SetVert(8,   0.5, -0.5,  0.5,  1.0,  0.0,  0.0,  0.0, 0.0);
  SetVert(9,   0.5, -0.5, -0.5,  1.0,  0.0,  0.0,  1.0, 0.0);
  SetVert(10,  0.5,  0.5, -0.5,  1.0,  0.0,  0.0,  1.0, 1.0);
  SetVert(11,  0.5,  0.5,  0.5,  1.0,  0.0,  0.0,  0.0, 1.0);
  // Left (negative X)
  SetVert(12, -0.5, -0.5, -0.5, -1.0,  0.0,  0.0,  0.0, 0.0);
  SetVert(13, -0.5, -0.5,  0.5, -1.0,  0.0,  0.0,  1.0, 0.0);
  SetVert(14, -0.5,  0.5,  0.5, -1.0,  0.0,  0.0,  1.0, 1.0);
  SetVert(15, -0.5,  0.5, -0.5, -1.0,  0.0,  0.0,  0.0, 1.0);
  // Top (+Y)
  SetVert(16, -0.5,  0.5,  0.5,  0.0,  1.0,  0.0,  0.0, 0.0);
  SetVert(17,  0.5,  0.5,  0.5,  0.0,  1.0,  0.0,  1.0, 0.0);
  SetVert(18,  0.5,  0.5, -0.5,  0.0,  1.0,  0.0,  1.0, 1.0);
  SetVert(19, -0.5,  0.5, -0.5,  0.0,  1.0,  0.0,  0.0, 1.0);
  // Bottom (negative Y)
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

procedure PushCube(var model: TMat4; cr, cg, cb: Single);
var
  base, m: Integer;
begin
  if instCount >= CUBE_COUNT then Exit;
  base := instCount * FLOATS_PER_INST;
  for m := 0 to 15 do instanceData[base + m] := model[m];
  instanceData[base + 16] := cr;
  instanceData[base + 17] := cg;
  instanceData[base + 18] := cb;
  instanceData[base + 19] := 1.0;
  instCount := instCount + 1;
end;

procedure PushBox(px, py, pz, sx, sy, sz, cr, cg, cb: Single);
var
  m: TMat4;
begin
  m := Mat4Mul(Mat4Translate(px, py, pz), Mat4Scale(sx, sy, sz));
  PushCube(m, cr, cg, cb);
end;

procedure PushSpinBox(px, py, pz, ry, rx, scaleVal, cr, cg, cb: Single);
var
  m: TMat4;
begin
  m := Mat4Mul(
    Mat4Mul(
      Mat4Mul(Mat4Translate(px, py, pz), Mat4RotateY(ry)),
      Mat4RotateX(rx)
    ),
    Mat4Scale(scaleVal, scaleVal, scaleVal)
  );
  PushCube(m, cr, cg, cb);
end;

procedure BuildScene(t: Single);
var
  gx, gz, i, cx, cz: Integer;
  ang, px, pz, shade: Single;
begin
  instCount := 0;

  // Floor
  for gx := 0 to FLOOR_DIM - 1 do
    for gz := 0 to FLOOR_DIM - 1 do
    begin
      px := Single(gx - 4) * 2.0;
      pz := Single(gz - 4) * 2.0;
      if ((gx + gz) mod 2) = 0 then
        PushBox(px, -0.06, pz, 1.94, 0.12, 1.94, 0.22, 0.30, 0.44)
      else
        PushBox(px, -0.06, pz, 1.94, 0.12, 1.94, 0.13, 0.18, 0.28);
    end;

  PushBox(0.0, 2.3, -7.5, 1.25, 4.6, 1.25, 0.92, 0.30, 0.32);
  PushSpinBox(0.0, 5.5, -7.5, t * 1.1, t * 0.7, 0.95, 1.00, 0.52, 0.46);

  PushBox(7.5, 2.3, 0.0, 1.25, 4.6, 1.25, 0.94, 0.68, 0.22);
  PushSpinBox(7.5, 5.5, 0.0, t * 1.1 + 1.5, t * 0.7, 0.95, 1.00, 0.85, 0.38);

  PushBox(0.0, 2.3, 7.5, 1.25, 4.6, 1.25, 0.56, 0.38, 0.94);
  PushSpinBox(0.0, 5.5, 7.5, t * 1.1 + 3.0, t * 0.7, 0.95, 0.78, 0.58, 1.00);

  PushBox(-7.5, 2.3, 0.0, 1.25, 4.6, 1.25, 0.18, 0.76, 0.86);
  PushSpinBox(-7.5, 5.5, 0.0, t * 1.1 + 4.5, t * 0.7, 0.95, 0.42, 0.94, 0.98);

  // Corners
  for cx := 0 to 1 do
    for cz := 0 to 1 do
    begin
      if cx = 0 then px := -6.4 else px := 6.4;
      if cz = 0 then pz := -6.4 else pz := 6.4;
      PushBox(px, 1.9, pz, 0.9, 3.8, 0.9, 0.42, 0.52, 0.68);
      PushBox(px, 4.05, pz, 1.3, 0.5, 1.3, 0.64, 0.76, 0.92);
    end;

  // Pedestals
  for cx := 0 to 1 do
    for cz := 0 to 1 do
    begin
      if cx = 0 then px := -3.4 else px := 3.4;
      if cz = 0 then pz := -3.4 else pz := 3.4;
      PushBox(px, 0.55, pz, 0.85, 1.1, 0.85, 0.28, 0.62, 0.58);
    end;

  // Sky
  for i := 0 to 11 do
  begin
    ang := Single(i) * 0.5235988 + t * 0.18;
    px := Single(Cos(Double(ang))) * 7.6;
    pz := Single(Sin(Double(ang))) * 7.6;
    shade := 0.55 + 0.40 * Single(Sin(Double(i) * 0.9));
    PushSpinBox(px, 7.9, pz, ang * 2.0, 0.65, 0.85, shade, 0.72, 1.00 - shade * 0.35);
  end;

  PushSpinBox(0.0, 10.6, 0.0, t * 0.9, t * 0.6, 1.35, 0.96, 0.86, 0.40);
end;

procedure UpdateHud;
var
  yawDeg, pitchDeg: Integer;
  lockStr, yawStr, pitchStr, fpsText: string;
begin
  yawDeg := Round(yaw * 57.2957795) mod 360;
  if yawDeg < 0 then yawDeg := yawDeg + 360;
  pitchDeg := Round(pitch * 57.2957795);
  Str(yawDeg, yawStr);
  Str(pitchDeg, pitchStr);
  Str(lastFps:0:1, fpsText);
  if isLocked then lockStr := 'Mouse Locked' else lockStr := 'Mouse Unlocked';
  if (not promptInitialized) or (lastPromptLocked <> isLocked) then
  begin
    promptInitialized := True;
    lastPromptLocked := isLocked;
    if isLocked then
      web.SetInnerText(promptH, 'Mouse locked: move mouse to turn and look up or down (Esc releases)')
    else
      web.SetInnerText(promptH, 'Click canvas to lock mouse and look around (Esc releases)');
  end;
  web.SetInnerText(hudH,
    lockStr + ' | Yaw ' + yawStr + ' deg | Pitch ' + pitchStr + ' deg | ' + fpsText + ' FPS');
  hudDirty := False;
end;

procedure OnCanvasDown(id: Integer);
begin
  if id < 0 then Exit;
  if web.EventButton <> 0 then Exit;
  if web.IsPointerLocked(canvasH) then Exit;
  isDragging := True;
  web.RequestPointerLock(canvasH);
end;

procedure OnDocUp(id: Integer);
begin
  if id < 0 then Exit;
  isDragging := False;
end;

procedure OnPointerLockChange(id: Integer);
begin
  if id < 0 then Exit;
  isLocked := web.IsPointerLocked(canvasH);
  if isLocked then isDragging := False;
  hudDirty := True;
end;

procedure OnMouseMove(id: Integer);
var
  lockedNow: Boolean;
  dx, dy: Double;
begin
  if id < 0 then Exit;
  lockedNow := web.IsPointerLocked(canvasH);
  if lockedNow <> isLocked then
  begin
    isLocked := lockedNow;
    hudDirty := True;
  end;
  if isLocked or isDragging then
  begin
    dx := web.EventMovementX;
    dy := web.EventMovementY;
    if dx > MAX_DELTA then dx := MAX_DELTA;
    if dx < -MAX_DELTA then dx := -MAX_DELTA;
    if dy > MAX_DELTA then dy := MAX_DELTA;
    if dy < -MAX_DELTA then dy := -MAX_DELTA;
    yaw := yaw + dx * LOOK_SENS;
    while yaw < 0.0 do yaw := yaw + TWO_PI;
    while yaw >= TWO_PI do yaw := yaw - TWO_PI;
    pitch := pitch - dy * LOOK_SENS;
    if pitch > PITCH_LIMIT then pitch := PITCH_LIMIT;
    if pitch < -PITCH_LIMIT then pitch := -PITCH_LIMIT;
    hudDirty := True;
  end;
end;

procedure Tick(id: Integer);
var
  nw, nh: Integer;
  t, aspect, cosP: Single;
  nowMs: Double;
  fwd, target: TVec3;
  proj, view, viewProj: TMat4;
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
  if (not hudInitialized) or (nowMs - fpsStart >= 500.0) or hudDirty then
  begin
    if nowMs - fpsStart >= 500.0 then
    begin
      lastFps := Double(frameCount) * 1000.0 / (nowMs - fpsStart);
      fpsStart := nowMs;
      frameCount := 0;
    end;
    hudInitialized := True;
    UpdateHud;
  end;

  if curH > 1 then aspect := Single(curW) / Single(curH) else aspect := Single(curW);
  proj := Mat4Perspective(DegToRad(62.0), aspect, 0.1, 80.0);

  cosP := Single(Cos(pitch));
  fwd := Vec3(cosP * Single(Sin(yaw)), Single(Sin(pitch)), -cosP * Single(Cos(yaw)));
  target := Vec3Add(eyePos, fwd);
  view := Mat4LookAt(eyePos, target, worldUp);
  viewProj := Mat4Mul(proj, view);

  BuildScene(t);

  cmd.Reset;
  cmd.Viewport(0, 0, curW, curH);
  cmd.ClearColor(0.06, 0.10, 0.19, 1.0);
  cmd.Clear(GL_COLOR_BUFFER_BIT or GL_DEPTH_BUFFER_BIT);

  cmd.UseProgram(prog);
  cmd.UniformMatrix4fv(uViewProj, False, @viewProj[0]);
  cmd.Uniform3f(uLightDir, lightDir.X, lightDir.Y, lightDir.Z);
  cmd.Uniform3f(uEyePos, eyePos.X, eyePos.Y, eyePos.Z);

  cmd.BindVertexArray(vao);
  cmd.BindBuffer(GL_ARRAY_BUFFER, instVBO);
  cmd.BufferSubDataFloats(GL_ARRAY_BUFFER, 0, @instanceData[0], instCount * FLOATS_PER_INST);
  cmd.DrawElementsInstanced(GL_TRIANGLES, 36, GL_UNSIGNED_SHORT, 0, instCount);
  cmd.Flush(gl);
end;

var
  stageH, xhairH, xhLineH, xvLineH, col: Integer;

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
  web.SetInnerText(hudH, 'Initializing WebGL2 mouselook...');
  web.AppendChild(wrapH, hudH);

  promptH := web.CreateElement('div');
  web.SetClassName(promptH, 'gl_prompt');
  web.SetInnerText(promptH, 'Click canvas to lock mouse and look around (Esc releases)');
  web.AppendChild(wrapH, promptH);

  xhairH := web.CreateElement('div');
  web.SetClassName(xhairH, 'gl_xhair');
  xhLineH := web.CreateElement('div');
  web.SetClassName(xhLineH, 'gl_xhair_h');
  xvLineH := web.CreateElement('div');
  web.SetClassName(xvLineH, 'gl_xhair_v');
  web.AppendChild(xhairH, xhLineH);
  web.AppendChild(xhairH, xvLineH);
  web.AppendChild(wrapH, xhairH);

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
  vbo := gl.AllocBuffer;
  ebo := gl.AllocBuffer;
  instVBO := gl.AllocBuffer;
  uViewProj := gl.AllocUniform;
  uLightDir := gl.AllocUniform;
  uEyePos := gl.AllocUniform;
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
  cmd.CacheUniformLocation(uLightDir, prog, 'uLightDir');
  cmd.CacheUniformLocation(uEyePos, prog, 'uEyePos');
  cmd.Enable(GL_DEPTH_TEST);
  cmd.Enable(GL_CULL_FACE);
  cmd.CullFace(GL_BACK);
  cmd.Flush(gl);

  web.CanvasResizeToDisplaySize(canvasH, curW, curH);
  if curW <= 0 then curW := 800;
  if curH <= 0 then curH := 600;

  yaw := 0.0;
  pitch := -0.06;
  isLocked := False;
  isDragging := False;
  promptInitialized := False;
  lastPromptLocked := False;
  hudDirty := True;

  lightDir := Vec3Normalize(Vec3(0.45, 0.90, 0.55));
  eyePos := Vec3(0.0, 1.75, 0.0);
  worldUp := Vec3(0.0, 1.0, 0.0);
  startMs := web.NowMs;
  fpsStart := startMs;
  lastFps := 0.0;
  frameCount := 0;
  hudInitialized := False;

  web.On(canvasH, 'mousedown', OnCanvasDown);
  web.On(web.Doc, 'mouseup', OnDocUp);
  web.On(web.WindowHandle, 'blur', OnDocUp);
  web.On(web.Doc, 'mousemove', OnMouseMove);
  web.On(web.Doc, 'pointerlockchange', OnPointerLockChange);
  web.OnTick(Tick);
end.
