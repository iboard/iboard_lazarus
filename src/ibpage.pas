{ The HTML the reader and the editor preview show in a TIpHtmlPanel: the
  post's header (subject, meta data, tags, attachments) and its body, with
  images fitted to the text column and media as boxes with Play, Download
  and Save as. Links the window handles itself use iboard-* schemes:

    iboard-tag:TAG          list posts with TAG
    iboard-copy:TEXT        copy TEXT (an attachment placeholder)
    iboard-play:N           open media N in the system player or browser
    iboard-download:N       download media N to the downloads folder
    iboard-saveas:N         download media N to a picked path

  N indexes the Media list the page fills with "URL<TAB>filename". No LCL. }
unit IbPage;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, fpjson, IbPostFormat, IbAppearance;

type
  { The local size of an image URL once it is downloaded; False before. }
  TImageSize = function(const Url: string; out W, H: Integer): Boolean of object;

  TPageStyle = record
    Palette: TPalette;
    Column: Integer;   { text column width in pixels }
  end;

{ Body blocks as HTML (no <html>/<body>). }
function BlocksHtml(const Blocks: TBlocks; const Style: TPageStyle; ImageSize: TImageSize;
  Media: TStrings): string;

{ The whole reader page for a post. }
function ReaderHtml(P: TJSONObject; const Lang, BaseUrl: string; const Style: TPageStyle;
  ImageSize: TImageSize; Media: TStrings): string;

{ The editor preview for a post-article text. Attachments may be nil. }
function PreviewHtml(const Article: TArticle; const Lang, BaseUrl: string; Attachments: TJSONArray;
  const Style: TPageStyle; ImageSize: TImageSize; Media: TStrings): string;

{ A one-line message page ("Select a post ..."). }
function MessageHtml(const Text: string; const Style: TPageStyle): string;

{ Every image URL the blocks show, block images and floated ones. }
function ImageUrls(const Blocks: TBlocks): TStringArray;

{ Width and height for an image of natural size W x H shown at Width
  ("", "320" or "50%") in a column of Column pixels, never wider than the
  column. }
procedure FitImage(W, H: Integer; const Width: string; Column: Integer; out OutW, OutH: Integer);

implementation

uses
  IbMarkdown, IbUtil, IbI18n;

procedure FitImage(W, H: Integer; const Width: string; Column: Integer; out OutW, OutH: Integer);
var
  Want: Integer;
begin
  if Column < 60 then
    Column := 60;
  if (Width <> '') and (Width[Length(Width)] = '%') then
    Want := Round(Column * StrToIntDef(Copy(Width, 1, Length(Width) - 1), 100) / 100)
  else if Width <> '' then
    Want := StrToIntDef(Width, W)
  else
    Want := W;
  if Want > Column then
    Want := Column;
  if Want < 1 then
    Want := 1;
  OutW := Want;
  if W > 0 then
    OutH := Round(H * Want / W)
  else
    OutH := H;
  if OutH < 1 then
    OutH := 1;
end;

function Attr(const Tag, Name: string): string;
var
  L: string;
  P, I: Integer;
  Q: Char;
