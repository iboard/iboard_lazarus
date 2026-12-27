{ The window: header bar, post list, reader, the built-in editor with live
  preview, and the status line. Everything that talks to the server runs in
  IbJobs threads; answers come back on the main thread and are dropped when
  a newer request of the same kind has been made since (generation
  counters, as in the Qt client). The UI is built in code, there is no
  .lfm. }
unit IbMain;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Math, Controls, Forms, Graphics, StdCtrls, ExtCtrls, Menus, Dialogs,
  LCLType, LCLIntf, Clipbrd, Process, fpjson, IpHtml, SynEdit, SynEditTypes, SynEditWrappedView,
  IbConfig, IbApi, IbJobs, IbPostFormat, IbPage, IbAppearance, IbI18n, IbCommands,
  IbWidgets, IbDialogs, IbUtil;

type
  TMainForm = class(TForm)
  private
    Cfg: TIbConfig;
    Look: TAppearance;
    Provider: TIbHtmlProvider;

    { header }
    Header: TPanel;
    LogoLabel: TLabel;
    BtnAll, BtnDrafts, BtnPublished, BtnSort, BtnLang, BtnSmaller, BtnScale, BtnLarger,
      BtnLook, BtnNew, BtnMenu: TIbButton;
    SearchEdit: TEdit;
    TagBox: TComboBox;
    SortMenu, MainMenu_: TPopupMenu;

    { body }
    Body: TPanel;
    List: TListBox;
    ListSplitter: TSplitter;
    Reader: TIpHtmlPanel;

    { editor }
    EditorPanel: TPanel;
    EditorBar: TPanel;
    EditorTitle: TLabel;
    BtnSend, BtnTerminal, BtnPreviewLang, BtnClose: TIbButton;
    FailureMemo: TMemo;
    Editor: TSynEdit;
    EditorSplitter: TSplitter;
    Preview: TIpHtmlPanel;

    { status line }
    StatusBar_: TPanel;
    StatusLabel, InfoLabel: TLabel;

    { list state }
    Posts: TJSONArray;
    HasMore: Boolean;
    ListLoading: Boolean;
    ListGen: Int64;
    Status, Sort, Dir, Query, TagFilter: string;
    Lang: string;              { language posts are shown in }

    { reader state }
    Current: TJSONObject;      { the post in the reader, nil for none }
    PostGen: Int64;
    ReaderMedia: TStringList;
    ReaderActive: Boolean;
    PendingOpen: string;       { id to show once the list has it }

    { editor state }
    EditId: string;            { '' for a new post }
    EditAttachments: TJSONArray;
    PreviewLang: string;
    PreviewMedia: TStringList;
    SavedText: string;
    SendProcess: TProcess;
    SendOutput: string;
    SendFile: string;
    SendId: string;
    ExternalFile: string;
    ExternalAge: LongInt;

    { images }
    CacheDir: string;
    ImageSizes: TStringList;   { URL<TAB>WxH, or "-" for unreadable }
    ImageGen: Int64;
    ReaderColumn: Integer;

    { desktop }
    PortalMonitor: TProcess;
    PortalBuffer: string;
    AccentFile, AccentStamp: string;
    LanguageFile: string;
    LanguageStamp: LongInt;
    UserLabel: string;

    ShowTimer, PreviewTimer, PollTimer, ResizeTimer, ScreenshotTimer: TTimer;
    Busy: Integer;
    PollCount: Integer;
    Closing: Boolean;

    procedure BuildUi;
    procedure BuildHeader;
    procedure BuildBody;
    procedure BuildEditor;
    procedure BuildStatus;
    procedure ApplyLook(Sender: TObject);
    procedure ApplyTexts;
    function DialogStyle: TDialogStyle;
    function FontPx(Base: Double): Integer;
    procedure StyleButton(B: TIbButton);
    function NewButton(AParent: TWinControl; AAlign: TAlign; AClick: TNotifyEvent): TIbButton;
    procedure StyleHtml(P: TIpHtmlPanel);

    procedure Say(const Msg: string; const Kind: string = '');
    procedure UpdateInfo;
    procedure Working(Delta: Integer);

    { requests }
    function NewJob(Kind: TJobKind; const Purpose, Path: string; ATag: Int64): TIbJob;
    procedure JobDone(Job: TIbJob);
    procedure LoadList(Append: Boolean);
    procedure ListLoaded(Job: TIbJob);
    procedure OpenPost(const Id: string);
    procedure PostLoaded(Job: TIbJob);
    procedure Publish(Notify: Boolean);
    procedure ShowAccount;
    procedure BeginEdit(const Id: string);
    procedure Upload(const Path, Title: string);
    procedure Download(N: Integer; Media: TStrings; AskPath: Boolean);
    procedure FetchImages(const Blocks: TBlocks; const Purpose: string);

    { list }
    procedure SetStatusFilter(const S: string);
    procedure SetSort(const Field: string);
    procedure ReverseSort;
    procedure SetTag(const T: string);
    procedure SetQuery(const Q: string);
    procedure FillTags;
    procedure UpdateHeaderState;
    function SelectedPost: TJSONObject;
    function SelectedId: string;
    function PostUrl(P: TJSONObject): string;
    procedure ListDrawItem(Control: TWinControl; Index: Integer; ARect: TRect; State: TOwnerDrawState);
    procedure ListSelectionChange(Sender: TObject; User: Boolean);
    procedure ShowTimerFired(Sender: TObject);
    procedure MoveSelection(Delta: Integer);
    procedure LoadMoreQueued;

    { reader }
    procedure RenderReader(KeepScroll: Boolean);
    function PageStyle(P: TIpHtmlPanel): TPageStyle;
    function ImageFile(const Url: string): string;
    function ImageSize(const Url: string; out W, H: Integer): Boolean;
    procedure HotClick(Sender: TObject);
    procedure HandleLink(const Href: string; Media: TStrings);
    procedure ScrollReader(Lines: Integer);
    procedure SetReaderActive(V: Boolean);
    procedure SetLang(const L: string);

    { editor }
    procedure OpenEditor(const Id, Article: string; Attachments: TJSONArray);
    function CloseEditor: Boolean;
    function EditorOpen: Boolean;
    function EditorDirty: Boolean;
    procedure EditorChange(Sender: TObject);
    procedure PreviewTimerFired(Sender: TObject);
    procedure RenderPreview(KeepScroll: Boolean);
    procedure Send;
    procedure StartSend(const Mode: string);
    procedure SendFinished;
    procedure OpenExternalEditor;
    procedure UpdateEditorTitle;

    { desktop }
    procedure StartPortal;
    procedure PollTimerFired(Sender: TObject);
    procedure ResizeTimerFired(Sender: TObject);
    procedure ScreenshotTimerFired(Sender: TObject);
    procedure ReadAccent;

    { commands and keys }
    procedure RunCommand(const Id: string);
    procedure CommandClicked(Sender: TObject);
    procedure SortClicked(Sender: TObject);
    procedure HeaderClicked(Sender: TObject);
    procedure SearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure TagBoxSelect(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormUTF8KeyPress(Sender: TObject; var UTF8Key: TUTF8Char);
    procedure FormDropFiles(Sender: TObject; const FileNames: array of string);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormResize(Sender: TObject);
    function TypingInField: Boolean;
    procedure AskOpen;
    procedure AskSearch;
    procedure AskAttachFile(const Path: string);
  public
    { Reads StartConfig; Application.CreateForm makes it the main form. }
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

var
  StartConfig: TIbConfig;

const
  AppVersion = '0.1.0';
  PageSize = 100;

implementation

uses
  md5, LazUTF8;

{ ------------------------------------------------------------- helpers }

function XdgDir(const Name, Fallback: string): string;
begin
  Result := GetEnvironmentVariable(Name);
  if Result = '' then
    Result := GetUserDir + Fallback;
  Result := ExcludeTrailingPathDelimiter(Result);
end;

function DownloadsDir: string;
var
  F, Line: string;
  Lines: TStringList;
  I: Integer;
begin
  Result := GetUserDir + 'Downloads';
  F := XdgDir('XDG_CONFIG_HOME', '.config') + '/user-dirs.dirs';
  if not FileExists(F) then
  begin
    if not DirectoryExists(Result) then
      Result := ExcludeTrailingPathDelimiter(GetUserDir);
    Exit;
  end;
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(F);
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[I]);
      if Copy(Line, 1, 18) = 'XDG_DOWNLOAD_DIR="' then
      begin
        Line := Copy(Line, 19, Length(Line) - 19);
        Line := StringReplace(Line, '$HOME', ExcludeTrailingPathDelimiter(GetUserDir), []);
        if DirectoryExists(Line) then
          Result := Line;
      end;
    end;
  finally
    Lines.Free;
  end;
  if not DirectoryExists(Result) then
    Result := ExcludeTrailingPathDelimiter(GetUserDir);
end;

function JArrayOf(P: TJSONObject; const Key: string): TJSONArray;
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

function JInt(P: TJSONObject; const Key: string): Integer;
begin
  Result := StrToIntDef(JStr(P, Key), 0);
end;

{ S cut to fit W pixels on C, with an ellipsis when cut. }
function Elide(C: TCanvas; const S: string; W: Integer): string;
var
  N: Integer;
begin
  Result := S;
  if C.TextWidth(S) <= W then
    Exit;
  N := UTF8Length(S);
  while (N > 0) and (C.TextWidth(UTF8Copy(S, 1, N) + '…') > W) do
    Dec(N);
  if N = 0 then
    Result := ''
  else
    Result := TrimRight(UTF8Copy(S, 1, N)) + '…';
end;

function CommandOutput(const Exe: string; const Args: array of string): string;
var
  S: string;
begin
  Result := '';
  try
    if RunCommand(Exe, Args, S, [poNoConsole]) then
      Result := S;
  except
    Result := '';
  end;
end;

function FileStamp(const Path: string): string;
begin
  if FileExists(Path) then
    Result := IntToStr(FileAge(Path))
  else
    Result := '';
end;

{ ------------------------------------------------------------ building }

constructor TMainForm.Create(AOwner: TComponent);
var
  ConfigHome: string;
