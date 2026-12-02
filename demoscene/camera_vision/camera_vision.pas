{$M 16M}
program camera_vision;

// Camera Night Vision: a Pascal image-processing demo.
//
// The shape is the same as every other demo in this folder — a pixel buffer on
// a canvas — with one new input: the camera. The pascaldom runtime owns the
// stream and copies one RGBA frame per tick into srcPixels; from there
// everything is Pascal. nightvision.pas turns luma into a phosphor image (gain,
// bloom, grain, scanlines, vignette, palettes) and hud.pas draws the viewfinder
// overlay.
//
// This root is bootstrap, the control deck, keyboard shortcuts and the frame
// loop.
//
// The camera imports are declared by hand because the compiler's `WEB` unit
// does not wrap them yet: the runtime provides dom_camera_start /
// dom_camera_status / dom_camera_grab and this file names them directly.

uses
  WEB,
  nightvision,
  hud;

function  dom_camera_start: Integer; external 'pascaldom_env' name 'dom_camera_start';
function  dom_camera_status: Integer; external 'pascaldom_env' name 'dom_camera_status';
function  dom_camera_grab(dst, w, h: Integer): Integer; external 'pascaldom_env' name 'dom_camera_grab';

const
  CH_1 = 49;
  CH_2 = 50;
  CH_3 = 51;
  CH_G = 71;
  CH_N = 78;
  CH_B = 66;
  CH_S = 83;
  CH_V = 86;
  CH_C = 67;
  CH_H = 72;
  CH_R = 82;
  CH_PLUS = 43;
  CH_EQUALS = 61;
  CH_MINUS = 45;
  CH_UNDERSCORE = 95;

var
  web: TWeb;

  stageH: Integer;
  rootH: Integer;
  canvasH: Integer;
  deckH: Integer;
  badgeH: Integer;

  palBtnH: Integer;
  gainDownH: Integer;
  gainUpH: Integer;
  noiseBtnH: Integer;
  bloomBtnH: Integer;
  scanBtnH: Integer;
  vigBtnH: Integer;
  crossBtnH: Integer;
  hudBtnH: Integer;
  retryBtnH: Integer;

  lastMs: Double;
  animTime: Double;
  fpsSmooth: Double;
  camState: Integer;
  lastCamState: Integer;

// ---------------------------------------------------------------------------
// Control deck
// ---------------------------------------------------------------------------

procedure InjectStyles;
begin
  web.AddStyle(
    '.cv-root{display:flex;flex-direction:column;gap:10px;width:100%;max-width:760px;align-self:center;box-sizing:border-box;padding:12px;background:#050a08;border:1px solid #173524;border-radius:10px;color:#c9f5d8;font:12px/1.4 ui-monospace,SFMono-Regular,Menlo,Consolas,monospace}' +
    '#stage .cv-root canvas{width:100%;height:auto;display:block;border:1px solid #2a6b45;border-radius:6px;image-rendering:pixelated;background:#000}');
  web.AddStyle(
    '.cv-head{display:flex;align-items:center;gap:10px}' +
    '.cv-title{font-size:13px;letter-spacing:.14em;text-transform:uppercase;color:#8fe0ae}' +
    '.cv-deck{display:flex;flex-wrap:wrap;align-items:center;gap:6px}' +
    '.cv-btn{font:inherit;padding:5px 10px;color:#c9f5d8;background:#0b1a12;border:1px solid #24503a;border-radius:6px;cursor:pointer}' +
    '.cv-btn:hover{background:#11291c;border-color:#3f8a5f}' +
    '.cv-btn.on{background:#54e08a;border-color:#54e08a;color:#04140b;font-weight:700}' +
    '.cv-badge{margin-left:auto;font-size:11px;padding:3px 9px;border-radius:999px;border:1px solid #24503a;color:#7fa98e;white-space:nowrap}' +
    '.cv-badge.on{background:#54e08a;border-color:#54e08a;color:#04140b;font-weight:700}' +
    '.cv-badge.err{background:#3a1414;border-color:#a33333;color:#ffb3b3}' +
    '.cv-hint{color:#5f8a72;font-size:11px}');