begin
  Result := '';
  L := LowerCase(Tag);
  P := Pos(' ' + Name + '=', L);
  if P = 0 then
    Exit;
  I := P + Length(Name) + 2;
  if (I <= Length(Tag)) and (Tag[I] in ['"', '''']) then
  begin
    Q := Tag[I];
    Inc(I);
    while (I <= Length(Tag)) and (Tag[I] <> Q) do
    begin
      Result := Result + Tag[I];
      Inc(I);
    end;
  end
  else
    while (I <= Length(Tag)) and not (Tag[I] in [' ', '>', '/']) do
    begin
      Result := Result + Tag[I];
      Inc(I);
    end;
end;

function Unescape(const S: string): string;
begin
  Result := StringReplace(S, '&quot;', '"', [rfReplaceAll]);
  Result := StringReplace(Result, '&lt;', '<', [rfReplaceAll]);
  Result := StringReplace(Result, '&gt;', '>', [rfReplaceAll]);
  Result := StringReplace(Result, '&amp;', '&', [rfReplaceAll]);
end;

{ The <img ...> tags of Html, each fitted, or replaced by a link while the
  image is not there yet. }
function FitImages(const Html: string; const Style: TPageStyle; ImageSize: TImageSize): string;
var
  I, J, W, H, OutW, OutH, Room: Integer;
  Tag, Src, Alt, Align, Width, Repl: string;
begin
  Result := '';
  I := 1;
  while I <= Length(Html) do
  begin
    J := Pos('<img ', LowerCase(Copy(Html, I, MaxInt)));
    if J = 0 then
      Break;
    J := J + I - 1;
    Result := Result + Copy(Html, I, J - I);
    I := J;
    while (I <= Length(Html)) and (Html[I] <> '>') do
      Inc(I);
    Tag := Copy(Html, J, I - J + 1);
    Inc(I);
    Src := Unescape(Attr(Tag, 'src'));
    Alt := Attr(Tag, 'alt');
    Align := LowerCase(Attr(Tag, 'align'));
    Width := Attr(Tag, 'width');
    if Assigned(ImageSize) and ImageSize(Src, W, H) then
    begin
      Room := Style.Column;
      if (Align = 'left') or (Align = 'right') then
        Room := Style.Column - 32;
      FitImage(W, H, Width, Room, OutW, OutH);
      Repl := Format('<img src="%s" alt="%s" width="%d" height="%d"', [HtmlEscape(Src), Alt, OutW, OutH]);
      if (Align = 'left') or (Align = 'right') then
        Repl := Repl + Format(' align="%s" hspace="16" vspace="6"', [Align]);
      Repl := Repl + '>';
    end
    else
    begin
      if Alt = '' then
        Alt := HtmlEscape(ExtractFileName(Src));
      Repl := Format('<a href="%s">[%s]</a>', [HtmlEscape(Src), Alt]);
    end;
    Result := Result + Repl;
  end;
  Result := Result + Copy(Html, I, MaxInt);
end;

{ <pre> blocks on a raised background. }
function BoxCode(const Html: string; const Style: TPageStyle): string;
begin
  Result := StringReplace(Html, '<pre>', Format(
    '<table width="100%%" cellpadding="10" cellspacing="0" bgcolor="%s"><tr><td><pre>',
    [ColorHex(Style.Palette.Raised)]), [rfReplaceAll]);
  Result := StringReplace(Result, '</pre>', '</pre></td></tr></table>', [rfReplaceAll]);
end;

function MarkdownBlock(const Markdown: string; const Style: TPageStyle; ImageSize: TImageSize): string;
begin
  Result := BoxCode(FitImages(MarkdownToHtml(Markdown), Style, ImageSize), Style);
end;

function AddMedia(Media: TStrings; const Url, Filename: string): Integer;
begin
  if Media = nil then
    Exit(-1);
  Result := Media.Add(Url + #9 + Filename);
end;

function Dim(const Text: string; const Style: TPageStyle): string;
begin
  Result := Format('<font color="%s">%s</font>', [ColorHex(Style.Palette.Dim), Text]);
end;

function MediaLinks(N: Integer; const Style: TPageStyle; Play: Boolean): string;
begin
  Result := '';
  if Play then
    Result := Format('<a href="iboard-play:%d">%s</a> &nbsp; ', [N, HtmlEscape(Tr('Play'))]);
  Result := Result + Format('<a href="iboard-download:%d">%s</a> &nbsp; <a href="iboard-saveas:%d">%s</a>',
    [N, HtmlEscape(Tr('Download')), N, HtmlEscape(Tr('Save as…'))]);
end;

function MediaBox(const B: TBlock; N: Integer; const Style: TPageStyle; ImageSize: TImageSize): string;
var
  Icon, Name: string;
begin
  if B.Kind = 'video' then Icon := '▶'
  else if B.Kind = 'audio' then Icon := '♪'
  else Icon := '📎';
  Name := '<b>' + HtmlEscape(B.Title) + '</b>';
  if B.Title <> B.Filename then
    Name := Name + ' ' + Dim(HtmlEscape(B.Filename), Style);
  Result := Format('<table width="100%%" cellpadding="10" cellspacing="0" bgcolor="%s"><tr><td>' +
    '%s %s<br>%s', [ColorHex(Style.Palette.Raised), Icon, Name,
    MediaLinks(N, Style, B.Kind <> 'file')]);
  if B.Description <> '' then
    Result := Result + MarkdownBlock(B.Description, Style, ImageSize);
  Result := Result + '</td></tr></table>'#10;
end;

function ImageBlock(const B: TBlock; N: Integer; const Style: TPageStyle; ImageSize: TImageSize): string;
var
  W, H, OutW, OutH: Integer;
  Align, Img: string;
begin
  if B.Align = 'center' then Align := 'center' else Align := 'left';
  if Assigned(ImageSize) and ImageSize(B.Url, W, H) then
  begin
    FitImage(W, H, B.Width, Style.Column, OutW, OutH);
    Img := Format('<a href="iboard-play:%d"><img src="%s" alt="%s" width="%d" height="%d"></a>',
      [N, HtmlEscape(B.Url), HtmlEscape(B.Title), OutW, OutH]);
  end
  else
    Img := Format('<a href="iboard-play:%d">[%s]</a>', [N, HtmlEscape(B.Title)]);
  Result := Format('<p align="%s">%s</p>'#10, [Align, Img]);
  if B.Description <> '' then
    Result := Result + Format('<div align="%s"><font color="%s" size="-1">%s</font></div>'#10,
      [Align, ColorHex(Style.Palette.Dim), MarkdownBlock(B.Description, Style, ImageSize)]);
end;

function BlocksHtml(const Blocks: TBlocks; const Style: TPageStyle; ImageSize: TImageSize;
  Media: TStrings): string;
var
  I, N: Integer;
begin
  Result := '';
  for I := 0 to High(Blocks) do
    if Blocks[I].Kind = 'markdown' then
      Result := Result + MarkdownBlock(Blocks[I].Text, Style, ImageSize)
    else
    begin
      N := AddMedia(Media, Blocks[I].Url, Blocks[I].Filename);
      if Blocks[I].Kind = 'image' then
        Result := Result + ImageBlock(Blocks[I], N, Style, ImageSize)
      else
        Result := Result + MediaBox(Blocks[I], N, Style, ImageSize);
    end;
end;

function ImageUrls(const Blocks: TBlocks): TStringArray;
var
  I, P: Integer;
  Html, Tag: string;

  procedure Add(const U: string);
  var
    K: Integer;
  begin
    if U = '' then
      Exit;
    for K := 0 to High(Result) do
      if Result[K] = U then
        Exit;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := U;
  end;

begin
  Result := nil;
  for I := 0 to High(Blocks) do
    if Blocks[I].Kind = 'image' then
      Add(Blocks[I].Url)
    else if Blocks[I].Kind = 'markdown' then
    begin
      Html := MarkdownToHtml(Blocks[I].Text);
      P := Pos('<img ', Html);
      while P > 0 do
      begin
        Tag := Copy(Html, P, MaxInt);
        Tag := Copy(Tag, 1, Pos('>', Tag));
        Add(Unescape(Attr(Tag, 'src')));
        Html := Copy(Html, P + 5, MaxInt);
        P := Pos('<img ', Html);
      end;
    end;
end;

function Document(const Inner: string; const Style: TPageStyle): string;
begin
  Result := Format('<html><body bgcolor="%s" text="%s" link="%s" vlink="%s" alink="%s">'#10'%s</body></html>',
    [ColorHex(Style.Palette.Window), ColorHex(Style.Palette.Text), ColorHex(Style.Palette.Accent),
     ColorHex(Style.Palette.Accent), ColorHex(Style.Palette.Accent), Inner]);
end;

function MessageHtml(const Text: string; const Style: TPageStyle): string;
begin
  Result := Document(Format('<br><br><p align="center">%s</p>', [Dim(HtmlEscape(Text), Style)]), Style);
end;

function JArr(P: TJSONObject; const Key: string): TJSONArray;
var
  D: TJSONData;
begin
  Result := nil;
  if P = nil then
    Exit;
  D := P.Find(Key);
  if (D <> nil) and (D.JSONType = jtArray) then
    Result := TJSONArray(D);
end;

function JoinArray(A: TJSONArray; const Sep: string): string;
var
  I: Integer;
begin
  Result := '';
  if A = nil then
    Exit;
  for I := 0 to A.Count - 1 do
  begin
    if I > 0 then
      Result := Result + Sep;
    Result := Result + JValueStr(A[I]);
  end;
end;

function TagLinks(Tags: TStringArray; const Style: TPageStyle): string;
var
  I: Integer;
  T: string;
begin
  Result := '';
  for I := 0 to High(Tags) do
  begin
    T := Tags[I];
    if Copy(T, 1, 1) = '#' then
      Delete(T, 1, 1);
    Result := Result + Format('<a href="iboard-tag:%s">#%s</a> &nbsp;', [PercentEncode(T), HtmlEscape(T)]);
  end;
  if Result <> '' then
    Result := '<p>' + Result + '</p>'#10;
end;

{ Inline Markdown as plain text: links keep their text, markers go. }
function PlainInline(const S: string): string;
var
  I, J, K: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] = '[' then
    begin
      J := Pos('](', Copy(S, I, MaxInt));
      if J > 0 then
      begin
        K := Pos(')', Copy(S, I + J + 1, MaxInt));
        if K > 0 then
        begin
          Result := Result + Copy(S, I + 1, J - 2);
          I := I + J + K + 1;
          Continue;
        end;
      end;
    end;
    if not (S[I] in ['*', '_', '`']) then
      Result := Result + S[I];
    Inc(I);
  end;
end;

function AttachmentRows(Atts: TJSONArray; const BaseUrl: string; const Style: TPageStyle;
  Media: TStrings): string;
var
  I, N, Size: Integer;
  A: TJSONObject;
  Placeholder, Info: string;
begin
  Result := '';
  if (Atts = nil) or (Atts.Count = 0) then
    Exit;
  Result := Format('<table width="100%%" cellpadding="6" cellspacing="0" bgcolor="%s">'#10,
    [ColorHex(Style.Palette.Panel)]);
  for I := 0 to Atts.Count - 1 do
  begin
    if Atts[I].JSONType <> jtObject then
      Continue;
    A := TJSONObject(Atts[I]);
    N := AddMedia(Media, AbsoluteUrl(BaseUrl, JStr(A, 'url')), JStr(A, 'filename'));
    Placeholder := JStr(A, 'placeholder');
    if Placeholder = '' then
      Placeholder := '{' + JStr(A, 'filename') + '}';
    Size := StrToIntDef(JStr(A, 'size'), 0);
    Info := JStr(A, 'description');
    if Info = '' then
      Info := JStr(A, 'title');
    Info := Simplified(PlainInline(Info));
    if Length(Info) > 80 then
      Info := Copy(Info, 1, 79) + '…';
    Result := Result + Format('<tr><td>📎 <a href="iboard-copy:%s"><code>%s</code></a> &nbsp; %s &nbsp; %s</td>' +
      '<td align="right" nowrap><a href="iboard-download:%d">%s</a> &nbsp; <a href="iboard-saveas:%d">%s</a></td></tr>'#10,
      [PercentEncode(Placeholder), HtmlEscape(Placeholder),
       Dim(HtmlEscape(JStr(A, 'content_type')) + ' · ' + IntToStr(Round(Size / 1024)) + ' KB', Style),
       Dim(HtmlEscape(Info), Style), N, HtmlEscape(Tr('Download')), N, HtmlEscape(Tr('Save as…'))]);
  end;
  Result := Result + '</table>'#10;
end;

function DateTimeText(const S: string): string;
begin
  Result := StringReplace(Copy(S, 1, 16), 'T', ' ', []);
end;

function ReaderHtml(P: TJSONObject; const Lang, BaseUrl: string; const Style: TPageStyle;
  ImageSize: TImageSize; Media: TStrings): string;
var
  Show, Meta, Status: string;
  Tags: TStringArray;
  A: TJSONArray;
  I: Integer;
begin
  Show := ShowLanguage(P, Lang);
  if JStr(P, 'published') = 'true' then
    Status := Format('<font color="%s">%s</font>', [ColorHex(Style.Palette.Published_),
      HtmlEscape(TrF('published %s', [DateTimeText(JStr(P, 'published_at'))]))])
  else
    Status := Format('<font color="%s">%s</font>', [ColorHex(Style.Palette.Draft), HtmlEscape(Tr('draft'))]);
  Meta := Dim('<code>#' + HtmlEscape(JStr(P, 'id')) + '</code>', Style) + ' &nbsp; ' + Status + ' &nbsp; ' +
    Dim(HtmlEscape(TrF('%s (showing %s)', [JoinArray(JArr(P, 'languages'), ','), UpperCase(Show)])) +
        ' &nbsp; ' + HtmlEscape(TrF('visibility: %s', [JStr(P, 'visibility')])) +
        ' &nbsp; ' + HtmlEscape(TrF('comments: %s', [JStr(P, 'comment_visibility')])) +
        ' &nbsp; ' + HtmlEscape(TrF('created %s, updated %s',
          [Copy(JStr(P, 'inserted_at'), 1, 10), Copy(JStr(P, 'updated_at'), 1, 10)])), Style);
  Tags := nil;
  A := JArr(P, 'tags');
  if A <> nil then
  begin
    SetLength(Tags, A.Count);
    for I := 0 to A.Count - 1 do
      Tags[I] := JValueStr(A[I]);
  end;
  Result := Document(
    '<h1>' + HtmlEscape(PostSubject(P, Show)) + '</h1>'#10 +
    '<p>' + Meta + '</p>'#10 +
    TagLinks(Tags, Style) +
    AttachmentRows(JArr(P, 'attachments'), BaseUrl, Style, Media) +
    Format('<hr color="%s">'#10, [ColorHex(Style.Palette.Line)]) +
    BlocksHtml(DisplayBlocks(PostBody(P, Show), JArr(P, 'attachments'), BaseUrl), Style, ImageSize, Media),
    Style);
end;

function PreviewHtml(const Article: TArticle; const Lang, BaseUrl: string; Attachments: TJSONArray;
  const Style: TPageStyle; ImageSize: TImageSize; Media: TStrings): string;
var
  Subject, Body: string;
begin
  if (Lang = 'de') and (Article.SubjectDe <> '') then
    Subject := Article.SubjectDe
  else
    Subject := Article.Subject;
  if Lang = 'de' then
    Body := Article.BodyDe
  else
    Body := Article.BodyEn;
  if Subject = '' then
    Subject := Dim(HtmlEscape(Tr('(no subject)')), Style)
  else
    Subject := HtmlEscape(Subject);
  Result := Document(
    '<h1>' + Subject + '</h1>'#10 +
    TagLinks(Article.Tags, Style) +
    Format('<hr color="%s">'#10, [ColorHex(Style.Palette.Line)]) +
    BlocksHtml(DisplayBlocks(Body, Attachments, BaseUrl), Style, ImageSize, Media),
    Style);
end;

end.
