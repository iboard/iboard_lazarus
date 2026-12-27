{ Settings shared with post-article, iboard-tui and iboard-qt:
  ~/.config/iboard-blog/config (IBOARD_URL=..., IBOARD_TOKEN=...), overridden
  by the environment, and -c/-u on the command line. The token is never taken
  from the command line. }
unit IbConfig;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes;

const
  FontScaleKey = 'IBOARD_LAZARUS_FONT_SCALE';

type
  TIbConfig = record
    Path: string;
    Url: string;
    Token: string;
    PostArticle: string;   { path of post-article, empty when not found }
    TmpDir: string;
    FontScale: Double;     { 0.5 to 2.0 }
    Error: string;         { set when the config is unusable }
    Warning: string;       { set for a value that was ignored }
    Help: Boolean;
    Version: Boolean;
    Screenshot: string;    { --screenshot FILE: render, save a PNG, quit }
  end;

{ Parses Args (without argv[0]) against Env (NAME=VALUE lines). Never exits. }
function LoadConfig(const Args: array of string; Env: TStrings): TIbConfig;

{ The process environment as NAME=VALUE lines; the caller frees it. }
function ProcessEnvironment: TStringList;

function ConfigOk(const C: TIbConfig): Boolean;

{ Value of Key in a config file, empty if absent. The file is parsed, not
  sourced: the last value wins and one level of quotes is removed. }
function FileValue(const Path, Key: string): string;

{ "0.85" or "0,85" as a font scale; 0 when it is not a number in 0.5..2.0. }
function ParseFontScale(const Value: string): Double;

{ The first executable called Name in the colon-separated Path list. }
function FindInPath(const Name, Path: string): string;

function Usage: string;

implementation

uses
  IbUtil;

function ProcessEnvironment: TStringList;
var
  I: Integer;
begin
  Result := TStringList.Create;
  for I := 1 to GetEnvironmentVariableCount do
    Result.Add(GetEnvironmentString(I));
end;

function ConfigOk(const C: TIbConfig): Boolean;
begin
  Result := C.Error = '';
end;

function FileValue(const Path, Key: string): string;
var
  Text, Line: string;
  Lines: TStringList;
  I, Eq: Integer;
