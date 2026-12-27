{ Markdown (the GitHub subset posts use) as HTML for TIpHtmlPanel: ATX and
  setext headings, paragraphs, hard breaks, fenced and indented code, block
  quotes, nested lists, pipe tables, rules, emphasis, strikethrough, code
  spans, links, images, autolinks and raw HTML. No LCL. }
unit IbMarkdown;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes;

function MarkdownToHtml(const Markdown: string): string;

{ One line of Markdown inline syntax as HTML. }
function InlineToHtml(const Text: string): string;

implementation

uses
  IbUtil;

type
  TLines = array of string;

function RenderBlocks(const L: TLines): string; forward;

{ ---------------------------------------------------------------- helpers }

function Indent(const S: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(S) do
    case S[I] of
      ' ': Inc(Result);
      #9: Inc(Result, 4 - Result mod 4);
    else
      Exit;
    end;
end;

function IsBlank(const S: string): Boolean;
begin
  Result := Trim(S) = '';
end;

{ S without its first N columns of indentation. }
function Dedent(const S: string; N: Integer): string;
var
  I, Col: Integer;
begin
  I := 1;
  Col := 0;
  while (I <= Length(S)) and (Col < N) and (S[I] in [' ', #9]) do
  begin
    if S[I] = #9 then
      Col := Col + 4 - Col mod 4
    else
      Inc(Col);
    Inc(I);
  end;
  Result := Copy(S, I, MaxInt);
end;

function SliceLines(const L: TLines; First, Last: Integer): TLines;
var
  I: Integer;
begin
  Result := nil;
  if Last < First then
    Exit;
  SetLength(Result, Last - First + 1);
  for I := First to Last do
    Result[I - First] := L[I];
end;

function SplitLines(const Text: string): TLines;
var
  I, Start, N: Integer;
  S: string;
begin
  Result := nil;
  N := 0;
  Start := 1;
  for I := 1 to Length(Text) + 1 do
    if (I > Length(Text)) or (Text[I] = #10) then
    begin
      S := Copy(Text, Start, I - Start);
      if (S <> '') and (S[Length(S)] = #13) then
        SetLength(S, Length(S) - 1);
      SetLength(Result, N + 1);
      Result[N] := S;
      Inc(N);
      Start := I + 1;
    end;
end;

{ --------------------------------------------------------------- inlines }

function IsPunct(C: Char): Boolean;
begin
  Result := C in ['!', '"', '#', '$', '%', '&', '''', '(', ')', '*', '+', ',', '-', '.', '/',
                  ':', ';', '<', '=', '>', '?', '@', '[', '\', ']', '^', '_', '`', '{', '|',
                  '}', '~'];
end;

function IsWordChar(C: Char): Boolean;
begin
  Result := (C in ['A'..'Z', 'a'..'z', '0'..'9']) or (Ord(C) >= 128);
end;

{ The position of the ']' that closes the '[' at Open, or 0. }
function MatchBracket(const S: string; Open: Integer): Integer;
var
  I, Depth: Integer;
begin
  Depth := 0;
  I := Open;
  while I <= Length(S) do
  begin
    case S[I] of
      '\': Inc(I);
      '[': Inc(Depth);
      ']':
        begin
          Dec(Depth);
          if Depth = 0 then
            Exit(I);
        end;
      '`':
        begin
          { skip code spans, brackets in them do not count }
          while (I < Length(S)) and (S[I + 1] <> '`') do
            Inc(I);
          Inc(I);
        end;
    end;
    Inc(I);
  end;
  Result := 0;
end;

{ Parses "(url "title")" at P; on success sets Url, Title and Stop (the
  position after ')'). }
function ParseDestination(const S: string; P: Integer; out Url, Title: string; out Stop: Integer): Boolean;
var
  I, Depth: Integer;
  Q: Char;
begin
  Result := False;
  Url := '';
  Title := '';
  if (P > Length(S)) or (S[P] <> '(') then
    Exit;
  I := P + 1;
  while (I <= Length(S)) and (S[I] = ' ') do
    Inc(I);
  if (I <= Length(S)) and (S[I] = '<') then
  begin
    Inc(I);
    while (I <= Length(S)) and (S[I] <> '>') do
    begin
      Url := Url + S[I];
      Inc(I);
    end;
    Inc(I);
  end
  else
  begin
    Depth := 0;
    while (I <= Length(S)) and not (S[I] in [' ', #9]) do
    begin
      if S[I] = '(' then
        Inc(Depth)
      else if S[I] = ')' then
      begin
        if Depth = 0 then
          Break;
        Dec(Depth);
      end;
      Url := Url + S[I];
      Inc(I);
    end;
  end;
  while (I <= Length(S)) and (S[I] = ' ') do
    Inc(I);
  if (I <= Length(S)) and (S[I] in ['"', '''']) then
  begin
    Q := S[I];
    Inc(I);
    while (I <= Length(S)) and (S[I] <> Q) do
    begin
      Title := Title + S[I];
      Inc(I);
    end;
    Inc(I);
    while (I <= Length(S)) and (S[I] = ' ') do
      Inc(I);
  end;
  if (I <= Length(S)) and (S[I] = ')') then
  begin
    Stop := I + 1;
    Result := True;
  end;
end;

{ A raw HTML tag at P ("<a href=...>", "</b>", "<!-- -->"): its length or 0. }
function HtmlTagLength(const S: string; P: Integer): Integer;
var
  I: Integer;
  Q: Char;
begin
  Result := 0;
  if (P >= Length(S)) or (S[P] <> '<') then
    Exit;
  if Copy(S, P, 4) = '<!--' then
  begin
    I := Pos('-->', Copy(S, P + 4, MaxInt));
    if I > 0 then
      Result := I + 6;
    Exit;
  end;
  I := P + 1;
  if (I <= Length(S)) and (S[I] = '/') then
    Inc(I);
  if (I > Length(S)) or not (S[I] in ['A'..'Z', 'a'..'z']) then
    Exit;
  while (I <= Length(S)) and (S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '-']) do
    Inc(I);
  if (I <= Length(S)) and not (S[I] in [' ', #9, #10, '/', '>']) then
    Exit;
  while I <= Length(S) do
  begin
    if S[I] in ['"', ''''] then
    begin
      Q := S[I];
      Inc(I);
      while (I <= Length(S)) and (S[I] <> Q) do
        Inc(I);
    end
    else if S[I] = '>' then
      Exit(I - P + 1)
    else if S[I] = '<' then
      Exit;
    Inc(I);
  end;
end;

function IsEntity(const S: string; P: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  I := P + 1;
  if (I <= Length(S)) and (S[I] = '#') then
  begin
    Inc(I);
    if (I <= Length(S)) and (S[I] in ['x', 'X']) then
      Inc(I);
  end;
  while (I <= Length(S)) and (S[I] in ['A'..'Z', 'a'..'z', '0'..'9']) do
    Inc(I);
  Result := (I > P + 1) and (I <= Length(S)) and (S[I] = ';') and (I - P <= 32);
end;

{ The closing delimiter Delim for an opener at P, or 0. A closer is not
  preceded by white space; "_" closers are not followed by a word char. }
function FindCloser(const S, Delim: string; P: Integer): Integer;
var
  I: Integer;
begin
  I := P + Length(Delim);
  while I <= Length(S) - Length(Delim) + 1 do
  begin
    if S[I] = '\' then
      Inc(I)
    else if S[I] = '`' then
    begin
      while (I < Length(S)) and (S[I + 1] <> '`') do
        Inc(I);
      Inc(I);
    end
    else if (Copy(S, I, Length(Delim)) = Delim) and (I > P + Length(Delim)) and
            not (S[I - 1] in [' ', #9, #10]) then
    begin
      if (Delim[1] = '_') and (I + Length(Delim) <= Length(S)) and
         IsWordChar(S[I + Length(Delim)]) then
      begin
        Inc(I);
        Continue;
      end;
      { "**" inside "***x***" style runs: take the outermost match }
      if (Length(Delim) = 1) and (I + 1 <= Length(S)) and (S[I + 1] = Delim[1]) and
         (Copy(S, P, 2) <> Delim + Delim) then
      begin
        Inc(I, 2);
        Continue;
      end;
      Exit(I);
    end;
    Inc(I);
  end;
  Result := 0;
end;

function AutolinkEnd(const S: string; P: Integer): Integer;
var
  I: Integer;
begin
  I := P;
  while (I <= Length(S)) and not (S[I] in [' ', #9, #10, '<', '>', '"']) do
    Inc(I);
  while (I > P) and (S[I - 1] in ['.', ',', ';', ':', '!', '?', ')', '''', '*', '_']) do
    Dec(I);
  Result := I;
end;

function InlineToHtml(const Text: string): string;
var
  S: string;
  I, J, N, Stop, Close: Integer;
  Url, Title, Inner, Delim: string;
  Tag: Integer;
begin
  S := Text;
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    case S[I] of
      '\':
        if (I < Length(S)) and IsPunct(S[I + 1]) then
        begin
          Result := Result + HtmlEscape(S[I + 1]);
          Inc(I, 2);
          Continue;
        end
        else if (I < Length(S)) and (S[I + 1] = #10) then
        begin
          Result := Result + '<br/>'#10;
          Inc(I, 2);
          Continue;
        end;
      '`':
        begin
          N := 0;
          while (I + N <= Length(S)) and (S[I + N] = '`') do
            Inc(N);
          J := I + N;
          Close := 0;
          while J <= Length(S) do
          begin
            if Copy(S, J, N) = StringOfChar('`', N) then
              if ((J + N > Length(S)) or (S[J + N] <> '`')) and (S[J - 1] <> '`') then
              begin
                Close := J;
                Break;
              end;
            Inc(J);
          end;
          if Close > 0 then
          begin
            Inner := Copy(S, I + N, Close - I - N);
            Inner := StringReplace(Inner, #10, ' ', [rfReplaceAll]);
            if (Length(Inner) >= 2) and (Inner[1] = ' ') and (Inner[Length(Inner)] = ' ') and
               (Trim(Inner) <> '') then
              Inner := Copy(Inner, 2, Length(Inner) - 2);
            Result := Result + '<code>' + HtmlEscape(Inner) + '</code>';
            I := Close + N;
            Continue;
          end;
          Result := Result + StringOfChar('`', N);
          Inc(I, N);
          Continue;
        end;
      '!':
        if (I < Length(S)) and (S[I + 1] = '[') then
        begin
          J := MatchBracket(S, I + 1);
          if (J > 0) and ParseDestination(S, J + 1, Url, Title, Stop) then
          begin
            Result := Result + '<img src="' + HtmlEscape(Url) + '" alt="' +
              HtmlEscape(Copy(S, I + 2, J - I - 2)) + '"';
            if Title <> '' then
              Result := Result + ' title="' + HtmlEscape(Title) + '"';
            Result := Result + '/>';
            I := Stop;
            Continue;
          end;
        end;
      '[':
        begin
          J := MatchBracket(S, I);
          if (J > 0) and ParseDestination(S, J + 1, Url, Title, Stop) then
          begin
            Result := Result + '<a href="' + HtmlEscape(Url) + '">' +
              InlineToHtml(Copy(S, I + 1, J - I - 1)) + '</a>';
            I := Stop;
            Continue;
          end;
        end;
      '<':
        begin
          J := I + 1;
          while (J <= Length(S)) and not (S[J] in [' ', '>', '<', #10]) do
            Inc(J);
          if (J <= Length(S)) and (S[J] = '>') and
             ((Pos('http://', Copy(S, I + 1, 7)) = 1) or (Pos('https://', Copy(S, I + 1, 8)) = 1) or
              (Pos('mailto:', Copy(S, I + 1, 7)) = 1)) then
          begin
            Url := Copy(S, I + 1, J - I - 1);
            Result := Result + '<a href="' + HtmlEscape(Url) + '">' + HtmlEscape(Url) + '</a>';
            I := J + 1;
            Continue;
          end;
          Tag := HtmlTagLength(S, I);
          if Tag > 0 then
          begin
            Result := Result + Copy(S, I, Tag);
            Inc(I, Tag);
            Continue;
          end;
        end;
      '&':
        if IsEntity(S, I) then
        begin
          J := I;
          while S[J] <> ';' do
            Inc(J);
          Result := Result + Copy(S, I, J - I + 1);
          I := J + 1;
          Continue;
        end;
      '*', '_', '~':
        begin
          if (S[I] = '~') and (Copy(S, I, 2) <> '~~') then
          begin
            Result := Result + '~';
            Inc(I);
            Continue;
          end;
          if Copy(S, I, 2) = StringOfChar(S[I], 2) then
            Delim := StringOfChar(S[I], 2)
          else
            Delim := S[I];
          { an opener is followed by a non-blank; "_" is not intraword }
          if (I + Length(Delim) <= Length(S)) and not (S[I + Length(Delim)] in [' ', #9, #10]) and
             not ((Delim[1] = '_') and (I > 1) and IsWordChar(S[I - 1])) then
          begin
            Close := FindCloser(S, Delim, I);
            if Close > 0 then
            begin
              Inner := InlineToHtml(Copy(S, I + Length(Delim), Close - I - Length(Delim)));
              if Delim = '~~' then
                Result := Result + '<s>' + Inner + '</s>'
              else if Length(Delim) = 2 then
                Result := Result + '<strong>' + Inner + '</strong>'
              else
                Result := Result + '<em>' + Inner + '</em>';
              I := Close + Length(Delim);
              Continue;
            end;
          end;
          Result := Result + Delim;
          Inc(I, Length(Delim));
          Continue;
        end;
      'h':
        if ((Copy(S, I, 7) = 'http://') or (Copy(S, I, 8) = 'https://')) and
           ((I = 1) or not IsWordChar(S[I - 1])) then
        begin
          J := AutolinkEnd(S, I);
          if J > I + 8 then
          begin
            Url := Copy(S, I, J - I);
            Result := Result + '<a href="' + HtmlEscape(Url) + '">' + HtmlEscape(Url) + '</a>';
            I := J;
            Continue;
          end;
        end;
      #10:
        begin
          if (Length(Result) >= 2) and (Copy(Result, Length(Result) - 1, 2) = '  ') then
          begin
            Result := TrimRight(Result) + '<br/>'#10;
          end
          else
            Result := TrimRight(Result) + #10;
          Inc(I);
          while (I <= Length(S)) and (S[I] = ' ') do
            Inc(I);
          Continue;
        end;
    end;
    Result := Result + HtmlEscape(S[I]);
    Inc(I);
  end;
end;

{ ---------------------------------------------------------------- blocks }

function IsFence(const S: string; out Marker: string): Boolean;
var
  T: string;
  C: Char;
  N: Integer;
begin
  Result := False;
  Marker := '';
  if Indent(S) > 3 then
    Exit;
  T := TrimLeft(S);
  if (T = '') or not (T[1] in ['`', '~']) then
    Exit;
  C := T[1];
  N := 0;
  while (N < Length(T)) and (T[N + 1] = C) do
    Inc(N);
  if N < 3 then
    Exit;
  if (C = '`') and (Pos('`', Copy(T, N + 1, MaxInt)) > 0) then
    Exit;
  Marker := StringOfChar(C, N);
  Result := True;
end;

function HeadingLevel(const S: string; out Text: string): Integer;
var
  T: string;
  N: Integer;
begin
  Result := 0;
  Text := '';
  if Indent(S) > 3 then
    Exit;
  T := TrimLeft(S);
  N := 0;
  while (N < Length(T)) and (T[N + 1] = '#') do
    Inc(N);
  if (N = 0) or (N > 6) or ((N < Length(T)) and not (T[N + 1] in [' ', #9])) then
    Exit;
  Text := Trim(Copy(T, N + 1, MaxInt));
  { an optional closing run of # }
  while (Text <> '') and (Text[Length(Text)] = '#') do
    SetLength(Text, Length(Text) - 1);
  Text := Trim(Text);
  Result := N;
end;

function IsRule(const S: string): Boolean;
var
  T: string;
  C: Char;
  I, N: Integer;
begin
  Result := False;
  if Indent(S) > 3 then
    Exit;
  T := Trim(S);
  if (T = '') or not (T[1] in ['-', '*', '_']) then
    Exit;
  C := T[1];
  N := 0;
  for I := 1 to Length(T) do
    if T[I] = C then
      Inc(N)
    else if not (T[I] in [' ', #9]) then
      Exit;
  Result := N >= 3;
end;

{ A list item marker: sets Ordered, Start (for "3."), and ContentCol, the
  column where the item's text begins. }
function ListMarker(const S: string; out Ordered: Boolean; out Start, ContentCol: Integer): Boolean;
var
  I, Ind, Digits: Integer;
begin
  Result := False;
  Ordered := False;
  Start := 1;
  ContentCol := 0;
  Ind := Indent(S);
  I := 1;
  while (I <= Length(S)) and (S[I] in [' ', #9]) do
    Inc(I);
  if I > Length(S) then
    Exit;
  if S[I] in ['-', '*', '+'] then
  begin
    if (I < Length(S)) and not (S[I + 1] in [' ', #9]) then
      Exit;
    ContentCol := Ind + 2;
  end
  else if S[I] in ['0'..'9'] then
  begin
    Digits := 0;
    while (I + Digits <= Length(S)) and (S[I + Digits] in ['0'..'9']) do
      Inc(Digits);
    if (Digits > 9) or (I + Digits > Length(S)) or not (S[I + Digits] in ['.', ')']) then
      Exit;
    if (I + Digits < Length(S)) and not (S[I + Digits + 1] in [' ', #9]) then
      Exit;
    Ordered := True;
    Start := StrToIntDef(Copy(S, I, Digits), 1);
    ContentCol := Ind + Digits + 2;
  end
  else
    Exit;
  Result := True;
end;

{ The text of a list item line after its marker and one blank. }
function ItemText(const S: string): string;
var
  I: Integer;
begin
  I := 1;
  while (I <= Length(S)) and (S[I] in [' ', #9]) do
    Inc(I);
  if (I <= Length(S)) and (S[I] in ['-', '*', '+']) then
    Inc(I)
  else
  begin
    while (I <= Length(S)) and (S[I] in ['0'..'9']) do
      Inc(I);
    Inc(I);  { . or ) }
  end;
  if (I <= Length(S)) and (S[I] in [' ', #9]) then
    Inc(I);
  Result := Copy(S, I, MaxInt);
end;

function IsTableSeparator(const S: string): Boolean;
var
  T: string;
  I: Integer;
  Dash: Boolean;
begin
  T := Trim(S);
  Result := False;
  if (T = '') or (Pos('-', T) = 0) then
    Exit;
  Dash := False;
  for I := 1 to Length(T) do
    case T[I] of
      '-': Dash := True;
      '|', ':', ' ', #9: ;
    else
      Exit;
    end;
  Result := Dash and ((Pos('|', T) > 0) or (Pos(':', T) > 0));
end;

function TableCells(const S: string): TStringArray;
var
  T, Cell: string;
  I, N: Integer;
begin
  Result := nil;
  T := Trim(S);
  if Copy(T, 1, 1) = '|' then
    Delete(T, 1, 1);
  if (T <> '') and (T[Length(T)] = '|') and ((Length(T) < 2) or (T[Length(T) - 1] <> '\')) then
    SetLength(T, Length(T) - 1);
  N := 0;
  Cell := '';
  I := 1;
  while I <= Length(T) + 1 do
  begin
    if (I > Length(T)) or (T[I] = '|') then
    begin
      SetLength(Result, N + 1);
      Result[N] := Trim(Cell);
      Inc(N);
      Cell := '';
    end
    else if (T[I] = '\') and (I < Length(T)) and (T[I + 1] = '|') then
    begin
      Cell := Cell + '|';
      Inc(I);
    end
    else
      Cell := Cell + T[I];
    Inc(I);
  end;
end;

const
  BlockTags: array[0..24] of string = ('address', 'article', 'aside', 'audio', 'blockquote',
    'br', 'center', 'details', 'div', 'dl', 'figure', 'footer', 'form', 'h1', 'h2', 'h3', 'h4',
    'h5', 'h6', 'hr', 'iframe', 'ol', 'p', 'pre', 'table');
  MoreBlockTags: array[0..3] of string = ('section', 'ul', 'video', 'summary');

function IsHtmlBlockStart(const S: string): Boolean;
var
  T, Name: string;
  I: Integer;
begin
  Result := False;
  if Indent(S) > 3 then
    Exit;
  T := LowerCase(TrimLeft(S));
  if Copy(T, 1, 4) = '<!--' then
    Exit(True);
  if Copy(T, 1, 1) <> '<' then
    Exit;
  I := 2;
  if (I <= Length(T)) and (T[I] = '/') then
    Inc(I);
  Name := '';
  while (I <= Length(T)) and (T[I] in ['a'..'z', '0'..'9']) do
  begin
    Name := Name + T[I];
    Inc(I);
  end;
  if (I <= Length(T)) and not (T[I] in [' ', '>', '/', #9]) then
    Exit;
  for I := 0 to High(BlockTags) do
    if Name = BlockTags[I] then
      Exit(True);
  for I := 0 to High(MoreBlockTags) do
    if Name = MoreBlockTags[I] then
      Exit(True);
end;

{ Starts a block that interrupts a paragraph. }
function StartsBlock(const S: string): Boolean;
var
  M, T: string;
  O: Boolean;
  St, Col: Integer;
begin
  Result := IsFence(S, M) or (HeadingLevel(S, T) > 0) or IsRule(S) or
            ((Indent(S) <= 3) and (Copy(TrimLeft(S), 1, 1) = '>')) or IsHtmlBlockStart(S);
  if not Result and ListMarker(S, O, St, Col) then
    { an ordered list interrupts a paragraph only when it starts at 1, and
      an empty item never does }
    Result := ((not O) or (St = 1)) and (Trim(ItemText(S)) <> '');
end;

function RenderList(const L: TLines; var I: Integer): string;
var
  Ordered, O, Loose, SawBlank: Boolean;
  Start, St, Col, BaseIndent, ItemCol, J, K: Integer;
  Items: array of TLines;
  Item: TLines;
  Body, Tag: string;

  procedure AddLine(const S: string);
  begin
    SetLength(Item, Length(Item) + 1);
    Item[High(Item)] := S;
  end;

  procedure EndItem;
  begin
    if Item <> nil then
    begin
      SetLength(Items, Length(Items) + 1);
      Items[High(Items)] := Item;
    end;
    Item := nil;
  end;

begin
  ListMarker(L[I], Ordered, Start, ItemCol);
  BaseIndent := Indent(L[I]);
  Items := nil;
  Item := nil;
  Loose := False;
  SawBlank := False;
  while I <= High(L) do
  begin
    if IsBlank(L[I]) then
    begin
      { a blank line ends the list unless more of it follows }
      J := I + 1;
      while (J <= High(L)) and IsBlank(L[J]) do
        Inc(J);
      if J > High(L) then
        Break;
      if (Indent(L[J]) >= ItemCol) or
         (ListMarker(L[J], O, St, Col) and (O = Ordered) and (Indent(L[J]) < ItemCol)
          and (Indent(L[J]) >= BaseIndent)) then
      begin
        if Indent(L[J]) < ItemCol then
          Loose := True
        else
          SawBlank := True;
        for K := I to J - 1 do
          AddLine('');
        I := J;
        Continue;
      end;
      Break;
    end;
    if (Indent(L[I]) < ItemCol) and ListMarker(L[I], O, St, Col) and (Indent(L[I]) >= BaseIndent)
       and (Indent(L[I]) <= BaseIndent + 3) then
    begin
      if O <> Ordered then
        Break;
      EndItem;
      ItemCol := Col;
      AddLine(ItemText(L[I]));
    end
    else if Indent(L[I]) >= ItemCol then
      AddLine(Dedent(L[I], ItemCol))
    else if (Item <> nil) and not IsBlank(Item[High(Item)]) and not StartsBlock(L[I]) then
      AddLine(Trim(L[I]))  { lazy continuation of the item's paragraph }
    else
      Break;
    Inc(I);
  end;
  EndItem;
  { a blank line between blocks inside an item also makes the list loose }
  if SawBlank then
    for J := 0 to High(Items) do
    begin
      for K := 1 to High(Items[J]) - 1 do
        if IsBlank(Items[J][K]) and not IsBlank(Items[J][K + 1]) and not IsBlank(Items[J][K - 1])
           and (Indent(Items[J][K + 1]) = 0) and not ListMarker(Items[J][K + 1], O, St, Col) then
          Loose := True;
    end;

  if Ordered then
  begin
    Tag := 'ol';
    if Start <> 1 then
      Result := '<ol start="' + IntToStr(Start) + '">'#10
    else
      Result := '<ol>'#10;
  end
  else
  begin
    Tag := 'ul';
    Result := '<ul>'#10;
  end;
  for J := 0 to High(Items) do
  begin
    { trailing blank lines of an item do not count }
    K := High(Items[J]);
    while (K >= 0) and IsBlank(Items[J][K]) do
      Dec(K);
    Body := RenderBlocks(SliceLines(Items[J], 0, K));
    if not Loose then
    begin
      { tight: the paragraphs lose their <p> }
      Body := StringReplace(Body, '<p>', '', [rfReplaceAll]);
      Body := StringReplace(Body, '</p>', '', [rfReplaceAll]);
    end;
    Result := Result + '<li>' + Trim(Body) + '</li>'#10;
  end;
  Result := Result + '</' + Tag + '>'#10;
end;

function RenderBlocks(const L: TLines): string;
var
  I, J, Level, Cols, K: Integer;
  Marker, Text, Para, Code: string;
  Quote: TLines;
  Header, Cells: TStringArray;
  O: Boolean;
  St, Col: Integer;
begin
  Result := '';
  I := 0;
  while I <= High(L) do
  begin
    if IsBlank(L[I]) then
    begin
      Inc(I);
      Continue;
    end;

    { fenced code }
    if IsFence(L[I], Marker) then
    begin
      Code := '';
      J := I + 1;
      while (J <= High(L)) and not ((Copy(Trim(L[J]), 1, Length(Marker)) = Marker) and
            (Trim(StringReplace(Trim(L[J]), Marker[1], '', [rfReplaceAll])) = '')) do
      begin
        Code := Code + Dedent(L[J], Indent(L[I])) + #10;
        Inc(J);
      end;
      Result := Result + '<pre>' + HtmlEscape(Code) + '</pre>'#10;
      I := J + 1;
      Continue;
    end;

    { indented code }
    if Indent(L[I]) >= 4 then
    begin
      Code := '';
      J := I;
      while (J <= High(L)) and ((Indent(L[J]) >= 4) or IsBlank(L[J])) do
      begin
        Code := Code + Dedent(L[J], 4) + #10;
        Inc(J);
      end;
      Result := Result + '<pre>' + HtmlEscape(TrimRight(Code) + #10) + '</pre>'#10;
      I := J;
      Continue;
    end;

    Level := HeadingLevel(L[I], Text);
    if Level > 0 then
    begin
      Result := Result + Format('<h%d>%s</h%d>'#10, [Level, InlineToHtml(Text), Level]);
      Inc(I);
      Continue;
    end;

    if IsRule(L[I]) then
    begin
      Result := Result + '<hr/>'#10;
      Inc(I);
      Continue;
    end;

    { block quote }
    if Copy(TrimLeft(L[I]), 1, 1) = '>' then
    begin
      Quote := nil;
      while (I <= High(L)) and not IsBlank(L[I]) do
      begin
        Text := TrimLeft(L[I]);
        if Copy(Text, 1, 1) = '>' then
        begin
          Delete(Text, 1, 1);
          if Copy(Text, 1, 1) = ' ' then
            Delete(Text, 1, 1);
        end
        else if StartsBlock(L[I]) then
          Break;
        SetLength(Quote, Length(Quote) + 1);
        Quote[High(Quote)] := Text;
        Inc(I);
      end;
      Result := Result + '<blockquote>'#10 + RenderBlocks(Quote) + '</blockquote>'#10;
      Continue;
    end;

    if ListMarker(L[I], O, St, Col) and (Trim(ItemText(L[I])) <> '') or
       (ListMarker(L[I], O, St, Col) and (I < High(L)) and (Indent(L[I + 1]) >= Col)) then
    begin
      Result := Result + RenderList(L, I);
      Continue;
    end;

    if IsHtmlBlockStart(L[I]) then
    begin
      while (I <= High(L)) and not IsBlank(L[I]) do
      begin
        Result := Result + L[I] + #10;
        Inc(I);
      end;
      Continue;
    end;

    { pipe table }
    if (Pos('|', L[I]) > 0) and (I < High(L)) and IsTableSeparator(L[I + 1]) then
    begin
      Header := TableCells(L[I]);
      Cols := Length(Header);
      Result := Result + '<table border="1" cellpadding="6" cellspacing="0">'#10'<tr>';
      for K := 0 to Cols - 1 do
        Result := Result + '<th>' + InlineToHtml(Header[K]) + '</th>';
      Result := Result + '</tr>'#10;
      I := I + 2;
      while (I <= High(L)) and not IsBlank(L[I]) and (Pos('|', L[I]) > 0) do
      begin
        Cells := TableCells(L[I]);
        Result := Result + '<tr>';
        for K := 0 to Cols - 1 do
          if K <= High(Cells) then
            Result := Result + '<td>' + InlineToHtml(Cells[K]) + '</td>'
          else
            Result := Result + '<td></td>';
        Result := Result + '</tr>'#10;
        Inc(I);
      end;
      Result := Result + '</table>'#10;
      Continue;
    end;

    { paragraph, maybe a setext heading }
    Para := TrimLeft(L[I]);
    Inc(I);
    Level := 0;
    while (I <= High(L)) and not IsBlank(L[I]) do
    begin
      Text := Trim(L[I]);
      if (Text <> '') and (Indent(L[I]) <= 3) and
         ((Text = StringOfChar('=', Length(Text))) or (Text = StringOfChar('-', Length(Text)))) then
      begin
        if Text[1] = '=' then Level := 1 else Level := 2;
        Inc(I);
        Break;
      end;
      if StartsBlock(L[I]) then
        Break;
      Para := Para + #10 + TrimLeft(L[I]);
      Inc(I);
    end;
    if Level > 0 then
      Result := Result + Format('<h%d>%s</h%d>'#10, [Level, InlineToHtml(TrimRight(Para)), Level])
    else
      Result := Result + '<p>' + InlineToHtml(TrimRight(Para)) + '</p>'#10;
  end;
end;

function MarkdownToHtml(const Markdown: string): string;
begin
  Result := RenderBlocks(SplitLines(Markdown));
end;

end.
