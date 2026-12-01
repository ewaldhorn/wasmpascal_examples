// ui.pas — Wave Pulse UI shell: canvas, LEDs, UI elements and keyboard input.
//  Owns all DOM handles and input callbacks that drive the whole show.
unit ui;

interface

uses
  WEB,
  core,
  audio,
  sequencer;

const
  CH_SPACE = 32;
  CH_1 = 49;
  CH_2 = 50;
  CH_3 = 51;
  CH_M = 109;

var
  stageH: Integer;
  rootH: Integer;
  canvasH: Integer;
  soundBtnH: Integer;
  audioBadgeH: Integer;
  bpmLabelH: Integer;
  ledH: array[0..STEPS - 1] of Integer;
  patBtnH: array[0..PATTERN_COUNT - 1] of Integer;
  volBtnH: array[0..3] of Integer;
  patCb: array[0..PATTERN_COUNT - 1] of Integer;
  volCb: array[0..3] of Integer;
  lastLedStep: Integer;

  numBuf: string;
  labelBuf: string;

procedure BuildUI;
procedure BindAudioEvents;

procedure UpdateAudioUI;
procedure OnAudioState(id: Integer);

procedure SyncStepLed(cur: Integer);
procedure HighlightPattern(p: Integer);
procedure HighlightVolume(idx: Integer);
procedure UpdateBpmText;

procedure ToggleSound;
procedure OnSoundToggle(id: Integer);
procedure OnPatternClick(id: Integer);
procedure OnVolClick(id: Integer);
procedure OnBpmDown(id: Integer);
procedure OnBpmUp(id: Integer);
procedure OnKeyDown(id: Integer);

procedure InitUI;

implementation

procedure InjectStyles;
begin
  web.AddStyle(
    '.wp-root{display:flex;flex-direction:column;gap:10px;width:100%;max-width:740px;align-self:center;box-sizing:border-box;padding:12px;background:#070a14;border:1px solid #1d2842;border-radius:10px;color:#d6e2ff;font:12px/1.4 ui-monospace,SFMono-Regular,Menlo,Consolas,monospace}' +
    '#stage .wp-root canvas{width:100%;height:auto;display:block;border:1px solid #263659;border-radius:6px;image-rendering:pixelated;cursor:pointer}');
  web.AddStyle(
    '.wp-leds{display:grid;grid-template-columns:repeat(16,1fr);gap:3px}.wp-led{height:6px;border-radius:2px;background:#141c30}.wp-led.beat{background:#233154}.wp-led.now{background:#48e5d2;box-shadow:0 0 8px rgba(72,229,210,.85)}');
  web.AddStyle(
    '.wp-deck{display:flex;flex-wrap:wrap;align-items:center;gap:6px}.wp-btn{font:inherit;padding:5px 10px;color:#d6e2ff;background:#11192b;border:1px solid #243352;border-radius:6px;cursor:pointer}.wp-btn:hover{background:#18233c;border-color:#42629c}.wp-btn.on{background:#48e5d2;border-color:#48e5d2;color:#041118;font-weight:700}');
  web.AddStyle(
    '.wp-sep{width:1px;height:18px;background:#1d2842;margin:0 2px}.wp-bpm{min-width:62px;text-align:center;color:#e5eeff;font-weight:700}.wp-badge{margin-left:auto;font-size:11px;padding:3px 9px;border-radius:999px;border:1px solid #243352;color:#8ea2c8;white-space:nowrap}.wp-badge.on{background:#48e5d2;border-color:#48e5d2;color:#041118;font-weight:700}');
end;

function MakeButton(parent: Integer; caption, tip: string): Integer;
var
  b: Integer;
begin
  b := web.CreateElement('button');
  web.SetClassName(b, 'wp-btn');
  web.SetInnerText(b, caption);
  web.SetPropertyStr(b, 'type', 'button');
  web.SetPropertyStr(b, 'title', tip);
  web.AppendChild(parent, b);
  MakeButton := b;
end;

procedure AddSep(parent: Integer);
var
  s: Integer;
