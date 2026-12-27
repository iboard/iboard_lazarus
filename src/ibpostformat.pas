{ Text conversions around a post: the post-article file format used by New
  and Edit, and the body as the reader shows it (Markdown with media blocks
  in between). No LCL. }
unit IbPostFormat;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, fpjson;

type
  { "markdown" blocks carry Text; "image", "video", "audio" and "file" blocks
    carry Url, Title, Filename, Description (Markdown), Width ("", "320" or
    "50%") and Align ("", "center", "left" or "right"). }
  TBlock = record
    Kind: string;
    Text: string;
    Url: string;
    Title: string;
    Filename: string;
    Description: string;
    Width: string;
    Align: string;
  end;
  TBlocks = array of TBlock;

  TArticle = record
    Subject: string;
    SubjectDe: string;
    Tags: TStringArray;
    BodyEn: string;
    BodyDe: string;
  end;

{ A JSON value as text: strings as they are, numbers without a needless
  fraction, booleans as true/false, anything else empty. }
function JStr(Obj: TJSONObject; const Key: string): string;
function JValueStr(V: TJSONData): string;

{ Template for a new post in the post-article format. }
function NewTemplate: string;

{ GET /api/posts/:id object as a post-article file: front matter, English
  body, a "--- de ---" line, German body. }
function ToArticle(P: TJSONObject): string;

function ParseArticle(const Text: string): TArticle;

{ Language to show: the preferred one when the post has it, else its first. }
function ShowLanguage(P: TJSONObject; const Preferred: string): string;
function PostSubject(P: TJSONObject; const Lang: string): string;
function PostBody(P: TJSONObject; const Lang: string): string;

(* The body as blocks. Floated images stay in the Markdown as <img> tags so
  text flows around them, {break} clears floats, embedded iframes become
  links. Code spans and fences are left alone. Attachments may be nil. *)
function DisplayBlocks(const Body: string; Attachments: TJSONArray; const BaseUrl: string): TBlocks;

{ "image", "video", "audio" or "file", the way the blog decides it. }
function MediaKind(Att: TJSONObject): string;

{ "9rem", "120px" as pixels ("144"), "50%" as a percentage ("50%"); empty if
  the value is not a length. }
function LengthAttr(const Value: string): string;

implementation

uses
  IbUtil;

function JValueStr(V: TJSONData): string;
var
  F: TFormatSettings;
begin
  Result := '';
  if V = nil then
    Exit;
  case V.JSONType of
    jtString: Result := V.AsString;
    jtBoolean: if V.AsBoolean then Result := 'true' else Result := 'false';
    jtNumber:
      if V is TJSONFloatNumber then
      begin
        F := DefaultFormatSettings;
        F.DecimalSeparator := '.';
        Result := FloatToStrF(V.AsFloat, ffGeneral, 15, 0, F);
      end
      else
        Result := V.AsString;
  end;
end;

function JStr(Obj: TJSONObject; const Key: string): string;
begin
  if Obj = nil then
    Exit('');
  Result := JValueStr(Obj.Find(Key));
end;

function JArray(Obj: TJSONObject; const Key: string): TJSONArray;
var
  D: TJSONData;
begin
  Result := nil;
  if Obj = nil then
    Exit;
  D := Obj.Find(Key);
  if (D <> nil) and (D.JSONType = jtArray) then
    Result := TJSONArray(D);
end;

function Languages(P: TJSONObject): TStringArray;
var
  A: TJSONArray;
  I: Integer;
begin
  Result := nil;
  A := JArray(P, 'languages');
  if A = nil then
    Exit;
  SetLength(Result, A.Count);
  for I := 0 to A.Count - 1 do
    Result[I] := JValueStr(A[I]);
end;

function Contains(const Items: TStringArray; const S: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Items) do
    if Items[I] = S then
      Exit(True);
  Result := False;
end;

function NewTemplate: string;
begin
  Result := '---'#10'subject:'#10'subject_de:'#10'tags:'#10'visibility: public'#10 +
            'comments: users'#10'---'#10#10'--- de ---'#10#10;
end;

function ToArticle(P: TJSONObject): string;
var
  Langs, Tags: TStringArray;
  Sen, Sde, BodyEn, BodyDe, Tag: string;
  A: TJSONArray;
  D: TJSONData;
  I: Integer;