begin
  inherited CreateNew(AOwner);
  Cfg := StartConfig;
  Status := 'all';
  Sort := 'published_at';
  Dir := 'desc';
  ConfigHome := XdgDir('XDG_CONFIG_HOME', '.config');
  LanguageFile := ConfigHome + '/omarchy/language';
  LanguageStamp := FileAge(LanguageFile);
  SetLanguage(ReadLanguage(LanguageFile));
  Lang := Language;
  PreviewLang := Lang;
  CacheDir := XdgDir('XDG_CACHE_HOME', '.cache') + '/iboard-lazarus/images';
  AccentFile := ExcludeTrailingPathDelimiter(GetUserDir) + '/.local/state/omarchy/current/theme/colors.toml';

  Posts := TJSONArray.Create;
  ReaderMedia := TStringList.Create;
  PreviewMedia := TStringList.Create;
  ImageSizes := TStringList.Create;
  ImageSizes.NameValueSeparator := #9;
  ImageSizes.Sorted := True;

  Look := TAppearance.Create(ConfigHome + '/iboard-lazarus/settings.ini');
  Look.SetDefaultFontScale(Cfg.FontScale);
  Look.SetSystemScheme(ParsePortalScheme(CommandOutput('gdbus', ['call', '--session',
    '--dest', 'org.freedesktop.portal.Desktop', '--object-path', '/org/freedesktop/portal/desktop',
    '--method', 'org.freedesktop.portal.Settings.ReadOne', 'org.freedesktop.appearance', 'color-scheme'])));
  ReadAccent;

  Provider := TIbHtmlProvider.Create(Self);
  Provider.OnImageFile := @ImageFile;

  Caption := 'iboard';
  Width := 1280;
  Height := 820;
  Position := poScreenCenter;
  KeyPreview := True;
  AllowDropFiles := True;
  OnKeyDown := @FormKeyDown;
  OnUTF8KeyPress := @FormUTF8KeyPress;
  OnDropFiles := @FormDropFiles;
  OnCloseQuery := @FormCloseQuery;
  OnResize := @FormResize;

  BuildUi;
  Look.OnChange := @ApplyLook;
  ApplyLook(nil);
  ApplyTexts;

  ShowTimer := TTimer.Create(Self);
  ShowTimer.Enabled := False;
  ShowTimer.Interval := 160;
  ShowTimer.OnTimer := @ShowTimerFired;
  PreviewTimer := TTimer.Create(Self);
  PreviewTimer.Enabled := False;
  PreviewTimer.Interval := 300;
  PreviewTimer.OnTimer := @PreviewTimerFired;
  ResizeTimer := TTimer.Create(Self);
  ResizeTimer.Enabled := False;
  ResizeTimer.Interval := 200;
  ResizeTimer.OnTimer := @ResizeTimerFired;
  PollTimer := TTimer.Create(Self);
  PollTimer.Interval := 250;
  PollTimer.OnTimer := @PollTimerFired;

  StartPortal;

  if not ConfigOk(Cfg) then
  begin
    Reader.SetHtmlFromStr(MessageHtml(Cfg.Error, PageStyle(Reader)));
    Say(Cfg.Error, 'err');
  end
  else
  begin
    if Cfg.Warning <> '' then
      Say(Cfg.Warning, 'warn');
    Reader.SetHtmlFromStr(MessageHtml(Tr('Select a post on the left, or press n to write one.'), PageStyle(Reader)));
    LoadList(False);
    ShowAccount;
  end;

  if Cfg.Screenshot <> '' then
  begin
    ScreenshotTimer := TTimer.Create(Self);
    ScreenshotTimer.Interval := 4000;
    ScreenshotTimer.OnTimer := @ScreenshotTimerFired;
  end;
end;

destructor TMainForm.Destroy;
begin
  Closing := True;
  StopCallbacks;
  if PortalMonitor <> nil then
  begin
    if PortalMonitor.Running then
      PortalMonitor.Terminate(0);
    PortalMonitor.Free;
  end;
  if SendProcess <> nil then
    SendProcess.Free;
  Posts.Free;
  Current.Free;
  EditAttachments.Free;
  ReaderMedia.Free;
  PreviewMedia.Free;
  ImageSizes.Free;
  Look.Free;
  inherited Destroy;
end;

function TMainForm.FontPx(Base: Double): Integer;
begin
  Result := Max(8, Round(Look.Pt(Base) * Screen.PixelsPerInch / 72));
end;

function TMainForm.NewButton(AParent: TWinControl; AAlign: TAlign; AClick: TNotifyEvent): TIbButton;
begin
  Result := TIbButton.Create(Self);
  Result.Parent := AParent;
  Result.Align := AAlign;
  Result.BorderSpacing.Around := 3;
  Result.OnClick := AClick;
end;

procedure TMainForm.BuildUi;
begin
  BuildHeader;
  BuildStatus;
  BuildBody;
  BuildEditor;
end;

procedure TMainForm.BuildHeader;
var
  Item: TMenuItem;
  I: Integer;
  C: TCommands;
const
  Sorts: array[0..3] of string = ('published_at', 'inserted_at', 'subject', 'reverse');
begin
  Header := TPanel.Create(Self);
  Header.Parent := Self;
  Header.Align := alTop;
  Header.BevelOuter := bvNone;
  Header.BorderSpacing.Around := 0;
  Header.ChildSizing.LeftRightSpacing := 8;
  Header.ParentBackground := False;

  LogoLabel := TLabel.Create(Self);
  LogoLabel.Parent := Header;
  LogoLabel.Align := alLeft;
  LogoLabel.Layout := tlCenter;
  LogoLabel.BorderSpacing.Left := 12;
  LogoLabel.BorderSpacing.Right := 14;
  LogoLabel.Caption := 'iboard';
  LogoLabel.Font.Style := [fsBold];

  { left to right: alLeft controls line up in creation order when each is
    created right of the last }
  BtnAll := NewButton(Header, alLeft, @HeaderClicked);
  BtnDrafts := NewButton(Header, alLeft, @HeaderClicked);
  BtnPublished := NewButton(Header, alLeft, @HeaderClicked);

  SearchEdit := TEdit.Create(Self);
  SearchEdit.Parent := Header;
  SearchEdit.Align := alLeft;
  SearchEdit.BorderSpacing.Around := 6;
  SearchEdit.BorderSpacing.Left := 12;
  SearchEdit.Width := 220;
  SearchEdit.OnKeyDown := @SearchKeyDown;

  TagBox := TComboBox.Create(Self);
  TagBox.Parent := Header;
  TagBox.Align := alLeft;
  TagBox.BorderSpacing.Around := 6;
  TagBox.Width := 160;
  TagBox.Style := csDropDownList;
  TagBox.OnSelect := @TagBoxSelect;

  BtnSort := NewButton(Header, alLeft, @HeaderClicked);

  BtnMenu := NewButton(Header, alRight, @HeaderClicked);
  BtnNew := NewButton(Header, alRight, @HeaderClicked);
  BtnLook := NewButton(Header, alRight, @HeaderClicked);
  BtnLarger := NewButton(Header, alRight, @HeaderClicked);
  BtnScale := NewButton(Header, alRight, @HeaderClicked);
  BtnSmaller := NewButton(Header, alRight, @HeaderClicked);
  BtnLang := NewButton(Header, alRight, @HeaderClicked);
  { alLeft/alRight place later controls further in; fix the order by Left }
  BtnAll.Left := 100; BtnDrafts.Left := 200; BtnPublished.Left := 300;
  SearchEdit.Left := 400; TagBox.Left := 700; BtnSort.Left := 900;
  BtnLang.Left := 1000; BtnSmaller.Left := 1050; BtnScale.Left := 1100; BtnLarger.Left := 1150;
  BtnLook.Left := 1200; BtnNew.Left := 1250; BtnMenu.Left := 1300;

  SortMenu := TPopupMenu.Create(Self);
  for I := 0 to High(Sorts) do
  begin
    Item := TMenuItem.Create(SortMenu);
    Item.Hint := Sorts[I];
    Item.OnClick := @SortClicked;
    SortMenu.Items.Add(Item);
  end;

  MainMenu_ := TPopupMenu.Create(Self);
  C := AllCommands;
  for I := 0 to High(C) do
  begin
    Item := TMenuItem.Create(MainMenu_);
    Item.Hint := C[I].Id;
    Item.OnClick := @CommandClicked;
    MainMenu_.Items.Add(Item);
  end;
end;

procedure TMainForm.BuildBody;
begin
  Body := TPanel.Create(Self);
  Body.Parent := Self;
  Body.Align := alClient;
  Body.BevelOuter := bvNone;
  Body.ParentBackground := False;

  List := TListBox.Create(Self);
  List.Parent := Body;
  List.Align := alLeft;
  List.Width := 460;
  List.Style := lbOwnerDrawFixed;
  List.BorderStyle := bsNone;
  List.OnDrawItem := @ListDrawItem;
  List.OnSelectionChange := @ListSelectionChange;

  ListSplitter := TSplitter.Create(Self);
  ListSplitter.Parent := Body;
  ListSplitter.Align := alLeft;
  ListSplitter.Left := List.Width + 1;
  ListSplitter.Width := 3;

  Reader := TIpHtmlPanel.Create(Self);
  Reader.Parent := Body;
  Reader.Align := alClient;
  Reader.DataProvider := Provider;
  Reader.OnHotClick := @HotClick;
  Reader.BorderSpacing.Left := 0;
end;

