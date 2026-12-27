{ The blog's JSON API over fphttpclient. Calls block; the window runs them
  in IbJobs threads. The token only ever goes into the Authorization header,
  and API requests do not follow redirects, so it cannot travel to another
  host. No LCL. }
unit IbApi;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, fpjson;

type
  TApiResponse = record
    Status: Integer;        { HTTP status, 0 when the request never got one }
    Body: string;
    NetworkError: string;   { set when Status is 0 }
  end;

function ApiOk(const R: TApiResponse): Boolean;

{ The "data" member of a JSON object body, or nil. The caller frees it. }
function ApiData(const R: TApiResponse): TJSONData;

{ One-line description for the status line. }
function ApiError(const R: TApiResponse): string;

{ Query string of GET /api/posts. }
function ListQuery(const Status, Sort, Dir, Q, Tag: string; Limit, Offset: Integer): string;

function ApiGet(const Url, Token, Path: string): TApiResponse;
function ApiPost(const Url, Token, Path, Json: string): TApiResponse;
function ApiUpload(const Url, Token, PostId, FilePath, Title: string): TApiResponse;

{ Downloads Url (an attachment, no token) to Path through Path + ".part", so
  a failed download leaves nothing behind. Empty on success, else the error. }
function DownloadFile(const Url, Path: string): string;

{ Content type for a file name, by extension. }
function MimeType(const FileName: string): string;

implementation

uses
  fphttpclient, opensslsockets, openssl, jsonparser, IbUtil;

const
  UserAgent = 'iboard-lazarus';

function ApiOk(const R: TApiResponse): Boolean;
begin
  Result := (R.Status >= 200) and (R.Status < 300);
end;

function ParseJson(const S: string): TJSONData;
begin
  try
    Result := GetJSON(S);
  except
    Result := nil;
  end;
end;

function ApiData(const R: TApiResponse): TJSONData;
var
  Doc, D: TJSONData;
begin
  Result := nil;
  Doc := ParseJson(R.Body);
  if Doc = nil then
    Exit;
  try
    if Doc.JSONType = jtObject then
    begin
      D := TJSONObject(Doc).Find('data');
      if D <> nil then
        Result := D.Clone;
    end;
  finally
    Doc.Free;
  end;
end;

function ApiError(const R: TApiResponse): string;
const
  Keys: array[0..2] of string = ('error', 'detail', 'errors');
var
  Doc, V: TJSONData;
  Parts, Detail: string;
  I: Integer;
begin
  if R.Status = 0 then
    Exit('connection failed: ' + R.NetworkError);
  if R.Status = 401 then
    Exit('HTTP 401 — token invalid, revoked or expired');
  Parts := '';
  Doc := ParseJson(R.Body);
  try
    if (Doc <> nil) and (Doc.JSONType = jtObject) then
      for I := 0 to High(Keys) do
      begin
        V := TJSONObject(Doc).Find(Keys[I]);
        if V = nil then
          Continue;
        if V.JSONType = jtString then
          Detail := V.AsString
        else if V.JSONType in [jtArray, jtObject] then
          Detail := V.FormatJSON([foSingleLineArray, foSingleLineObject, foSkipWhiteSpace])
        else
          Continue;
        if Parts <> '' then
          Parts := Parts + ': ';
        Parts := Parts + Detail;
      end;
  finally
    Doc.Free;
  end;
  if Parts = '' then
    Parts := 'error';
  Result := Format('HTTP %d %s', [R.Status, Simplified(Parts)]);
end;

function ListQuery(const Status, Sort, Dir, Q, Tag: string; Limit, Offset: Integer): string;
begin
  Result := 'status=' + PercentEncode(Status) + '&sort=' + PercentEncode(Sort) +
            '&dir=' + PercentEncode(Dir) + '&limit=' + IntToStr(Limit) +
            '&offset=' + IntToStr(Offset);
  if Q <> '' then
    Result := Result + '&q=' + PercentEncode(Q);
  if Tag <> '' then
    Result := Result + '&tag=' + PercentEncode(Tag);
end;

function NewClient(const Token: string; TimeoutMs: Integer): TFPHTTPClient;
begin
  Result := TFPHTTPClient.Create(nil);
  Result.AllowRedirect := False;
  Result.IOTimeout := TimeoutMs;
  Result.ConnectTimeout := 15000;
  Result.AddHeader('User-Agent', UserAgent);
  if Token <> '' then
  begin
    Result.AddHeader('Authorization', 'Bearer ' + Token);
    Result.AddHeader('Accept', 'application/json');
  end;
end;

function Request(const Method, Url, Token, ContentType: string; Body: TStream;
  TimeoutMs: Integer): TApiResponse;
var
  C: TFPHTTPClient;
  Response: TStringStream;