begin
  Result := '';
  if not ReadTextFile(Path, Text) then
    Exit;
  Lines := TStringList.Create;
  try
    Lines.Text := Text;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := TrimLeft(Lines[I]);
      Eq := Pos('=', Line);
      if (Eq > 0) and (Copy(Line, 1, Eq - 1) = Key) then
        Result := Copy(Line, Eq + 1, MaxInt);
    end;
  finally
    Lines.Free;
  end;
  if (Length(Result) >= 2) and
     (((Result[1] = '"') and (Result[Length(Result)] = '"')) or
      ((Result[1] = '''') and (Result[Length(Result)] = ''''))) then
    Result := Copy(Result, 2, Length(Result) - 2);
end;

function ParseFontScale(const Value: string): Double;
var
  V: string;
  F: TFormatSettings;
begin
  V := StringReplace(Trim(Value), ',', '.', [rfReplaceAll]);
  F := DefaultFormatSettings;
  F.DecimalSeparator := '.';
  if TryStrToFloat(V, Result, F) and (Result >= 0.5) and (Result <= 2.0) then
    Exit;
  Result := 0;
end;

function FindInPath(const Name, Path: string): string;
var
  Dirs: TStringArray;
  I: Integer;
begin
  Dirs := SplitWords(Path, [':']);
  for I := 0 to High(Dirs) do
  begin
    Result := IncludeTrailingPathDelimiter(Dirs[I]) + Name;
    if FileExists(Result) and (FileGetAttr(Result) and faDirectory = 0) then
      Exit;
  end;
  Result := '';
end;

function Usage: string;
begin
  Result :=
    'Usage: iboard-lazarus [-c CONFIG] [-u URL]' + LineEnding +
    LineEnding +
    'Desktop client for an iboard blog.' + LineEnding +
    LineEnding +
    '  -c, --config FILE   config file (default: ~/.config/iboard-blog/config)' + LineEnding +
    '  -u, --url URL       blog URL, overrides IBOARD_URL' + LineEnding +
    '  -h, --help          this help' + LineEnding +
    '  -V, --version       print version' + LineEnding +
    LineEnding +
    FontScaleKey + '=0.85 (environment or config file) scales the' + LineEnding +
    'text, 0.5 to 2.0.' + LineEnding +
    LineEnding +
    'The token is read from IBOARD_TOKEN or the config file, never from the' + LineEnding +
    'command line. With -c the file wins over IBOARD_URL/IBOARD_TOKEN.' + LineEnding;
end;

function FirstOf(const Values: array of string): string;
var
  I: Integer;
begin
  for I := 0 to High(Values) do
    if Values[I] <> '' then
      Exit(Values[I]);
  Result := '';
end;

function LoadConfig(const Args: array of string; Env: TStrings): TIbConfig;
var
  I: Integer;
  A, CliUrl, Url, Scale: string;
  Explicit: Boolean;

  function Next: string;
  begin
    Inc(I);
    if I <= High(Args) then
      Result := Args[I]
    else
      Result := '';
  end;

begin
  Result := Default(TIbConfig);
  Result.FontScale := 1.0;
  Result.Path := FirstOf([Env.Values['IBOARD_CONFIG'],
                          Env.Values['HOME'] + '/.config/iboard-blog/config']);
  CliUrl := '';
  Explicit := False;

  I := 0;
  while I <= High(Args) do
  begin
    A := Args[I];
    if (A = '-c') or (A = '--config') then
    begin
      Result.Path := Next;
      Explicit := True;
    end
    else if (A = '-u') or (A = '--url') then
      CliUrl := Next
    else if (A = '-h') or (A = '--help') then
    begin
      Result.Help := True;
      Exit;
    end
    else if (A = '-V') or (A = '--version') then
    begin
      Result.Version := True;
      Exit;
    end
    else if A = '--screenshot' then
      Result.Screenshot := Next
    else
    begin
      Result.Error := Format('unknown argument: %s (try --help)', [A]);
      Exit;
    end;
    Inc(I);
  end;

  { An explicit -c wins over the environment, so a production token exported
    in the shell never travels to the server named in a dev config. }
  if Explicit then
  begin
    if not FileExists(Result.Path) then
    begin
      Result.Error := Format('cannot read config: %s', [Result.Path]);
      Exit;
    end;
    Url := FirstOf([CliUrl, FileValue(Result.Path, 'IBOARD_URL')]);
    Result.Token := FileValue(Result.Path, 'IBOARD_TOKEN');
    Scale := FileValue(Result.Path, FontScaleKey);
  end
  else
  begin
    Url := FirstOf([CliUrl, Env.Values['IBOARD_URL'], FileValue(Result.Path, 'IBOARD_URL')]);
    Result.Token := FirstOf([Env.Values['IBOARD_TOKEN'], FileValue(Result.Path, 'IBOARD_TOKEN')]);
    Scale := FirstOf([Env.Values[FontScaleKey], FileValue(Result.Path, FontScaleKey)]);
  end;

  if Trim(Scale) <> '' then
  begin
    Result.FontScale := ParseFontScale(Scale);
    if Result.FontScale = 0 then
    begin
      Result.Warning := Format('%s=%s ignored — use a number from 0.5 to 2.0', [FontScaleKey, Scale]);
      Result.FontScale := 1.0;
    end;
  end;

  while (Url <> '') and (Url[Length(Url)] = '/') do
    SetLength(Url, Length(Url) - 1);
  Result.Url := Url;

  Result.PostArticle := Env.Values['IBOARD_POST_ARTICLE'];
  if Result.PostArticle = '' then
    Result.PostArticle := FindInPath('post-article', Env.Values['PATH']);
  Result.TmpDir := FirstOf([Env.Values['XDG_RUNTIME_DIR'], '/tmp']);

  if Result.Url = '' then
    Result.Error := Format('no blog URL — set IBOARD_URL in %s', [Result.Path])
  else if Result.Token = '' then
    Result.Error := Format('no API token — set IBOARD_TOKEN in %s', [Result.Path])
  else if (Pos(#13, Result.Token) > 0) or (Pos(#10, Result.Token) > 0) then
    Result.Error := 'the API token contains a line break';
end;

end.
