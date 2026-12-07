library webgl_cards;

// Batched SDF UI cards, directional drop shadows, Canvas2D native glyph atlas,
// and per instance scroll viewport clipping, rendered in one instanced
// DrawElementsInstanced call and one TGLCmdBuf.Flush per frame.

uses WEB, WEBGL;

const
  MAX_QUADS    = 256;
  QUAD_FLOATS  = 24;
  ATLAS_SIZE   = 2048;
  MAX_ATLAS    = 96;
  NUM_ROWS     = 24;
  MODE_SOLID   = 0.0;
  MODE_TEXT    = 1.0;
  MODE_SHADOW  = 3.0;
  STYLE_CSS =
    '.gl_wrap{position:relative;width:100%;max-width:720px;min-height:320px;aspect-ratio:4/3;margin:0 auto;border:1px solid #1b2436;border-radius:8px;overflow:hidden;background:#0a0d17}' +
    '#stage .gl_wrap canvas{width:100%;height:100%;display:block;outline:none}' +
    '.gl_hud{position:absolute;left:10px;top:10px;padding:4px 8px;border-radius:4px;background:rgba(10,14,23,0.78);color:#cdd7ea;font:12px monospace;pointer-events:none}';

type
  TCol4 = record
    R, G, B, A: Single;
  end;

var
  web: TWeb;
  gl: TGLContext;
  cmd: TGLCmdBuf;
  canvasH, wrapH, hudH: Integer;
  prog, vao, quadVBO, quadEBO, instVBO, atlasTex: Integer;
  uRes, uAtlas: Integer;
  curW, curH, frameCount: Integer;
  startMs: Double;

  // Offscreen Canvas2D glyph atlas + CanvasCmdFlush staging buffer
  atlasCv, atlasCtx, atlasSrc: Integer;
  atlasDirty, atlasFull: Boolean;
  lastDpr: Double;
  penX, penY, rowH, atlasCount: Integer;
  atlasKeys: array[0..MAX_ATLAS - 1] of string;
  atlasPxW, atlasPxH: array[0..MAX_ATLAS - 1] of Single;
  atlasU0, atlasV0, atlasU1, atlasV1: array[0..MAX_ATLAS - 1] of Single;
  c2dBuf: array[0..2047] of Byte;
  c2dLen: Integer;

  // Instanced SDF quad staging buffer
  unitVerts: array[0..7] of Single;
  indices: array[0..5] of Word;
  quadCount: Integer;
  quadData: array[0..MAX_QUADS * QUAD_FLOATS - 1] of Single;
  clipX, clipY, clipW, clipH: Single;

  // Palette and labels
  colPanelBg, colPanelBorder, colCardBg, colRowEven, colRowOdd: TCol4;
  colTextPrimary, colTextMuted, colShadow, colClear: TCol4;
  accents: array[0..3] of TCol4;
  cardTitles: array[0..3] of string;
  cardSubs: array[0..3] of string;
  rowLabels: array[0..NUM_ROWS - 1] of string;

