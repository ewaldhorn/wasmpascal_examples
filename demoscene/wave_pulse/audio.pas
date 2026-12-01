// audio.pas — Wave Pulse Web Audio engine
//
// If you look closely, you'll notice a lot of web. calls which basically bridge to JavaScript
// to call whatever web audio calls are needed.
//
// At some point I need to figure out a way to batch these, like I did with graphics, I guess.
unit audio;

interface

uses
  WEB,
  core;

var
  soundEnabled: Boolean;
  audioRunning: Boolean;
  audioH: Integer;
  masterNode: Integer;
  masterGain: Integer;
  compNode: Integer;
  hatFilter: Integer;
  snareFilter: Integer;
  audioNow: Double;
  volIdx: Integer;

function AudioClock: Double;
procedure RefreshAudioRunning;

procedure BuildAudio;

procedure EmitKick(accent: Boolean);
procedure EmitBass(midi: Integer; accent: Boolean; stepDur: Double);
procedure EmitLead(midi: Integer; useSquare: Boolean; stepDur: Double);
procedure EmitSnare;
procedure EmitHat(openHat: Boolean);

procedure SetVolumeLevel(idx: Integer);

procedure InitAudio;

implementation

function MidiHz(midi: Integer): Double;
begin
  MidiHz := 440.0 * Power(2.0, (Double(midi) - 69.0) / 12.0);
end;

function VolGain(i: Integer): Double;
begin
  if i = 0 then VolGain := 0.16
  else if i = 1 then VolGain := 0.28
  else if i = 2 then VolGain := 0.42
  else VolGain := 0.56;
end;

function AudioClock: Double;
begin
  if audioH = 0 then
  begin
    AudioClock := 0.0;
    exit;
  end;
  AudioClock := web.GetPropertyF64(audioH, 'currentTime');
end;

procedure RefreshAudioRunning;
begin
  if audioH = 0 then
    audioRunning := false
  else
    audioRunning := web.GetPropertyStr(audioH, 'state') = 'running';
end;

function MakeDrumFilter(kind: string; freq, qVal: Double): Integer;
var
  flt, freqP, qP: Integer;
begin
  flt := web.CallMethodRet(audioH, 'createBiquadFilter');
  if flt = 0 then
  begin
    MakeDrumFilter := 0;
    exit;
  end;
  web.SetPropertyStr(flt, 'type', kind);
  freqP := web.GetProperty(flt, 'frequency');
  web.SetPropertyF64(freqP, 'value', freq);
  qP := web.GetProperty(flt, 'Q');
  web.SetPropertyF64(qP, 'value', qVal);
  web.CallMethod1h(flt, 'connect', masterNode);
  web.ReleaseHandle(freqP);
  web.ReleaseHandle(qP);
  MakeDrumFilter := flt;
end;

procedure BuildAudio;
var
  dest: Integer;
begin
  audioH := web.NewAudioContext;
  if audioH = 0 then exit;

  masterNode := web.CallMethodRet(audioH, 'createGain');
  masterGain := web.GetProperty(masterNode, 'gain');
  web.SetPropertyF64(masterGain, 'value', VolGain(volIdx));

  dest := web.GetProperty(audioH, 'destination');
  compNode := web.CallMethodRet(audioH, 'createDynamicsCompressor');
  if compNode <> 0 then
  begin
    web.CallMethod1h(masterNode, 'connect', compNode);
    web.CallMethod1h(compNode, 'connect', dest);
  end
  else
  begin
    web.CallMethod1h(masterNode, 'connect', dest);
  end;
  web.ReleaseHandle(dest);

  hatFilter := MakeDrumFilter('highpass', 7400.0, 1.0);
  snareFilter := MakeDrumFilter('bandpass', 1500.0, 1.1);
end;

procedure EmitKick(accent: Boolean);
var
  osc, gn, freqP, gainP: Integer;
  t, peakAmp: Double;