begin
  Langs := Languages(P);
  Sen := JStr(P, 'subject_en');
  Sde := JStr(P, 'subject_de');
  if (Sen = '') and (Sde = '') then
    Sen := JStr(P, 'subject');
  Tags := nil;
  A := JArray(P, 'tags');
  if A <> nil then
    for I := 0 to A.Count - 1 do
    begin
      Tag := JValueStr(A[I]);
      if Copy(Tag, 1, 1) = '#' then
        Delete(Tag, 1, 1);
      SetLength(Tags, Length(Tags) + 1);
      Tags[High(Tags)] := Tag;
    end;
  D := P.Find('body_en');
  if (D <> nil) and (D.JSONType <> jtNull) then
    BodyEn := JValueStr(D)
  else if not Contains(Langs, 'de') then
    BodyEn := JStr(P, 'body')
  else
    BodyEn := '';
  BodyDe := JStr(P, 'body_de');

  Result := '---'#10;
  if (Sen <> '') or (Sde = '') then
    Result := Result + 'subject: ' + Sen + #10;
  if Sde <> '' then
    Result := Result + 'subject_de: ' + Sde + #10;
  Result := Result + 'tags: ' + JoinStrings(Tags, ' ') + #10;
  Result := Result + 'visibility: ' + JStr(P, 'visibility') + #10;
  Result := Result + 'comments: ' + JStr(P, 'comment_visibility') + #10;
  if Sde = '' then
    Result := Result + '# German: add ''subject_de:'' and a ''--- de ---'' line before the German text.'#10;
  if Sen = '' then
    Result := Result + '# English: add ''subject:'' and put the English text above ''--- de ---''.'#10;
  Result := Result + '---'#10;
  if BodyEn <> '' then
    Result := Result + BodyEn + #10;
  if Sde <> '' then
    Result := Result + #10'--- de ---'#10#10 + BodyDe + #10;
end;