function VertShaderSrc: string;
begin
  VertShaderSrc :=
    '#version 300 es'#10 +
    'layout(location = 0) in vec2 aUnitPos;'#10 +
    'layout(location = 1) in vec4 aBounds;'#10 +
    'layout(location = 2) in vec4 aBgColor;'#10 +
    'layout(location = 3) in vec4 aBorderColor;'#10 +
    'layout(location = 4) in vec4 aStyle;'#10 +
    'layout(location = 5) in vec4 aUV;'#10 +
    'layout(location = 6) in vec4 aClip;'#10 +
    'uniform vec2 uResolution;'#10 +
    'flat out vec4 vBounds;'#10 +
    'flat out vec4 vBgColor;'#10 +
    'flat out vec4 vBorderColor;'#10 +
    'flat out vec4 vStyle;'#10 +
    'out vec2 vUV;'#10 +
    'flat out vec4 vClip;'#10 +
    'out vec2 vPixelPos;'#10 +
    'void main() {'#10 +
    '  float mode = aStyle.w;'#10 +
    '  float pad = (mode < 0.5 || (mode >= 2.5 && mode < 3.5)) ? max(1.0, aStyle.z * 2.0) : 0.0;'#10 +
    '  vec2 localPos = aUnitPos * (aBounds.zw + vec2(pad * 2.0));'#10 +
    '  vec2 center = aBounds.xy + aBounds.zw * 0.5;'#10 +
    '  vPixelPos = center + localPos;'#10 +
    '  vec2 ndc = (vPixelPos / uResolution) * 2.0 - 1.0;'#10 +
    '  ndc.y = -ndc.y;'#10 +
    '  gl_Position = vec4(ndc, 0.0, 1.0);'#10 +
    '  vBounds = aBounds;'#10 +
    '  vBgColor = aBgColor;'#10 +
    '  vBorderColor = aBorderColor;'#10 +
    '  vStyle = aStyle;'#10 +
    '  vUV = mix(aUV.xy, aUV.zw, aUnitPos + vec2(0.5));'#10 +
    '  vClip = aClip;'#10 +
    '}'#10;
end;

function FragShaderSrc: string;
begin
  FragShaderSrc :=
    '#version 300 es'#10 +
    'precision highp float;'#10 +
    'uniform sampler2D uAtlas;'#10 +
    'flat in vec4 vBounds;'#10 +
    'flat in vec4 vBgColor;'#10 +
    'flat in vec4 vBorderColor;'#10 +
    'flat in vec4 vStyle;'#10 +
    'in vec2 vUV;'#10 +
    'flat in vec4 vClip;'#10 +
    'in vec2 vPixelPos;'#10 +
    'out vec4 fragColor;'#10 +
    'float roundedBoxSDF(vec2 p, vec2 halfSize, float radius) {'#10 +
    '  float r = clamp(radius, 0.0, min(halfSize.x, halfSize.y));'#10 +
    '  vec2 q = abs(p) - (halfSize - vec2(r));'#10 +
    '  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;'#10 +
    '}'#10 +
    'void main() {'#10 +
    '  if (vPixelPos.x < vClip.x || vPixelPos.y < vClip.y || vPixelPos.x >= vClip.x + vClip.z || vPixelPos.y >= vClip.y + vClip.w) discard;'#10 +
    '  float mode = vStyle.w;'#10 +
    '  if (mode > 0.5 && mode < 1.5) {'#10 +
    '    float mask = texture(uAtlas, vUV).a;'#10 +
    '    float a = vBgColor.a * mask;'#10 +
    '    if (a <= 0.001) discard;'#10 +
    '    fragColor = vec4(vBgColor.rgb, a);'#10 +
    '    return;'#10 +
    '  }'#10 +
    '  vec2 halfSize = vBounds.zw * 0.5;'#10 +
    '  vec2 localPos = vPixelPos - (vBounds.xy + halfSize);'#10 +
    '  float dist = roundedBoxSDF(localPos, halfSize, vStyle.y);'#10 +
    '  if (mode >= 2.5) {'#10 +
    '    float blur = max(vStyle.z, 1.0);'#10 +
    '    float a = (1.0 - smoothstep(-blur, blur, dist)) * vBgColor.a;'#10 +
    '    if (a <= 0.001) discard;'#10 +
    '    fragColor = vec4(vBgColor.rgb, a);'#10 +
    '    return;'#10 +
    '  }'#10 +
    '  float bodyAlpha = 1.0 - smoothstep(-0.5, 0.5, dist);'#10 +
    '  vec4 fillCol = vBgColor;'#10 +
    '  if (vStyle.x > 0.0 && vBorderColor.a > 0.0) {'#10 +
    '    float innerDist = dist + vStyle.x;'#10 +
    '    float borderMix = smoothstep(-0.5, 0.5, innerDist);'#10 +
    '    float ba = vBorderColor.a * borderMix;'#10 +
    '    float compA = ba + vBgColor.a * (1.0 - ba);'#10 +
    '    vec3 compRGB = compA > 0.0001 ? (vBorderColor.rgb * ba + vBgColor.rgb * vBgColor.a * (1.0 - ba)) / compA : vec3(0.0);'#10 +
    '    fillCol = vec4(compRGB, compA);'#10 +
    '  }'#10 +
    '  vec4 outCol = vec4(fillCol.rgb, fillCol.a * bodyAlpha);'#10 +
    '  if (outCol.a <= 0.001) discard;'#10 +
    '  fragColor = outCol;'#10 +
    '}'#10;