begin
  if audioH = 0 then exit;
  t := audioNow;
  if accent then peakAmp := 0.95 else peakAmp := 0.80;

  osc := web.CallMethodRet(audioH, 'createOscillator');
  gn := web.CallMethodRet(audioH, 'createGain');
  web.SetPropertyStr(osc, 'type', 'sine');

  freqP := web.GetProperty(osc, 'frequency');
  web.CallMethod2f(freqP, 'setValueAtTime', 160.0, t);
  web.CallMethod2f(freqP, 'exponentialRampToValueAtTime', 42.0, t + 0.095);

  gainP := web.GetProperty(gn, 'gain');
  web.CallMethod2f(gainP, 'setValueAtTime', peakAmp, t);
  web.CallMethod2f(gainP, 'exponentialRampToValueAtTime', 0.0001, t + 0.25);

  web.CallMethod1h(osc, 'connect', gn);
  web.CallMethod1h(gn, 'connect', masterNode);
  web.CallMethod1f(osc, 'start', t);
  web.CallMethod1f(osc, 'stop', t + 0.28);

  web.ReleaseHandle(freqP);
  web.ReleaseHandle(gainP);
  web.ReleaseHandle(osc);
  web.ReleaseHandle(gn);
end;

procedure EmitBass(midi: Integer; accent: Boolean; stepDur: Double);
var
  osc, flt, gn, freqP, cutP, qP, gainP: Integer;
  t, dur, qVal, cutStart, peakAmp: Double;
begin
  if audioH = 0 then exit;
  t := audioNow;
  dur := stepDur * 1.45;
  if accent then
  begin
    qVal := 8.0;
    cutStart := 2200.0;
    peakAmp := 0.36;
  end
  else
  begin
    qVal := 4.5;
    cutStart := 1250.0;
    peakAmp := 0.26;
  end;

  osc := web.CallMethodRet(audioH, 'createOscillator');
  flt := web.CallMethodRet(audioH, 'createBiquadFilter');
  gn := web.CallMethodRet(audioH, 'createGain');

  web.SetPropertyStr(osc, 'type', 'sawtooth');
  freqP := web.GetProperty(osc, 'frequency');
  web.SetPropertyF64(freqP, 'value', MidiHz(midi));

  web.SetPropertyStr(flt, 'type', 'lowpass');
  qP := web.GetProperty(flt, 'Q');
  web.SetPropertyF64(qP, 'value', qVal);
  cutP := web.GetProperty(flt, 'frequency');
  web.CallMethod2f(cutP, 'setValueAtTime', cutStart, t);
  web.CallMethod2f(cutP, 'exponentialRampToValueAtTime', 140.0, t + dur);

  gainP := web.GetProperty(gn, 'gain');
  web.CallMethod2f(gainP, 'setValueAtTime', peakAmp, t);
  web.CallMethod2f(gainP, 'exponentialRampToValueAtTime', 0.0001, t + dur + 0.03);

  web.CallMethod1h(osc, 'connect', flt);
  web.CallMethod1h(flt, 'connect', gn);
  web.CallMethod1h(gn, 'connect', masterNode);
  web.CallMethod1f(osc, 'start', t);
  web.CallMethod1f(osc, 'stop', t + dur + 0.06);

  web.ReleaseHandle(freqP);
  web.ReleaseHandle(qP);
  web.ReleaseHandle(cutP);
  web.ReleaseHandle(gainP);
  web.ReleaseHandle(osc);
  web.ReleaseHandle(flt);
  web.ReleaseHandle(gn);
end;

procedure EmitLead(midi: Integer; useSquare: Boolean; stepDur: Double);
var
  osc, flt, gn, freqP, cutP, qP, gainP: Integer;
  t, dur: Double;
