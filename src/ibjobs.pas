{ Requests off the main thread. A job runs one API call, a download, or the
  download of a post's images into the cache, then calls OnDone on the main
  thread (TThread.Synchronize, which the LCL main loop serves) and frees
  itself. Callers tell answers apart by Purpose and drop stale ones by Tag
  (a generation counter). No LCL. }
unit IbJobs;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, IbApi;

type
  TJobKind = (jkGet, jkPost, jkUpload, jkDownload, jkImages);

  TIbJob = class;
  TJobDone = procedure(Job: TIbJob) of object;

  TIbJob = class(TThread)
  private
    FOnDone: TJobDone;
    procedure CallDone;
  protected
    procedure Execute; override;
  public
    Kind: TJobKind;
    Purpose: string;     { 'list', 'post', 'me', 'edit', ... }
    Tag: Int64;          { generation the caller compares with }
    Url, Token, Path, Body: string;
    FilePath, Title: string;
    Target: string;      { jkDownload: where to save }
    Images: TStringList; { jkImages: URL<TAB>cache file, missing ones fetched }
    Response: TApiResponse;
    Error: string;       { jkDownload / jkImages: empty on success }
    Extra: string;       { anything the caller wants back }
    constructor Create(AKind: TJobKind; const APurpose: string; ADone: TJobDone);
    destructor Destroy; override;
  end;

{ Jobs still running. }
function RunningJobs: Integer;

{ After this, finished jobs no longer call back (the window is closing). }
procedure StopCallbacks;

implementation

var
  Running: Integer = 0;
  Stopped: Boolean = False;

function RunningJobs: Integer;
begin
  Result := Running;
end;

procedure StopCallbacks;
begin
  Stopped := True;
end;

constructor TIbJob.Create(AKind: TJobKind; const APurpose: string; ADone: TJobDone);
begin
  inherited Create(True);
  FreeOnTerminate := True;
  Kind := AKind;
  Purpose := APurpose;
  FOnDone := ADone;
  Images := TStringList.Create;
  Images.NameValueSeparator := #9;  { URLs contain '=' }
  InterLockedIncrement(Running);
end;

destructor TIbJob.Destroy;
begin
  Images.Free;
  inherited Destroy;
end;

procedure TIbJob.CallDone;
begin
  InterLockedDecrement(Running);
  if not Stopped and Assigned(FOnDone) then
    FOnDone(Self);
end;

procedure TIbJob.Execute;
var
  I: Integer;
  E: string;
begin
  try
    case Kind of
      jkGet: Response := ApiGet(Url, Token, Path);
      jkPost: Response := ApiPost(Url, Token, Path, Body);
      jkUpload: Response := ApiUpload(Url, Token, Path, FilePath, Title);
      jkDownload: Error := DownloadFile(Url, Target);
      jkImages:
        for I := 0 to Images.Count - 1 do
          if not FileExists(Images.ValueFromIndex[I]) then
          begin
            ForceDirectories(ExtractFileDir(Images.ValueFromIndex[I]));
            E := DownloadFile(Images.Names[I], Images.ValueFromIndex[I]);
            if (E <> '') and (Error = '') then
              Error := E;
          end;
    end;
  except
    on X: Exception do
      Error := X.Message;
  end;
  Synchronize(@CallDone);
end;

end.