begin
  s := web.CreateElement('span');
  web.SetClassName(s, 'wp-sep');
  web.AppendChild(parent, s);
end;

procedure BuildUI;
var
  leds, deck, b, i: Integer;
begin
  InjectStyles;

  stageH := web.GetElementById('stage');
  if stageH = 0 then stageH := web.GetElementById('app');
  if stageH = 0 then stageH := web.Doc;

  rootH := web.CreateElement('div');
  web.SetClassName(rootH, 'wp-root');
  web.AppendChild(stageH, rootH);

  canvasH := web.MakeCanvas(rootH, WIDTH, HEIGHT);
  web.On(canvasH, 'click', OnSoundToggle);

  leds := web.CreateElement('div');
  web.SetClassName(leds, 'wp-leds');
  web.AppendChild(rootH, leds);
  for i := 0 to STEPS - 1 do
  begin
    b := web.CreateElement('span');
    if (i mod 4) = 0 then
      web.SetClassName(b, 'wp-led beat')
    else
      web.SetClassName(b, 'wp-led');
    web.AppendChild(leds, b);
    ledH[i] := b;
  end;

  deck := web.CreateElement('div');
  web.SetClassName(deck, 'wp-deck');
  web.AppendChild(rootH, deck);

  soundBtnH := MakeButton(deck, 'Start Sound', 'Toggle synth audio (Space or M)');
  web.On(soundBtnH, 'click', OnSoundToggle);
  AddSep(deck);

  patBtnH[0] := MakeButton(deck, '1: Warehouse', 'Pattern 1 (Key 1)');
  patBtnH[1] := MakeButton(deck, '2: Acid Runner', 'Pattern 2 (Key 2)');
  patBtnH[2] := MakeButton(deck, '3: Neon Rave', 'Pattern 3 (Key 3)');
  for i := 0 to PATTERN_COUNT - 1 do
    patCb[i] := web.On(patBtnH[i], 'click', OnPatternClick);
  AddSep(deck);

  b := MakeButton(deck, 'Slow', 'Decrease tempo by 4 BPM');
  web.On(b, 'click', OnBpmDown);
  bpmLabelH := web.CreateElement('span');
  web.SetClassName(bpmLabelH, 'wp-bpm');
  web.AppendChild(deck, bpmLabelH);
  b := MakeButton(deck, 'Fast', 'Increase tempo by 4 BPM');
  web.On(b, 'click', OnBpmUp);
  AddSep(deck);

  volBtnH[0] := MakeButton(deck, '25%', 'Volume 25%');
  volBtnH[1] := MakeButton(deck, '50%', 'Volume 50%');
  volBtnH[2] := MakeButton(deck, '75%', 'Volume 75%');
  volBtnH[3] := MakeButton(deck, '100%', 'Volume 100%');
  for i := 0 to 3 do
    volCb[i] := web.On(volBtnH[i], 'click', OnVolClick);

  audioBadgeH := web.CreateElement('span');
  web.SetClassName(audioBadgeH, 'wp-badge off');
  web.AppendChild(deck, audioBadgeH);
end;

procedure BindAudioEvents;
begin
  if audioH <> 0 then
    web.On(audioH, 'statechange', OnAudioState);
end;

procedure UpdateAudioUI;
begin
  RefreshAudioRunning;
  if audioH = 0 then
  begin
    web.SetInnerText(audioBadgeH, 'Audio unavailable');
    web.SetClassName(audioBadgeH, 'wp-badge off');
    web.SetInnerText(soundBtnH, 'No Audio');
    web.ClassListRemove(soundBtnH, 'on');
    exit;
  end;

  if soundEnabled then
  begin
    web.SetInnerText(soundBtnH, 'Mute Sound');
    web.ClassListAdd(soundBtnH, 'on');
    if audioRunning then
    begin
      web.SetInnerText(audioBadgeH, 'Audio live');
      web.SetClassName(audioBadgeH, 'wp-badge on');
    end
    else
    begin
      web.SetInnerText(audioBadgeH, 'Starting audio');
      web.SetClassName(audioBadgeH, 'wp-badge off');
    end;
  end
  else
  begin
    web.SetInnerText(soundBtnH, 'Start Sound');
    web.ClassListRemove(soundBtnH, 'on');
    if audioRunning then
      web.SetInnerText(audioBadgeH, 'Audio muted')
    else
      web.SetInnerText(audioBadgeH, 'Click canvas for sound');
    web.SetClassName(audioBadgeH, 'wp-badge off');
  end;