begin
  Result := Default(TApiResponse);
  C := NewClient(Token, TimeoutMs);
  Response := TStringStream.Create('');
  try
    try
      if ContentType <> '' then
        C.AddHeader('Content-Type', ContentType);
      C.RequestBody := Body;
      { any status is an answer; only transport failures raise }
      C.HTTPMethod(Method, Url, Response, []);
      Result.Status := C.ResponseStatusCode;
      Result.Body := Response.DataString;
    except
      on E: Exception do
      begin
        Result.Status := 0;
        Result.NetworkError := E.Message;
      end;
    end;
  finally
    C.RequestBody := nil;
    Response.Free;
    C.Free;
  end;
end;

function ApiGet(const Url, Token, Path: string): TApiResponse;
begin
  Result := Request('GET', Url + Path, Token, '', nil, 30000);
end;

function ApiPost(const Url, Token, Path, Json: string): TApiResponse;
var
  Body: TStringStream;
begin
  Body := TStringStream.Create(Json);
  try
    Result := Request('POST', Url + Path, Token, 'application/json', Body, 30000);
  finally
    Body.Free;
  end;
end;

function MimeType(const FileName: string): string;
var
  E: string;
begin
  E := LowerCase(ExtractFileExt(FileName));
  case E of
    '.jpg', '.jpeg': Result := 'image/jpeg';
    '.png': Result := 'image/png';
    '.gif': Result := 'image/gif';
    '.webp': Result := 'image/webp';
    '.svg': Result := 'image/svg+xml';
    '.avif': Result := 'image/avif';
    '.mp4', '.m4v': Result := 'video/mp4';
    '.webm': Result := 'video/webm';
    '.mov': Result := 'video/quicktime';
    '.mkv': Result := 'video/x-matroska';
    '.mp3': Result := 'audio/mpeg';
    '.m4a': Result := 'audio/mp4';
    '.ogg', '.oga', '.opus': Result := 'audio/ogg';
    '.wav': Result := 'audio/wav';
    '.flac': Result := 'audio/flac';
    '.pdf': Result := 'application/pdf';
    '.md', '.txt': Result := 'text/plain';
    '.zip': Result := 'application/zip';
  else
    Result := 'application/octet-stream';
  end;
end;

function ApiUpload(const Url, Token, PostId, FilePath, Title: string): TApiResponse;
var
  Boundary, Name, Head: string;
  Body: TMemoryStream;
  F: TFileStream;

  procedure Put(const S: string);
  begin
    if S <> '' then
      Body.WriteBuffer(S[1], Length(S));
  end;

begin
  Result := Default(TApiResponse);
  try
    F := TFileStream.Create(FilePath, fmOpenRead or fmShareDenyWrite);
  except
    on E: Exception do
    begin
      Result.NetworkError := E.Message;
      Exit;
    end;
  end;
  Body := TMemoryStream.Create;
  try
    Boundary := '----iboard' + IntToHex(Random(MaxInt), 8) + IntToHex(Random(MaxInt), 8);
    Name := ExtractFileName(FilePath);
    { RFC 7578 quoting: backslash and double quote are escaped }
    Name := StringReplace(Name, '\', '\\', [rfReplaceAll]);
    Name := StringReplace(Name, '"', '\"', [rfReplaceAll]);
    Head := '--' + Boundary + #13#10 +
            'Content-Disposition: form-data; name="file"; filename="' + Name + '"'#13#10 +
            'Content-Type: ' + MimeType(FilePath) + #13#10#13#10;
    Put(Head);
    Body.CopyFrom(F, 0);
    Put(#13#10);
    if Title <> '' then
      Put('--' + Boundary + #13#10 + 'Content-Disposition: form-data; name="title"'#13#10#13#10 +
          Title + #13#10);
    Put('--' + Boundary + '--'#13#10);
    Body.Position := 0;
    Result := Request('POST', Url + '/api/posts/' + PostId + '/attachments', Token,
                      'multipart/form-data; boundary=' + Boundary, Body, 600000);
  finally
    Body.Free;
    F.Free;
  end;
end;

function DownloadFile(const Url, Path: string): string;
var
  C: TFPHTTPClient;
  Part: string;
  Out_: TFileStream;
begin
  Result := '';
  Part := Path + '.part';
  C := TFPHTTPClient.Create(nil);
  try
    C.AllowRedirect := True;
    C.MaxRedirects := 5;
    C.IOTimeout := 120000;
    C.ConnectTimeout := 15000;
    C.AddHeader('User-Agent', UserAgent);
    try
      Out_ := TFileStream.Create(Part, fmCreate);
      try
        C.HTTPMethod('GET', Url, Out_, [200]);
      finally
        Out_.Free;
      end;
      if not RenameFile(Part, Path) then
        Result := 'cannot write ' + Path;
    except
      on E: Exception do
        Result := E.Message;
    end;
  finally
    C.Free;
    if FileExists(Part) then
      DeleteFile(Part);
  end;
end;

initialization
  { Loading libssl is not thread-safe: do it once here, on the main thread,
    before any request thread runs. }
  InitSSLInterface;
end.