end;

function MakeButton(parent: Integer; caption, tip: string): Integer;
var
  b: Integer;
begin
  b := web.CreateElement('button');
  web.SetClassName(b, 'cv-btn');
  web.SetInnerText(b, caption);
  web.SetPropertyStr(b, 'type', 'button');
  web.SetPropertyStr(b, 'title', tip);
  web.AppendChild(parent, b);
  MakeButton := b;
end;

procedure SetToggle(h: Integer; on: Boolean);
begin
  if on then
    web.ClassListAdd(h, 'on')
  else
    web.ClassListRemove(h, 'on');
end;

procedure RefreshDeck;
var
  cap: String[32];
begin
  cap := 'PAL ' + PaletteLabel;
  web.SetInnerText(palBtnH, cap);
  SetToggle(noiseBtnH, grainOn);
  SetToggle(bloomBtnH, bloomOn);
  SetToggle(scanBtnH, scanlinesOn);
  SetToggle(vigBtnH, vignetteOn);
  SetToggle(crossBtnH, crosshairOn);
  SetToggle(hudBtnH, hudOn);
end;

procedure UpdateBadge;
var
  txt: String[32];
  cls: String[32];
begin
  if camState = 1 then
  begin
    txt := 'CAMERA LIVE';
    cls := 'cv-badge on';
  end
  else if camState = 2 then
  begin
    txt := 'CAMERA BLOCKED';
    cls := 'cv-badge err';
  end
  else
  begin
    txt := 'REQUESTING CAMERA';
    cls := 'cv-badge';
  end;
  web.SetInnerText(badgeH, txt);
  web.SetClassName(badgeH, cls);
end;

// ---------------------------------------------------------------------------
// Actions (shared by buttons and keys)
// ---------------------------------------------------------------------------

procedure SelectPalette(idx: Integer);
begin
  SetPalette(idx);
  RefreshDeck;
end;

procedure NudgeGain(delta: Integer);
begin
  AdjustGain(delta);
  RefreshDeck;
end;

procedure ToggleGrain;
begin
  grainOn := not grainOn;
  RefreshDeck;
end;

procedure ToggleBloom;
begin
  bloomOn := not bloomOn;
  RefreshDeck;
end;

procedure ToggleScanlines;
begin
  scanlinesOn := not scanlinesOn;
  RefreshDeck;
end;

procedure ToggleVignette;
begin
  vignetteOn := not vignetteOn;
  RefreshDeck;
end;

procedure ToggleCross;
begin
  ToggleCrosshair;
  RefreshDeck;
end;

procedure ToggleHudOn;
begin
  ToggleHUD;
  RefreshDeck;
end;

procedure OnPaletteClick(id: Integer);
begin
  CyclePalette;
  RefreshDeck;
end;

procedure OnGainDown(id: Integer);
begin
  NudgeGain(-GAIN_STEP);
end;

procedure OnGainUp(id: Integer);
begin
  NudgeGain(GAIN_STEP);
end;

procedure OnNoiseClick(id: Integer);
begin
  ToggleGrain;
end;

procedure OnBloomClick(id: Integer);
begin
  ToggleBloom;
end;

procedure OnScanClick(id: Integer);
begin
  ToggleScanlines;
end;

procedure OnVigClick(id: Integer);
begin
  ToggleVignette;
end;

procedure OnCrossClick(id: Integer);
begin
  ToggleCross;
end;

procedure OnHudClick(id: Integer);
begin
  ToggleHudOn;
end;

procedure OnRetryCamera(id: Integer);
begin
  dom_camera_start;
end;

// ---------------------------------------------------------------------------
// Keyboard
// ---------------------------------------------------------------------------

function EventFlagIsTrue(ev: Integer; keyName: string): Boolean;
begin
  EventFlagIsTrue := web.GetPropertyStr(ev, keyName) = 'true';
end;

procedure OnKeyDown(id: Integer);
var
  ev, k: Integer;
  keyStr: String[255];