begin
  if audioH = 0 then exit;
  t := audioNow;
  dur := stepDur * 1.3;

  osc := web.CallMethodRet(audioH, 'createOscillator');
  flt := web.CallMethodRet(audioH, 'createBiquadFilter');
  gn := web.CallMethodRet(audioH, 'createGain');

  if useSquare then
    web.SetPropertyStr(osc, 'type', 'square')
  else
    web.SetPropertyStr(osc, 'type', 'sawtooth');

  freqP := web.GetProperty(osc, 'frequency');
  web.SetPropertyF64(freqP, 'value', MidiHz(midi));

  web.SetPropertyStr(flt, 'type', 'lowpass');
  qP := web.GetProperty(flt, 'Q');
  web.SetPropertyF64(qP, 'value', 3.0);
  cutP := web.GetProperty(flt, 'frequency');
  web.CallMethod2f(cutP, 'setValueAtTime', 2800.0, t);
  web.CallMethod2f(cutP, 'exponentialRampToValueAtTime', 480.0, t + dur);

  gainP := web.GetProperty(gn, 'gain');
  web.CallMethod2f(gainP, 'setValueAtTime', 0.18, t);
  web.CallMethod2f(gainP, 'exponentialRampToValueAtTime', 0.0001, t + dur + 0.02);

  web.CallMethod1h(osc, 'connect', flt);
  web.CallMethod1h(flt, 'connect', gn);
  web.CallMethod1h(gn, 'connect', masterNode);
  web.CallMethod1f(osc, 'start', t);
  web.CallMethod1f(osc, 'stop', t + dur + 0.05);

  web.ReleaseHandle(freqP);
  web.ReleaseHandle(qP);
  web.ReleaseHandle(cutP);
  web.ReleaseHandle(gainP);
  web.ReleaseHandle(osc);
  web.ReleaseHandle(flt);
  web.ReleaseHandle(gn);
end;

procedure EmitSnare;
var
  osc, gn, freqP, gainP: Integer;
  t: Double;
begin
  if audioH = 0 then exit;
  t := audioNow;
  if snareFilter <> 0 then
    web.AudioNoise(audioH, snareFilter, 0.13, 0.45)
  else
    web.AudioNoise(audioH, masterNode, 0.11, 0.25);

  osc := web.CallMethodRet(audioH, 'createOscillator');
  gn := web.CallMethodRet(audioH, 'createGain');
  web.SetPropertyStr(osc, 'type', 'triangle');
  freqP := web.GetProperty(osc, 'frequency');
  web.CallMethod2f(freqP, 'setValueAtTime', 210.0, t);
  web.CallMethod2f(freqP, 'exponentialRampToValueAtTime', 115.0, t + 0.055);
  gainP := web.GetProperty(gn, 'gain');
  web.CallMethod2f(gainP, 'setValueAtTime', 0.26, t);
  web.CallMethod2f(gainP, 'exponentialRampToValueAtTime', 0.0001, t + 0.08);
  web.CallMethod1h(osc, 'connect', gn);
  web.CallMethod1h(gn, 'connect', masterNode);
  web.CallMethod1f(osc, 'start', t);
  web.CallMethod1f(osc, 'stop', t + 0.10);

  web.ReleaseHandle(freqP);
  web.ReleaseHandle(gainP);
  web.ReleaseHandle(osc);
  web.ReleaseHandle(gn);
end;

procedure EmitHat(openHat: Boolean);
var
  destNode: Integer;
begin
  if audioH = 0 then exit;
  if hatFilter <> 0 then destNode := hatFilter else destNode := masterNode;
  if openHat then
    web.AudioNoise(audioH, destNode, 0.14, 0.24)
  else
    web.AudioNoise(audioH, destNode, 0.032, 0.16);
end;

procedure SetVolumeLevel(idx: Integer);
begin
  if (idx < 0) or (idx > 3) then exit;
  volIdx := idx;
  if audioH <> 0 then
    web.SetPropertyF64(masterGain, 'value', VolGain(idx));
end;

procedure InitAudio;
begin
  soundEnabled := false;
  audioRunning := false;
  audioH := 0;
  masterNode := 0;
  masterGain := 0;
  compNode := 0;
  hatFilter := 0;
  snareFilter := 0;
  audioNow := 0.0;
  volIdx := 2;
end;

begin
end.