end;

function IntStr(v: Integer): string;
var
  s: string;
begin
  Str(v, s);
  IntStr := s;
end;

function MakeCol(r, g, b, a: Byte): TCol4;
begin
  Result.R := Single(r) / 255.0;
  Result.G := Single(g) / 255.0;
  Result.B := Single(b) / 255.0;
  Result.A := Single(a) / 255.0;
end;

// Canvas2D command stream writers for offscreen glyph rasterization
procedure C2dU8(b: Byte);
begin
  if c2dLen < 2048 then
  begin
    c2dBuf[c2dLen] := b;
    c2dLen := c2dLen + 1;
  end;
end;

procedure C2dU16(v: Integer);
begin
  C2dU8(Byte(v and $FF));
  C2dU8(Byte((v shr 8) and $FF));
end;

procedure C2dF32(v: Single);
var
  bits: Cardinal;
begin
  bits := F32Bits(v);
  C2dU8(Byte(bits and $FF));
  C2dU8(Byte((bits shr 8) and $FF));
  C2dU8(Byte((bits shr 16) and $FF));
  C2dU8(Byte((bits shr 24) and $FF));
end;

procedure C2dStr(s: string);
var
  n, i: Integer;
begin
  n := Length(s);
  C2dU16(n);
  for i := 1 to n do C2dU8(Byte(s[i]));
end;

procedure ResetAtlasCanvas;
begin
  atlasCount := 0;
  atlasFull := False;
  penX := 2;
  penY := 2;
  rowH := 0;
  c2dLen := 0;
  C2dU8($12); C2dF32(0.0); C2dF32(0.0); C2dF32(Single(ATLAS_SIZE)); C2dF32(Single(ATLAS_SIZE));
  web.CanvasCmdFlush(atlasCtx, @c2dBuf[0], c2dLen);
  atlasDirty := True;
end;

function EnsureText(weightPrefix: string; pxBase: Integer; dpr: Double; txt: string; var outIdx: Integer): Boolean;
var
  pxScaled, i, cellW, cellH: Integer;
  fontStr, key: string;
  tw: Double;
begin
  EnsureText := False;
  pxScaled := Round(Double(pxBase) * dpr);
  if pxScaled < 8 then pxScaled := 8;
  fontStr := weightPrefix + IntStr(pxScaled) + 'px sans-serif';
  key := fontStr + '|' + txt;

  for i := 0 to atlasCount - 1 do
  begin
    if atlasKeys[i] = key then
    begin
      outIdx := i;
      EnsureText := True;
      Exit;
    end;
  end;

  if atlasCount >= MAX_ATLAS then
  begin
    atlasFull := True;
    Exit;
  end;

  tw := web.MeasureText(fontStr, txt);
  cellW := Trunc(tw) + 6;
  cellH := Round(Double(pxScaled) * 1.35) + 4;
  if cellW < 8 then cellW := 8;

  if penX + cellW + 2 > ATLAS_SIZE then
  begin
    penX := 2;
    penY := penY + rowH + 2;
    rowH := 0;
  end;
  if penY + cellH + 2 > ATLAS_SIZE then
  begin
    atlasFull := True;
    Exit;
  end;

  c2dLen := 0;
  C2dU8($04); C2dStr(fontStr);
  C2dU8($01); C2dStr('#ffffff');
  C2dU8($05); C2dStr('left');
  C2dU8($06); C2dStr('top');
  C2dU8($30); C2dStr(txt); C2dF32(Single(penX + 1)); C2dF32(Single(penY + 1));
  web.CanvasCmdFlush(atlasCtx, @c2dBuf[0], c2dLen);

  i := atlasCount;
  atlasKeys[i] := key;
  atlasPxW[i] := Single(cellW);
  atlasPxH[i] := Single(cellH);
  atlasU0[i] := Single(penX) / Single(ATLAS_SIZE);
  atlasV0[i] := Single(penY) / Single(ATLAS_SIZE);
  atlasU1[i] := Single(penX + cellW) / Single(ATLAS_SIZE);
  atlasV1[i] := Single(penY + cellH) / Single(ATLAS_SIZE);
  atlasCount := atlasCount + 1;

  penX := penX + cellW + 2;
  if cellH > rowH then rowH := cellH;
  atlasDirty := True;
  outIdx := i;
  EnsureText := True;