procedure TMainForm.BuildEditor;
begin
  EditorPanel := TPanel.Create(Self);
  EditorPanel.Parent := Self;
  EditorPanel.Align := alClient;
  EditorPanel.BevelOuter := bvNone;
  EditorPanel.Visible := False;
  EditorPanel.ParentBackground := False;

  EditorBar := TPanel.Create(Self);
  EditorBar.Parent := EditorPanel;
  EditorBar.Align := alTop;
  EditorBar.BevelOuter := bvNone;
  EditorBar.ParentBackground := False;

  EditorTitle := TLabel.Create(Self);
  EditorTitle.Parent := EditorBar;
  EditorTitle.Align := alLeft;
  EditorTitle.Layout := tlCenter;
  EditorTitle.BorderSpacing.Left := 12;
  EditorTitle.Font.Style := [fsBold];

  BtnClose := NewButton(EditorBar, alRight, @HeaderClicked);
  BtnPreviewLang := NewButton(EditorBar, alRight, @HeaderClicked);
  BtnTerminal := NewButton(EditorBar, alRight, @HeaderClicked);
  BtnSend := NewButton(EditorBar, alRight, @HeaderClicked);
  BtnSend.Left := 100; BtnTerminal.Left := 200; BtnPreviewLang.Left := 300; BtnClose.Left := 400;

  FailureMemo := TMemo.Create(Self);
  FailureMemo.Parent := EditorPanel;
  FailureMemo.Align := alTop;
  FailureMemo.Top := 100;
  FailureMemo.Height := 110;
  FailureMemo.ReadOnly := True;
  FailureMemo.ScrollBars := ssAutoVertical;
  FailureMemo.Visible := False;
  FailureMemo.BorderStyle := bsNone;

  Editor := TSynEdit.Create(Self);
  Editor.Parent := EditorPanel;
  Editor.Align := alLeft;
  Editor.Width := 620;
  Editor.BorderStyle := bsNone;
  Editor.Font.Name := 'monospace';
  Editor.Gutter.Visible := False;
  Editor.RightEdge := -1;
  Editor.Options := Editor.Options + [eoTabsToSpaces] - [eoScrollPastEol, eoSmartTabs];
  Editor.TabWidth := 2;
  Editor.OnChange := @EditorChange;
  Editor.ScrollBars := ssAutoVertical;
  TLazSynEditLineWrapPlugin.Create(Editor);

  EditorSplitter := TSplitter.Create(Self);
  EditorSplitter.Parent := EditorPanel;
  EditorSplitter.Align := alLeft;
  EditorSplitter.Left := Editor.Width + 1;
  EditorSplitter.Width := 3;

  Preview := TIpHtmlPanel.Create(Self);
  Preview.Parent := EditorPanel;
  Preview.Align := alClient;
  Preview.DataProvider := Provider;
  Preview.OnHotClick := @HotClick;
end;

procedure TMainForm.BuildStatus;
begin
  StatusBar_ := TPanel.Create(Self);
  StatusBar_.Parent := Self;
  StatusBar_.Align := alBottom;
  StatusBar_.BevelOuter := bvNone;
  StatusBar_.ParentBackground := False;

  InfoLabel := TLabel.Create(Self);
  InfoLabel.Parent := StatusBar_;
  InfoLabel.Align := alRight;
  InfoLabel.Layout := tlCenter;
  InfoLabel.BorderSpacing.Right := 12;

  StatusLabel := TLabel.Create(Self);
  StatusLabel.Parent := StatusBar_;
  StatusLabel.Align := alClient;
  StatusLabel.Layout := tlCenter;
  StatusLabel.BorderSpacing.Left := 12;
  StatusLabel.ShowAccelChar := False;
end;

{ ------------------------------------------------------------ look, texts }

function TMainForm.DialogStyle: TDialogStyle;
begin
  Result.Palette := Look.Palette;
  Result.FontPx := FontPx(10);
end;

procedure TMainForm.StyleButton(B: TIbButton);
var
  P: TPalette;
begin
  P := Look.Palette;
  B.Font.Height := -FontPx(10);
  B.SetColors(P.Text, P.Accent, P.AccentForeground, P.Raised, P.Dim);
  B.FitWidth;
  B.Height := Round(FontPx(10) * 2.1);
end;

procedure TMainForm.StyleHtml(P: TIpHtmlPanel);
var
  Pal: TPalette;
begin
  Pal := Look.Palette;
  P.BgColor := Pal.Window;
  P.TextColor := Pal.Text;
  P.LinkColor := Pal.Accent;
  P.VLinkColor := Pal.Accent;
  P.ALinkColor := Pal.Accent;
  P.DefaultFontSize := Look.Pt(11);
  P.DefaultTypeFace := 'sans-serif';
  P.FixedTypeface := 'monospace';
  P.Color := Pal.Window;
  P.MarginHeight := 18;
end;

procedure TMainForm.ApplyLook(Sender: TObject);
var
  P: TPalette;
  Px: Integer;
  I: Integer;
begin
  P := Look.Palette;
  Px := FontPx(10);
  Color := P.Window;
  Font.Color := P.Text;
  Font.Height := -Px;

  Header.Color := P.Panel;
  Header.Height := Round(Px * 3.2);
  LogoLabel.Font.Color := P.Accent;
  LogoLabel.Font.Height := -Round(Px * 1.3);
  SearchEdit.Color := P.Window;
  SearchEdit.Font.Color := P.Text;
  SearchEdit.Font.Height := -Px;
  SearchEdit.Width := Px * 16;
  TagBox.Font.Height := -Px;
  TagBox.Width := Px * 11;
  for I := 0 to ComponentCount - 1 do
    if Components[I] is TIbButton then
      StyleButton(TIbButton(Components[I]));

  Body.Color := P.Window;
  List.Color := P.Panel;
  List.ItemHeight := Round(Px * 4.6);
  List.Width := Max(List.Width, Px * 30);
  ListSplitter.Color := P.Line;
  StyleHtml(Reader);

  EditorPanel.Color := P.Window;
  EditorBar.Color := P.Panel;
  EditorBar.Height := Round(Px * 3.0);
  EditorTitle.Font.Color := P.Text;
  EditorTitle.Font.Height := -Px;
  Editor.Color := P.Window;
  Editor.Font.Color := P.Text;
  Editor.Font.Height := -Round(Px * 1.05);
  Editor.LineHighlightColor.Background := P.Panel;
  Editor.SelectedColor.Background := P.Accent;
  Editor.SelectedColor.Foreground := P.AccentForeground;
  EditorSplitter.Color := P.Line;
  FailureMemo.Color := P.ErrorBackground;
  FailureMemo.Font.Color := P.Text;
  FailureMemo.Font.Name := 'monospace';
  FailureMemo.Font.Height := -Round(Px * 0.95);
  StyleHtml(Preview);

  StatusBar_.Color := P.Panel;
  StatusBar_.Height := Round(Px * 2.2);
  InfoLabel.Font.Color := P.Dim;
  InfoLabel.Font.Height := -Px;
  StatusLabel.Font.Height := -Px;

  UpdateHeaderState;
  List.Invalidate;
  if Current <> nil then
    RenderReader(True)
  else if Sender <> nil then
    Reader.SetHtmlFromStr(MessageHtml(Tr('Select a post on the left, or press n to write one.'), PageStyle(Reader)));
  if EditorOpen then
    RenderPreview(True);
end;

procedure TMainForm.ApplyTexts;
var
  I: Integer;
  C: TCommands;
begin
  BtnAll.Caption := Tr('All');
  BtnDrafts.Caption := Tr('Drafts');
  BtnPublished.Caption := Tr('Published');
  SearchEdit.TextHint := Tr('Search  /');
  BtnNew.Caption := Tr('+ New');
  BtnMenu.Caption := '☰';
  BtnSmaller.Caption := 'A−';
  BtnLarger.Caption := 'A+';
  BtnSend.Caption := Tr('Send  Ctrl+S');
  BtnTerminal.Caption := Tr('Terminal  Ctrl+E');
  BtnClose.Caption := Tr('Close  Esc');
  SortMenu.Items[0].Caption := Tr('Newest published first');
  SortMenu.Items[1].Caption := Tr('Newest created first');
  SortMenu.Items[2].Caption := Tr('By subject');
  SortMenu.Items[3].Caption := Tr('Reverse the order');
  C := AllCommands;
  for I := 0 to High(C) do
    MainMenu_.Items[I].Caption := CommandName(C[I]) + '  —  ' + Tr(C[I].Description);
  FillTags;
  UpdateHeaderState;
  UpdateEditorTitle;
  UpdateInfo;
end;

procedure TMainForm.UpdateHeaderState;
var
  I: Integer;
begin
  if BtnAll = nil then
    Exit;
  BtnAll.Highlighted := Status = 'all';
  BtnDrafts.Highlighted := Status = 'draft';
  BtnPublished.Highlighted := Status = 'published';
  if Sort = 'subject' then
    BtnSort.Caption := Tr('Subject')
  else if Sort = 'inserted_at' then
    BtnSort.Caption := Tr('Created')
  else
    BtnSort.Caption := Tr('Published');
  if Dir = 'asc' then
    BtnSort.Caption := BtnSort.Caption + ' ↑'
  else
    BtnSort.Caption := BtnSort.Caption + ' ↓';
  BtnLang.Caption := UpperCase(Lang);
  BtnPreviewLang.Caption := TrF('Preview %s  Ctrl+L', [UpperCase(PreviewLang)]);
  BtnScale.Caption := IntToStr(Round(Look.FontScale * 100)) + '%';
  if Look.Mode = 'dark' then
    BtnLook.Caption := '☾'
  else if Look.Mode = 'light' then
    BtnLook.Caption := '☀'
  else
    BtnLook.Caption := '◐';
  for I := 0 to ComponentCount - 1 do
    if Components[I] is TIbButton then
      TIbButton(Components[I]).FitWidth;
  if SearchEdit.Text <> Query then
    SearchEdit.Text := Query;
end;

procedure TMainForm.Say(const Msg: string; const Kind: string);
var
  P: TPalette;
begin
  P := Look.Palette;
  StatusLabel.Caption := Msg;
  if Kind = 'err' then
    StatusLabel.Font.Color := P.Error
  else if Kind = 'warn' then
    StatusLabel.Font.Color := P.Warn
  else
    StatusLabel.Font.Color := P.Dim;
end;

procedure TMainForm.UpdateInfo;
var
  S: string;
begin
  S := '';
  if Busy > 0 then
    S := '⟳  ';
  if UserLabel <> '' then
    S := S + UserLabel + '  ·  ';
  S := S + ExtractFileName(ExcludeTrailingPathDelimiter(Cfg.Url));
  InfoLabel.Caption := S;
end;

procedure TMainForm.Working(Delta: Integer);
begin
  Busy := Max(0, Busy + Delta);
  UpdateInfo;
end;

{ ------------------------------------------------------------- requests }

function TMainForm.NewJob(Kind: TJobKind; const Purpose, Path: string; ATag: Int64): TIbJob;
begin
  Result := TIbJob.Create(Kind, Purpose, @JobDone);
  Result.Url := Cfg.Url;
  Result.Token := Cfg.Token;
  Result.Path := Path;
  Result.Tag := ATag;
  if Kind <> jkImages then
    Working(1);
end;

procedure TMainForm.JobDone(Job: TIbJob);
var
  D: TJSONData;
  Placeholder: string;
