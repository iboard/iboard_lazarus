{ Small string, URL and file helpers shared by the other units. No LCL. }
unit IbUtil;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes;

{ &, <, >, " as HTML entities. }
function HtmlEscape(const S: string): string;

{ Percent-encodes everything but A-Z a-z 0-9 - . _ ~ (like
  QUrl::toPercentEncoding), so '+' and blanks survive Plug's decoding. }
function PercentEncode(const S: string): string;

{ Dir/Name, with "-1", "-2", ... before the extension while that exists.
  Only the last path component of Name counts. }
function UniquePath(const Dir, RawName: string): string;

{ Link resolved against the blog URL: absolute links stay, "/x" and "x"
  become Base + "/x". }
function AbsoluteUrl(const Base, Link: string): string;

{ Scheme, host and port of Url equal those of Base. }
function SameOrigin(const Url, Base: string): Boolean;

function ReadTextFile(const Path: string; out Text: string): Boolean;
function WriteTextFile(const Path, Text: string): Boolean;

{ Collapses runs of white space to one blank and trims. }
function Simplified(const S: string): string;

{ The words of S split at runs of the given characters. }
function SplitWords(const S: string; const Seps: TSysCharSet): TStringArray;

function JoinStrings(const Items: array of string; const Sep: string): string;

{ A unique file name in Dir: Prefix.XXXXXX.md, created empty. }
function TempFileName(const Dir, Prefix: string): string;

implementation

function HtmlEscape(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    case S[I] of
      '&': Result := Result + '&amp;';
      '<': Result := Result + '&lt;';
      '>': Result := Result + '&gt;';
      '"': Result := Result + '&quot;';
    else
      Result := Result + S[I];
    end;
end;

function PercentEncode(const S: string): string;
const
  Hex = '0123456789ABCDEF';
var
  I: Integer;
  C: Char;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    C := S[I];
    if C in ['A'..'Z', 'a'..'z', '0'..'9', '-', '.', '_', '~'] then
      Result := Result + C
    else
      Result := Result + '%' + Hex[Ord(C) shr 4 + 1] + Hex[Ord(C) and 15 + 1];
  end;
end;

function UniquePath(const Dir, RawName: string): string;
var
  Name, Base, Ext: string;
  N: Integer;
begin
  Name := RawName;
  while (Name <> '') and (Pos('/', Name) > 0) do
    Delete(Name, 1, Pos('/', Name));
  if (Name = '') or (Name = '.') or (Name = '..') then
    Name := 'download';
  Ext := ExtractFileExt(Name);
  if Ext = Name then
    Ext := '';  { ".bashrc" has no extension }
  Base := Copy(Name, 1, Length(Name) - Length(Ext));
  Result := IncludeTrailingPathDelimiter(Dir) + Name;
  N := 1;
  while FileExists(Result) or DirectoryExists(Result) do
  begin
    Result := Format('%s%s-%d%s', [IncludeTrailingPathDelimiter(Dir), Base, N, Ext]);
    Inc(N);
  end;
end;

function HasScheme(const Link: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to Length(Link) do
    case Link[I] of
      'A'..'Z', 'a'..'z', '0'..'9', '+', '-', '.': ;
      ':': Exit(I > 1);
    else
      Exit;
    end;
end;

function AbsoluteUrl(const Base, Link: string): string;
begin
  if HasScheme(Link) then
    Result := Link
  else if Copy(Link, 1, 2) = '//' then
    Result := Copy(Base, 1, Pos(':', Base)) + Link
  else if Copy(Link, 1, 1) = '/' then
    Result := Base + Link
  else
    Result := Base + '/' + Link;
end;

function Origin(const Url: string): string;
var
  P, I: Integer;
begin
  P := Pos('://', Url);
  if P = 0 then
    Exit('');
  I := P + 3;
  while (I <= Length(Url)) and not (Url[I] in ['/', '?', '#']) do
    Inc(I);
  Result := LowerCase(Copy(Url, 1, I - 1));
end;

function SameOrigin(const Url, Base: string): Boolean;
begin
  Result := (Origin(Url) <> '') and (Origin(Url) = Origin(Base));
end;

function ReadTextFile(const Path: string; out Text: string): Boolean;
var
  S: TFileStream;
begin
  Text := '';
  Result := False;
  try
    S := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      SetLength(Text, S.Size);
      if S.Size > 0 then
        S.ReadBuffer(Text[1], S.Size);
      Result := True;
    finally
      S.Free;
    end;
  except
    Text := '';
  end;
end;

function WriteTextFile(const Path, Text: string): Boolean;
var
  S: TFileStream;
begin
  Result := False;
  try
    S := TFileStream.Create(Path, fmCreate);
    try
      if Text <> '' then
        S.WriteBuffer(Text[1], Length(Text));
      Result := True;
    finally
      S.Free;
    end;
  except
  end;
end;

function Simplified(const S: string): string;
var
  I: Integer;
  Blank: Boolean;
begin
  Result := '';
  Blank := False;
  for I := 1 to Length(S) do
    if S[I] in [' ', #9, #10, #13, #12, #11] then
      Blank := Result <> ''
    else
    begin
      if Blank then
        Result := Result + ' ';
      Blank := False;
      Result := Result + S[I];
    end;
end;

function SplitWords(const S: string; const Seps: TSysCharSet): TStringArray;
var
  I, Start, N: Integer;
begin
  Result := nil;
  N := 0;
  I := 1;
  while I <= Length(S) do
  begin
    while (I <= Length(S)) and (S[I] in Seps) do
      Inc(I);
    Start := I;
    while (I <= Length(S)) and not (S[I] in Seps) do
      Inc(I);
    if I > Start then
    begin
      SetLength(Result, N + 1);
      Result[N] := Copy(S, Start, I - Start);
      Inc(N);
    end;
  end;
end;

function JoinStrings(const Items: array of string; const Sep: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Items) do
  begin
    if I > 0 then
      Result := Result + Sep;
    Result := Result + Items[I];
  end;
end;

function TempFileName(const Dir, Prefix: string): string;
const
  Chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
var
  I, Tries: Integer;
  Suffix: string;
  H: THandle;
begin
  Randomize;
  for Tries := 1 to 100 do
  begin
    Suffix := '';
    for I := 1 to 6 do
      Suffix := Suffix + Chars[Random(Length(Chars)) + 1];
    Result := IncludeTrailingPathDelimiter(Dir) + Prefix + '.' + Suffix + '.md';
    if FileExists(Result) then
      Continue;
    H := FileCreate(Result, fmShareExclusive, &600);
    if H <> THandle(-1) then
    begin
      FileClose(H);
      Exit;
    end;
  end;
  Result := '';
end;

end.