end;

procedure OnAudioState(id: Integer);
begin
  UpdateAudioUI;
end;

procedure SyncStepLed(cur: Integer);
begin
  if cur = lastLedStep then exit;
  if (lastLedStep >= 0) and (lastLedStep < STEPS) then
    web.ClassListRemove(ledH[lastLedStep], 'now');
  web.ClassListAdd(ledH[cur], 'now');
  lastLedStep := cur;
end;

procedure HighlightPattern(p: Integer);
var
  i: Integer;
begin
  if (p < 0) or (p >= PATTERN_COUNT) then exit;
  for i := 0 to PATTERN_COUNT - 1 do
  begin
    if i = p then web.ClassListAdd(patBtnH[i], 'on')
    else web.ClassListRemove(patBtnH[i], 'on');
  end;
end;

procedure HighlightVolume(idx: Integer);
var
  i: Integer;
begin
  if (idx < 0) or (idx > 3) then exit;
  for i := 0 to 3 do
  begin
    if i = idx then web.ClassListAdd(volBtnH[i], 'on')
    else web.ClassListRemove(volBtnH[i], 'on');
  end;
end;

procedure UpdateBpmText;
begin
  Str(bpm, numBuf);
  labelBuf := numBuf + ' BPM';
  web.SetInnerText(bpmLabelH, labelBuf);
end;

procedure ToggleSound;
begin
  soundEnabled := not soundEnabled;
  if soundEnabled and (audioH <> 0) then
    web.CallMethod0(audioH, 'resume');
  UpdateAudioUI;
end;

procedure OnSoundToggle(id: Integer);
begin
  ToggleSound;
end;

procedure OnPatternClick(id: Integer);
var
  i: Integer;
begin
  for i := 0 to PATTERN_COUNT - 1 do
    if patCb[i] = id then
    begin
      SelectPattern(i);
      HighlightPattern(i);
      UpdateBpmText;
    end;
end;

procedure OnVolClick(id: Integer);
var
  i: Integer;
begin
  for i := 0 to 3 do
    if volCb[i] = id then
    begin
      SetVolumeLevel(i);
      HighlightVolume(i);
    end;
end;

procedure OnBpmDown(id: Integer);
begin
  AdjustBpm(-BPM_STEP);
  UpdateBpmText;
end;

procedure OnBpmUp(id: Integer);
begin
  AdjustBpm(BPM_STEP);
  UpdateBpmText;
end;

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
  if (k = CH_SPACE) or (k = CH_M) or (k = CH_M - 32) then
  begin
    web.CallMethod0(ev, 'preventDefault');
    ToggleSound;
  end
  else if k = CH_1 then
  begin
    web.CallMethod0(ev, 'preventDefault');
    SelectPattern(0);
    HighlightPattern(0);
    UpdateBpmText;
  end
  else if k = CH_2 then
  begin
    web.CallMethod0(ev, 'preventDefault');
    SelectPattern(1);
    HighlightPattern(1);
    UpdateBpmText;
  end
  else if k = CH_3 then
  begin
    web.CallMethod0(ev, 'preventDefault');
    SelectPattern(2);
    HighlightPattern(2);
    UpdateBpmText;
  end;
end;

procedure InitUI;
begin
  stageH := 0;
  rootH := 0;
  canvasH := 0;
  soundBtnH := 0;
  audioBadgeH := 0;
  bpmLabelH := 0;
  lastLedStep := -1;
  numBuf := '';
  labelBuf := '';
end;

begin
end.