begin
  if Closing then
    Exit;
  if Job.Kind <> jkImages then
    Working(-1);
  if Job.Purpose = 'list' then
    ListLoaded(Job)
  else if (Job.Purpose = 'post') or (Job.Purpose = 'open') then
    PostLoaded(Job)
  else if Job.Purpose = 'images' then
  begin
    if (Job.Tag = ImageGen) and (Current <> nil) then
      RenderReader(True);
  end
  else if Job.Purpose = 'preview-images' then
  begin
    if EditorOpen then
      RenderPreview(True);
  end
  else if Job.Purpose = 'publish' then
  begin
    if not ApiOk(Job.Response) then
      Say(TrF('Publish #%s: %s', [Job.Extra, ApiError(Job.Response)]), 'err')
    else
    begin
      if Job.Tag = 1 then
        Say(TrF('Published #%s, followers notified', [Job.Extra]))
      else
        Say(TrF('Published #%s', [Job.Extra]));
      LoadList(False);
      OpenPost(Job.Extra);
    end;
  end
  else if Job.Purpose = 'me' then
  begin
    if not ApiOk(Job.Response) then
      Say(ApiError(Job.Response), 'err')
    else
    begin
      D := ApiData(Job.Response);
      try
        if (D <> nil) and (D.JSONType = jtObject) then
        begin
          UserLabel := JStr(TJSONObject(D), 'name');
          if UserLabel = '' then
            UserLabel := JStr(TJSONObject(D), 'email');
          if Job.Tag = 1 then
            Say(Format('#%s %s <%s>', [JStr(TJSONObject(D), 'id'), JStr(TJSONObject(D), 'name'),
              JStr(TJSONObject(D), 'email')]));
          UpdateInfo;
        end;
      finally
        D.Free;
      end;
    end;
  end
  else if Job.Purpose = 'edit' then
  begin
    if not ApiOk(Job.Response) then
      Say(TrF('Edit #%s: %s', [Job.Extra, ApiError(Job.Response)]), 'err')
    else
    begin
      D := ApiData(Job.Response);
      try
        if (D <> nil) and (D.JSONType = jtObject) then
          OpenEditor(Job.Extra, ToArticle(TJSONObject(D)), JArrayOf(TJSONObject(D), 'attachments'));
      finally
        D.Free;
      end;
    end;
  end
  else if Job.Purpose = 'upload' then
  begin
    if not ApiOk(Job.Response) then
      Say(TrF('Upload failed: %s', [ApiError(Job.Response)]), 'err')
    else
    begin
      Placeholder := '{' + ExtractFileName(Job.FilePath) + '}';
      D := ApiData(Job.Response);
      try
        if (D <> nil) and (D.JSONType = jtObject) and (JStr(TJSONObject(D), 'placeholder') <> '') then
          Placeholder := JStr(TJSONObject(D), 'placeholder');
      finally
        D.Free;
      end;
      Clipboard.AsText := Placeholder;
      Say(TrF('Uploaded — %s copied', [Placeholder]));
      if (Current <> nil) and (JStr(Current, 'id') = Job.Extra) then
        OpenPost(Job.Extra);
    end;
  end
  else if Job.Purpose = 'download' then
  begin
    if Job.Error <> '' then
      Say(TrF('Download failed: %s', [Job.Error]), 'err')
    else
      Say(TrF('Saved %s', [Job.Target]));
  end;
end;

procedure TMainForm.LoadList(Append: Boolean);
var
  Job: TIbJob;
  Offset: Integer;
begin
  if not ConfigOk(Cfg) then
    Exit;
  Inc(ListGen);
  if Append then
    Offset := Posts.Count
  else
    Offset := 0;
  ListLoading := True;
  Job := NewJob(jkGet, 'list', '/api/posts?' + ListQuery(Status, Sort, Dir, Query, TagFilter, PageSize, Offset), ListGen);
  if Append then
    Job.Extra := 'append';
  Say(Tr('Loading posts…'));
  Job.Start;
end;

procedure TMainForm.ListLoaded(Job: TIbJob);
var
  D: TJSONData;
  A: TJSONArray;
  KeepId: string;
  I: Integer;
begin
  if Job.Tag <> ListGen then
    Exit;
  ListLoading := False;
  if not ApiOk(Job.Response) then
  begin
    if Job.Response.Status = 404 then
      Say(Tr('The server has no GET /api/posts yet — deploy the current iboard_blog.'), 'warn')
    else
      Say(ApiError(Job.Response), 'err');
    Exit;
  end;
  D := ApiData(Job.Response);
  if (D = nil) or (D.JSONType <> jtArray) then
  begin
    D.Free;
    Say(Tr('Unexpected answer from GET /api/posts'), 'err');
    Exit;
  end;
  A := TJSONArray(D);
  HasMore := A.Count = PageSize;
  KeepId := SelectedId;
  if PendingOpen <> '' then
    KeepId := PendingOpen;
  List.Items.BeginUpdate;
  try
    if Job.Extra <> 'append' then
    begin
      Posts.Clear;
      List.Items.Clear;
    end;
    while A.Count > 0 do
    begin
      Posts.Add(A.Extract(0));
      List.Items.Add('');
    end;
  finally
    List.Items.EndUpdate;
    A.Free;
  end;
  if Job.Extra <> 'append' then
  begin
    for I := 0 to Posts.Count - 1 do
      if JStr(TJSONObject(Posts[I]), 'id') = KeepId then
      begin
        List.ItemIndex := I;
        Break;
      end;
    if (List.ItemIndex < 0) and (List.Count > 0) and (PendingOpen = '') then
      List.ItemIndex := 0;
    PendingOpen := '';
  end;
  FillTags;
  Say(PostCountText(Posts.Count, HasMore));
end;

procedure TMainForm.OpenPost(const Id: string);
var
  Job: TIbJob;
begin
  if (Trim(Id) = '') or not ConfigOk(Cfg) then
    Exit;
  Inc(PostGen);
  Job := NewJob(jkGet, 'post', '/api/posts/' + Trim(Id), PostGen);
  Job.Extra := Trim(Id);
  Job.Start;
end;

procedure TMainForm.PostLoaded(Job: TIbJob);
var
  D: TJSONData;
begin
  if Job.Tag <> PostGen then
    Exit;
  if not ApiOk(Job.Response) then
  begin
    Say(TrF('Post #%s: %s', [Job.Extra, ApiError(Job.Response)]), 'err');
    Exit;
  end;
  D := ApiData(Job.Response);
  if (D = nil) or (D.JSONType <> jtObject) then
  begin
    D.Free;
    Exit;
  end;
  FreeAndNil(Current);
  Current := TJSONObject(D);
  Reader.VScrollPos := 0;
  RenderReader(False);
end;

procedure TMainForm.Publish(Notify: Boolean);
var
  Job: TIbJob;
  Id: string;
begin
  Id := SelectedId;
  if Id = '' then
    Exit;
  if Notify and not AskYesNo(TrF('Publish #%s and e-mail every follower?', [Id])) then
    Exit;
  if Notify then
    Job := NewJob(jkPost, 'publish', '/api/posts/' + Id + '/publish', 1)
  else
    Job := NewJob(jkPost, 'publish', '/api/posts/' + Id + '/publish', 0);
  if Notify then
    Job.Body := '{"notify":true}'
  else
    Job.Body := '{"notify":false}';
  Job.Extra := Id;
  Say(TrF('Publishing #%s…', [Id]));
  Job.Start;
end;

procedure TMainForm.ShowAccount;
begin
  { Tag 1: say who it is; 0 at startup, only fills the status line label }
  if UserLabel = '' then
    NewJob(jkGet, 'me', '/api/me', 0).Start
  else
    NewJob(jkGet, 'me', '/api/me', 1).Start;
end;

procedure TMainForm.BeginEdit(const Id: string);
var
  Job: TIbJob;
begin
  if Id = '' then
    Exit;
  if Cfg.PostArticle = '' then
  begin
    Say(Tr('post-article not found — put it in PATH or set IBOARD_POST_ARTICLE'), 'err');
    Exit;
  end;
  Job := NewJob(jkGet, 'edit', '/api/posts/' + Id, 0);
  Job.Extra := Id;
  Job.Start;
end;

procedure TMainForm.Upload(const Path, Title: string);
var
  Job: TIbJob;
  Id: string;
begin
  if EditorOpen then
    Id := EditId
  else
    Id := SelectedId;
  if Id = '' then
  begin
    Say(Tr('Save the post first, then attach files to it.'), 'warn');
    Exit;
  end;
  if not FileExists(Path) then
  begin
    Say(TrF('File not found: %s', [Path]), 'err');
    Exit;
  end;
  Job := NewJob(jkUpload, 'upload', Id, 0);
  Job.FilePath := Path;
  Job.Title := Title;
  Job.Extra := Id;
  Say(TrF('Uploading %s…', [ExtractFileName(Path)]));
  Job.Start;
end;

procedure TMainForm.Download(N: Integer; Media: TStrings; AskPath: Boolean);
var
  Url, FileName_, Target: string;
  D: TSaveDialog;
  Job: TIbJob;
