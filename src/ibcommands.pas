{ The command menu of iboard-tui, as a palette: commands are words ("List
  Drafts"), every typed token narrows the choices as a prefix of the word at
  its place, and the common prefix of what is left is completed, so "p n"
  publishes with notification just as Esc p n does in the terminal. }
unit IbCommands;

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

type
  TCommand = record
    Id: string;            { what the window runs: "list.drafts" }
    Words: TStringArray;   { "List", "Drafts": English, like key names }
    Description: string;   { English; translate with Tr }
    NeedsPost: Boolean;
    DraftOnly: Boolean;
  end;
  TCommands = array of TCommand;

{ The help window: (keys, text) rows, a row without keys before rows with
  keys is a section title. Texts go through Tr. }
const
  HelpRows: array[0..27] of array[0..1] of string = (
    ('', 'Commands'),
    ('Esc  :  Ctrl+K', 'Command palette — type letters, e.g. "p n" publishes with e-mail'),
    ('?', 'This help'),
    ('q  Ctrl+Q', 'Back to the list, or quit'),
    ('Ctrl+  Ctrl-  Ctrl+0', 'Larger / smaller text, reset'),
    ('', 'List and reader'),
    ('j k ↓ ↑', 'Move / scroll'),
    ('Ctrl+D Ctrl+U', 'Half page'),
    ('PgDn PgUp Space', 'Page'),
    ('g G Home End', 'First / last'),
    ('l → Enter', 'Read the selected post'),
    ('h ← Backspace', 'Back to the list'),
    ('', 'Posts'),
    ('/  t', 'Search / tag filter'),
    ('r  F5', 'Reload'),
    ('n  e', 'New post / edit the selected one'),
    ('a', 'Attach a file (or drop one on the window)'),
    ('o  y', 'Open in the system browser / copy the URL'),
    ('L', 'Post language EN ↔ DE'),
    ('Esc', 'Leave a text field, keys work again'),
    ('', 'Editor'),
    ('Ctrl+S', 'Send / save with post-article'),
    ('Ctrl+E', 'Open in the terminal editor; saving there updates the text'),
    ('Ctrl+L', 'Preview EN ↔ DE'),
    ('Esc', 'Close the editor'),
    ('', ''),
    ('', 'Links in a post open in the system browser; video and audio'),
    ('', 'open in the system player.'));

function AllCommands: TCommands;

{ The commands available in this context that Query matches. }
function MatchCommands(const Query: string; HasPost, IsDraft: Boolean): TCommands;

{ Query extended by the common prefix of its matches, in their spelling. }
function CompleteCommand(const Query: string; HasPost, IsDraft: Boolean): string;

function CommandName(const C: TCommand): string;

implementation

uses
  IbUtil;

var
  Commands: TCommands;

procedure Add(const Id, Words, Description: string; NeedsPost: Boolean = False;
  DraftOnly: Boolean = False);
var
  C: TCommand;
begin
  C.Id := Id;
  C.Words := SplitWords(Words, [' ']);
  C.Description := Description;
  C.NeedsPost := NeedsPost;
  C.DraftOnly := DraftOnly;
  SetLength(Commands, Length(Commands) + 1);
  Commands[High(Commands)] := C;
end;

procedure Init;
begin
  Add('about', 'About', 'Version, license and source of iboard-lazarus');
  Add('account', 'Account', 'Show the user behind the token');
  Add('appearance.dark', 'Appearance Dark', 'Dark colors');
  Add('appearance.light', 'Appearance Light', 'Light colors');
  Add('appearance.system', 'Appearance System', 'Follow the desktop''s dark or light mode');
  Add('attach', 'Attach', 'Upload a file to the selected post', True);
  Add('browser', 'Browser', 'Open the post in the system browser', True);
  Add('copy', 'Copy', 'Copy the post URL', True);
  Add('edit', 'Edit', 'Edit the selected post', True);
  Add('help', 'Help', 'Key reference');
  Add('lang.en', 'Language English', 'Show subjects and bodies in English');
  Add('lang.de', 'Language Deutsch', 'Show subjects and bodies in German');
  Add('list.all', 'List All', 'Drafts and published posts');
  Add('list.clear', 'List Clear', 'Remove search and tag filter');
  Add('list.drafts', 'List Drafts', 'Only drafts');
  Add('list.published', 'List Published', 'Only published posts');
  Add('list.search', 'List Search', 'Search subjects and bodies');
  Add('sort.created', 'List Sort Created', 'Newest created first');
  Add('sort.published', 'List Sort Published', 'Newest published first');
  Add('sort.subject', 'List Sort Subject', 'By subject');
  Add('sort.reverse', 'List Sort Reverse', 'Reverse the order');
  Add('list.tag', 'List Tag', 'Only posts with a tag');
  Add('new', 'New', 'Write a new post');
  Add('open', 'Open', 'Open a post by id');
  Add('publish.quietly', 'Publish Quietly', 'Publish without e-mail', True, True);
  Add('publish.notify', 'Publish Notify', 'Publish and e-mail followers', True, True);
  Add('quit', 'Quit', 'Quit iboard-lazarus');
  Add('reader', 'Reader', 'Show the post in the reader');
  Add('refresh', 'Refresh', 'Reload the list and the post');
end;

function AllCommands: TCommands;
begin
  Result := Commands;
end;

function CommandName(const C: TCommand): string;
begin
  Result := JoinStrings(C.Words, ' ');
end;

function Available(const C: TCommand; HasPost, IsDraft: Boolean): Boolean;
begin
  Result := (not C.NeedsPost or HasPost) and (not C.DraftOnly or IsDraft);
end;

{ Leading blanks are ignored; a trailing blank opens the next (empty) word. }
function Tokens(const Query: string): TStringArray;
var
  Q: string;
begin
  Q := TrimLeft(Query);
  Result := SplitWords(Q, [' ']);
  if (Q = '') or (Q[Length(Q)] = ' ') then
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := '';
  end;
end;

function MatchCommands(const Query: string; HasPost, IsDraft: Boolean): TCommands;
var
  T: TStringArray;
  I, J: Integer;
  Ok: Boolean;
begin
  Result := nil;
  T := Tokens(Query);
  for I := 0 to High(Commands) do
  begin
    if not Available(Commands[I], HasPost, IsDraft) or (Length(T) > Length(Commands[I].Words)) then
      Continue;
    Ok := True;
    for J := 0 to High(T) do
      if Ok then
        Ok := (T[J] = '') or (Pos(LowerCase(T[J]), LowerCase(Commands[I].Words[J])) = 1);
    if Ok then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Commands[I];
    end;
  end;
end;

function WordAt(const C: TCommand; I: Integer): string;
begin
  if I <= High(C.Words) then
    Result := C.Words[I]
  else
    Result := '';
end;

function CompleteCommand(const Query: string; HasPost, IsDraft: Boolean): string;
var
  M: TCommands;
  T: TStringArray;
  Done, I, N: Integer;
  Common, W, Typed: string;
  Settled, MoreWords: Boolean;
  Words: array of string;
begin
  M := MatchCommands(Query, HasPost, IsDraft);
  if Length(M) = 0 then
    Exit(Query);
  T := Tokens(Query);
  Done := High(T);  { index of the word being typed }
  Typed := T[Done];

  { Words before the one being typed are spelled out; the one being typed is
    extended to the common prefix of the matches at its place, and closed
    with a blank when that settles it and more words follow. }
  Common := WordAt(M[0], Done);
  for I := 0 to High(M) do
  begin
    W := WordAt(M[I], Done);
    N := 0;
    while (N < Length(Common)) and (N < Length(W)) and
          (LowerCase(Common[N + 1]) = LowerCase(W[N + 1])) do
      Inc(N);
    Common := Copy(Common, 1, N);
  end;
  if Length(Common) < Length(Typed) then
    Exit(Query);
  Settled := True;
  MoreWords := False;
  for I := 0 to High(M) do
  begin
    Settled := Settled and (Length(WordAt(M[I], Done)) = Length(Common));
    MoreWords := MoreWords or (Length(M[I].Words) > Done + 1);
  end;
  Words := nil;
  SetLength(Words, Done + 1);
  for I := 0 to Done - 1 do
    Words[I] := M[0].Words[I];
  Words[Done] := Common;
  Result := JoinStrings(Words, ' ');
  if Settled and MoreWords and (Common <> '') then
    Result := Result + ' ';
end;

initialization
  Init;
end.
