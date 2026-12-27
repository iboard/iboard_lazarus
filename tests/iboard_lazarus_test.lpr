{ Tests for the parts of iboard-lazarus that need no window: config, API
  helpers and a request against a local HTTP server, commands, the
  post-article format, body blocks, Markdown, appearance and translation.

  Usage: make test }
program iboard_lazarus_test;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cthreads,{$endif}
  SysUtils, Classes, fpjson, jsonparser, fphttpserver,
  IbUtil, IbConfig, IbApi, IbCommands, IbPostFormat, IbMarkdown, IbAppearance, IbI18n, IbPage;

var
  Passed: Integer = 0;
  Failed: Integer = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  if Ok then
    Inc(Passed)
  else
  begin
    Inc(Failed);
    WriteLn('FAIL ', Name);
  end;
end;

procedure Eq(const Name, Expected, Actual: string);
begin
  if Expected = Actual then
    Inc(Passed)
  else
  begin
    Inc(Failed);
    WriteLn('FAIL ', Name);
    WriteLn('  expected: ', StringReplace(Expected, #10, '\n', [rfReplaceAll]));
    WriteLn('  actual:   ', StringReplace(Actual, #10, '\n', [rfReplaceAll]));
  end;
end;

procedure EqF(const Name: string; Expected, Actual: Double);
begin
  Check(Name + Format(' (%g = %g)', [Expected, Actual]), Abs(Expected - Actual) < 1e-9);
end;

function Contains(const S, Sub: string): Boolean;
begin
  Result := Pos(Sub, S) > 0;
end;

function TempDir: string;
begin
  Result := GetTempDir(False) + 'iboard-lazarus-test-' + IntToStr(GetProcessID) + '-' + IntToStr(Random(1000000));
  ForceDirectories(Result);
end;

procedure RemoveDir_(const Dir: string);
var
  R: TSearchRec;
begin
  if FindFirst(Dir + '/*', faAnyFile, R) = 0 then
  begin
    repeat
      if (R.Name <> '.') and (R.Name <> '..') then
        DeleteFile(Dir + '/' + R.Name);
    until FindNext(R) <> 0;
    FindClose(R);
  end;
  RemoveDir(Dir);
end;

function Obj(const Json: string): TJSONObject;
begin
  Result := TJSONObject(GetJSON(Json));
end;

{ ------------------------------------------------------------------ config }

procedure TestConfig;
var
  Dir, Path: string;
  Env: TStringList;
  C: TIbConfig;
begin
  Dir := TempDir;
  Path := Dir + '/config';
  WriteTextFile(Path, 'IBOARD_URL="https://file.example/"'#10'IBOARD_TOKEN=''filetoken'''#10'IBOARD_TOKEN=last'#10);
  Env := TStringList.Create;
  try
    Env.Values['IBOARD_CONFIG'] := Path;
    C := LoadConfig([], Env);
    Check('config ok', ConfigOk(C));
    Eq('config file url', 'https://file.example', C.Url);
    Eq('config file token, last wins', 'last', C.Token);

    Env.Values['IBOARD_URL'] := 'https://env.example';
    Env.Values['IBOARD_TOKEN'] := 'envtoken';
    C := LoadConfig([], Env);
    Eq('env url', 'https://env.example', C.Url);
    Eq('env token', 'envtoken', C.Token);
    C := LoadConfig(['-u', 'https://cli.example'], Env);
    Eq('cli url', 'https://cli.example', C.Url);
    C := LoadConfig(['-c', Path], Env);
    Eq('-c wins over env url', 'https://file.example', C.Url);
    Eq('-c wins over env token', 'last', C.Token);

    { font scale }
    WriteTextFile(Path, 'IBOARD_URL=https://x'#10'IBOARD_TOKEN=t'#10'IBOARD_LAZARUS_FONT_SCALE=0,85'#10);
    Env.Clear;
    Env.Values['IBOARD_CONFIG'] := Path;
    EqF('font scale from file', 0.85, LoadConfig([], Env).FontScale);
    Env.Values['IBOARD_LAZARUS_FONT_SCALE'] := '1.2';
    EqF('font scale from env', 1.2, LoadConfig([], Env).FontScale);
    EqF('font scale -c', 0.85, LoadConfig(['-c', Path], Env).FontScale);
    Env.Values['IBOARD_LAZARUS_FONT_SCALE'] := '3';
    C := LoadConfig([], Env);
    EqF('bad font scale falls back', 1.0, C.FontScale);
    Check('bad font scale warns', Contains(C.Warning, 'ignored'));
    Check('bad font scale keeps config ok', ConfigOk(C));
    EqF('parse word', 0, ParseFontScale('small'));
    EqF('parse blanks', 0.5, ParseFontScale(' 0.5 '));

    { problems }
    Env.Clear;
    Env.Values['IBOARD_CONFIG'] := Dir + '/missing';
    Check('no url', Contains(LoadConfig([], Env).Error, 'no blog URL'));
    Env.Values['IBOARD_URL'] := 'https://x';
    Check('no token', Contains(LoadConfig([], Env).Error, 'no API token'));
    Check('missing -c', Contains(LoadConfig(['-c', Dir + '/missing'], Env).Error, 'cannot read config'));
    Check('no token argument', Contains(LoadConfig(['--token', 'x'], Env).Error, 'unknown argument'));
    Check('help', LoadConfig(['--help'], Env).Help);
    Env.Values['IBOARD_TOKEN'] := 'a'#10'b';
    Check('token with line break', Contains(LoadConfig([], Env).Error, 'line break'));
  finally
    Env.Free;
    RemoveDir_(Dir);
  end;
end;

{ --------------------------------------------------------------------- api }

procedure TestApiHelpers;
var
  R: TApiResponse;
  D: TJSONData;
begin
  Eq('list query encodes', 'status=draft&sort=subject&dir=asc&limit=100&offset=200&q=a%2Bb%20%26%20c&tag=c%2B%2B',
     ListQuery('draft', 'subject', 'asc', 'a+b & c', 'c++', 100, 200));
  Eq('list query without filters', 'status=all&sort=published_at&dir=desc&limit=100&offset=0',
     ListQuery('all', 'published_at', 'desc', '', '', 100, 0));

  R := Default(TApiResponse);
  R.Status := 422;
  R.Body := '{"error":"invalid","errors":{"subject":["can''t be blank"]}}';
  Eq('api error one line', 'HTTP 422 invalid: {"subject":["can''t be blank"]}', ApiError(R));
  R.Status := 401;
  Check('api 401', Contains(ApiError(R), 'token invalid'));
  R.Status := 0;
  R.NetworkError := 'Connection refused';
  Eq('api network error', 'connection failed: Connection refused', ApiError(R));
  R.Status := 500;
  R.Body := 'not json';
  Eq('api error without json', 'HTTP 500 error', ApiError(R));

  R.Status := 200;
  R.Body := '{"data":[1,2]}';
  Check('api ok', ApiOk(R));
  D := ApiData(R);
  Check('api data array', (D <> nil) and (D.JSONType = jtArray) and (D.Count = 2));
  D.Free;

  Eq('mime by extension', 'image/jpeg', MimeType('/x/Photo.JPG'));
  Eq('mime unknown', 'application/octet-stream', MimeType('x.bin'));
end;

type
  TServer = class(TThread)
  public
    Server: TFPHttpServer;
    Request: string;
    Auth: string;
    Body: string;
    procedure Handle(Sender: TObject; var ARequest: TFPHTTPConnectionRequest;
      var AResponse: TFPHTTPConnectionResponse);
    procedure Execute; override;
  end;

procedure TServer.Handle(Sender: TObject; var ARequest: TFPHTTPConnectionRequest;
  var AResponse: TFPHTTPConnectionResponse);
begin
  Request := ARequest.Method + ' ' + ARequest.URI;
  Auth := ARequest.Authorization;
  AResponse.ContentType := 'application/json';
  AResponse.Content := Body;
  AResponse.Code := 200;
end;

procedure TServer.Execute;
begin
  try
    Server.Active := True;
  except
  end;
end;

procedure TestApiRequest;
var
  S: TServer;
  R: TApiResponse;
  Port: Integer;
begin
  Port := 20000 + Random(20000);
  S := TServer.Create(True);
  S.Server := TFPHttpServer.Create(nil);
  S.Server.Port := Port;
  S.Server.OnRequest := @S.Handle;
  S.Body := '{"data":[{"id":7,"subject":"Hi"}]}';
  S.Start;
  Sleep(300);
  R := ApiGet('http://127.0.0.1:' + IntToStr(Port), 'secret-token',
              '/api/posts?' + ListQuery('all', 'published_at', 'desc', 'x y', '', 100, 0));
  Eq('request status', '200', IntToStr(R.Status));
  Eq('request line', 'GET /api/posts?status=all&sort=published_at&dir=desc&limit=100&offset=0&q=x%20y', S.Request);
  Eq('token in the header', 'Bearer secret-token', S.Auth);
  Check('token not in the URL', not Contains(S.Request, 'secret'));
  Check('body arrives', Contains(R.Body, '"Hi"'));

  R := ApiGet('http://127.0.0.1:1', 'x', '/api/me');
  Check('refused connection gives status 0', (R.Status = 0) and (R.NetworkError <> ''));

  S.Server.Active := False;
  { the server thread leaves its accept loop on the next connection }
  ApiGet('http://127.0.0.1:' + IntToStr(Port), '', '/');
  S.WaitFor;
  S.Server.Free;
  S.Free;
end;

{ ---------------------------------------------------------------- commands }

function Names(const C: TCommands): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(C) do
  begin
    if I > 0 then
      Result := Result + '|';
    Result := Result + C[I].Id;
  end;
end;

procedure TestCommands;
begin
  Eq('match p n', 'publish.notify', Names(MatchCommands('p n', True, True)));
  Eq('publish needs a draft', '', Names(MatchCommands('p', True, False)));
  Eq('commands needing a post hidden', 'edit', Names(MatchCommands('ed', True, False)));
  Eq('no post, no edit', '', Names(MatchCommands('ed', False, False)));
  Eq('li d', 'list.drafts', Names(MatchCommands('li d', False, False)));
  Eq('sort words', 'sort.created|sort.published|sort.subject|sort.reverse', Names(MatchCommands('l s ', False, False)));
  Eq('complete l', 'L', CompleteCommand('l', False, False));
  Eq('complete la', 'Language ', CompleteCommand('la', False, False));
  Eq('complete li d', 'List Drafts', CompleteCommand('li d', False, False));
  Eq('complete p n', 'Publish Notify', CompleteCommand('p n', True, True));
  Eq('complete unknown keeps query', 'zz', CompleteCommand('zz', False, False));
  Eq('complete leading blank', 'Help', CompleteCommand('  he', False, False));
  Eq('complete empty', '', CompleteCommand('', False, False));
  Eq('complete li s', 'List S', CompleteCommand('li s', False, False));
  Eq('complete li so', 'List Sort ', CompleteCommand('li so', False, False));
end;

{ ----------------------------------------------------------- post format }

procedure TestArticle;
var
  P: TJSONObject;
  A: TArticle;
  S: string;
begin
  P := Obj('{"subject_en": "Hello", "subject_de": "Hallo", "tags": ["#one", "#two"],' +
           '"visibility": "public", "comment_visibility": "users",' +
           '"languages": ["en", "de"], "body_en": "English", "body_de": "Deutsch"}');
  Eq('article from post', '---'#10'subject: Hello'#10'subject_de: Hallo'#10'tags: one two'#10 +
     'visibility: public'#10'comments: users'#10'---'#10'English'#10#10'--- de ---'#10#10'Deutsch'#10,
     ToArticle(P));
  P.Free;

  P := Obj('{"subject_de": "Hallo", "languages": ["de"], "body_en": null, "body": "Deutsch", "body_de": "Deutsch"}');
  S := ToArticle(P);
  Check('only German: no subject line', not Contains(S, #10'subject: '));
  Check('only German: hint', Contains(S, '# English: add ''subject:'''));
  Check('only German: German body', Copy(S, Length(S) - 19, 20) = '--- de ---'#10#10'Deutsch'#10);
  P.Free;

  A := ParseArticle('---'#10'subject: Hello'#10'subject_de: Hallo'#10'# comment: no'#10'tags: one, two'#10'---'#10 +
                    'English'#10#10'--- de ---'#10#10'Deutsch'#10);
  Eq('parse subject', 'Hello', A.Subject);
  Eq('parse subject_de', 'Hallo', A.SubjectDe);
  Eq('parse tags', 'one two', JoinStrings(A.Tags, ' '));
  Eq('parse body en', 'English', A.BodyEn);
  Eq('parse body de', 'Deutsch', A.BodyDe);
  A := ParseArticle(NewTemplate);
  Check('template has no subject', A.Subject = '');
  Check('template has no body', A.BodyEn = '');
  A := ParseArticle('just text');
  Eq('no front matter', 'just text', A.BodyEn);

  P := Obj('{"languages":["de"],"subject":"S","subject_de":"D"}');
  Eq('language falls back', 'de', ShowLanguage(P, 'en'));
  Eq('subject de', 'D', PostSubject(P, 'de'));
  Eq('subject falls back', 'S', PostSubject(P, 'en'));
  P.Free;
  P := Obj('{"id": 7, "n": 1.5, "b": true}');
  Eq('json int', '7', JStr(P, 'id'));
  Eq('json float', '1.5', JStr(P, 'n'));
  Eq('json bool', 'true', JStr(P, 'b'));
  Eq('json missing', '', JStr(P, 'x'));
  P.Free;
end;

function Kinds(const B: TBlocks): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(B) do
  begin
    if I > 0 then
      Result := Result + ' ';
    Result := Result + B[I].Kind;
  end;
end;

procedure TestBlocks;
var
  Atts: TJSONArray;
  B: TBlocks;
begin
  Atts := TJSONArray(GetJSON('[' +
    '{"filename":"a.jpg","title":"A","description":"*Photo*","content_type":"image/jpeg","url":"/uploads/a.jpg"},' +
    '{"filename":"b.pdf","title":"","content_type":"application/pdf","url":"/uploads/b.pdf"},' +
    '{"filename":"c.mp4","title":"C","content_type":"video/mp4","url":"/uploads/c.mp4"},' +
    '{"filename":"d.mp3","title":"D","content_type":"application/octet-stream","url":"/uploads/d.mp3"}]'));
  B := DisplayBlocks('Intro {a.jpg,width}'#10#10'mid {gone.png} `{a.jpg}` {break}'#10#10 +
                     '{b.pdf}{c.mp4,center,50%}{d.mp3}'#10#10'end', Atts, 'https://blog');
  Eq('block kinds', 'markdown image markdown file video audio markdown', Kinds(B));
  if Length(B) = 7 then
  begin
    Eq('image url', 'https://blog/uploads/a.jpg', B[1].Url);
    Eq('image title', 'A', B[1].Title);
    Eq('image description', '*Photo*', B[1].Description);
    Eq('image width', '100%', B[1].Width);
    Eq('image align', '', B[1].Align);
    Check('missing attachment', Contains(B[2].Text, '_(attachment gone.png missing)_'));
    Check('code span untouched', Contains(B[2].Text, '`{a.jpg}`'));
    Check('break clears', Contains(B[2].Text, '<br clear="all"/>'));
    Eq('file title falls back to name', 'b.pdf', B[3].Title);
    Eq('video width', '50%', B[4].Width);
    Eq('video align', 'center', B[4].Align);
    Eq('first block', 'Intro', B[0].Text);
  end;

  B := DisplayBlocks('{a.jpg,right,9rem} text', Atts, 'https://blog');
  Eq('floated image is one block', '1', IntToStr(Length(B)));
  Eq('floated image stays in the text',
     '<img src="https://blog/uploads/a.jpg" alt="A" width="144" align="right"/> text', B[0].Text);

  B := DisplayBlocks('<div style="x"><iframe src="https://yt/embed/1" title="Talk" allowfullscreen></iframe></div>', nil, '');
  Eq('iframe as link', '▶ [Talk](https://yt/embed/1)', B[0].Text);

  B := DisplayBlocks('```'#10'{a.jpg}'#10'```', Atts, '');
  Eq('fence untouched', '```'#10'{a.jpg}'#10'```', B[0].Text);
  B := DisplayBlocks('a { b } {a.jpg,bogus}', Atts, 'https://blog');
  Eq('unknown option gives the default block', 'markdown image', Kinds(B));
  Atts.Free;

  Eq('rem', '144', LengthAttr('9rem'));
  Eq('px', '120', LengthAttr(' 120px '));
  Eq('percent', '50%', LengthAttr('50%'));
  Eq('percent capped', '100%', LengthAttr('250%'));
  Eq('fraction', '24', LengthAttr('1.5em'));
  Eq('vw is no length here', '', LengthAttr('10vw'));
  Eq('garbage', '', LengthAttr('wide'));
end;

{ ---------------------------------------------------------------- markdown }

procedure TestMarkdown;
begin
  Eq('paragraphs', '<p>One</p>'#10'<p>Two</p>'#10, MarkdownToHtml('One'#10#10'Two'));
  Eq('soft break', '<p>a'#10'b</p>'#10, MarkdownToHtml('a'#10'b'));
  Eq('hard break', '<p>a<br/>'#10'b</p>'#10, MarkdownToHtml('a  '#10'b'));
  Eq('heading', '<h2>Title</h2>'#10, MarkdownToHtml('## Title ##'));
  Eq('setext', '<h1>Title</h1>'#10, MarkdownToHtml('Title'#10'====='));
  Eq('emphasis', '<p><strong>b</strong> <em>i</em> <s>s</s> <code>c&lt;</code></p>'#10,
     MarkdownToHtml('**b** *i* ~~s~~ `c<`'));
  Eq('intraword underscore', '<p>snake_case_name</p>'#10, MarkdownToHtml('snake_case_name'));
  Eq('link', '<p><a href="https://x">a <em>b</em></a></p>'#10, MarkdownToHtml('[a *b*](https://x)'));
  Eq('image', '<p><img src="p.png" alt="alt"/></p>'#10, MarkdownToHtml('![alt](p.png)'));
  Eq('autolink', '<p>see <a href="https://x.y/z">https://x.y/z</a>.</p>'#10, MarkdownToHtml('see https://x.y/z.'));
  Eq('escape', '<p>a &lt; b &amp; *c*</p>'#10, MarkdownToHtml('a < b & \*c\*'));
  Eq('entity kept', '<p>&copy;</p>'#10, MarkdownToHtml('&copy;'));
  Eq('raw inline html', '<p><img src="a" align="right"/> text</p>'#10, MarkdownToHtml('<img src="a" align="right"/> text'));
  Eq('html block', '<div class="x">'#10'<b>y</b>'#10'</div>'#10, MarkdownToHtml('<div class="x">'#10'<b>y</b>'#10'</div>'));
  Eq('fence', '<pre>a &lt;b&gt;'#10'  c'#10'</pre>'#10, MarkdownToHtml('```elixir'#10'a <b>'#10'  c'#10'```'));
  Eq('indented code', '<pre>x = 1'#10'</pre>'#10, MarkdownToHtml('    x = 1'));
  Eq('rule', '<hr/>'#10, MarkdownToHtml('---'));
  Eq('quote', '<blockquote>'#10'<p>q'#10'r</p>'#10'</blockquote>'#10, MarkdownToHtml('> q'#10'> r'));
  Eq('tight list', '<ul>'#10'<li>a</li>'#10'<li>b</li>'#10'</ul>'#10, MarkdownToHtml('- a'#10'- b'));
  Eq('ordered list', '<ol start="3">'#10'<li>a</li>'#10'<li>b</li>'#10'</ol>'#10, MarkdownToHtml('3. a'#10'4. b'));
  Eq('nested list', '<ul>'#10'<li>a'#10'<ul>'#10'<li>b</li>'#10'</ul></li>'#10'<li>c</li>'#10'</ul>'#10,
     MarkdownToHtml('- a'#10'  - b'#10'- c'));
  Eq('loose list', '<ul>'#10'<li><p>a</p></li>'#10'<li><p>b</p></li>'#10'</ul>'#10, MarkdownToHtml('- a'#10#10'- b'));
  Eq('list after paragraph', '<p>Intro</p>'#10'<ul>'#10'<li>a</li>'#10'</ul>'#10, MarkdownToHtml('Intro'#10'- a'));
  Eq('table', '<table border="1" cellpadding="6" cellspacing="0">'#10'<tr><th>A</th><th>B</th></tr>'#10 +
     '<tr><td>1</td><td><em>2</em></td></tr>'#10'</table>'#10,
     MarkdownToHtml('| A | B |'#10'|---|:-:|'#10'| 1 | *2* |'));
  Eq('break tag stays', '<br clear="all"/>'#10, MarkdownToHtml('<br clear="all"/>'));
  Eq('star in text', '<p>2 * 3 * 4</p>'#10, MarkdownToHtml('2 * 3 * 4'));
end;

{ -------------------------------------------------------------- appearance }

procedure TestAppearance;
var
  Dir, F: string;
  A: TAppearance;
  Light: TRgb;
begin
  Dir := TempDir;
  F := Dir + '/s.conf';
  A := TAppearance.Create(F);
  Eq('default mode', 'system', A.Mode);
  Check('no portal answer is dark', A.Dark);
  A.SetSystemScheme(2);
  Check('portal light', not A.Dark);
  A.SetMode('dark');
  Check('dark mode', A.Dark);
  A.SetMode('bogus');
  Eq('bogus mode ignored', 'dark', A.Mode);
  A.Free;
  A := TAppearance.Create(F);
  Eq('mode kept', 'dark', A.Mode);
  A.Free;

  Eq('accent unchanged on dark', '#ffd60a', ColorHex(ReadableAccent(HexColor('#FFD60A', 0), True)));
  Light := ReadableAccent(HexColor('#FFD60A', 0), False);
  Check('accent darkened on light', (RgbRed(Light) + RgbGreen(Light)) div 2 < 160);
  Eq('dark accent kept on light', '#1a4fa0', ColorHex(ReadableAccent(HexColor('#1a4fa0', 0), False)));
  Eq('foreground on yellow', '#111111', ColorHex(ForegroundOn(HexColor('#FFD60A', 0))));
  Eq('foreground on blue', '#ffffff', ColorHex(ForegroundOn(HexColor('#1a4fa0', 0))));

  DeleteFile(F);
  A := TAppearance.Create(F);
  A.SetDefaultFontScale(0.85);
  EqF('default font scale', 0.85, A.FontScale);
  A.Zoom(2);
  EqF('zoom', 0.95, A.FontScale);
  A.Zoom(-100);
  EqF('zoom floor', 0.5, A.FontScale);
  A.Zoom(1);
  A.Free;
  A := TAppearance.Create(F);
  A.SetDefaultFontScale(0.85);
  EqF('picked size wins over the config', 0.55, A.FontScale);
  A.ResetZoom;
  EqF('reset', 0.85, A.FontScale);
  A.Free;
  A := TAppearance.Create(F);
  EqF('reset removed the saved size', 1.0, A.FontScale);
  A.Free;

  WriteTextFile(Dir + '/colors.toml', 'foreground = "#ffffff"'#10'accent = "#7aa2f7"'#10);
  Eq('omarchy accent', '#7aa2f7', ReadOmarchyAccent(Dir + '/colors.toml'));
  Eq('no colors file', '', ReadOmarchyAccent(Dir + '/none.toml'));
  Eq('portal read', '1', IntToStr(ParsePortalScheme('(<<uint32 1>>,)')));
  Eq('portal monitor', '2', IntToStr(ParsePortalScheme(
     '/org/freedesktop/portal/desktop: org.freedesktop.portal.Settings.SettingChanged (''org.freedesktop.appearance'', ''color-scheme'', <uint32 2>)')));
  Eq('portal garbage', '-1', IntToStr(ParsePortalScheme('Error: no such')));
  RemoveDir_(Dir);
end;

{ -------------------------------------------------------------------- page }

type
  TSizes = class
    function Size(const Url: string; out W, H: Integer): Boolean;
  end;

function TSizes.Size(const Url: string; out W, H: Integer): Boolean;
begin
  W := 1600;
  H := 1200;
  Result := Pos('missing', Url) = 0;
end;

procedure TestPage;
var
  W, H: Integer;
  Style: TPageStyle;
  Sizes: TSizes;
  Media: TStringList;
  P: TJSONObject;
  Html: string;
  Urls: TStringArray;
  A: TArticle;
begin
  FitImage(1600, 1200, '', 800, W, H);
  Eq('fit to column', '800x600', Format('%dx%d', [W, H]));
  FitImage(400, 300, '', 800, W, H);
  Eq('small image keeps its size', '400x300', Format('%dx%d', [W, H]));
  FitImage(1600, 1200, '50%', 800, W, H);
  Eq('percent of column', '400x300', Format('%dx%d', [W, H]));
  FitImage(1600, 1200, '200', 800, W, H);
  Eq('pixel width', '200x150', Format('%dx%d', [W, H]));

  Style.Palette := Default(TPalette);
  Style.Column := 800;
  Sizes := TSizes.Create;
  Media := TStringList.Create;
  P := Obj('{"id": 7, "published": true, "published_at": "2026-12-22T20:00:00Z", "languages": ["en"],' +
           '"subject": "Hi <there>", "tags": ["#a b"], "body": "Text {p.jpg,right,50%} {v.mp4} {missing.png}",' +
           '"attachments": [' +
           '{"filename":"p.jpg","title":"P","content_type":"image/jpeg","url":"/u/p.jpg","size":2048},' +
           '{"filename":"v.mp4","title":"V","content_type":"video/mp4","url":"/u/v.mp4"},' +
           '{"filename":"missing.png","title":"M","content_type":"image/png","url":"/u/missing.png"}]}');
  try
    Html := ReaderHtml(P, 'en', 'https://b', Style, @Sizes.Size, Media);
    Check('subject escaped', Contains(Html, '<h1>Hi &lt;there&gt;</h1>'));
    Check('tag link', Contains(Html, 'href="iboard-tag:a%20b"'));
    Check('placeholder copy link', Contains(Html, 'href="iboard-copy:%7Bp.jpg%7D"'));
    Check('floated image fitted', Contains(Html, 'width="384" height="288" align="right" hspace="16"'));
    Check('video box plays', Contains(Html, 'iboard-play:'));
    Check('image not there yet is a link', Contains(Html, '">[M]</a>'));
    Eq('media: 3 attachments, then the video and the image block', '5', IntToStr(Media.Count));
    Eq('media entry', 'https://b/u/p.jpg'#9'p.jpg', Media[0]);
  finally
    P.Free;
  end;

  A := ParseArticle('---'#10'subject: S'#10'---'#10'![x](https://i/1.png) <img src="https://i/2.png"/> ![y](https://i/1.png)');
  Urls := ImageUrls(DisplayBlocks(A.BodyEn, nil, ''));
  Eq('image urls, once each', 'https://i/1.png https://i/2.png', JoinStrings(Urls, ' '));
  Media.Clear;
  Html := PreviewHtml(A, 'de', '', nil, Style, @Sizes.Size, Media);
  Check('preview without German subject falls back', Contains(Html, '<h1>S</h1>'));
  Check('message page', Contains(MessageHtml('a & b', Style), 'a &amp; b'));
  Media.Free;
  Sizes.Free;
end;

{ ------------------------------------------------------------------- utils }

procedure TestUtil;
var
  Dir: string;
begin
  Dir := TempDir;
  Eq('unique path', Dir + '/a.pdf', UniquePath(Dir, 'a.pdf'));
  WriteTextFile(Dir + '/a.pdf', '');
  WriteTextFile(Dir + '/a-1.pdf', '');
  Eq('unique path counts', Dir + '/a-2.pdf', UniquePath(Dir, 'a.pdf'));
  Eq('unique path strips dirs', Dir + '/x', UniquePath(Dir, '../../etc/x'));
  Eq('unique path empty', Dir + '/download', UniquePath(Dir, ''));
  RemoveDir_(Dir);
  Eq('absolute keeps', 'https://o/x', AbsoluteUrl('https://b', 'https://o/x'));
  Eq('absolute root', 'https://b/posts/1', AbsoluteUrl('https://b', '/posts/1'));
  Eq('absolute relative', 'https://b/x', AbsoluteUrl('https://b', 'x'));
  Eq('absolute mailto', 'mailto:a@b', AbsoluteUrl('https://b', 'mailto:a@b'));
  Check('same origin', SameOrigin('https://B/x?y', 'https://b'));
  Check('other port', not SameOrigin('https://b:8443/x', 'https://b'));
  Eq('percent', 'a%2Bb%20c~', PercentEncode('a+b c~'));
  Eq('simplified', 'a b c', Simplified('  a'#10#9'b   c '));
end;

{ -------------------------------------------------------------------- i18n }

{ The string literals passed to Tr/TrF in src/*.pas ('' unescaped) that
  have no German entry, each on its own line. }
function MissingTranslations: string;
var
  R: TSearchRec;
  Text, Lit: string;
  I, J: Integer;
begin
  Result := '';
  if FindFirst('src/*.pas', faAnyFile, R) <> 0 then
    Exit('  (src/ not found: run the tests from the project root)');
  repeat
    if not ReadTextFile('src/' + R.Name, Text) then
      Continue;
    I := 1;
    while I < Length(Text) do
    begin
      if ((Copy(Text, I, 4) = 'Tr(''') or (Copy(Text, I, 5) = 'TrF(''')) and
         ((I = 1) or not (Text[I - 1] in ['A'..'Z', 'a'..'z', '0'..'9', '_'])) then
      begin
        J := Pos('''', Copy(Text, I, 6)) + I;  { first char of the literal }
        Lit := '';
        while J <= Length(Text) do
        begin
          if Text[J] = '''' then
            if (J < Length(Text)) and (Text[J + 1] = '''') then
            begin
              Lit := Lit + '''';
              Inc(J, 2);
              Continue;
            end
            else
              Break;
          Lit := Lit + Text[J];
          Inc(J);
        end;
        if not HasTranslation(Lit) and (Pos(#10 + Lit + #10, Result + #10) = 0) then
          Result := Result + #10'    ' + Lit;
        I := J;
      end;
      Inc(I);
    end;
  until FindNext(R) <> 0;
  FindClose(R);
end;

procedure TestI18n;
var
  Dir, Missing: string;
  I: Integer;
begin
  Dir := TempDir;
  Eq('no language file is English', 'en', ReadLanguage(Dir + '/none'));
  WriteTextFile(Dir + '/language', 'de'#10);
  Eq('language file', 'de', ReadLanguage(Dir + '/language'));
  WriteTextFile(Dir + '/language', 'not a code'#10);
  Eq('bad language file', 'en', ReadLanguage(Dir + '/language'));
  RemoveDir_(Dir);
  SetLanguage('de');
  Eq('German', 'Abbrechen', Tr('Cancel'));
  Eq('German plural', '1 Beitrag', PostCountText(1, False));
  Eq('German plural more', '3 Beiträge, weitere unten', PostCountText(3, True));
  Eq('unknown string stays', 'zz', Tr('zz'));
  Eq('German table sorted', '', TranslationOrderError);
  Missing := MissingTranslations;
  for I := 0 to High(AllCommands) do
    if not HasTranslation(AllCommands[I].Description) then
      Missing := Missing + #10'    ' + AllCommands[I].Description;
  for I := 0 to High(HelpRows) do
    if (HelpRows[I][1] <> '') and not HasTranslation(HelpRows[I][1]) then
      Missing := Missing + #10'    ' + HelpRows[I][1];
  Check('every Tr literal in src/ has a German entry', Missing = '');
  if Missing <> '' then
    WriteLn('  missing:', Missing);
  SetLanguage('en');
  Eq('English', 'Cancel', Tr('Cancel'));
  Eq('English plural', '1 post', PostCountText(1, False));
end;

begin
  Randomize;
  TestConfig;
  TestApiHelpers;
  TestApiRequest;
  TestCommands;
  TestArticle;
  TestBlocks;
  TestMarkdown;
  TestPage;
  TestAppearance;
  TestUtil;
  TestI18n;
  WriteLn(Passed, ' passed, ', Failed, ' failed');
  if Failed > 0 then
    Halt(1);
end.
