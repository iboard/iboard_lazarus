{ Dark, light or the desktop's mode, the text size, and the colors that
  follow from them. The mode and a picked text size are kept in
  ~/.config/iboard-lazarus/iboard-lazarus.conf. Colors are LCL TColor values
  ($00BBGGRR) but this unit needs no LCL. }
unit IbAppearance;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, IniFiles;

type
  TRgb = LongInt;  { same layout as LCL's TColor }

  TPalette = record
    Window, Panel, Raised, Line, Text, Dim: TRgb;
    Published_, Draft, Warn, Error, ErrorBackground: TRgb;
    Accent, AccentForeground: TRgb;
  end;

  TAppearance = class
  private
    FFile: string;
    FMode: string;
    FSystemDark: Boolean;
    FFontScale: Double;
    FDefaultFontScale: Double;
    FFontScaleSaved: Boolean;
    FAccentHex: string;
    FOnChange: TNotifyEvent;
    procedure Changed;
    procedure Save(const Key, Value: string);
    procedure Remove(const Key: string);
  public
    constructor Create(const SettingsFile: string);
    procedure SetMode(const Mode: string);
    { color-scheme of org.freedesktop.appearance: 1 dark, 2 light, 0 none }
    procedure SetSystemScheme(Scheme: Integer);
    procedure SetDefaultFontScale(Scale: Double);
    procedure SetFontScale(Scale: Double);
    procedure Zoom(Steps: Integer);
    procedure ResetZoom;
    procedure SetAccent(const Hex: string);
    function Dark: Boolean;
    function Palette: TPalette;
    { Size in points for a base size at scale 1.0. }
    function Pt(Base: Double): Integer;
    property Mode: string read FMode;
    property FontScale: Double read FFontScale;
    property AccentHex: string read FAccentHex;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

function Rgb(R, G, B: Byte): TRgb;
function RgbRed(C: TRgb): Byte;
function RgbGreen(C: TRgb): Byte;
function RgbBlue(C: TRgb): Byte;

{ "#rrggbb" as a color; Fallback when it is not one. }
function HexColor(const Hex: string; Fallback: TRgb): TRgb;
{ A color as "#rrggbb" for HTML. }
function ColorHex(C: TRgb): string;

{ The accent, darkened on light backgrounds until it reads as text
  (relative luminance at most 0.3, about 3:1 against white). }
function ReadableAccent(Accent: TRgb; Dark: Boolean): TRgb;

{ #111111 or #ffffff, whichever reads on the color (WCAG luminance). }
function ForegroundOn(C: TRgb): TRgb;

{ The accent = "#rrggbb" line of an Omarchy colors.toml, or "". }
function ReadOmarchyAccent(const Path: string): string;

{ The uint of a `gdbus call ... ReadOne` answer like "(<<uint32 1>>,)" or a
  `gdbus monitor` SettingChanged line, -1 when there is none. }
function ParsePortalScheme(const Output: string): Integer;

implementation

uses
  Math, IbUtil;

function Rgb(R, G, B: Byte): TRgb;
begin
  Result := R or (G shl 8) or (B shl 16);
end;

function RgbRed(C: TRgb): Byte;
begin
  Result := C and $FF;
end;

function RgbGreen(C: TRgb): Byte;
begin
  Result := (C shr 8) and $FF;
end;

function RgbBlue(C: TRgb): Byte;
begin
  Result := (C shr 16) and $FF;
end;

function HexColor(const Hex: string; Fallback: TRgb): TRgb;
var
  V: LongInt;
begin
  if (Length(Hex) = 7) and (Hex[1] = '#') and TryStrToInt('$' + Copy(Hex, 2, 6), V) then
    Result := Rgb((V shr 16) and $FF, (V shr 8) and $FF, V and $FF)
  else
    Result := Fallback;
end;

function ColorHex(C: TRgb): string;
begin
  Result := '#' + LowerCase(IntToHex(RgbRed(C), 2) + IntToHex(RgbGreen(C), 2) + IntToHex(RgbBlue(C), 2));
end;

function Linear(V: Double): Double;
begin
  if V <= 0.03928 then
    Result := V / 12.92
  else
    Result := Power((V + 0.055) / 1.055, 2.4);
end;

function Luminance(C: TRgb): Double;
begin
  Result := 0.2126 * Linear(RgbRed(C) / 255) + 0.7152 * Linear(RgbGreen(C) / 255) +
            0.0722 * Linear(RgbBlue(C) / 255);
end;

{ QColor::darker(Factor): HSV value divided by Factor/100. }
function Darker(C: TRgb; Factor: Integer): TRgb;
var
  R, G, B, Mx, Mn, V, S, H, F, P, Q, T: Double;
  Sector: Integer;
begin
  R := RgbRed(C) / 255;
  G := RgbGreen(C) / 255;
  B := RgbBlue(C) / 255;
  Mx := Max(R, Max(G, B));
  Mn := Min(R, Min(G, B));
  V := Mx;
  if Mx = 0 then S := 0 else S := (Mx - Mn) / Mx;
  if Mx = Mn then
    H := 0
  else if Mx = R then
    H := (G - B) / (Mx - Mn)
  else if Mx = G then
    H := 2 + (B - R) / (Mx - Mn)
  else
    H := 4 + (R - G) / (Mx - Mn);
  H := H * 60;
  if H < 0 then
    H := H + 360;
  V := V * 100 / Factor;
  Sector := Trunc(H / 60) mod 6;
  F := H / 60 - Trunc(H / 60);
  P := V * (1 - S);
  Q := V * (1 - S * F);
  T := V * (1 - S * (1 - F));
  case Sector of
    0: begin R := V; G := T; B := P; end;
    1: begin R := Q; G := V; B := P; end;
    2: begin R := P; G := V; B := T; end;
    3: begin R := P; G := Q; B := V; end;
    4: begin R := T; G := P; B := V; end;
  else
    begin R := V; G := P; B := Q; end;
  end;
  Result := Rgb(Round(R * 255), Round(G * 255), Round(B * 255));
end;

function ReadableAccent(Accent: TRgb; Dark: Boolean): TRgb;
var
  I: Integer;
begin
  Result := Accent;
  if Dark then
    Exit;
  I := 0;
  while (I < 20) and (Luminance(Result) > 0.3) do
  begin
    Result := Darker(Result, 115);
    Inc(I);
  end;
end;

function ForegroundOn(C: TRgb): TRgb;
begin
  if Luminance(C) > 0.179 then
    Result := Rgb($11, $11, $11)
  else
    Result := Rgb($FF, $FF, $FF);
end;

function ReadOmarchyAccent(const Path: string): string;
var
  Text, Line: string;
  Lines: TStringList;
  I: Integer;
begin
  Result := '';
  if not ReadTextFile(Path, Text) then
    Exit;
  Lines := TStringList.Create;
  try
    Lines.Text := Text;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[I]);
      if Copy(Line, 1, 6) <> 'accent' then
        Continue;
      Line := TrimLeft(Copy(Line, 7, MaxInt));
      if Copy(Line, 1, 1) <> '=' then
        Continue;
      Line := Trim(Copy(Line, 2, MaxInt));
      if (Length(Line) >= 9) and (Line[1] in ['"', '''']) and (Line[2] = '#') and (Line[9] = Line[1]) then
      begin
        Result := Copy(Line, 2, 7);
        if HexColor(Result, -1) = -1 then
          Result := ''
        else
          Exit;
      end;
    end;
  finally
    Lines.Free;
  end;
end;

function ParsePortalScheme(const Output: string): Integer;
var
  P, I: Integer;
begin
  Result := -1;
  P := Pos('uint32 ', Output);
  if P = 0 then
    Exit;
  I := P + 7;
  Result := 0;
  while (I <= Length(Output)) and (Output[I] in ['0'..'9']) do
  begin
    Result := Result * 10 + Ord(Output[I]) - Ord('0');
    Inc(I);
  end;
end;

{ -------------------------------------------------------------- TAppearance }

constructor TAppearance.Create(const SettingsFile: string);
var
  Ini: TIniFile;
  Saved: string;
  Scale: Double;
  F: TFormatSettings;
begin
  FFile := SettingsFile;
  FMode := 'system';
  FSystemDark := True;  { no portal answer: dark, the look of Omarchy's apps }
  FFontScale := 1.0;
  FDefaultFontScale := 1.0;
  FAccentHex := '#FFD60A';
  if (FFile <> '') and FileExists(FFile) then
  begin
    Ini := TIniFile.Create(FFile);
    try
      Saved := Ini.ReadString('appearance', 'mode', '');
      if (Saved = 'dark') or (Saved = 'light') or (Saved = 'system') then
        FMode := Saved;
      F := DefaultFormatSettings;
      F.DecimalSeparator := '.';
      Scale := StrToFloatDef(Ini.ReadString('appearance', 'fontScale', ''), 0, F);
      if (Scale >= 0.5) and (Scale <= 2.0) then
      begin
        FFontScale := Scale;
        FFontScaleSaved := True;
      end;
    finally
      Ini.Free;
    end;
  end;
end;

procedure TAppearance.Changed;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TAppearance.Save(const Key, Value: string);
var
  Ini: TIniFile;
begin
  if FFile = '' then
    Exit;
  ForceDirectories(ExtractFileDir(FFile));
  Ini := TIniFile.Create(FFile);
  try
    Ini.WriteString('appearance', Key, Value);
    Ini.UpdateFile;
  finally
    Ini.Free;
  end;
end;

procedure TAppearance.Remove(const Key: string);
var
  Ini: TIniFile;
begin
  if (FFile = '') or not FileExists(FFile) then
    Exit;
  Ini := TIniFile.Create(FFile);
  try
    Ini.DeleteKey('appearance', Key);
    Ini.UpdateFile;
  finally
    Ini.Free;
  end;
end;

procedure TAppearance.SetMode(const Mode: string);
begin
  if (Mode = FMode) or not ((Mode = 'dark') or (Mode = 'light') or (Mode = 'system')) then
    Exit;
  FMode := Mode;
  Save('mode', Mode);
  Changed;
end;

procedure TAppearance.SetSystemScheme(Scheme: Integer);
var
  D: Boolean;
begin
  D := Scheme <> 2;
  if D = FSystemDark then
    Exit;
  FSystemDark := D;
  Changed;
end;

procedure TAppearance.SetDefaultFontScale(Scale: Double);
begin
  FDefaultFontScale := Scale;
  if not FFontScaleSaved and not SameValue(FFontScale, Scale) then
  begin
    FFontScale := Scale;
    Changed;
  end;
end;

procedure TAppearance.SetFontScale(Scale: Double);
var
  F: TFormatSettings;
begin
  Scale := Round(Scale * 100) / 100;
  if Scale < 0.5 then Scale := 0.5;
  if Scale > 2.0 then Scale := 2.0;
  if SameValue(Scale, FFontScale) then
    Exit;
  FFontScale := Scale;
  FFontScaleSaved := True;
  F := DefaultFormatSettings;
  F.DecimalSeparator := '.';
  Save('fontScale', FloatToStr(Scale, F));
  Changed;
end;

procedure TAppearance.Zoom(Steps: Integer);
begin
  SetFontScale(FFontScale + Steps * 0.05);
end;

procedure TAppearance.ResetZoom;
begin
  Remove('fontScale');
  FFontScaleSaved := False;
  if not SameValue(FFontScale, FDefaultFontScale) then
  begin
    FFontScale := FDefaultFontScale;
    Changed;
  end;
end;

procedure TAppearance.SetAccent(const Hex: string);
begin
  if (Hex = '') or (Hex = FAccentHex) then
    Exit;
  FAccentHex := Hex;
  Changed;
end;

function TAppearance.Dark: Boolean;
begin
  if FMode = 'dark' then
    Result := True
  else if FMode = 'light' then
    Result := False
  else
    Result := FSystemDark;
end;

function TAppearance.Palette: TPalette;
var
  D: Boolean;
begin
  D := Dark;
  if D then
  begin
    Result.Window := HexColor('#0e0e10', 0);
    Result.Panel := HexColor('#16161a', 0);
    Result.Raised := HexColor('#1f1f25', 0);
    Result.Line := HexColor('#2a2a32', 0);
    Result.Text := HexColor('#e6e6e9', 0);
    Result.Dim := HexColor('#8b8b96', 0);
    Result.Published_ := HexColor('#7bd88f', 0);
    Result.Draft := HexColor('#ffb454', 0);
    Result.Warn := HexColor('#ffb454', 0);
    Result.Error := HexColor('#ff6b6b', 0);
    Result.ErrorBackground := HexColor('#3a1d1d', 0);
  end
  else
  begin
    Result.Window := HexColor('#f7f7f8', 0);
    Result.Panel := HexColor('#ececef', 0);
    Result.Raised := HexColor('#ffffff', 0);
    Result.Line := HexColor('#d6d6dc', 0);
    Result.Text := HexColor('#1c1c21', 0);
    Result.Dim := HexColor('#62626e', 0);
    Result.Published_ := HexColor('#1d7a35', 0);
    Result.Draft := HexColor('#a85a00', 0);
    Result.Warn := HexColor('#a85a00', 0);
    Result.Error := HexColor('#c62828', 0);
    Result.ErrorBackground := HexColor('#fbe3e3', 0);
  end;
  Result.Accent := ReadableAccent(HexColor(FAccentHex, HexColor('#FFD60A', 0)), D);
  Result.AccentForeground := ForegroundOn(Result.Accent);
end;

function TAppearance.Pt(Base: Double): Integer;
begin
  Result := Max(1, Round(Base * FFontScale));
end;

end.