begin
  ev := web.LastEvent;
  keyStr := web.GetPropertyStr(ev, 'key');
  if Length(keyStr) <> 1 then exit;
  if EventFlagIsTrue(ev, 'ctrlKey') or EventFlagIsTrue(ev, 'metaKey') then exit;
  if EventFlagIsTrue(ev, 'repeat') then exit;

  k := Ord(keyStr[1]);

  if k = CH_1 then
  begin
    web.CallMethod0(ev, 'preventDefault');
    SelectPalette(0);
  end
  else if k = CH_2 then
  begin
    web.CallMethod0(ev, 'preventDefault');
    SelectPalette(1);
  end
  else if k = CH_3 then
  begin
    web.CallMethod0(ev, 'preventDefault');
    SelectPalette(2);
  end
  else if (k = CH_G) or (k = CH_G + 32) then
  begin
    web.CallMethod0(ev, 'preventDefault');
    CyclePalette;
    RefreshDeck;
  end
  else if (k = CH_PLUS) or (k = CH_EQUALS) then
  begin
    web.CallMethod0(ev, 'preventDefault');
    NudgeGain(GAIN_STEP);
  end
  else if (k = CH_MINUS) or (k = CH_UNDERSCORE) then
  begin
    web.CallMethod0(ev, 'preventDefault');
    NudgeGain(-GAIN_STEP);
  end
  else if (k = CH_N) or (k = CH_N + 32) then
  begin
    web.CallMethod0(ev, 'preventDefault');
    ToggleGrain;
  end
  else if (k = CH_B) or (k = CH_B + 32) then
  begin
    web.CallMethod0(ev, 'preventDefault');
    ToggleBloom;
  end
  else if (k = CH_S) or (k = CH_S + 32) then
  begin
    web.CallMethod0(ev, 'preventDefault');
    ToggleScanlines;
  end
  else if (k = CH_V) or (k = CH_V + 32) then
  begin
    web.CallMethod0(ev, 'preventDefault');
    ToggleVignette;
  end
  else if (k = CH_C) or (k = CH_C + 32) then
  begin
    web.CallMethod0(ev, 'preventDefault');
    ToggleCross;
  end
  else if (k = CH_H) or (k = CH_H + 32) then
  begin
    web.CallMethod0(ev, 'preventDefault');
    ToggleHudOn;
  end
  else if (k = CH_R) or (k = CH_R + 32) then
  begin
    web.CallMethod0(ev, 'preventDefault');
    dom_camera_start;
  end;
end;

// ---------------------------------------------------------------------------
// UI construction
// ---------------------------------------------------------------------------

procedure BuildUI;
var
  headH, titleH, hintH: Integer;