begin
  if (N < 0) or (N >= Media.Count) then
    Exit;
  Url := Copy(Media[N], 1, Pos(#9, Media[N]) - 1);
  FileName_ := Copy(Media[N], Pos(#9, Media[N]) + 1, MaxInt);
  if FileName_ = '' then
    FileName_ := ExtractFileName(Url);
  if AskPath then
  begin
    D := TSaveDialog.Create(Self);
    try
      D.InitialDir := DownloadsDir;
      D.FileName := FileName_;
      D.Options := D.Options + [ofOverwritePrompt];
      if not D.Execute then
        Exit;
      Target := D.FileName;
    finally
      D.Free;
    end;
  end
  else
    Target := UniquePath(DownloadsDir, FileName_);
  Job := NewJob(jkDownload, 'download', '', 0);
  Job.Url := Url;
  Job.Target := Target;
  Say(TrF('Downloading %s…', [FileName_]));
  Job.Start;
end;

procedure TMainForm.FetchImages(const Blocks: TBlocks; const Purpose: string);
var
  Urls: TStringArray;
  Job: TIbJob;
  I: Integer;
begin
  Urls := ImageUrls(Blocks);
  Job := nil;
  for I := 0 to High(Urls) do
    if (Pos('http', Urls[I]) = 1) and not FileExists(ImageFile(Urls[I])) and
       (ImageSizes.IndexOfName(Urls[I]) < 0) then
    begin
      if Job = nil then
      begin
        if Purpose = 'images' then
          Inc(ImageGen);
        Job := NewJob(jkImages, Purpose, '', ImageGen);
      end;
      Job.Images.Add(Urls[I] + #9 + ImageFile(Urls[I]));
    end;
  if Job <> nil then
    Job.Start;
end;

{ ------------------------------------------------------------------ list }

procedure TMainForm.SetStatusFilter(const S: string);
begin
  Status := S;
  UpdateHeaderState;
  LoadList(False);
end;

procedure TMainForm.SetSort(const Field: string);
begin
  if Field = Sort then
    Exit;
  Sort := Field;
  if Field = 'subject' then
    Dir := 'asc'
  else
    Dir := 'desc';
  UpdateHeaderState;
  LoadList(False);
end;

procedure TMainForm.ReverseSort;
begin
  if Dir = 'asc' then Dir := 'desc' else Dir := 'asc';
  UpdateHeaderState;
  LoadList(False);
end;

procedure TMainForm.SetTag(const T: string);
var
  S: string;
begin
  S := Trim(T);
  if Copy(S, 1, 1) = '#' then
    Delete(S, 1, 1);
  TagFilter := S;
  FillTags;
  LoadList(False);
  if S = '' then
    Say(Tr('Tag filter removed'))
  else
    Say(TrF('Only posts tagged #%s', [S]));
end;

procedure TMainForm.SetQuery(const Q: string);
begin
  Query := Trim(Q);
  UpdateHeaderState;
  LoadList(False);
end;

procedure TMainForm.FillTags;
var
  Tags: TStringList;
  I, J: Integer;
  A: TJSONArray;
  T: string;
begin
  Tags := TStringList.Create;
  try
    Tags.Sorted := True;
    Tags.Duplicates := dupIgnore;
    for I := 0 to Posts.Count - 1 do
    begin
      A := JArrayOf(TJSONObject(Posts[I]), 'tags');
      if A <> nil then
        for J := 0 to A.Count - 1 do
        begin
          T := JValueStr(A[J]);
          if Copy(T, 1, 1) = '#' then
            Delete(T, 1, 1);
          if T <> '' then
            Tags.Add(T);
        end;
    end;
    if TagFilter <> '' then
      Tags.Add(TagFilter);
    TagBox.Items.BeginUpdate;
    try
      TagBox.Items.Clear;
      TagBox.Items.Add(Tr('All tags'));
      for I := 0 to Tags.Count - 1 do
        TagBox.Items.Add('#' + Tags[I]);
    finally
      TagBox.Items.EndUpdate;
    end;
    if TagFilter = '' then
      TagBox.ItemIndex := 0
    else
      TagBox.ItemIndex := TagBox.Items.IndexOf('#' + TagFilter);
  finally
    Tags.Free;
  end;
end;

function TMainForm.SelectedPost: TJSONObject;
begin
  if (List.ItemIndex >= 0) and (List.ItemIndex < Posts.Count) then
    Result := TJSONObject(Posts[List.ItemIndex])
  else
    Result := nil;
end;

function TMainForm.SelectedId: string;
begin
  if Current <> nil then
    Result := JStr(Current, 'id')
  else if SelectedPost <> nil then
    Result := JStr(SelectedPost, 'id')
  else
    Result := '';
end;

function TMainForm.PostUrl(P: TJSONObject): string;
begin
  Result := '';
  if P = nil then
    Exit;
  Result := JStr(P, 'url');
  if Result = '' then
    Result := '/posts/' + JStr(P, 'id');
  Result := AbsoluteUrl(Cfg.Url, Result);
end;

procedure TMainForm.ListDrawItem(Control: TWinControl; Index: Integer; ARect: TRect;
  State: TOwnerDrawState);
var
  C: TCanvas;
  P: TJSONObject;
  Pal: TPalette;
  X, Y, Px, W: Integer;
  S, Counts, Tags: string;
  A: TJSONArray;
  I: Integer;
  Selected: Boolean;
begin
  C := List.Canvas;
  Pal := Look.Palette;
  Px := FontPx(10);
  Selected := odSelected in State;
  if Selected then
    C.Brush.Color := Pal.Raised
  else
    C.Brush.Color := Pal.Panel;
  C.FillRect(ARect);
  if Selected then
  begin
    if ReaderActive then
      C.Brush.Color := Pal.Line
    else
      C.Brush.Color := Pal.Accent;
    C.FillRect(Rect(ARect.Left, ARect.Top, ARect.Left + 3, ARect.Bottom));
  end;
  C.Pen.Color := Pal.Line;
  C.Line(ARect.Left, ARect.Bottom - 1, ARect.Right, ARect.Bottom - 1);
  if (Index < 0) or (Index >= Posts.Count) then
    Exit;
  P := TJSONObject(Posts[Index]);
  C.Brush.Style := bsClear;

  { first line: #id, status, date, languages ... tags }
  X := ARect.Left + 14;
  Y := ARect.Top + Round(Px * 0.55);
  C.Font.Height := -Round(Px * 0.88);
  C.Font.Style := [];
  C.Font.Name := 'monospace';
  C.Font.Color := Pal.Dim;
  S := '#' + JStr(P, 'id');
  C.TextOut(X, Y, S);
  Inc(X, C.TextWidth(S) + Px);
  C.Font.Name := 'default';
  if JStr(P, 'published') = 'true' then
  begin
    C.Font.Color := Pal.Published_;
    S := Tr('published');
  end
  else
  begin
    C.Font.Color := Pal.Draft;
    S := Tr('draft');
  end;
  C.TextOut(X, Y, S);
  Inc(X, C.TextWidth(S) + Px);
  C.Font.Color := Pal.Dim;
  S := JStr(P, 'published_at');
  if S = '' then
    S := JStr(P, 'inserted_at');
  S := Copy(S, 1, 10);
  A := JArrayOf(P, 'languages');
  if A <> nil then
    for I := 0 to A.Count - 1 do
      S := S + '  ' + UpperCase(JValueStr(A[I]));
  C.TextOut(X, Y, S);
  Inc(X, C.TextWidth(S) + Px);
  Tags := '';
  A := JArrayOf(P, 'tags');
  if A <> nil then
    for I := 0 to A.Count - 1 do
    begin
      S := JValueStr(A[I]);
      if Copy(S, 1, 1) <> '#' then
        S := '#' + S;
      Tags := Tags + S + ' ';
    end;
  Tags := Trim(Tags);
  if Tags <> '' then
  begin
    Tags := Elide(C, Tags, ARect.Right - 12 - X);
    if Tags <> '' then
      C.TextOut(ARect.Right - 12 - C.TextWidth(Tags), Y, Tags);
  end;

  { second line: subject ... counts }
  Y := ARect.Top + Round(Px * 2.25);
  Counts := '';
  if JInt(P, 'like_count') > 0 then
    Counts := Counts + '♥ ' + IntToStr(JInt(P, 'like_count')) + '  ';
  if JInt(P, 'comment_count') > 0 then
    Counts := Counts + '💬 ' + IntToStr(JInt(P, 'comment_count')) + '  ';
  I := JInt(P, 'attachment_count');
  if JArrayOf(P, 'attachments') <> nil then
    I := JArrayOf(P, 'attachments').Count;
  if I > 0 then
    Counts := Counts + '📎 ' + IntToStr(I);
  Counts := Trim(Counts);
  C.Font.Height := -Round(Px * 0.9);
  W := 0;
  if Counts <> '' then
  begin
    W := C.TextWidth(Counts) + Px;
    C.TextOut(ARect.Right - 12 - C.TextWidth(Counts), Y + Round(Px * 0.1), Counts);
  end;
  C.Font.Height := -Round(Px * 1.05);
  C.Font.Style := [fsBold];
  C.Font.Color := Pal.Text;
  S := PostSubject(P, ShowLanguage(P, Lang));
  if S = '' then
    S := Tr('(no subject)');
  S := Elide(C, S, ARect.Right - 26 - ARect.Left - W);
  C.TextOut(ARect.Left + 14, Y, S);

  { the end of the list loads the next page }
  if (Index = Posts.Count - 1) and HasMore and not ListLoading then
  begin
    ListLoading := True;
    TThread.ForceQueue(nil, @LoadMoreQueued);
  end;
end;

procedure TMainForm.ListSelectionChange(Sender: TObject; User: Boolean);
begin
  ShowTimer.Enabled := False;
  ShowTimer.Enabled := True;
end;

procedure TMainForm.ShowTimerFired(Sender: TObject);
begin
  ShowTimer.Enabled := False;
  if SelectedPost <> nil then
    OpenPost(JStr(SelectedPost, 'id'));
end;

procedure TMainForm.LoadMoreQueued;
begin
  if not Closing and HasMore then
    LoadList(True)
  else
    ListLoading := False;
end;

procedure TMainForm.MoveSelection(Delta: Integer);
var
  I: Integer;
begin
  if List.Count = 0 then
    Exit;
  I := EnsureRange(List.ItemIndex + Delta, 0, List.Count - 1);
  List.ItemIndex := I;
end;

{ ---------------------------------------------------------------- reader }

function TMainForm.PageStyle(P: TIpHtmlPanel): TPageStyle;
var
  W: Integer;
begin
  Result.Palette := Look.Palette;
  W := P.ClientWidth;
  if W < 200 then
    W := 860;
  P.MarginWidth := Max(18, (W - 860) div 2);
  { minus the scroll bar and some slack for table padding }
  Result.Column := W - 2 * P.MarginWidth - 40;
end;

function TMainForm.ImageFile(const Url: string): string;
var
  Ext: string;
begin
  Ext := LowerCase(ExtractFileExt(Copy(Url, 1, Pos('?', Url + '?') - 1)));
  if (Length(Ext) > 6) or (Ext = '') then
    Ext := '.img';
  Result := CacheDir + '/' + MD5Print(MD5String(Url)) + Ext;
end;

function TMainForm.ImageSize(const Url: string; out W, H: Integer): Boolean;
var
  I: Integer;
  S: string;
begin
  W := 0;
  H := 0;
  I := ImageSizes.IndexOfName(Url);
  if I >= 0 then
  begin
    S := ImageSizes.ValueFromIndex[I];
    if S = '-' then
      Exit(False);
    W := StrToIntDef(Copy(S, 1, Pos('x', S) - 1), 0);
    H := StrToIntDef(Copy(S, Pos('x', S) + 1, MaxInt), 0);
    Exit(True);
  end;
  if not FileExists(ImageFile(Url)) then
    Exit(False);
  Result := ImageFileSize(ImageFile(Url), W, H);
  if Result then
    ImageSizes.Add(Url + #9 + IntToStr(W) + 'x' + IntToStr(H))
  else
    ImageSizes.Add(Url + #9 + '-');
end;

procedure TMainForm.RenderReader(KeepScroll: Boolean);
var
  Html: string;
  Pos_: Integer;
  Style: TPageStyle;
  ShowLang: string;
begin
  if Current = nil then
    Exit;
  Pos_ := Reader.VScrollPos;
  ReaderMedia.Clear;
  Style := PageStyle(Reader);
  ReaderColumn := Style.Column;
  Html := ReaderHtml(Current, Lang, Cfg.Url, Style, @ImageSize, ReaderMedia);
  Reader.SetHtmlFromStr(Html);
  if KeepScroll then
    Reader.VScrollPos := Pos_;
  ShowLang := ShowLanguage(Current, Lang);
  FetchImages(DisplayBlocks(PostBody(Current, ShowLang), JArrayOf(Current, 'attachments'), Cfg.Url), 'images');
end;

procedure TMainForm.HotClick(Sender: TObject);
var
  Href: string;
begin
  Href := TIpHtmlPanel(Sender).HotURL;
  if Sender = Preview then
    HandleLink(Href, PreviewMedia)
  else
    HandleLink(Href, ReaderMedia);
end;

procedure TMainForm.HandleLink(const Href: string; Media: TStrings);
var
  N: Integer;
  Url: string;

  function After(const Prefix: string): string;
  begin
    Result := Copy(Href, Length(Prefix) + 1, MaxInt);
  end;

  function Decode(const S: string): string;
  var
    I: Integer;
  begin
    Result := '';
    I := 1;
    while I <= Length(S) do
    begin
      if (S[I] = '%') and (I + 2 <= Length(S)) then
      begin
        Result := Result + Chr(StrToIntDef('$' + Copy(S, I + 1, 2), 63));
        Inc(I, 3);
      end
      else
      begin
        Result := Result + S[I];
        Inc(I);
      end;
    end;
  end;

begin
  if Href = '' then
    Exit;
  if Pos('iboard-tag:', Href) = 1 then
  begin
    if EditorOpen then
      Exit;
    SetTag(Decode(After('iboard-tag:')));
  end
  else if Pos('iboard-copy:', Href) = 1 then
  begin
    Clipboard.AsText := Decode(After('iboard-copy:'));
    Say(TrF('Copied %s', [Decode(After('iboard-copy:'))]));
  end
  else if Pos('iboard-download:', Href) = 1 then
    Download(StrToIntDef(After('iboard-download:'), -1), Media, False)
  else if Pos('iboard-saveas:', Href) = 1 then
    Download(StrToIntDef(After('iboard-saveas:'), -1), Media, True)
  else if Pos('iboard-play:', Href) = 1 then
  begin
    N := StrToIntDef(After('iboard-play:'), -1);
    if (N >= 0) and (N < Media.Count) then
    begin
      Url := Copy(Media[N], 1, Pos(#9, Media[N]) - 1);
      OpenURL(Url);
    end;
  end
  else
  begin
    Url := AbsoluteUrl(Cfg.Url, Href);
    OpenURL(Url);
    Say(TrF('Opened %s', [Url]));
  end;
end;

procedure TMainForm.ScrollReader(Lines: Integer);
begin
  Reader.VScrollPos := Max(0, Reader.VScrollPos + Lines * FontPx(11) * 2);
end;

procedure TMainForm.SetReaderActive(V: Boolean);
begin
  ReaderActive := V;
  if V then
  begin
    if Reader.CanFocus then
      Reader.SetFocus;
  end
  else if List.CanFocus then
    List.SetFocus;
  List.Invalidate;
end;

procedure TMainForm.SetLang(const L: string);
begin
  Lang := L;
  UpdateHeaderState;
  List.Invalidate;
  RenderReader(False);
  if L = 'de' then
    Say(Tr('Posts in German where there is a German version'))
  else
    Say(Tr('Posts in English where there is an English version'));
end;

{ ---------------------------------------------------------------- editor }

function TMainForm.EditorOpen: Boolean;
begin
  Result := EditorPanel.Visible;
end;

function TMainForm.EditorDirty: Boolean;
begin
  Result := EditorOpen and (Editor.Text <> SavedText);
end;

procedure TMainForm.OpenEditor(const Id, Article: string; Attachments: TJSONArray);
begin
  EditId := Id;
  FreeAndNil(EditAttachments);
  if Attachments <> nil then
    EditAttachments := TJSONArray(Attachments.Clone);
  Editor.Text := Article;
  SavedText := Editor.Text;
  FailureMemo.Visible := False;
  PreviewLang := Lang;
  Body.Visible := False;
  EditorPanel.Visible := True;
  Editor.Width := EditorPanel.ClientWidth div 2;
  UpdateHeaderState;
  UpdateEditorTitle;
  RenderPreview(False);
  if Editor.CanFocus then
    Editor.SetFocus;
  if Id = '' then
    Editor.CaretXY := Point(10, 2);  { after "subject: " }
end;

function TMainForm.CloseEditor: Boolean;
begin
  Result := True;
  if not EditorOpen then
    Exit;
  if (SendProcess <> nil) and SendProcess.Running then
  begin
    Say(Tr('Still sending — wait a moment.'), 'warn');
    Exit(False);
  end;
  if EditorDirty and not AskYesNo(Tr('Discard the changes?')) then
    Exit(False);
  EditorPanel.Visible := False;
  Body.Visible := True;
  ExternalFile := '';
  if List.CanFocus then
    List.SetFocus;
end;

procedure TMainForm.UpdateEditorTitle;
var
  S: string;
begin
  if EditorTitle = nil then
    Exit;
  if EditId = '' then
    S := Tr('New post')
  else
    S := TrF('Edit #%s', [EditId]);
  if EditorDirty then
    S := S + '  ●';
  EditorTitle.Caption := S;
end;

procedure TMainForm.EditorChange(Sender: TObject);
begin
  UpdateEditorTitle;
  PreviewTimer.Enabled := False;
  PreviewTimer.Enabled := True;
end;

procedure TMainForm.PreviewTimerFired(Sender: TObject);
begin
  PreviewTimer.Enabled := False;
  RenderPreview(True);
end;

procedure TMainForm.RenderPreview(KeepScroll: Boolean);
var
  A: TArticle;
  Pos_: Integer;
  Body_: string;
begin
  A := ParseArticle(Editor.Text);
  Pos_ := Preview.VScrollPos;
  PreviewMedia.Clear;
  Preview.SetHtmlFromStr(PreviewHtml(A, PreviewLang, Cfg.Url, EditAttachments, PageStyle(Preview),
    @ImageSize, PreviewMedia));
  if KeepScroll then
    Preview.VScrollPos := Pos_;
  if PreviewLang = 'de' then
    Body_ := A.BodyDe
  else
    Body_ := A.BodyEn;
  FetchImages(DisplayBlocks(Body_, EditAttachments, Cfg.Url), 'preview-images');
end;

procedure TMainForm.Send;
var
  Mode: string;
begin
  if (SendProcess <> nil) and SendProcess.Running then
    Exit;
  if Cfg.PostArticle = '' then
  begin
    Say(Tr('post-article not found — put it in PATH or set IBOARD_POST_ARTICLE'), 'err');
    Exit;
  end;
  if EditId <> '' then
  begin
    StartSend('update');
    Exit;
  end;
  Mode := AskSendMode(DialogStyle);
  if (Mode = '') or (Mode = 'edit') then
  begin
    if Editor.CanFocus then
      Editor.SetFocus;
    Exit;
  end;
  if (Mode = 'notify') and not AskYesNo(Tr('Publish and e-mail every follower?')) then
    Exit;
  StartSend(Mode);
end;

procedure TMainForm.StartSend(const Mode: string);
var
  I: Integer;
  Prefix: string;
begin
  if EditId = '' then
    Prefix := 'iboard-new'
  else
    Prefix := 'iboard-' + EditId;
  SendFile := TempFileName(Cfg.TmpDir, Prefix);
  if (SendFile = '') or not WriteTextFile(SendFile, Editor.Text) then
  begin
    Say(TrF('Cannot write a temp file in %s', [Cfg.TmpDir]), 'err');
    Exit;
  end;
  FreeAndNil(SendProcess);
  SendProcess := TProcess.Create(nil);
  SendProcess.Executable := Cfg.PostArticle;
  if Mode = 'update' then
  begin
    SendProcess.Parameters.Add('--update');
    SendProcess.Parameters.Add(EditId);
  end
  else if Mode = 'draft' then
    SendProcess.Parameters.Add('--draft')
  else if Mode = 'publish' then
    SendProcess.Parameters.Add('--publish')
  else if Mode = 'notify' then
  begin
    SendProcess.Parameters.Add('--publish');
    SendProcess.Parameters.Add('--notify');
  end;
  SendProcess.Parameters.Add(SendFile);
  { the token goes to post-article through its environment, never argv }
  for I := 0 to GetEnvironmentVariableCount - 1 do
    if (Pos('IBOARD_URL=', GetEnvironmentString(I)) <> 1) and
       (Pos('IBOARD_TOKEN=', GetEnvironmentString(I)) <> 1) then
      SendProcess.Environment.Add(GetEnvironmentString(I));
  SendProcess.Environment.Add('IBOARD_URL=' + Cfg.Url);
  SendProcess.Environment.Add('IBOARD_TOKEN=' + Cfg.Token);
  SendProcess.Options := [poUsePipes, poStderrToOutPut, poNoConsole];
  SendOutput := '';
  if Mode = 'update' then
    SendId := EditId
  else
    SendId := '';
  try
    SendProcess.Execute;
  except
    on E: Exception do
    begin
      Say(TrF('Cannot run post-article: %s — text kept in %s', [E.Message, SendFile]), 'err');
      FreeAndNil(SendProcess);
      Exit;
    end;
  end;
  Working(1);
  Say(Tr('Sending to the server…'));
end;

procedure TMainForm.SendFinished;
var
  Ok: Boolean;
  Id, Rest: string;
  P: Integer;
begin
  Working(-1);
  SendOutput := Trim(SendOutput);
  Ok := (SendProcess.ExitStatus = 0) and ((SendId <> '') or (Pos('/posts/', SendOutput) > 0));
  FreeAndNil(SendProcess);
  Id := SendId;
  if not Ok then
  begin
    FailureMemo.Text := SendOutput;
    FailureMemo.Visible := True;
    Say(TrF('Failed — text kept in %s', [SendFile]), 'err');
    Exit;
  end;
  DeleteFile(SendFile);
  if Id = '' then
  begin
    { the last /posts/N in the output }
    Rest := SendOutput;
    P := Pos('/posts/', Rest);
    while P > 0 do
    begin
      Rest := Copy(Rest, P + 7, MaxInt);
      P := 1;
      while (P <= Length(Rest)) and (Rest[P] in ['0'..'9']) do
        Inc(P);
      if P > 1 then
        Id := Copy(Rest, 1, P - 1);
      P := Pos('/posts/', Rest);
    end;
  end;
  if SendId = '' then
    Say(TrF('Created #%s', [Id]))
  else
    Say(TrF('Saved #%s', [Id]));
  SavedText := Editor.Text;
  FailureMemo.Visible := False;
  EditorPanel.Visible := False;
  Body.Visible := True;
  PendingOpen := Id;
  LoadList(False);
  if Id <> '' then
    OpenPost(Id);
  if List.CanFocus then
    List.SetFocus;
end;

procedure TMainForm.OpenExternalEditor;
var
  P: TProcess;
  Exe, Ed: string;
begin
  ExternalFile := TempFileName(Cfg.TmpDir, 'iboard-edit');
  if (ExternalFile = '') or not WriteTextFile(ExternalFile, Editor.Text) then
  begin
    Say(TrF('Cannot write a temp file in %s', [Cfg.TmpDir]), 'err');
    ExternalFile := '';
    Exit;
  end;
  ExternalAge := FileAge(ExternalFile);
  P := TProcess.Create(nil);
  try
    Exe := FindInPath('omarchy-launch-editor', GetEnvironmentVariable('PATH'));
    if Exe <> '' then
    begin
      P.Executable := Exe;
      P.Parameters.Add(ExternalFile);
    end
    else
    begin
      P.Executable := FindInPath('xdg-terminal-exec', GetEnvironmentVariable('PATH'));
      Ed := GetEnvironmentVariable('VISUAL');
      if Ed = '' then
        Ed := GetEnvironmentVariable('EDITOR');
      if Ed = '' then
        Ed := 'vi';
      P.Parameters.Add('sh');
      P.Parameters.Add('-c');
      P.Parameters.Add(Ed + ' "$1"');
      P.Parameters.Add('editor');
      P.Parameters.Add(ExternalFile);
    end;
    if P.Executable = '' then
    begin
      Say(Tr('Cannot start an editor (omarchy-launch-editor or xdg-terminal-exec)'), 'err');
      Exit;
    end;
    P.Options := [poNoConsole];
    P.InheritHandles := False;
    try
      P.Execute;
      Say(TrF('Editing in the terminal — saving there updates the text (%s)', [ExternalFile]));
    except
      on E: Exception do
        Say(TrF('Cannot start an editor: %s', [E.Message]), 'err');
    end;
  finally
    P.Free;  { the editor keeps running on its own }
  end;
end;

{ --------------------------------------------------------------- desktop }

procedure TMainForm.StartPortal;
var
  Gdbus: string;
begin
  Gdbus := FindInPath('gdbus', GetEnvironmentVariable('PATH'));
  if (Gdbus = '') or (Cfg.Screenshot <> '') then
    Exit;
  PortalMonitor := TProcess.Create(nil);
  PortalMonitor.Executable := Gdbus;
  PortalMonitor.Parameters.CommaText := 'monitor,--session,--dest,org.freedesktop.portal.Desktop,' +
    '--object-path,/org/freedesktop/portal/desktop';
  PortalMonitor.Options := [poUsePipes, poNoConsole];
  try
    PortalMonitor.Execute;
  except
    FreeAndNil(PortalMonitor);
  end;
end;

procedure TMainForm.ReadAccent;
var
  Hex: string;
begin
  AccentStamp := FileStamp(AccentFile);
  Hex := ReadOmarchyAccent(AccentFile);
  Look.SetAccent(Hex);
end;

procedure TMainForm.PollTimerFired(Sender: TObject);
var
  Buf: array[0..4095] of Char;
  N, P, Scheme: Integer;
  Line: string;
  Age: LongInt;
begin
  { post-article output }
  if SendProcess <> nil then
  begin
    while SendProcess.Output.NumBytesAvailable > 0 do
    begin
      N := SendProcess.Output.Read(Buf, SizeOf(Buf));
      if N <= 0 then
        Break;
      SetString(Line, PChar(@Buf[0]), N);
      SendOutput := SendOutput + Line;
    end;
    if not SendProcess.Running then
    begin
      while SendProcess.Output.NumBytesAvailable > 0 do
      begin
        N := SendProcess.Output.Read(Buf, SizeOf(Buf));
        if N <= 0 then
          Break;
        SetString(Line, PChar(@Buf[0]), N);
        SendOutput := SendOutput + Line;
      end;
      SendFinished;
    end;
  end;

  { dark/light from the portal }
  if (PortalMonitor <> nil) and PortalMonitor.Running then
    while PortalMonitor.Output.NumBytesAvailable > 0 do
    begin
      N := PortalMonitor.Output.Read(Buf, SizeOf(Buf));
      if N <= 0 then
        Break;
      SetString(Line, PChar(@Buf[0]), N);
      PortalBuffer := PortalBuffer + Line;
      P := Pos(#10, PortalBuffer);
      while P > 0 do
      begin
        Line := Copy(PortalBuffer, 1, P - 1);
        Delete(PortalBuffer, 1, P);
        if Pos('color-scheme', Line) > 0 then
        begin
          Scheme := ParsePortalScheme(Line);
          if Scheme >= 0 then
            Look.SetSystemScheme(Scheme);
        end;
        P := Pos(#10, PortalBuffer);
      end;
    end;

  { the external editor saved }
  if (ExternalFile <> '') and EditorOpen then
  begin
    Age := FileAge(ExternalFile);
    if (Age <> -1) and (Age <> ExternalAge) then
    begin
      ExternalAge := Age;
      if ReadTextFile(ExternalFile, Line) and (Line <> Editor.Text) then
      begin
        Editor.Text := Line;
        Say(Tr('Text updated from the terminal editor'));
      end;
    end;
  end;

  { theme accent and language, checked about every two seconds }
  Inc(PollCount);
  if PollCount mod 8 = 0 then
  begin
    if FileStamp(AccentFile) <> AccentStamp then
      ReadAccent;
    Age := FileAge(LanguageFile);
    if Age <> LanguageStamp then
    begin
      LanguageStamp := Age;
      SetLanguage(ReadLanguage(LanguageFile));
      ApplyTexts;
      List.Invalidate;
    end;
  end;
end;

procedure TMainForm.FormResize(Sender: TObject);
begin
  if ResizeTimer <> nil then
  begin
    ResizeTimer.Enabled := False;
    ResizeTimer.Enabled := True;
  end;
end;

procedure TMainForm.ResizeTimerFired(Sender: TObject);
var
  Style: TPageStyle;
begin
  ResizeTimer.Enabled := False;
  if Current <> nil then
  begin
    Style := PageStyle(Reader);
    if Abs(Style.Column - ReaderColumn) > 30 then
      RenderReader(True);
  end;
  if EditorOpen then
    RenderPreview(True);
end;

procedure TMainForm.ScreenshotTimerFired(Sender: TObject);
var
  Bmp: TBitmap;
  Png: TPortableNetworkGraphic;
begin
  ScreenshotTimer.Enabled := False;
  { IBOARD_LAZARUS_SHOT=editor: shoot the editor on the first post instead }
  if (GetEnvironmentVariable('IBOARD_LAZARUS_SHOT') = 'editor') and not EditorOpen then
  begin
    BeginEdit(SelectedId);
    ScreenshotTimer.Interval := 3000;
    ScreenshotTimer.Enabled := True;
    Exit;
  end;
  Bmp := GetFormImage;
  Png := TPortableNetworkGraphic.Create;
  try
    Png.Assign(Bmp);
    Png.SaveToFile(Cfg.Screenshot);
  finally
    Png.Free;
    Bmp.Free;
  end;
  Close;
end;

{ ------------------------------------------------------- commands, keys }

procedure TMainForm.RunCommand(const Id: string);
var
  P: TJSONObject;
begin
  if Id = '' then
    Exit
  else if Id = 'about' then
    ShowAbout(DialogStyle, AppVersion, Cfg.Url)
  else if Id = 'account' then
    ShowAccount
  else if Id = 'appearance.dark' then
    Look.SetMode('dark')
  else if Id = 'appearance.light' then
    Look.SetMode('light')
  else if Id = 'appearance.system' then
    Look.SetMode('system')
  else if Id = 'attach' then
    AskAttachFile('')
  else if Id = 'browser' then
  begin
    P := Current;
    if P = nil then
      P := SelectedPost;
    if P <> nil then
      OpenURL(PostUrl(P));
  end
  else if Id = 'copy' then
  begin
    P := Current;
    if P = nil then
      P := SelectedPost;
    if P <> nil then
    begin
      Clipboard.AsText := PostUrl(P);
      Say(TrF('Copied %s', [PostUrl(P)]));
    end;
  end
  else if Id = 'edit' then
    BeginEdit(SelectedId)
  else if Id = 'help' then
    IbDialogs.ShowHelp(DialogStyle)
  else if Id = 'lang.en' then
    SetLang('en')
  else if Id = 'lang.de' then
    SetLang('de')
  else if Id = 'list.all' then
    SetStatusFilter('all')
  else if Id = 'list.drafts' then
    SetStatusFilter('draft')
  else if Id = 'list.published' then
    SetStatusFilter('published')
  else if Id = 'list.clear' then
  begin
    Query := '';
    TagFilter := '';
    FillTags;
    UpdateHeaderState;
    LoadList(False);
  end
  else if Id = 'list.search' then
    AskSearch
  else if Id = 'list.tag' then
  begin
    if TagBox.CanFocus then
    begin
      TagBox.SetFocus;
      TagBox.DroppedDown := True;
    end;
  end
  else if Id = 'sort.created' then
    SetSort('inserted_at')
  else if Id = 'sort.published' then
    SetSort('published_at')
  else if Id = 'sort.subject' then
    SetSort('subject')
  else if Id = 'sort.reverse' then
    ReverseSort
  else if Id = 'new' then
  begin
    if Cfg.PostArticle = '' then
      Say(Tr('post-article not found — put it in PATH or set IBOARD_POST_ARTICLE'), 'err')
    else if not EditorOpen then
      OpenEditor('', NewTemplate, nil);
  end
  else if Id = 'open' then
    AskOpen
  else if Id = 'publish.quietly' then
    Publish(False)
  else if Id = 'publish.notify' then
    Publish(True)
  else if Id = 'quit' then
    Close
  else if Id = 'reader' then
    SetReaderActive(True)
  else if Id = 'refresh' then
  begin
    LoadList(False);
    if Current <> nil then
      OpenPost(JStr(Current, 'id'));
  end;
end;

procedure TMainForm.CommandClicked(Sender: TObject);
begin
  RunCommand(TMenuItem(Sender).Hint);
end;

procedure TMainForm.SortClicked(Sender: TObject);
begin
  if TMenuItem(Sender).Hint = 'reverse' then
    ReverseSort
  else
    SetSort(TMenuItem(Sender).Hint);
end;

procedure TMainForm.HeaderClicked(Sender: TObject);
var
  Pt: TPoint;
begin
  if Sender = BtnAll then SetStatusFilter('all')
  else if Sender = BtnDrafts then SetStatusFilter('draft')
  else if Sender = BtnPublished then SetStatusFilter('published')
  else if Sender = BtnSort then
  begin
    Pt := BtnSort.ClientToScreen(Point(0, BtnSort.Height));
    SortMenu.PopUp(Pt.X, Pt.Y);
  end
  else if Sender = BtnLang then
  begin
    if Lang = 'de' then SetLang('en') else SetLang('de');
  end
  else if Sender = BtnSmaller then Look.Zoom(-1)
  else if Sender = BtnLarger then Look.Zoom(1)
  else if Sender = BtnScale then Look.ResetZoom
  else if Sender = BtnLook then
  begin
    if Look.Mode = 'system' then Look.SetMode('dark')
    else if Look.Mode = 'dark' then Look.SetMode('light')
    else Look.SetMode('system');
  end
  else if Sender = BtnNew then RunCommand('new')
  else if Sender = BtnMenu then
  begin
    Pt := BtnMenu.ClientToScreen(Point(BtnMenu.Width, BtnMenu.Height));
    MainMenu_.PopUp(Pt.X - 360, Pt.Y);
  end
  else if Sender = BtnSend then Send
  else if Sender = BtnTerminal then OpenExternalEditor
  else if Sender = BtnPreviewLang then
  begin
    if PreviewLang = 'de' then PreviewLang := 'en' else PreviewLang := 'de';
    UpdateHeaderState;
    RenderPreview(False);
  end
  else if Sender = BtnClose then CloseEditor;
end;

procedure TMainForm.SearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    SetQuery(SearchEdit.Text);
    if List.CanFocus then
      List.SetFocus;
    Key := 0;
  end;
end;

procedure TMainForm.TagBoxSelect(Sender: TObject);
begin
  if TagBox.ItemIndex <= 0 then
    SetTag('')
  else
    SetTag(TagBox.Items[TagBox.ItemIndex]);
  if List.CanFocus then
    List.SetFocus;
end;

function TMainForm.TypingInField: Boolean;
begin
  Result := (ActiveControl is TCustomEdit) or (ActiveControl is TCustomComboBox) or
            (ActiveControl is TCustomSynEdit);
end;

procedure TMainForm.AskOpen;
var
  S: string;
begin
  S := '';
  if not InputQuery(Tr('Open a post'), Tr('Post id'), S) then
    Exit;
  S := Trim(S);
  if Copy(S, 1, 1) = '#' then
    Delete(S, 1, 1);
  if (S = '') or (StrToIntDef(S, -1) < 0) then
  begin
    Say(Tr('A post id is a number'), 'warn');
    Exit;
  end;
  OpenPost(S);
  SetReaderActive(True);
end;

procedure TMainForm.AskSearch;
begin
  if SearchEdit.CanFocus then
  begin
    SearchEdit.SetFocus;
    SearchEdit.SelectAll;
  end;
end;

procedure TMainForm.AskAttachFile(const Path: string);
var
  P, T, Id: string;
begin
  if EditorOpen then Id := EditId else Id := SelectedId;
  if Id = '' then
  begin
    Say(Tr('Save the post first, then attach files to it.'), 'warn');
    Exit;
  end;
  P := Path;
  T := '';
  if AskAttach(DialogStyle, Id, P, T) then
    Upload(P, T);
end;

procedure TMainForm.FormDropFiles(Sender: TObject; const FileNames: array of string);
begin
  if Length(FileNames) > 0 then
    AskAttachFile(FileNames[0]);
end;

procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if Cfg.Screenshot <> '' then
    Exit;
  if EditorOpen and (EditorDirty or ((SendProcess <> nil) and SendProcess.Running)) then
    CanClose := CloseEditor;
end;

procedure TMainForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  Handled: Boolean;
begin
  Handled := True;
  { everywhere }
  if (ssCtrl in Shift) and (Key = VK_K) then
    RunCommand(RunPalette(DialogStyle, SelectedId <> '', (SelectedPost <> nil) and
      (JStr(SelectedPost, 'published') <> 'true')))
  else if (ssCtrl in Shift) and (Key = VK_Q) then
    Close
  else if (ssCtrl in Shift) and (Key in [VK_ADD, VK_OEM_PLUS]) then
    Look.Zoom(1)
  else if (ssCtrl in Shift) and (Key in [VK_SUBTRACT, VK_OEM_MINUS]) then
    Look.Zoom(-1)
  else if (ssCtrl in Shift) and (Key in [VK_0, VK_NUMPAD0]) then
    Look.ResetZoom
  else if EditorOpen then
  begin
    if (ssCtrl in Shift) and (Key = VK_S) then Send
    else if (ssCtrl in Shift) and (Key = VK_E) then OpenExternalEditor
    else if (ssCtrl in Shift) and (Key = VK_L) then HeaderClicked(BtnPreviewLang)
    else if Key = VK_ESCAPE then CloseEditor
    else Handled := False;
  end
  else if TypingInField then
  begin
    if Key = VK_ESCAPE then
    begin
      if ActiveControl = SearchEdit then
        SearchEdit.Text := Query;
      List.SetFocus;
    end
    else
      Handled := False;
  end
  else if Key = VK_ESCAPE then
    RunCommand(RunPalette(DialogStyle, SelectedId <> '', (SelectedPost <> nil) and
      (JStr(SelectedPost, 'published') <> 'true')))
  else if (ssCtrl in Shift) and (Key = VK_D) then
  begin
    if ReaderActive then ScrollReader(10) else MoveSelection(5);
  end
  else if (ssCtrl in Shift) and (Key = VK_U) then
  begin
    if ReaderActive then ScrollReader(-10) else MoveSelection(-5);
  end
  else if Shift * [ssCtrl, ssAlt] <> [] then
    Handled := False
  else
    case Key of
      VK_DOWN: if ReaderActive then ScrollReader(1) else MoveSelection(1);
      VK_UP: if ReaderActive then ScrollReader(-1) else MoveSelection(-1);
      VK_NEXT: if ReaderActive then ScrollReader(20) else MoveSelection(10);
      VK_PRIOR: if ReaderActive then ScrollReader(-20) else MoveSelection(-10);
      VK_HOME: if ReaderActive then Reader.VScrollPos := 0 else MoveSelection(-MaxInt div 2);
      VK_END: if ReaderActive then Reader.VScrollPos := MaxInt div 2 else MoveSelection(MaxInt div 2);
      VK_RIGHT, VK_RETURN: SetReaderActive(True);
      VK_LEFT, VK_BACK: SetReaderActive(False);
      VK_F5: RunCommand('refresh');
    else
      Handled := False;
    end;
  if Handled then
    Key := 0;
end;

procedure TMainForm.FormUTF8KeyPress(Sender: TObject; var UTF8Key: TUTF8Char);
var
  K: string;
  Handled: Boolean;
begin
  if EditorOpen or TypingInField then
    Exit;
  K := UTF8Key;
  Handled := True;
  if K = ':' then
    RunCommand(RunPalette(DialogStyle, SelectedId <> '', (SelectedPost <> nil) and
      (JStr(SelectedPost, 'published') <> 'true')))
  else if K = '?' then RunCommand('help')
  else if K = 'q' then
  begin
    if ReaderActive then SetReaderActive(False) else Close;
  end
  else if K = 'j' then
  begin
    if ReaderActive then ScrollReader(1) else MoveSelection(1);
  end
  else if K = 'k' then
  begin
    if ReaderActive then ScrollReader(-1) else MoveSelection(-1);
  end
  else if K = ' ' then
  begin
    if ReaderActive then ScrollReader(20) else MoveSelection(10);
  end
  else if K = 'g' then
  begin
    if ReaderActive then Reader.VScrollPos := 0 else MoveSelection(-MaxInt div 2);
  end
  else if K = 'G' then
  begin
    if ReaderActive then Reader.VScrollPos := MaxInt div 2 else MoveSelection(MaxInt div 2);
  end
  else if K = 'l' then SetReaderActive(True)
  else if K = 'h' then SetReaderActive(False)
  else if K = '/' then AskSearch
  else if K = 't' then RunCommand('list.tag')
  else if K = 'r' then RunCommand('refresh')
  else if K = 'n' then RunCommand('new')
  else if K = 'e' then RunCommand('edit')
  else if K = 'a' then RunCommand('attach')
  else if K = 'o' then RunCommand('browser')
  else if K = 'y' then RunCommand('copy')
  else if K = 'L' then HeaderClicked(BtnLang)
  else
    Handled := False;
  if Handled then
    UTF8Key := '';
end;

end.
