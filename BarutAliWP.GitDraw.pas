unit BarutAliWP.GitDraw;

{ Liste satırlarının altına renkli "etiketler" (chip) çizer.
  - DrawGitBadges : proje satırı için git durumu
      [⑂ dev] [✓ temiz] / [+2 hazır] [~3 değişti] [?1 yeni] [!1 çakışma] [↑1] [↓2]
      · 2 saat önce · son commit mesajı
  - DrawBadges    : diğer paneller için serbest etiket listesi
  Her çizim, tıklanabilir etiketlerin dikdörtgenlerini (satıra göre) döndürür.
  Renkler satırın arka planından türetilir; açık ve koyu temada okunur kalır. }

interface

uses
  System.Types, Vcl.Graphics, BarutAliWP.Git;

type
  TGitState = (gsNone, gsLoading, gsReady, gsMissing);

  { Tıklanınca ne olacağı. }
  TBadgeTag = (btNone, btBranch, btChanges, btAhead, btBehind, btCommits, btFetchError);

  TBadgeSpec = record
    Text: string;
    Color: TColor;
    class function Make(const AText: string; AColor: TColor): TBadgeSpec; static;
  end;

  TBadgeHit = record
    Rect: TRect;
    Tag: TBadgeTag;
  end;

const
  C_BLUE   = TColor($00FF9D4F); // #4F9DFF (BGR)
  C_GREEN  = TColor($0050B93F); // #3FB950
  C_AMBER  = TColor($0008A0E3); // #E3A008
  C_GRAY   = TColor($009E948B); // #8B949E
  C_RED    = TColor($004951F8); // #F85149
  C_PURPLE = TColor($00FF8CBC); // #BC8CFF
  C_SKY    = TColor($00FFA658); // #58A6FF