end;

procedure PushQuad(
  x, y, w, h: Single;
  bg, border: TCol4;
  borderW, radius, blur, mode: Single;
  u0, v0, u1, v1: Single
);
var
  base: Integer;
begin
  if quadCount >= MAX_QUADS then Exit;
  base := quadCount * QUAD_FLOATS;
  quadData[base +  0] := x;        quadData[base +  1] := y;
  quadData[base +  2] := w;        quadData[base +  3] := h;
  quadData[base +  4] := bg.R;     quadData[base +  5] := bg.G;
  quadData[base +  6] := bg.B;     quadData[base +  7] := bg.A;
  quadData[base +  8] := border.R; quadData[base +  9] := border.G;
  quadData[base + 10] := border.B; quadData[base + 11] := border.A;
  quadData[base + 12] := borderW;  quadData[base + 13] := radius;
  quadData[base + 14] := blur;     quadData[base + 15] := mode;
  quadData[base + 16] := u0;       quadData[base + 17] := v0;
  quadData[base + 18] := u1;       quadData[base + 19] := v1;
  quadData[base + 20] := clipX;    quadData[base + 21] := clipY;
  quadData[base + 22] := clipW;    quadData[base + 23] := clipH;
  quadCount := quadCount + 1;
end;

procedure AddShadow(x, y, w, h, radius, blur: Single);
begin
  PushQuad(x, y, w, h, colShadow, colClear, 0.0, radius, blur, MODE_SHADOW, 0.0, 0.0, 1.0, 1.0);
end;

procedure AddBox(x, y, w, h: Single; bg, border: TCol4; borderW, radius: Single);
begin
  PushQuad(x, y, w, h, bg, border, borderW, radius, 0.0, MODE_SOLID, 0.0, 0.0, 1.0, 1.0);
end;

procedure AddText(weightPrefix: string; pxBase: Integer; txt: string; x, y: Single; dpr: Double; col: TCol4);
var
  idx: Integer;
begin
  if EnsureText(weightPrefix, pxBase, dpr, txt, idx) then
    PushQuad(
      x, y, atlasPxW[idx], atlasPxH[idx],
      col, colClear, 0.0, 0.0, 0.0, MODE_TEXT,
      atlasU0[idx], atlasV0[idx], atlasU1[idx], atlasV1[idx]
    );
end;

procedure InitData;
var
  i: Integer;
