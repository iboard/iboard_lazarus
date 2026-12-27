{ English and German, following Omarchy's language (~/.config/omarchy/language,
  one code on the first line; anything else, or no file, is English).
  Strings are written in English in the code and looked up here. The
  command words of the palette stay English in every language. No LCL. }
unit IbI18n;

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

{ The language code in an Omarchy language file, "en" when there is none. }
function ReadLanguage(const Path: string): string;

procedure SetLanguage(const Code: string);
function Language: string;

{ S in the current language; S itself when there is no translation. }
function Tr(const S: string): string;
{ Tr(S) with Format arguments. }
function TrF(const S: string; const Args: array of const): string;

function HasTranslation(const S: string): Boolean;

{ '' when the German table is in CompareStr order, else the first entry out
  of order. }
function TranslationOrderError: string;

{ "1 post" / "3 posts, more below" and their German forms. }
function PostCountText(N: Integer; More: Boolean): string;

implementation

{$I ibi18n_de.inc}

var
  Lang: string = 'en';

function ReadLanguage(const Path: string): string;
var
  F: TextFile;
  Line: string;
  I, Dash: Integer;
  Ok: Boolean;
begin
  Result := 'en';
  if not FileExists(Path) then
    Exit;
  try
    AssignFile(F, Path);
    Reset(F);
    try
      if Eof(F) then
        Exit;
      ReadLn(F, Line);
    finally
      CloseFile(F);
    end;
  except
    Exit;
  end;
  Line := Trim(Line);
  // [a-z]{2,3}(-[A-Za-z]{2})?
  Dash := Pos('-', Line);
  if Dash = 0 then
    Dash := Length(Line) + 1;
  Ok := (Dash - 1 in [2, 3]) and ((Dash > Length(Line)) or (Length(Line) - Dash = 2));
  for I := 1 to Length(Line) do
    if I < Dash then
      Ok := Ok and (Line[I] in ['a'..'z'])
    else if I > Dash then
      Ok := Ok and (Line[I] in ['A'..'Z', 'a'..'z']);
  if Ok then
    Result := Line;
end;

procedure SetLanguage(const Code: string);
begin
  if Copy(Code, 1, 2) = 'de' then
    Lang := 'de'
  else
    Lang := 'en';
end;

function Language: string;
begin
  Result := Lang;
end;

function Lookup(const S: string; out De: string): Boolean;
var
  Lo, Hi, Mid, C: Integer;
begin
  { German is sorted by the English text, see ibi18n_de.inc }
  Lo := 0;
  Hi := High(German);
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    C := CompareStr(German[Mid].En, S);
    if C = 0 then
    begin
      De := German[Mid].De;
      Exit(True);
    end;
    if C < 0 then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
  De := '';
  Result := False;
end;

function Tr(const S: string): string;
var
  De: string;
begin
  if (Lang = 'de') and Lookup(S, De) then
    Result := De
  else
    Result := S;
end;

function TrF(const S: string; const Args: array of const): string;
begin
  Result := Format(Tr(S), Args);
end;

function HasTranslation(const S: string): Boolean;
var
  De: string;
begin
  Result := Lookup(S, De);
end;

function TranslationOrderError: string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to High(German) do
    if CompareStr(German[I - 1].En, German[I].En) >= 0 then
      Exit(German[I].En);
end;

function PostCountText(N: Integer; More: Boolean): string;
begin
  if Lang = 'de' then
  begin
    if N = 1 then Result := '1 Beitrag' else Result := IntToStr(N) + ' Beiträge';
    if More then Result := Result + ', weitere unten';
  end
  else
  begin
    if N = 1 then Result := '1 post' else Result := IntToStr(N) + ' posts';
    if More then Result := Result + ', more below';
  end;
end;

end.