{ (AX, AY) noktasından başlar, ARight'ı geçmez. AScale: PPI / 96. }
procedure DrawGitBadges(ACanvas: TCanvas; AX, AY, ARight: Integer; AScale: Single;
  AState: TGitState; const AGit: TGitStatus; const AFetchError: string;
  out AHits: TArray<TBadgeHit>);

procedure DrawBadges(ACanvas: TCanvas; AX, AY, ARight: Integer; AScale: Single;
  const ABadges: TArray<TBadgeSpec>);

{ Etiket satırının yüksekliği (yerleşim hesabı için). }
function GitBadgeHeight(ACanvas: TCanvas; AScale: Single): Integer;

{ GDI+'ı (paket içinde) bir kez başlatır; kullanılabiliyorsa True. }
function EnsureGdiPlus: Boolean;

implementation

uses
  System.SysUtils, System.Math, System.UITypes, Winapi.Windows,
  Winapi.GDIPAPI, Winapi.GDIPOBJ, BarutAliWP.Lang;

{ Winapi.GDIPOBJ GDI+'ı yalnızca exe'de başlatır (IsLibrary kontrolü); paket
  içinde kendimiz başlatırız. GDI+ referans sayımlıdır, IDE ile çakışmaz. }
var
  GGdipToken: ULONG_PTR = 0;
  GGdipReady: Boolean = False;

function EnsureGdiPlus: Boolean;
var
  Input: TGdiplusStartupInput;
begin
  if not GGdipReady then
  begin
    FillChar(Input, SizeOf(Input), 0);
    Input.GdiplusVersion := 1;
    GGdipReady := GdiplusStartup(GGdipToken, @Input, nil) = Ok;
  end;
  Result := GGdipReady;
end;

function GPColor(AColor: TColor): ARGB;
var
  C: Cardinal;
begin
  C := ColorToRGB(AColor);
  Result := MakeColor(255, GetRValue(C), GetGValue(C), GetBValue(C));
end;

class function TBadgeSpec.Make(const AText: string; AColor: TColor): TBadgeSpec;
begin
  Result.Text := AText;
  Result.Color := AColor;
end;

function Blend(AColor, ABack: TColor; AAmount: Single): TColor;
var
  C1, C2: Cardinal;
begin
  C1 := ColorToRGB(AColor);
  C2 := ColorToRGB(ABack);
  Result := RGB(
    Round(GetRValue(C1) * AAmount + GetRValue(C2) * (1 - AAmount)),
    Round(GetGValue(C1) * AAmount + GetGValue(C2) * (1 - AAmount)),
    Round(GetBValue(C1) * AAmount + GetBValue(C2) * (1 - AAmount)));
end;

function IsDark(AColor: TColor): Boolean;
var
  C: Cardinal;
begin
  C := ColorToRGB(AColor);
  Result := (GetRValue(C) * 299 + GetGValue(C) * 587 + GetBValue(C) * 114) div 1000 < 128;
end;

procedure SetBadgeFont(ACanvas: TCanvas; AScale: Single);
begin
  ACanvas.Font.Name := 'Segoe UI';
  ACanvas.Font.Height := -Round(11 * AScale);
  ACanvas.Font.Style := [];
end;

function GitBadgeHeight(ACanvas: TCanvas; AScale: Single): Integer;
begin
  SetBadgeFont(ACanvas, AScale);
  Result := ACanvas.TextHeight('Ag') + 2 * Max(1, Round(2 * AScale));
end;

type
  TBadgePainter = record
    Canvas: TCanvas;
    X, Y, Right, H: Integer;
    Scale: Single;
    Back: TColor;
    Dark: Boolean;
    Full: Boolean; // sağ kenara ulaşıldı; başka etiket çizilmez
    Hits: TArray<TBadgeHit>;
    function S(AValue: Integer): Integer;
    procedure Init(ACanvas: TCanvas; AX, AY, ARight: Integer; AScale: Single);
    procedure Badge(const AText: string; AAccent: TColor; ATag: TBadgeTag = btNone;
      ABranchGlyph: Boolean = False);
    procedure Tail(const AText: string; ATag: TBadgeTag);
    procedure AddHit(const R: TRect; ATag: TBadgeTag);
  end;

function TBadgePainter.S(AValue: Integer): Integer;
begin
  Result := Max(1, Round(AValue * Scale));
end;

procedure TBadgePainter.Init(ACanvas: TCanvas; AX, AY, ARight: Integer; AScale: Single);
begin
  Canvas := ACanvas;
  X := AX;
  Y := AY;
  Right := ARight;
  Scale := AScale;
  H := GitBadgeHeight(ACanvas, AScale);
  // Arka planı etiketlerin başlayacağı yerden örnekle (hover rengi dahil).
  Back := ACanvas.Pixels[AX, AY + H div 2];
  if Back = TColor(CLR_INVALID) then
    Back := clBtnFace;
  Dark := IsDark(Back);
  Full := False;
  Hits := nil;
end;

procedure TBadgePainter.AddHit(const R: TRect; ATag: TBadgeTag);
var
  Hit: TBadgeHit;
begin
  if ATag = btNone then
    Exit;
  Hit.Rect := R;
  Hit.Tag := ATag;
  Hits := Hits + [Hit];
end;

{ Basit dal simgesi (GDI+, yumuşatılmış): dikey hat + iki düğüm + çapraz kol.
  (AX, AY) bitmap içindeki sol üst köşe. }
procedure DrawBranchGlyph(G: TGPGraphics; AX, AY, AH: Single; AScale: Single; AColor: TColor);
var
  Pen: TGPPen;
  Brush: TGPSolidBrush;
  R, L, T, B: Single;
begin
  R := 1.9 * AScale;
  L := AX + R;
  T := AY + AH * 0.28;
  B := AY + AH * 0.74;
  Pen := TGPPen.Create(GPColor(AColor), Max(1.0, 1.15 * AScale));
  Brush := TGPSolidBrush.Create(GPColor(AColor));
  try
    G.DrawLine(Pen, L, T, L, B);
    // çapraz kol: alttaki hattan sağ üstteki düğüme
    G.DrawBezier(Pen, L, B - 2.5 * AScale, L, T + 3 * AScale,
      AX + 7.5 * AScale, B - 3 * AScale, AX + 7.5 * AScale + R, T + R);
    G.FillEllipse(Brush, L - R, T - R, R * 2, R * 2);
    G.FillEllipse(Brush, L - R, B - R, R * 2, R * 2);
    G.FillEllipse(Brush, AX + 7.5 * AScale, T - R, R * 2, R * 2);
  finally
    Brush.Free;
    Pen.Free;
  end;
end;

{ Rozeti küçük bir bitmap'te çizer: önce altındaki gerçek arka plan kopyalanır,
  sonra GDI+ ile kenarları yumuşatılmış hap şekli + simge + metin çizilir ve
  bitmap yerine geri yazılır. BitBlt hedef DC'nin pencere orijinine uyar. }
procedure TBadgePainter.Badge(const AText: string; AAccent: TColor; ATag: TBadgeTag;
  ABranchGlyph: Boolean);
var
  PadX, GlyphW, W: Integer;
  Fill, Border, TextColor: TColor;
  TR: TRect;
  Txt: string;
  Bmp: Vcl.Graphics.TBitmap;
  G: TGPGraphics;
  Path: TGPGraphicsPath;
  Brush: TGPSolidBrush;
  Pen: TGPPen;
  D, Inset: Single;
begin
  if Full or (AText = '') then
    Exit;
  SetBadgeFont(Canvas, Scale);
  PadX := S(7);
  GlyphW := 0;
  if ABranchGlyph then
    GlyphW := S(13);
  W := PadX * 2 + GlyphW + Canvas.TextWidth(AText);
  if X + W > Right then
  begin
    Full := True;
    Exit;
  end;

  if Dark then
  begin
    Fill := Blend(AAccent, Back, 0.20);
    Border := Blend(AAccent, Back, 0.50);
    TextColor := Blend(AAccent, clWhite, 0.70);
  end
  else
  begin
    Fill := Blend(AAccent, Back, 0.14);
    Border := Blend(AAccent, Back, 0.45);
    TextColor := Blend(AAccent, clBlack, 0.75);
  end;

  EnsureGdiPlus;
  Bmp := Vcl.Graphics.TBitmap.Create;
  try
    Bmp.PixelFormat := pf24bit;
    Bmp.SetSize(W, H);
    BitBlt(Bmp.Canvas.Handle, 0, 0, W, H, Canvas.Handle, X, Y, SRCCOPY);

    if GGdipReady then
    begin
      G := TGPGraphics.Create(Bmp.Canvas.Handle);
      Path := TGPGraphicsPath.Create;
      Brush := TGPSolidBrush.Create(GPColor(Fill));
      Pen := TGPPen.Create(GPColor(Border), 1.0);
      try
        G.SetSmoothingMode(SmoothingModeAntiAlias);
        G.SetPixelOffsetMode(PixelOffsetModeHalf);
        // Kenar çizgisi piksel ortasına otursun diye yarım piksel içeri.
        Inset := 0.5;
        D := H - 2 * Inset;
        Path.AddArc(Inset, Inset, D, D, 90, 180);
        Path.AddArc(W - Inset - D, Inset, D, D, 270, 180);
        Path.CloseFigure;
        G.FillPath(Brush, Path);
        G.DrawPath(Pen, Path);
        if ABranchGlyph then
          DrawBranchGlyph(G, PadX - S(1), 0, H, Scale, TextColor);
      finally
        Pen.Free;
        Brush.Free;
        Path.Free;
        G.Free;
      end;
    end
    else
    begin
      // GDI+ yoksa eski (yumuşatmasız) yöntem
      Bmp.Canvas.Pen.Color := Border;
      Bmp.Canvas.Brush.Color := Fill;
      Bmp.Canvas.RoundRect(0, 0, W, H, H, H);
    end;

    Bmp.Canvas.Font.Assign(Canvas.Font);
    Bmp.Canvas.Font.Color := TextColor;
    Bmp.Canvas.Brush.Style := bsClear;
    TR := Rect(PadX + GlyphW, 0, W - PadX + S(1), H);
    Txt := AText;
    Bmp.Canvas.TextRect(TR, Txt, [tfSingleLine, tfVerticalCenter, tfNoPrefix]);

    BitBlt(Canvas.Handle, X, Y, W, H, Bmp.Canvas.Handle, 0, 0, SRCCOPY);
  finally
    Bmp.Free;
  end;

  AddHit(Rect(X, Y, X + W, Y + H), ATag);
  X := X + W + S(5);
end;

{ Etiketlerden sonra kalan alana soluk metin. }
procedure TBadgePainter.Tail(const AText: string; ATag: TBadgeTag);
var
  TR: TRect;
  Txt: string;
  W: Integer;
begin
  if (AText = '') or (X + S(30) > Right) then
    Exit;
  SetBadgeFont(Canvas, Scale);
  Txt := AText;
  Canvas.Brush.Style := bsClear;
  if Dark then
    Canvas.Font.Color := Blend(clWhite, Back, 0.55)
  else
    Canvas.Font.Color := Blend(clBlack, Back, 0.55);
  TR := Rect(X + S(2), Y, Right, Y + H);
  W := Min(Canvas.TextWidth(Txt), TR.Width);
  Canvas.TextRect(TR, Txt, [tfSingleLine, tfVerticalCenter, tfEndEllipsis, tfNoPrefix]);
  AddHit(Rect(TR.Left, Y, TR.Left + W, Y + H), ATag);
end;

procedure DrawGitBadges(ACanvas: TCanvas; AX, AY, ARight: Integer; AScale: Single;
  AState: TGitState; const AGit: TGitStatus; const AFetchError: string;
  out AHits: TArray<TBadgeHit>);
var
  P: TBadgePainter;
  When: string;
begin
  AHits := nil;
  if ARight - AX < 40 then
    Exit;
  P.Init(ACanvas, AX, AY, ARight, AScale);
  try
    case AState of
      gsLoading:
        begin
          P.Badge(Tx('git okunuyor…'), C_GRAY);
          Exit;
        end;
      gsMissing:
        begin
          P.Badge(Tx('dosya bulunamadı'), C_RED);
          Exit;
        end;
      gsNone:
        Exit;
    end;

    if not AGit.IsRepo then
    begin
      if AGit.Error <> '' then
        P.Badge('git: ' + AGit.Error, C_RED)
      else
        P.Badge(Tx('git deposu değil'), C_GRAY);
      Exit;
    end;

    P.Badge(AGit.Branch, C_BLUE, btBranch, True);

    if AGit.Changes = 0 then
      P.Badge(#$2713 + ' ' + Tx('temiz'), C_GREEN)
    else
    begin
      if AGit.Conflicts > 0 then
        P.Badge(TxN('!%d çakışma', AGit.Conflicts), C_RED, btChanges);
      if AGit.Staged > 0 then
        P.Badge(TxN('+%d hazır', AGit.Staged), C_GREEN, btChanges);
      if AGit.Modified > 0 then
        P.Badge(TxN('~%d değişti', AGit.Modified), C_AMBER, btChanges);
      if AGit.Untracked > 0 then
        P.Badge(TxN('?%d yeni', AGit.Untracked), C_GRAY, btChanges);
    end;

    if AGit.Ahead > 0 then
      P.Badge(Format('%s%d', [#$2191, AGit.Ahead]), C_SKY, btAhead);
    if AGit.Behind > 0 then
      P.Badge(Format('%s%d', [#$2193, AGit.Behind]), C_PURPLE, btBehind);
    if not AGit.HasUpstream then
      P.Badge(Tx('upstream yok'), C_GRAY);
    if AFetchError <> '' then
      P.Badge(Tx('fetch hatası'), C_RED, btFetchError);

    When := RelativeTimeText(AGit.LastCommitTime);
    if When <> '' then
      P.Tail(When + ' · ' + AGit.LastCommitSubject, btCommits);
  finally
    AHits := P.Hits;
  end;
end;

procedure DrawBadges(ACanvas: TCanvas; AX, AY, ARight: Integer; AScale: Single;
  const ABadges: TArray<TBadgeSpec>);
var
  P: TBadgePainter;
  B: TBadgeSpec;
begin
  if (Length(ABadges) = 0) or (ARight - AX < 40) then
    Exit;
  P.Init(ACanvas, AX, AY, ARight, AScale);
  for B in ABadges do
    P.Badge(B.Text, B.Color);
end;

initialization

finalization
  if GGdipReady then
    GdiplusShutdown(GGdipToken);

end.
