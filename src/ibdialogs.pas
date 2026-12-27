{ The window's popups, each a small modal form in the app's colors: the
  command palette, Send (draft / publish / notify), Attach, Help and About.
  Yes/no questions and the post id prompt use the LCL's own dialogs. }
unit IbDialogs;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, Graphics, Dialogs, LCLType,
  IbAppearance, IbCommands;

type
  TDialogStyle = record
    Palette: TPalette;
    FontPx: Integer;      { body text in pixels }
  end;

{ The command palette. Returns the command id to run, or ''. }
function RunPalette(const Style: TDialogStyle; HasPost, IsDraft: Boolean): string;

{ 'draft', 'publish', 'notify', 'edit' (keep writing) or '' (cancelled). }
function AskSendMode(const Style: TDialogStyle): string;

{ Path and optional title of a file to attach to post PostId. }
function AskAttach(const Style: TDialogStyle; const PostId: string; var Path, Title: string): Boolean;

function AskYesNo(const Text: string): Boolean;

procedure ShowHelp(const Style: TDialogStyle);

procedure ShowAbout(const Style: TDialogStyle; const Version, Blog: string);

implementation

uses
  IbI18n, IbUtil;

function NewForm(const Style: TDialogStyle; const Caption_: string; W, H: Integer): TForm;
begin
  Result := TForm.CreateNew(Application);
  Result.Caption := Caption_;
  Result.BorderStyle := bsDialog;
  Result.Position := poMainFormCenter;
  Result.Width := W;
  Result.Height := H;
  Result.Color := Style.Palette.Panel;
  Result.Font.Color := Style.Palette.Text;
  Result.Font.Height := -Style.FontPx;
  Result.KeyPreview := True;
end;

function NewLabel(Owner: TWinControl; const Text: string; Color: TColor): TLabel;
begin
  Result := TLabel.Create(Owner);
  Result.Parent := Owner;
  Result.Caption := Text;
  Result.Font.Color := Color;
  Result.WordWrap := True;
  Result.AutoSize := True;
end;

procedure StyleEdit(E: TCustomEdit; const Style: TDialogStyle);
begin
  E.Color := Style.Palette.Window;
  E.Font.Color := Style.Palette.Text;
end;

{ ---------------------------------------------------------------- palette }

type
  TPaletteForm = class(TForm)
  public
    Edit: TEdit;
    List: TListBox;
    HasPost, IsDraft: Boolean;
    Matches: TCommands;
    Chosen: string;
    LastText: string;
    Style: TDialogStyle;
    procedure EditChange(Sender: TObject);
    procedure EditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ListDblClick(Sender: TObject);
    procedure ListDrawItem(Control: TWinControl; Index: Integer; ARect: TRect; State: TOwnerDrawState);
    procedure Refill;
    procedure RunSelected;
  end;

procedure TPaletteForm.Refill;
var
  I: Integer;
begin
  Matches := MatchCommands(Edit.Text, HasPost, IsDraft);
  List.Items.BeginUpdate;
  try
    List.Items.Clear;
    for I := 0 to High(Matches) do
      List.Items.Add(CommandName(Matches[I]));
  finally
    List.Items.EndUpdate;
  end;
  if List.Count > 0 then
    List.ItemIndex := 0;
end;

procedure TPaletteForm.EditChange(Sender: TObject);
var
  Completed: string;
begin
  { typing completes the common prefix; deleting does not }
  if Length(Edit.Text) > Length(LastText) then
  begin
    Completed := CompleteCommand(Edit.Text, HasPost, IsDraft);
    if (Completed <> Edit.Text) and (Length(Completed) > Length(Edit.Text)) then
    begin
      LastText := Completed;
      Edit.Text := Completed;
      Edit.SelStart := Length(Completed);
      Exit;  { the assignment calls EditChange again }
    end;
  end;
  LastText := Edit.Text;
  Refill;
  { a unique, fully typed match runs }
  if (Length(Matches) = 1) and (Trim(LowerCase(Edit.Text)) = LowerCase(CommandName(Matches[0]))) then
  begin
    Chosen := Matches[0].Id;
    ModalResult := mrOk;
  end;
end;

procedure TPaletteForm.RunSelected;
begin
  if (List.ItemIndex >= 0) and (List.ItemIndex <= High(Matches)) then
  begin
    Chosen := Matches[List.ItemIndex].Id;
    ModalResult := mrOk;
  end;
end;

procedure TPaletteForm.EditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_ESCAPE:
      begin
        ModalResult := mrCancel;
        Key := 0;
      end;
    VK_RETURN:
      begin
        RunSelected;
        Key := 0;
      end;
    VK_DOWN:
      begin
        if List.ItemIndex < List.Count - 1 then
          List.ItemIndex := List.ItemIndex + 1;
        Key := 0;
      end;
    VK_UP:
      begin
        if List.ItemIndex > 0 then
          List.ItemIndex := List.ItemIndex - 1;
        Key := 0;
      end;
    VK_TAB:
      begin
        if (List.ItemIndex >= 0) and (List.ItemIndex <= High(Matches)) then
        begin
          LastText := CommandName(Matches[List.ItemIndex]);
          Edit.Text := LastText;
          Edit.SelStart := Length(LastText);
        end;
        Key := 0;
      end;
  end;
end;

procedure TPaletteForm.ListDblClick(Sender: TObject);
begin
  RunSelected;
end;

procedure TPaletteForm.ListDrawItem(Control: TWinControl; Index: Integer; ARect: TRect;
  State: TOwnerDrawState);
var
  C: TCanvas;
  Desc: string;
begin
  C := List.Canvas;
  if odSelected in State then
    C.Brush.Color := Style.Palette.Raised
  else
    C.Brush.Color := Style.Palette.Panel;
  C.FillRect(ARect);
  if odSelected in State then
  begin
    C.Brush.Color := Style.Palette.Accent;
    C.FillRect(Rect(ARect.Left, ARect.Top, ARect.Left + 3, ARect.Bottom));
  end;
  C.Brush.Style := bsClear;
  C.Font.Height := -Style.FontPx;
  C.Font.Color := Style.Palette.Text;
  C.Font.Style := [fsBold];
  C.TextOut(ARect.Left + 12, ARect.Top + (ARect.Height - C.TextHeight('Ag')) div 2, List.Items[Index]);
  C.Font.Style := [];
  C.Font.Color := Style.Palette.Dim;
  if Index <= High(Matches) then
    Desc := Tr(Matches[Index].Description)
  else
    Desc := '';
  C.TextOut(ARect.Left + 12 + Round(Style.FontPx * 13), ARect.Top + (ARect.Height - C.TextHeight('Ag')) div 2, Desc);
end;

function RunPalette(const Style: TDialogStyle; HasPost, IsDraft: Boolean): string;
var
  F: TPaletteForm;
begin
  F := TPaletteForm.CreateNew(Application);
  try
    F.Style := Style;
    F.Caption := Tr('Command palette');
    F.BorderStyle := bsDialog;
    F.Position := poMainFormCenter;
    F.Width := Style.FontPx * 44;
    F.Height := Style.FontPx * 28;
    F.Color := Style.Palette.Panel;
    F.Font.Height := -Style.FontPx;
    F.HasPost := HasPost;
    F.IsDraft := IsDraft;

    F.Edit := TEdit.Create(F);
    F.Edit.Parent := F;
    F.Edit.Align := alTop;
    F.Edit.BorderSpacing.Around := 10;
    F.Edit.TextHint := Tr('Type a command, e.g. "li d" or "p n"');
    StyleEdit(F.Edit, Style);
    F.Edit.OnChange := @F.EditChange;
    F.Edit.OnKeyDown := @F.EditKeyDown;

    F.List := TListBox.Create(F);
    F.List.Parent := F;
    F.List.Align := alClient;
    F.List.BorderSpacing.Around := 10;
    F.List.Style := lbOwnerDrawFixed;
    F.List.ItemHeight := Round(Style.FontPx * 2.2);
    F.List.Color := Style.Palette.Panel;
    F.List.BorderStyle := bsNone;
    F.List.OnDrawItem := @F.ListDrawItem;
    F.List.OnDblClick := @F.ListDblClick;

    F.Refill;
    F.ActiveControl := F.Edit;
    if F.ShowModal = mrOk then
      Result := F.Chosen
    else
      Result := '';
  finally
    F.Free;
  end;
end;

{ ------------------------------------------------------------------- send }

type
  TSendForm = class(TForm)
  public
    Mode: string;
    procedure Pick(Sender: TObject);
    procedure KeyPressed(Sender: TObject; var Key: Char);
  end;

procedure TSendForm.Pick(Sender: TObject);
begin
  Mode := TComponent(Sender).Name;
  Delete(Mode, 1, 4);  { "btn_draft" }
  ModalResult := mrOk;
end;

procedure TSendForm.KeyPressed(Sender: TObject; var Key: Char);
begin
  case Key of
    'd': Mode := 'draft';
    'p': Mode := 'publish';
    'n': Mode := 'notify';
    'e': Mode := 'edit';
  else
    Exit;
  end;
  Key := #0;
  ModalResult := mrOk;
end;

function AskSendMode(const Style: TDialogStyle): string;
const
  Modes: array[0..3] of string = ('draft', 'publish', 'notify', 'edit');
var
  Labels, Hints: array[0..3] of string;
  F: TSendForm;
  I, Y: Integer;
  B: TButton;
  L: TLabel;
begin
  Labels[0] := Tr('Draft  d');
  Labels[1] := Tr('Publish  p');
  Labels[2] := Tr('Notify  n');
  Labels[3] := Tr('Edit  e');
  Hints[0] := Tr('Save it unpublished');
  Hints[1] := Tr('Publish without e-mail');
  Hints[2] := Tr('Publish and e-mail followers');
  Hints[3] := Tr('Keep writing');
  F := TSendForm.CreateNew(Application);
  try
    F.Caption := Tr('Send the new post');
    F.BorderStyle := bsDialog;
    F.Position := poMainFormCenter;
    F.Color := Style.Palette.Panel;
    F.Font.Color := Style.Palette.Text;
    F.Font.Height := -Style.FontPx;
    F.KeyPreview := True;
    F.OnKeyPress := @F.KeyPressed;
    F.Width := Style.FontPx * 34;
    Y := 14;
    for I := 0 to High(Modes) do
    begin
      B := TButton.Create(F);
      B.Parent := F;
      B.Name := 'btn_' + Modes[I];
      B.Caption := Labels[I];
      B.SetBounds(14, Y, Style.FontPx * 11, Round(Style.FontPx * 2.3));
      B.OnClick := @F.Pick;
      L := NewLabel(F, Hints[I], Style.Palette.Dim);
      L.WordWrap := False;
      L.Left := B.Left + B.Width + 14;
      L.Top := Y + (B.Height - L.Height) div 2;
      Inc(Y, B.Height + 10);
    end;
    B := TButton.Create(F);
    B.Parent := F;
    B.Caption := Tr('Cancel');
    B.Cancel := True;
    B.ModalResult := mrCancel;
    B.SetBounds(F.Width - Style.FontPx * 8 - 14, Y + 4, Style.FontPx * 8, Round(Style.FontPx * 2.3));
    F.Height := Y + B.Height + 22;
    if F.ShowModal = mrOk then
      Result := F.Mode
    else
      Result := '';
  finally
    F.Free;
  end;
end;

{ ----------------------------------------------------------------- attach }

type
  TAttachForm = class(TForm)
  public
    PathEdit, TitleEdit: TEdit;
    procedure Choose(Sender: TObject);
  end;

procedure TAttachForm.Choose(Sender: TObject);
var
  D: TOpenDialog;
begin
  D := TOpenDialog.Create(Self);
  try
    D.Title := Caption;
    if D.Execute then
    begin
      PathEdit.Text := D.FileName;
      ActiveControl := TitleEdit;
    end;
  finally
    D.Free;
  end;
end;

function AskAttach(const Style: TDialogStyle; const PostId: string; var Path, Title: string): Boolean;
var
  F: TAttachForm;
  B, Ok: TButton;
  L: TLabel;
  Px: Integer;
begin
  Px := Style.FontPx;
  F := TAttachForm.CreateNew(Application);
  try
    F.Caption := TrF('Attach a file to #%s', [PostId]);
    F.BorderStyle := bsDialog;
    F.Position := poMainFormCenter;
    F.Color := Style.Palette.Panel;
    F.Font.Color := Style.Palette.Text;
    F.Font.Height := -Px;
    F.Width := Px * 40;

    F.PathEdit := TEdit.Create(F);
    F.PathEdit.Parent := F;
    F.PathEdit.SetBounds(14, 14, F.Width - Px * 9 - 38, Round(Px * 2.2));
    F.PathEdit.TextHint := Tr('File');
    F.PathEdit.Text := Path;
    StyleEdit(F.PathEdit, Style);

    B := TButton.Create(F);
    B.Parent := F;
    B.Caption := Tr('Choose…');
    B.SetBounds(F.PathEdit.Left + F.PathEdit.Width + 10, 14, Px * 9, F.PathEdit.Height);
    B.OnClick := @F.Choose;

    F.TitleEdit := TEdit.Create(F);
    F.TitleEdit.Parent := F;
    F.TitleEdit.SetBounds(14, F.PathEdit.Top + F.PathEdit.Height + 10, F.Width - 28, F.PathEdit.Height);
    F.TitleEdit.TextHint := Tr('Title (optional)');
    F.TitleEdit.Text := Title;
    StyleEdit(F.TitleEdit, Style);

    L := NewLabel(F, Tr('The placeholder to embed it is copied to the clipboard after the upload.'),
                  Style.Palette.Dim);
    L.AutoSize := False;
    L.SetBounds(14, F.TitleEdit.Top + F.TitleEdit.Height + 10, F.Width - 28, Round(Px * 2.8));

    Ok := TButton.Create(F);
    Ok.Parent := F;
    Ok.Caption := Tr('Upload');
    Ok.Default := True;
    Ok.ModalResult := mrOk;
    Ok.SetBounds(F.Width - Px * 8 - 14, L.Top + L.Height + 8, Px * 8, Round(Px * 2.3));
    B := TButton.Create(F);
    B.Parent := F;
    B.Caption := Tr('Cancel');
    B.Cancel := True;
    B.ModalResult := mrCancel;
    B.SetBounds(Ok.Left - Px * 8 - 10, Ok.Top, Px * 8, Ok.Height);
    F.Height := Ok.Top + Ok.Height + 14;

    if Path = '' then
      F.ActiveControl := F.PathEdit
    else
      F.ActiveControl := F.TitleEdit;
    if (Path = '') then
      F.Choose(nil);
    Result := F.ShowModal = mrOk;
    if Result then
    begin
      Path := Trim(F.PathEdit.Text);
      Title := Trim(F.TitleEdit.Text);
      Result := Path <> '';
    end;
  finally
    F.Free;
  end;
end;

function AskYesNo(const Text: string): Boolean;
begin
  Result := MessageDlg(Text, mtConfirmation, [mbYes, mbNo], 0) = mrYes;
end;

{ ------------------------------------------------------------ help, about }

type
  TCloseOnKey = class(TForm)
  public
    procedure KeyPressed(Sender: TObject; var Key: Char);
  end;

procedure TCloseOnKey.KeyPressed(Sender: TObject; var Key: Char);
begin
  if Key in ['?', 'q', #27, #13] then
  begin
    Key := #0;
    ModalResult := mrOk;
  end;
end;

procedure ShowHelp(const Style: TDialogStyle);
var
  F: TCloseOnKey;
  Y, Px, KeyW: Integer;
  L: TLabel;
  I: Integer;
begin
  Px := Style.FontPx;
  F := TCloseOnKey.CreateNew(Application);
  try
    F.Caption := Tr('Help');
    F.BorderStyle := bsDialog;
    F.Position := poMainFormCenter;
    F.Color := Style.Palette.Panel;
    F.Font.Height := -Px;
    F.KeyPreview := True;
    F.OnKeyPress := @F.KeyPressed;
    F.Width := Px * 46;
    KeyW := Px * 13;
    Y := 14;
    for I := 0 to High(HelpRows) do
    begin
      if (HelpRows[I][0] = '') and (I + 2 < Length(HelpRows)) and (HelpRows[I + 1][0] <> '') or (I = 0) then
      begin
        { a section title }
        L := NewLabel(F, Tr(HelpRows[I][1]), Style.Palette.Accent);
        L.Font.Style := [fsBold];
        L.Left := 14;
        L.Top := Y + 6;
        Inc(Y, L.Height + 10);
        Continue;
      end;
      if HelpRows[I][0] <> '' then
      begin
        L := NewLabel(F, HelpRows[I][0], Style.Palette.Text);
        L.Font.Name := 'monospace';
        L.WordWrap := False;
        L.Left := 14;
        L.Top := Y;
      end;
      L := NewLabel(F, Tr(HelpRows[I][1]), Style.Palette.Dim);
      L.WordWrap := False;
      L.Left := 14 + KeyW;
      L.Top := Y;
      Inc(Y, L.Height + 4);
    end;
    F.Height := Y + 18;
    F.ShowModal;
  finally
    F.Free;
  end;
end;

procedure ShowAbout(const Style: TDialogStyle; const Version, Blog: string);
var
  F: TCloseOnKey;
  L: TLabel;
  B: TButton;
  Y, Px: Integer;

  procedure Line(const Key, Value: string);
  var
    K: TLabel;
  begin
    K := NewLabel(F, Key, Style.Palette.Dim);
    K.WordWrap := False;
    K.Left := 18;
    K.Top := Y;
    K := NewLabel(F, Value, Style.Palette.Text);
    K.WordWrap := False;
    K.Left := 18 + Px * 7;
    K.Top := Y;
    Inc(Y, K.Height + 6);
  end;

begin
  Px := Style.FontPx;
  F := TCloseOnKey.CreateNew(Application);
  try
    F.Caption := Tr('About iboard-lazarus');
    F.BorderStyle := bsDialog;
    F.Position := poMainFormCenter;
    F.Color := Style.Palette.Panel;
    F.Font.Height := -Px;
    F.KeyPreview := True;
    F.OnKeyPress := @F.KeyPressed;
    F.Width := Px * 36;
    L := NewLabel(F, 'iboard-lazarus', Style.Palette.Accent);
    L.Font.Height := -Round(Px * 1.6);
    L.Font.Style := [fsBold];
    L.Left := 18;
    L.Top := 16;
    Y := L.Top + L.Height + 4;
    L := NewLabel(F, TrF('Version %s', [Version]), Style.Palette.Dim);
    L.Left := 18;
    L.Top := Y;
    Inc(Y, L.Height + 10);
    L := NewLabel(F, Tr('Desktop client for an iboard blog: posts and editor, in Free Pascal and Lazarus.'),
                  Style.Palette.Text);
    L.AutoSize := False;
    L.SetBounds(18, Y, F.Width - 36, Round(Px * 2.8));
    Inc(Y, L.Height + 10);
    Line(Tr('Blog'), Blog);
    Line(Tr('Source'), 'github.com/iboard/iboard_lazarus');
    Line(Tr('License'), 'Apache 2.0 — © 2026 Andreas Altendorfer');
    B := TButton.Create(F);
    B.Parent := F;
    B.Caption := Tr('Close');
    B.Default := True;
    B.ModalResult := mrOk;
    B.SetBounds(F.Width - Px * 8 - 18, Y + 8, Px * 8, Round(Px * 2.3));
    F.Height := B.Top + B.Height + 16;
    F.ShowModal;
  finally
    F.Free;
  end;
end;

end.