begin
  InjectStyles;

  stageH := web.GetElementById('stage');
  if stageH = 0 then stageH := web.GetElementById('app');
  if stageH = 0 then stageH := web.Doc;

  rootH := web.CreateElement('div');
  web.SetClassName(rootH, 'cv-root');
  web.AppendChild(stageH, rootH);

  headH := web.CreateElement('div');
  web.SetClassName(headH, 'cv-head');
  web.AppendChild(rootH, headH);

  titleH := web.CreateElement('div');
  web.SetClassName(titleH, 'cv-title');
  web.SetInnerText(titleH, 'Camera Night Vision');
  web.AppendChild(headH, titleH);

  badgeH := web.CreateElement('span');
  web.SetClassName(badgeH, 'cv-badge');
  web.AppendChild(headH, badgeH);

  canvasH := web.MakeCanvas(rootH, WIDTH, HEIGHT);

  deckH := web.CreateElement('div');
  web.SetClassName(deckH, 'cv-deck');
  web.AppendChild(rootH, deckH);

  palBtnH := MakeButton(deckH, 'PAL GREEN', 'Cycle palette (1/2/3, G)');
  web.On(palBtnH, 'click', OnPaletteClick);

  gainDownH := MakeButton(deckH, '- GAIN', 'Decrease gain (-)');
  web.On(gainDownH, 'click', OnGainDown);

  gainUpH := MakeButton(deckH, '+ GAIN', 'Increase gain (+)');
  web.On(gainUpH, 'click', OnGainUp);

  noiseBtnH := MakeButton(deckH, 'NOISE', 'Film grain (N)');
  web.On(noiseBtnH, 'click', OnNoiseClick);

  bloomBtnH := MakeButton(deckH, 'BLOOM', 'Bright-source halo (B)');
  web.On(bloomBtnH, 'click', OnBloomClick);

  scanBtnH := MakeButton(deckH, 'SCAN', 'Scanlines (S)');
  web.On(scanBtnH, 'click', OnScanClick);

  vigBtnH := MakeButton(deckH, 'VIGNETTE', 'Goggle vignette (V)');
  web.On(vigBtnH, 'click', OnVigClick);

  crossBtnH := MakeButton(deckH, 'CROSS', 'Reticle (C)');
  web.On(crossBtnH, 'click', OnCrossClick);

  hudBtnH := MakeButton(deckH, 'HUD', 'Overlay (H)');
  web.On(hudBtnH, 'click', OnHudClick);

  retryBtnH := MakeButton(deckH, 'CAMERA', 'Retry camera access (R)');
  web.On(retryBtnH, 'click', OnRetryCamera);

  hintH := web.CreateElement('div');
  web.SetClassName(hintH, 'cv-hint');
  web.SetInnerText(hintH,
    'Runs entirely in Pascal: the page only hands over camera frames. ' +
    'Allow camera access when prompted. Keys: 1-3/G palette, +/- gain, N noise, B bloom, S scan, V vignette, C reticle, H hud, R retry camera.');
  web.AppendChild(rootH, hintH);

  RefreshDeck;
  UpdateBadge;
end;

// ---------------------------------------------------------------------------
// Frame loop
// ---------------------------------------------------------------------------

procedure HandleTick(id: Integer);
var
  nowMs, dt: Double;
  got, fps: Integer;
begin
  nowMs := web.NowMs;
  dt := (nowMs - lastMs) * 0.001;
  lastMs := nowMs;
  if dt < 0.001 then dt := 0.001
  else if dt > 0.1 then dt := 0.1;

  animTime := animTime + dt;
  fpsSmooth := fpsSmooth * 0.90 + (1.0 / dt) * 0.10;

  got := 0;
  camState := dom_camera_status;
  if camState = 1 then
    got := dom_camera_grab(Integer(@srcPixels[0]), WIDTH, HEIGHT);

  if camState = 1 then
  begin
    // A failed grab is NOT a lost camera. dom_camera_grab returns 0 whenever
    // there is no new frame yet (the decoder is catching up, the tab just
    // regained focus), and the stream is still live. Treating that as "camera
    // unavailable" would show the no-signal page and tell the user to allow
    // access that is already granted, so hold the previous frame instead and
    // let the camera status decide when to surrender the screen.
    //
    // The pipeline only re-runs on a new frame. That is not just about the
    // grain crawling over a frozen image: the HUD is alpha-blended INTO
    // outPixels, so drawing it again on an unchanged buffer would composite
    // the same overlay repeatedly and saturate it to a solid block. Both the
    // effects and the overlay wait for a frame, which is what "hold the last
    // frame" has to mean.
    if got = 1 then
    begin
      ApplyNightVision;
      if hudOn then
      begin
        fps := Trunc(fpsSmooth + 0.5);
        DrawHUD(animTime, fps);
      end;
    end;
  end
  else
    DrawNoSignal(animTime, camState);

  if camState <> lastCamState then
  begin
    lastCamState := camState;
    UpdateBadge;
  end;

  web.RenderCanvas(Integer(@outPixels[0]), PIXEL_BUFFER_SIZE);
end;

begin
  web := TWeb.Create;

  InitNightVision;
  InitHUD;
  BuildUI;

  lastMs := web.NowMs;
  animTime := 0.0;
  fpsSmooth := 60.0;
  camState := 0;
  lastCamState := -1;

  dom_camera_start;

  web.On(web.Doc, 'keydown', OnKeyDown);
  web.OnTick(HandleTick);
end.