begin
  unitVerts[0] := -0.5; unitVerts[1] := -0.5;
  unitVerts[2] :=  0.5; unitVerts[3] := -0.5;
  unitVerts[4] :=  0.5; unitVerts[5] :=  0.5;
  unitVerts[6] := -0.5; unitVerts[7] :=  0.5;
  indices[0] := 0; indices[1] := 1; indices[2] := 2;
  indices[3] := 0; indices[4] := 2; indices[5] := 3;

  colPanelBg := MakeCol(20, 26, 42, 255);
  colPanelBorder := MakeCol(51, 65, 85, 255);
  colCardBg := MakeCol(27, 35, 56, 255);
  colRowEven := MakeCol(24, 31, 50, 255);
  colRowOdd := MakeCol(30, 39, 61, 255);
  colTextPrimary.R := 0.95; colTextPrimary.G := 0.97; colTextPrimary.B := 1.0; colTextPrimary.A := 1.0;
  colTextMuted.R := 0.62; colTextMuted.G := 0.70; colTextMuted.B := 0.82; colTextMuted.A := 1.0;
  colShadow.R := 0.0; colShadow.G := 0.0; colShadow.B := 0.0; colShadow.A := 0.45;
  colClear.R := 0.0; colClear.G := 0.0; colClear.B := 0.0; colClear.A := 0.0;

  accents[0] := MakeCol(56, 189, 248, 255);
  accents[1] := MakeCol(168, 85, 247, 255);
  accents[2] := MakeCol(52, 211, 153, 255);
  accents[3] := MakeCol(251, 191, 36, 255);

  cardTitles[0] := 'SDF Quads';
  cardTitles[1] := 'Glyph Atlas';
  cardTitles[2] := 'Clip Stack';
  cardTitles[3] := 'Single Flush';

  cardSubs[0] := 'Rounded borders';
  cardSubs[1] := 'Canvas2D text atlas';
  cardSubs[2] := 'Scroll clipping';
  cardSubs[3] := '1 WASM to JS call';

  for i := 0 to NUM_ROWS - 1 do
    rowLabels[i] := 'Row ' + IntStr(i + 1) + ': Batched list item inside clipped viewport';
end;

procedure Tick(id: Integer);
var
  nw, nh, i, ops, bufBytes: Integer;
  dpr, t, totalH, scrollOff: Double;
  s, pad, usableW, headerH, headerY, cardsY, cardGap, cardW, cardH: Single;
  cx, pulse, lift, listY, listH, innerX, innerY, innerW, innerH: Single;
  rowH, rowGap, pitch, ry: Single;
  rowBg: TCol4;
