{ LCL pieces the window is built from: a flat button that draws itself in
  the app's colors (the widgetset's buttons ignore dark and light), and the
  data provider that gives TIpHtmlPanel images from the local cache. }
unit IbWidgets;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Controls, Graphics, Forms, IpHtml, IpMsg, Types;

type
  TIbButton = class(TCustomControl)
  private
    FHighlighted: Boolean;
    FHover: Boolean;
    FTextColor, FAccent, FAccentText, FHoverColor, FDimColor: TColor;
    FHint2: string;
    procedure SetHighlighted(V: Boolean);
  protected
    procedure Paint; override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure TextChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetColors(TextColor, Accent, AccentText, Hover, DimColor: TColor);
    { Width that fits the caption with padding. }
    procedure FitWidth;
    property Highlighted: Boolean read FHighlighted write SetHighlighted;
    property OnClick;
    property Caption;
    property Font;
    property Enabled;
  end;

  { The window's resolver: the cache file of an image URL, '' while there is
    none. }
  TImageFileEvent = function(const Url: string): string of object;

  TIbHtmlProvider = class(TIpAbstractHtmlDataProvider)
  private
    FOnImageFile: TImageFileEvent;
  protected
    function DoGetHtmlStream(const URL: string; PostData: TIpFormDataEntity): TStream; override;
    function DoCheckURL(const URL: string; var ContentType: string): Boolean; override;
    procedure DoLeave(Html: TIpHtml); override;
    procedure DoReference(const URL: string); override;
    procedure DoGetImage(Sender: TIpHtmlNode; const URL: string; var Picture: TPicture); override;
    function CanHandle(const URL: string): Boolean; override;
  public
    function BuildURL(const OldURL, NewURL: string): string; override;
    function DoGetStream(const URL: string): TStream; override;
    property OnImageFile: TImageFileEvent read FOnImageFile write FOnImageFile;
  end;

{ Natural size of an image file; False when the LCL cannot read it (webp,
  avif, svg). }
function ImageFileSize(const Path: string; out W, H: Integer): Boolean;

implementation

uses
  LCLType;

{ ---------------------------------------------------------------- button }

constructor TIbButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csClickEvents, csCaptureMouse] - [csSetCaption];
  TabStop := False;
  Height := 30;
  Width := 60;
  FTextColor := clBlack;
  FAccent := clHighlight;
  FAccentText := clHighlightText;
  FHoverColor := clBtnFace;
  FDimColor := clGrayText;
  Cursor := crHandPoint;
end;

procedure TIbButton.SetColors(TextColor, Accent, AccentText, Hover, DimColor: TColor);
begin
  FTextColor := TextColor;
  FAccent := Accent;
  FAccentText := AccentText;
  FHoverColor := Hover;
  FDimColor := DimColor;
  Invalidate;
end;

procedure TIbButton.SetHighlighted(V: Boolean);
begin
  if V = FHighlighted then
    Exit;
  FHighlighted := V;
  Invalidate;
end;

procedure TIbButton.FitWidth;
begin
  Canvas.Font.Assign(Font);
  Width := Canvas.TextWidth(Caption) + 20;
end;

procedure TIbButton.TextChanged;
begin
  inherited TextChanged;
  Invalidate;
end;

procedure TIbButton.MouseEnter;
begin
  inherited MouseEnter;
  FHover := True;
  Invalidate;
end;

procedure TIbButton.MouseLeave;
begin
  inherited MouseLeave;
  FHover := False;
  Invalidate;
end;

procedure TIbButton.Paint;
var
  R: TRect;
  TS: TTextStyle;
begin
  R := ClientRect;
  Canvas.Brush.Style := bsSolid;
  if FHighlighted then
    Canvas.Brush.Color := FAccent
  else if FHover and Enabled then
    Canvas.Brush.Color := FHoverColor
  else
    Canvas.Brush.Color := Parent.Brush.Color;
  Canvas.Pen.Color := Canvas.Brush.Color;
  Canvas.RoundRect(R, 6, 6);
  Canvas.Font.Assign(Font);
  if FHighlighted then
    Canvas.Font.Color := FAccentText
  else if Enabled then
    Canvas.Font.Color := FTextColor
  else
    Canvas.Font.Color := FDimColor;
  TS := Canvas.TextStyle;
  TS.Alignment := taCenter;
  TS.Layout := tlCenter;
  TS.SingleLine := True;
  TS.Opaque := False;
  Canvas.Brush.Style := bsClear;
  Canvas.TextRect(R, 0, 0, Caption, TS);
end;

{ -------------------------------------------------------------- provider }

function TIbHtmlProvider.DoGetHtmlStream(const URL: string; PostData: TIpFormDataEntity): TStream;
begin
  Result := nil;
end;

function TIbHtmlProvider.DoCheckURL(const URL: string; var ContentType: string): Boolean;
begin
  Result := False;
end;

procedure TIbHtmlProvider.DoLeave(Html: TIpHtml);
begin
end;

procedure TIbHtmlProvider.DoReference(const URL: string);
begin
end;

procedure TIbHtmlProvider.DoGetImage(Sender: TIpHtmlNode; const URL: string; var Picture: TPicture);
var
  F: string;
begin
  Picture := nil;
  if not Assigned(FOnImageFile) then
    Exit;
  F := FOnImageFile(URL);
  if (F = '') or not FileExists(F) then
    Exit;
  Picture := TPicture.Create;
  try
    Picture.LoadFromFile(F);
  except
    FreeAndNil(Picture);
  end;
end;

{ Links are the window's business (OnHotClick), never the panel's. }
function TIbHtmlProvider.CanHandle(const URL: string): Boolean;
begin
  Result := False;
end;

function TIbHtmlProvider.BuildURL(const OldURL, NewURL: string): string;
begin
  Result := NewURL;
end;

function TIbHtmlProvider.DoGetStream(const URL: string): TStream;
begin
  Result := nil;
end;

function ImageFileSize(const Path: string; out W, H: Integer): Boolean;
var
  P: TPicture;
begin
  W := 0;
  H := 0;
  Result := False;
  if not FileExists(Path) then
    Exit;
  P := TPicture.Create;
  try
    try
      P.LoadFromFile(Path);
      W := P.Width;
      H := P.Height;
      Result := (W > 0) and (H > 0);
    except
      Result := False;
    end;
  finally
    P.Free;
  end;
end;

end.