{ Text split into lines at #10 (a trailing #13 is kept on its line). }
function Lines(const Text: string): TStringArray;
var
  I, Start, N: Integer;
begin
  Result := nil;
  N := 0;
  Start := 1;
  for I := 1 to Length(Text) + 1 do
    if (I > Length(Text)) or (Text[I] = #10) then
    begin
      SetLength(Result, N + 1);
      Result[N] := Copy(Text, Start, I - Start);
      Inc(N);
      Start := I + 1;
    end;
end;

function IsDashLine(const Line, Dashes: string): Boolean;
begin
  Result := (Copy(Line, 1, Length(Dashes)) = Dashes) and
            (Trim(Copy(Line, Length(Dashes) + 1, MaxInt)) = '');
end;

function ParseArticle(const Text: string): TArticle;
var
  L: TStringArray;
  I, Close, Colon, DeLine: Integer;
  Key, Value, Rest, Tail: string;
begin
  Result := Default(TArticle);
  L := Lines(Text);
  Rest := Text;
  if (Length(L) > 0) and IsDashLine(L[0], '---') then
  begin
    Close := -1;
    for I := 1 to High(L) do
      if IsDashLine(L[I], '---') then
      begin
        Close := I;
        Break;
      end;
    if Close > 0 then
    begin
      for I := 1 to Close - 1 do
      begin
        Colon := Pos(':', L[I]);
        if (Copy(L[I], 1, 1) = '#') or (Colon = 0) then
          Continue;
        Key := Trim(Copy(L[I], 1, Colon - 1));
        Value := Trim(Copy(L[I], Colon + 1, MaxInt));
        if Key = 'subject' then
          Result.Subject := Value
        else if Key = 'subject_de' then
          Result.SubjectDe := Value
        else if Key = 'tags' then
          Result.Tags := SplitWords(Value, [' ', #9, ',']);
      end;
      Rest := '';
      for I := Close + 1 to High(L) do
      begin
        if I > Close + 1 then
          Rest := Rest + #10;
        Rest := Rest + L[I];
      end;
    end;
  end;

  L := Lines(Rest);
  DeLine := -1;
  for I := 0 to High(L) do
    if TrimRight(L[I]) = '--- de ---' then
    begin
      DeLine := I;
      Break;
    end;
  if DeLine < 0 then
    Result.BodyEn := Trim(Rest)
  else
  begin
    Rest := '';
    Tail := '';
    for I := 0 to DeLine - 1 do
      Rest := Rest + L[I] + #10;
    for I := DeLine + 1 to High(L) do
      Tail := Tail + L[I] + #10;
    Result.BodyEn := Trim(Rest);
    Result.BodyDe := Trim(Tail);
  end;
end;

function ShowLanguage(P: TJSONObject; const Preferred: string): string;
var
  Langs: TStringArray;
begin
  Langs := Languages(P);
  if Contains(Langs, Preferred) then
    Result := Preferred
  else if Length(Langs) = 0 then
    Result := 'en'
  else
    Result := Langs[0];
end;

function PostSubject(P: TJSONObject; const Lang: string): string;
begin
  if Lang = 'de' then
    Result := JStr(P, 'subject_de')
  else
    Result := JStr(P, 'subject_en');
  if Result = '' then
    Result := JStr(P, 'subject');
end;

function PostBody(P: TJSONObject; const Lang: string): string;
begin
  if Lang = 'de' then
    Exit(JStr(P, 'body_de'));
  Result := JStr(P, 'body_en');
  if Result = '' then
    Result := JStr(P, 'body');
end;

function MediaKind(Att: TJSONObject): string;
var
  T, E: string;
begin
  T := JStr(Att, 'content_type');
  if (T = '') or (T = 'application/octet-stream') then
  begin
    E := LowerCase(ExtractFileExt(JStr(Att, 'filename')));
    Delete(E, 1, 1);
    if Pos(',' + E + ',', ',jpg,jpeg,png,gif,webp,svg,avif,') > 0 then
      T := 'image/'
    else if Pos(',' + E + ',', ',mp4,webm,mov,m4v,mkv,ogv,') > 0 then
      T := 'video/'
    else if Pos(',' + E + ',', ',mp3,m4a,ogg,oga,opus,wav,flac,aac,') > 0 then
      T := 'audio/';
  end;
  if Copy(T, 1, 6) = 'image/' then
    Result := 'image'
  else if Copy(T, 1, 6) = 'video/' then
    Result := 'video'
  else if Copy(T, 1, 6) = 'audio/' then
    Result := 'audio'
  else
    Result := 'file';
end;

function LengthAttr(const Value: string): string;
var
  V, Num, UnitName: string;
  I: Integer;
  N: Double;
  F: TFormatSettings;
begin
  Result := '';
  V := Trim(Value);
  I := 1;
  while (I <= Length(V)) and (V[I] in ['0'..'9']) do
    Inc(I);
  if I = 1 then
    Exit;
  if (I <= Length(V)) and (V[I] = '.') then
  begin
    Inc(I);
    if (I > Length(V)) or not (V[I] in ['0'..'9']) then
      Exit;
    while (I <= Length(V)) and (V[I] in ['0'..'9']) do
      Inc(I);
  end;
  Num := Copy(V, 1, I - 1);
  UnitName := Trim(Copy(V, I, MaxInt));
  if (UnitName <> 'px') and (UnitName <> 'rem') and (UnitName <> 'em') and (UnitName <> '%') then
    Exit;
  F := DefaultFormatSettings;
  F.DecimalSeparator := '.';
  N := StrToFloat(Num, F);
  if UnitName = '%' then
  begin
    I := Trunc(N + 0.5);
    if I < 1 then I := 1;
    if I > 100 then I := 100;
    Result := IntToStr(I) + '%';
  end
  else
  begin
    if UnitName <> 'px' then
      N := N * 16;
    I := Trunc(N + 0.5);
    if I < 1 then I := 1;
    Result := IntToStr(I);
  end;
end;

{ ------------------------------------------------------------------ blocks }

type
  TCollector = record
    List: TBlocks;
    Markdown: string;
  end;

procedure Flush(var C: TCollector);
var
  B: TBlock;
begin
  if Trim(C.Markdown) <> '' then
  begin
    B := Default(TBlock);
    B.Kind := 'markdown';
    B.Text := Trim(C.Markdown);
    SetLength(C.List, Length(C.List) + 1);
    C.List[High(C.List)] := B;
  end;
  C.Markdown := '';
end;

procedure AddBlock(var C: TCollector; const B: TBlock);
begin
  Flush(C);
  SetLength(C.List, Length(C.List) + 1);
  C.List[High(C.List)] := B;
end;

function AttrValue(const Attrs, Name: string): string;
var
  L: string;
  P, I: Integer;
begin
  Result := '';
  L := LowerCase(Attrs);
  P := 0;
  repeat
    P := Pos(Name, Copy(L, P + 1, MaxInt)) + P;
    if P = 0 then
      Exit;
    { a word boundary before the name }
    if (P = 1) or not (L[P - 1] in ['a'..'z', '0'..'9', '_', '-']) then
    begin
      I := P + Length(Name);
      while (I <= Length(L)) and (L[I] = ' ') do Inc(I);
      if (I <= Length(L)) and (L[I] = '=') then
      begin
        Inc(I);
        while (I <= Length(L)) and (L[I] = ' ') do Inc(I);
        if (I <= Length(L)) and (L[I] = '"') then
        begin
          Result := Copy(Attrs, I + 1, MaxInt);
          if Pos('"', Result) > 0 then
            Result := Copy(Result, 1, Pos('"', Result) - 1)
          else
            Result := '';
          Exit;
        end;
      end;
    end;
  until P = 0;
end;

function IsSpace(C: Char): Boolean; inline;
begin
  Result := C in [' ', #9, #10, #13, #12, #11];
end;

{ <div ...><iframe src="X" title="T" ...></iframe></div> as a link, since the
  reader cannot embed a player. }
function ReplaceIframes(const Text: string): string;
var
  L, Attrs, Url, Label_: string;
  I, J, K, Start, Stop: Integer;
begin
  Result := '';
  L := LowerCase(Text);
  I := 1;
  while I <= Length(Text) do
  begin
    J := Pos('<iframe', Copy(L, I, MaxInt));
    if J = 0 then
      Break;
    J := J + I - 1;
    K := J + Length('<iframe');
    if (K <= Length(L)) and (L[K] in ['a'..'z', '0'..'9', '_']) then
    begin
      Result := Result + Copy(Text, I, K - I);
      I := K;
      Continue;
    end;
    Stop := K;
    while (Stop <= Length(L)) and (L[Stop] <> '>') do
      Inc(Stop);
    if Stop > Length(L) then
      Break;
    Attrs := Copy(Text, K, Stop - K);
    K := Stop + 1;
    while (K <= Length(L)) and IsSpace(L[K]) do
      Inc(K);
    if Copy(L, K, 9) <> '</iframe>' then
    begin
      Result := Result + Copy(Text, I, Stop + 1 - I);
      I := Stop + 1;
      Continue;
    end;
    Stop := K + 9;  { just after </iframe> }
    Start := J;
    { an opening <div ...> right before it }
    K := J - 1;
    while (K >= I) and IsSpace(L[K]) do
      Dec(K);
    if (K >= I) and (L[K] = '>') then
    begin
      while (K >= I) and (L[K] <> '<') do
        Dec(K);
      if (K >= I) and (Copy(L, K, 4) = '<div') and
         ((K + 4 > Length(L)) or not (L[K + 4] in ['a'..'z', '0'..'9'])) then
      begin
        Start := K;
        { and the closing </div> after it }
        K := Stop;
        while (K <= Length(L)) and IsSpace(L[K]) do
          Inc(K);
        if Copy(L, K, 6) = '</div>' then
          Stop := K + 6;
      end;
    end;
    Url := AttrValue(Attrs, 'src');
    Label_ := AttrValue(Attrs, 'title');
    if Label_ = '' then
      Label_ := Url;
    Result := Result + Copy(Text, I, Start - I) + '▶ [' + Label_ + '](' + Url + ')';
    I := Stop;
  end;
  Result := Result + Copy(Text, I, MaxInt);
end;

function FindAttachment(Attachments: TJSONArray; const Filename: string): TJSONObject;
var
  I: Integer;
begin
  Result := nil;
  if Attachments = nil then
    Exit;
  for I := 0 to Attachments.Count - 1 do
    if (Attachments[I].JSONType = jtObject) and
       (JStr(TJSONObject(Attachments[I]), 'filename') = Filename) then
      Result := TJSONObject(Attachments[I]);
end;

procedure ExpandPlaceholders(Text: string; Attachments: TJSONArray; const BaseUrl: string;
  var C: TCollector);
var
  I, Last, J, Close: Integer;
  Filename, OptText, Url, Label_, Kind, Width, Align, Mode: string;
  Opts: TStringArray;
  Att: TJSONObject;
  B: TBlock;
  K: Integer;
begin
  Text := StringReplace(Text, '{break}', #10#10'<br clear="all"/>'#10#10, [rfReplaceAll]);
  Text := ReplaceIframes(Text);

  (* {filename} or {filename,mode,length}: the syntax the blog expands. *)
  Last := 1;
  I := 1;
  while I <= Length(Text) do
  begin
    if (Text[I] <> '{') or (I = Length(Text)) or (Text[I + 1] in [',', '}']) or IsSpace(Text[I + 1]) then
    begin
      Inc(I);
      Continue;
    end;
    J := I + 1;
    while (J <= Length(Text)) and not (Text[J] in [',', '}']) do
      Inc(J);
    if J > Length(Text) then
      Break;
    Filename := Trim(Copy(Text, I + 1, J - I - 1));
    OptText := '';
    Close := J;
    if Text[J] = ',' then
    begin
      Close := J + 1;
      while (Close <= Length(Text)) and (Text[Close] <> '}') do
        Inc(Close);
      if (Close > Length(Text)) or (Close = J + 1) then
      begin
        Inc(I);
        Continue;
      end;
      OptText := Copy(Text, J + 1, Close - J - 1);
    end;

    C.Markdown := C.Markdown + Copy(Text, Last, I - Last);
    Last := Close + 1;
    I := Close + 1;

    Opts := SplitWords(OptText, [',']);
    for K := 0 to High(Opts) do
      Opts[K] := LowerCase(Trim(Opts[K]));

    Att := FindAttachment(Attachments, Filename);
    if Att = nil then
    begin
      C.Markdown := C.Markdown + '_(attachment ' + Filename + ' missing)_';
      Continue;
    end;

    Url := JStr(Att, 'url');
    if Copy(Url, 1, 1) = '/' then
      Url := BaseUrl + Url;
    Label_ := JStr(Att, 'title');
    if Label_ = '' then
      Label_ := Filename;
    Kind := MediaKind(Att);

    (* {f,width} fills the column, {f,center} centers, {f,width|center,N}
      centers at width N, {f,left|right,N} floats. Unknown options give the
      default block. *)
    Width := '';
    Align := '';
    if Length(Opts) > 0 then Mode := Opts[0] else Mode := '';
    if (Length(Opts) = 1) and (Mode = 'width') then
      Width := '100%'
    else if (Length(Opts) = 1) and (Mode = 'center') then
      Align := 'center'
    else if (Length(Opts) = 2) and ((Mode = 'width') or (Mode = 'center') or (Mode = 'left') or (Mode = 'right')) then
    begin
      Width := LengthAttr(Opts[1]);
      if Width <> '' then
        if Mode = 'width' then Align := 'center' else Align := Mode;
    end;

    { A floated image stays in the text so the text flows around it. }
    if (Kind = 'image') and ((Align = 'left') or (Align = 'right')) then
    begin
      C.Markdown := C.Markdown + Format('<img src="%s" alt="%s" width="%s" align="%s"/>',
        [Url, HtmlEscape(Label_), Width, Align]);
      Continue;
    end;
    B := Default(TBlock);
    B.Kind := Kind;
    B.Url := Url;
    B.Title := Label_;
    B.Filename := Filename;
    B.Description := Trim(JStr(Att, 'description'));
    B.Width := Width;
    B.Align := Align;
    AddBlock(C, B);
  end;
  C.Markdown := C.Markdown + Copy(Text, Last, MaxInt);
end;

function DisplayBlocks(const Body: string; Attachments: TJSONArray; const BaseUrl: string): TBlocks;
var
  C: TCollector;
  I, Last, J: Integer;
begin
  C := Default(TCollector);
  Last := 1;
  I := 1;
  while I <= Length(Body) do
  begin
    if Body[I] <> '`' then
    begin
      Inc(I);
      Continue;
    end;
    J := 0;
    if Copy(Body, I, 3) = '```' then
    begin
      J := Pos('```', Copy(Body, I + 3, MaxInt));
      if J > 0 then
        J := I + 3 + J - 1 + 3;  { just after the closing fence }
    end;
    if J = 0 then
    begin
      J := I + 1;
      while (J <= Length(Body)) and not (Body[J] in ['`', #10]) do
        Inc(J);
      if (J <= Length(Body)) and (Body[J] = '`') and (J > I + 1) then
        Inc(J)
      else
        J := 0;
    end;
    if J = 0 then
    begin
      Inc(I);
      Continue;
    end;
    ExpandPlaceholders(Copy(Body, Last, I - Last), Attachments, BaseUrl, C);
    C.Markdown := C.Markdown + Copy(Body, I, J - I);
    Last := J;
    I := J;
  end;
  ExpandPlaceholders(Copy(Body, Last, MaxInt), Attachments, BaseUrl, C);
  Flush(C);
  Result := C.List;
end;

end.