begin
  if id < 0 then Exit;
  if web.CanvasResizeToDisplaySize(canvasH, nw, nh) then
  begin
    if nw > 0 then curW := nw;
    if nh > 0 then curH := nh;
  end;
  if (curW <= 0) or (curH <= 0) then Exit;

  dpr := web.DevicePixelRatio;
  if (lastDpr > 0.0) and (Abs(dpr - lastDpr) > 0.01) then ResetAtlasCanvas;
  lastDpr := dpr;
  if atlasFull then ResetAtlasCanvas;
  s := Single(dpr);
  t := (web.NowMs - startMs) * 0.001;

  quadCount := 0;
  clipX := 0.0;
  clipY := 0.0;
  clipW := Single(curW);
  clipH := Single(curH);

  pad := 20.0 * s;
  usableW := Single(curW) - pad * 2.0;
  if usableW < 200.0 * s then usableW := 200.0 * s;

  // Header card with directional shadow
  headerY := 44.0 * s;
  headerH := 68.0 * s;
  AddShadow(pad + 4.0 * s, headerY + 6.0 * s, usableW, headerH, 12.0 * s, 14.0 * s);
  AddBox(pad, headerY, usableW, headerH, colPanelBg, colPanelBorder, 1.5 * s, 12.0 * s);
  AddText('600 ', 18, 'WasmPascal WebGL2 Cards and Glyph Atlas', pad + 16.0 * s, headerY + 12.0 * s, dpr, colTextPrimary);
  AddText('', 12, 'Instanced signed distance field quads, Canvas2D glyph atlas, and clip rects', pad + 16.0 * s, headerY + 40.0 * s, dpr, colTextMuted);

  // Four animated feature cards
  cardsY := headerY + headerH + 16.0 * s;
  cardGap := 12.0 * s;
  cardW := (usableW - cardGap * 3.0) / 4.0;
  if cardW < 60.0 * s then cardW := 60.0 * s;
  cardH := 92.0 * s;

  for i := 0 to 3 do
  begin
    cx := pad + Single(i) * (cardW + cardGap);
    pulse := Single(0.5 + 0.5 * Sin(t * 2.2 + Double(i) * 0.9));
    lift := pulse * 4.0 * s;

    AddShadow(cx + 3.0 * s, cardsY - lift + 8.0 * s, cardW, cardH, 12.0 * s, (10.0 + pulse * 6.0) * s);
    AddBox(cx, cardsY - lift, cardW, cardH, colCardBg, accents[i], (1.5 + pulse) * s, 12.0 * s);
    AddBox(cx + 12.0 * s, cardsY - lift + 14.0 * s, 28.0 * s, 6.0 * s, accents[i], colClear, 0.0, 3.0 * s);
    AddText('600 ', 14, cardTitles[i], cx + 12.0 * s, cardsY - lift + 30.0 * s, dpr, colTextPrimary);
    AddText('', 11, cardSubs[i], cx + 12.0 * s, cardsY - lift + 54.0 * s, dpr, colTextMuted);
  end;

  // Clipped scrolling list panel sharing the same instanced draw call
  listY := cardsY + cardH + 16.0 * s;
  listH := Single(curH) - listY - pad;
  if listH < 100.0 * s then listH := 100.0 * s;

  AddShadow(pad + 4.0 * s, listY + 6.0 * s, usableW, listH, 12.0 * s, 14.0 * s);
  AddBox(pad, listY, usableW, listH, colPanelBg, colPanelBorder, 1.5 * s, 12.0 * s);
  AddText('600 ', 13, 'Clipped Scroll Viewport (Single Draw Call)', pad + 14.0 * s, listY + 12.0 * s, dpr, colTextPrimary);

  innerX := pad + 12.0 * s;
  innerY := listY + 38.0 * s;
  innerW := usableW - 24.0 * s;
  innerH := listH - 48.0 * s;
  if innerH < 20.0 * s then innerH := 20.0 * s;

  clipX := innerX;
  clipY := innerY;
  clipW := innerW;
  clipH := innerH;

  rowH := 32.0 * s;
  rowGap := 6.0 * s;
  pitch := rowH + rowGap;
  totalH := Double(NUM_ROWS) * Double(pitch);
  scrollOff := t * 34.0 * dpr;
  scrollOff := scrollOff - Int(scrollOff / totalH) * totalH;

  for i := 0 to NUM_ROWS - 1 do
  begin
    ry := innerY + Single(i) * pitch - Single(scrollOff);
    if ry + rowH < innerY then ry := ry + Single(totalH);
    if (i mod 2) = 1 then rowBg := colRowOdd else rowBg := colRowEven;
    AddBox(innerX, ry, innerW, rowH, rowBg, colClear, 0.0, 6.0 * s);
    AddBox(innerX + 10.0 * s, ry + 8.0 * s, 6.0 * s, rowH - 16.0 * s, accents[i mod 4], colClear, 0.0, 3.0 * s);
    AddText('', 12, rowLabels[i], innerX + 24.0 * s, ry + 8.0 * s, dpr, colTextPrimary);
  end;

  cmd.Reset;
  cmd.Viewport(0, 0, curW, curH);
  cmd.ClearColor(0.04, 0.05, 0.09, 1.0);
  cmd.Clear(GL_COLOR_BUFFER_BIT);

  if atlasDirty then
  begin
    cmd.ActiveTexture(GL_TEXTURE0);
    cmd.BindTexture(GL_TEXTURE_2D, atlasTex);
    cmd.TexImage2DSource(GL_TEXTURE_2D, 0, GL_RGBA, GL_RGBA, GL_UNSIGNED_BYTE, atlasSrc);
    atlasDirty := False;
  end;

  cmd.UseProgram(prog);
  cmd.Uniform2f(uRes, Single(curW), Single(curH));
  cmd.ActiveTexture(GL_TEXTURE0);
  cmd.BindTexture(GL_TEXTURE_2D, atlasTex);
  cmd.Uniform1i(uAtlas, 0);

  cmd.BindVertexArray(vao);
  cmd.BindBuffer(GL_ARRAY_BUFFER, instVBO);
  if quadCount > 0 then
  begin
    cmd.BufferSubDataFloats(GL_ARRAY_BUFFER, 0, @quadData[0], quadCount * QUAD_FLOATS);
    cmd.DrawElementsInstanced(GL_TRIANGLES, 6, GL_UNSIGNED_SHORT, 0, quadCount);
  end;

  ops := cmd.OpCount;
  bufBytes := cmd.ByteLen;
  cmd.Flush(gl);

  frameCount := frameCount + 1;
  if (frameCount mod 10) = 1 then
    web.SetInnerText(hudH,
      IntStr(quadCount) + ' quads (1 draw call) | ' + IntStr(atlasCount) + ' glyphs | ' +
      IntStr(ops) + ' ops (' + IntStr(bufBytes) + ' bytes)');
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
  web.SetInnerText(hudH, 'Initializing WebGL2 cards and glyph atlas...');
  web.AppendChild(wrapH, hudH);

  gl := TGLContext.Create(canvasH, GL_OPT_DEFAULT);
  if not gl.IsValid then
  begin
    web.SetInnerText(hudH, 'WebGL2 is not available in this browser.');
    Exit;
  end;

  cmd := TGLCmdBuf.Create(65536);
  prog := gl.CompileProgram(VertShaderSrc, FragShaderSrc);
  if prog = 0 then
  begin
    web.SetInnerText(hudH, 'Shader error: ' + gl.LastError);
    web.Log(gl.LastError);
    Exit;
  end;

  // Offscreen Canvas2D atlas texture backing
  atlasCv := web.CreateElement('canvas');
  web.SetPropertyF64(atlasCv, 'width', ATLAS_SIZE);
  web.SetPropertyF64(atlasCv, 'height', ATLAS_SIZE);
  atlasCtx := web.CanvasGetContext(atlasCv);
  atlasSrc := gl.RegisterSource(atlasCv);
  atlasCount := 0;
  penX := 2;
  penY := 2;
  rowH := 0;
  atlasDirty := True;
  atlasFull := False;
  lastDpr := 0.0;

  vao := gl.AllocVertexArray;
  quadVBO := gl.AllocBuffer;
  quadEBO := gl.AllocBuffer;
  instVBO := gl.AllocBuffer;
  atlasTex := gl.AllocTexture;
  uRes := gl.AllocUniform;
  uAtlas := gl.AllocUniform;
  InitData;

  cmd.CreateTexture(atlasTex);
  cmd.BindTexture(GL_TEXTURE_2D, atlasTex);
  cmd.TexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
  cmd.TexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
  cmd.TexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
  cmd.TexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);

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
  cmd.BufferDataAlloc(GL_ARRAY_BUFFER, MAX_QUADS * QUAD_FLOATS * 4, GL_DYNAMIC_DRAW);

  cmd.EnableVertexAttribArray(1);
  cmd.VertexAttribPointer(1, 4, GL_FLOAT, False, QUAD_FLOATS * 4, 0);
  cmd.VertexAttribDivisor(1, 1);

  cmd.EnableVertexAttribArray(2);
  cmd.VertexAttribPointer(2, 4, GL_FLOAT, False, QUAD_FLOATS * 4, 16);
  cmd.VertexAttribDivisor(2, 1);

  cmd.EnableVertexAttribArray(3);
  cmd.VertexAttribPointer(3, 4, GL_FLOAT, False, QUAD_FLOATS * 4, 32);
  cmd.VertexAttribDivisor(3, 1);

  cmd.EnableVertexAttribArray(4);
  cmd.VertexAttribPointer(4, 4, GL_FLOAT, False, QUAD_FLOATS * 4, 48);
  cmd.VertexAttribDivisor(4, 1);

  cmd.EnableVertexAttribArray(5);
  cmd.VertexAttribPointer(5, 4, GL_FLOAT, False, QUAD_FLOATS * 4, 64);
  cmd.VertexAttribDivisor(5, 1);

  cmd.EnableVertexAttribArray(6);
  cmd.VertexAttribPointer(6, 4, GL_FLOAT, False, QUAD_FLOATS * 4, 80);
  cmd.VertexAttribDivisor(6, 1);

  cmd.CacheUniformLocation(uRes, prog, 'uResolution');
  cmd.CacheUniformLocation(uAtlas, prog, 'uAtlas');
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
