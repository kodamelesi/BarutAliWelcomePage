unit BarutAliWP.Plugins;

{ BarutAli welcome page panelleri. İkisi de IDE'nin hazır liste görünümünü
  (WelcomePagePluginService.CreateListViewFrame) kullanır; biz veri modelini,
  tıklama davranışını ve satır altına çizilen etiketleri sağlarız:

    Favori Projelerim   : config.json'daki projeler + canlı git durumu
                          (repo izleme, periyodik fetch, tıklanabilir etiketler)
                          + "ayar dosyasını düzenle" / "panelleri yenile"
    Son Açılan Projeler : IDE'nin File > Reopen listesinden son projeler;
                          temizleme ve favorilere ekleme (BarutAliWP.Recent)

  Etiketler IDE'nin TControlList'ine OnBefore/AfterDrawItem kancasıyla
  çizilir. Liste bulunamazsa paneller düz metin görünümüyle çalışır. }

interface

uses
  System.SysUtils, System.Classes, System.Types, System.SyncObjs,
  System.Generics.Collections, System.Threading, System.UITypes,
  Winapi.Windows, Vcl.Forms, Vcl.Controls, Vcl.Graphics, Vcl.ImageCollection,
  Vcl.ControlList, Vcl.StdCtrls, Vcl.Menus, Vcl.ExtCtrls, Vcl.WinXCtrls,
  ToolsAPI.WelcomePage, BarutAliWP.Git, BarutAliWP.GitDraw, BarutAliWP.Watcher;

type
  TWPItem = class(TInterfacedObject, INTAWelcomePageModelItemData,
    INTAWelcomePageModelItemAdditionalData, INTAWelcomePageModelItemStateData,
    INTAWelcomePageModelAdjustedItemData280, INTAWelcomePageModelAdjustedItemData)
  private
    FTitle: string;
    FDescription: string;
    FStatus: string;
    FImageIndex: Integer;
    FAdditionalImageIndex: Integer;
    FEnabled: Boolean;
    FTarget: string;
    FConfigIndex: Integer;
    FAlwaysVisible: Boolean;
    FHasCustomIcon: Boolean;
    FRich: Boolean;
    FBadges: TArray<TBadgeSpec>;
    FHits: TArray<TBadgeHit>;
    // proje öğeleri
    FRepoDir: string;
    FWatchDir: string;
    FGit: TGitStatus;
    FGitState: TGitState;
    FGitSeq: Integer;
    FFetchError: string;
  public
    constructor Create(const ATitle, ADescription, ATarget: string; AImageIndex: Integer);
    // INTAWelcomePageModelItemData
    function GetTitle: string;
    procedure SetTitle(const Value: string);
    function GetDescription: string;
    procedure SetDescription(const Value: string);
    function GetImageIndex: Integer;
    procedure SetImageIndex(const Value: Integer);
    // INTAWelcomePageModelItemAdditionalData
    function GetAdditionalImageIndex: Integer;
    procedure SetAdditionalImageIndex(const Value: Integer);
    // INTAWelcomePageModelItemStateData
    function GetEnabled: Boolean;
    procedure SetEnabled(const Value: Boolean);
    // INTAWelcomePageModelAdjustedItemData
    function GetAdjustedDescription(ACanvas: TCanvas; ARect: TRect): string;

    property AdditionalImageIndex: Integer read FAdditionalImageIndex write FAdditionalImageIndex;
    { Düz metin görünümünde açıklamanın önüne eklenen durum metni. }
    property Status: string read FStatus write FStatus;
    { Tıklanınca açılacak yol/URL/action adı. }
    property Target: string read FTarget write FTarget;
    { config.json'daki dizi sırası; -1: sabit satır (ekle, ayar...). }
    property ConfigIndex: Integer read FConfigIndex write FConfigIndex;
    { Arama süzgecinden etkilenmeyen sabit satır (ekle, ayar hatası...). }
    property AlwaysVisible: Boolean read FAlwaysVisible write FAlwaysVisible;
    property HasCustomIcon: Boolean read FHasCustomIcon write FHasCustomIcon;
    { True: durum etiket olarak çiziliyor, açıklamaya metin olarak yazılmaz. }
    property Rich: Boolean read FRich write FRich;
    property Badges: TArray<TBadgeSpec> read FBadges write FBadges;
    { Son çizimde tıklanabilir etiketlerin satıra göre konumları. }
    property Hits: TArray<TBadgeHit> read FHits write FHits;
    property RepoDir: string read FRepoDir write FRepoDir;
    property WatchDir: string read FWatchDir write FWatchDir;
    property Git: TGitStatus read FGit write FGit;
    property GitState: TGitState read FGitState write FGitState;
    property GitSeq: Integer read FGitSeq write FGitSeq;
    property FetchError: string read FFetchError write FFetchError;
  end;

  { Model iki liste tutar: FAll tüm öğeler, FData IDE listesinin gösterdiği
    (arama süzgecinden geçen) öğeler. Item/Count görünen listeyi (IDE'nin
    satır indeksleri), AllItem/AllCount tüm öğeleri verir; arka plan işleri
    (git, izleme) süzgeçten bağımsız olarak AllItem üzerinde çalışır. }
  TWPModel = class(TInterfacedObject, INTAWelcomePagePluginModel)
  private
    FData: IInterfaceList;
    FAll: IInterfaceList;
    FImages: TImageCollection;
    FLoaded: Boolean;
    FStatusMessage: string;
    FOnLoadingFinished: TProc;
    FOnChanged: TProc;
    FRichItems: Boolean;
    FFilter: string;
    FNoMatchItem: IInterface;
    procedure SetRichItems(const Value: Boolean);
    procedure ApplyFilter;
    function ItemAt(const AList: IInterfaceList; AIndex: Integer): TWPItem;
  protected
    procedure Populate; virtual; abstract;
    procedure AfterLoad; virtual;
    function AddItem(const ATitle, ADescription, ATarget: string;
      AImageIndex: Integer): TWPItem;
    procedure DoChanged;
    { Öğe aranan metni içeriyor mu? ALowerText küçük harfe çevrilmiş bir
      kelimedir. Varsayılan: başlık ve açıklama. }
    function ItemMatches(AItem: TWPItem; const ALowerText: string): Boolean; virtual;
    { Süzgeç hiçbir öğeyle eşleşmezse gösterilecek satır; nil: gösterilmez. }
    function CreateNoMatchItem: TWPItem; virtual;
  public
    constructor Create;
    destructor Destroy; override;
    function Item(AIndex: Integer): TWPItem;
    function Count: Integer;
    function AllItem(AIndex: Integer): TWPItem;
    function AllCount: Integer;
    { Arama metnini değiştirir ve listeyi hemen süzer. }
    procedure SetFilter(const AText: string);
    property Filter: string read FFilter;
    // INTAWelcomePagePluginModel
    function GetData: IInterfaceList;
    function GetStatusMessage: string;
    function GetImageCollection: TImageCollection;
    function GetIsDataLoaded: Boolean;
    procedure LoadData;
    procedure RefreshData;
    procedure StopLoading; virtual;
    procedure SetOnLoadingFinished(const AProc: TProc);
    { Paket kaldırılırken arka plan işlerini durdurur. }
    procedure Shutdown; virtual;

    property Images: TImageCollection read FImages;
    property StatusMessage: string read FStatusMessage write FStatusMessage;
    { Veri sonradan değiştiğinde liste yeniden çizilsin diye. }
    property OnChanged: TProc read FOnChanged write FOnChanged;
    property RichItems: Boolean read FRichItems write SetRichItems;
  end;

  TWPPlugin = class(TInterfacedObject, INTAWelcomePagePlugin,
    INTAWelcomePageContentPluginCreator, INTAWelcomePageNotifier280,
    INTAWelcomePageNotifier, INTAWelcomePagePluginNotifier280,
    INTAWelcomePagePluginNotifier)
  private
    FID: string;
    { Panel adının Türkçe kaynağı (sözlük anahtarı); gösterilen ad GetPluginName. }
    FNameKey: string;
    { Başlıkta şu an görünen ad (dil değişince başlık etiketini bulmak için). }
    FShownName: string;
    FViewMode: TWelcomePageViewMode;
    FModel: TWPModel;
    FModelIntf: INTAWelcomePagePluginModel;
    FView: TFrame;
    FIconIndex: Integer;
    FIcon: TGraphicArray;
    FIconStockId: Integer;
    // liste kancası
    FList: TControlList;
    FTitleLabel, FDescLabel, FButton: TControl;
    FOldBefore, FOldAfter: TControlListDrawItemEvent;
    FOldMouseMove: TMouseMoveEvent;
    FOldMouseUp: TMouseEvent;
    FOldCursor: TCursor;
    // açılır menü
    FPopup: TPopupMenu;
    // arama kutusu (HasSearch)
    FSearch: TSearchBox;
    FMenuActions: TArray<TProc>;
    procedure ModelChanged;
    procedure HookList(AListView: TComponent);
    procedure UnhookList;
    procedure ListBeforeDrawItem(AIndex: Integer; ACanvas: TCanvas; ARect: TRect;
      AState: TOwnerDrawState);
    procedure ListAfterDrawItem(AIndex: Integer; ACanvas: TCanvas; ARect: TRect;
      AState: TOwnerDrawState);
    procedure ListMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure ListMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer);
    function HitAt(X, Y: Integer; out AIndex: Integer; out ATag: TBadgeTag): Boolean;
    procedure MenuClick(Sender: TObject);
  protected
    procedure ItemDblClick(Sender: TObject; ItemIndex: Integer); virtual;
    procedure ItemAdditionalClick(Sender: TObject; ItemIndex: Integer); virtual;
    procedure ExecuteItem(AItem: TWPItem); virtual; abstract;
    { Etiketli görünümde satır yüksekliği. }
    function RichItemHeight: Integer; virtual;
    { Satırın etiket alanını çizer; varsayılan: AItem.Badges. }
    procedure DrawItemBadges(AItem: TWPItem; ACanvas: TCanvas; AX, AY, ARight: Integer;
      AScale: Single); virtual;
    procedure BadgeClicked(AItem: TWPItem; ATag: TBadgeTag; const AScreenPos: TPoint); virtual;
    { Satıra sağ tıklanınca. }
    procedure ItemContextMenu(AItem: TWPItem; const AScreenPos: TPoint); virtual;
    { config.json'daki komşu kayıtlar: taşıma menülerinin etkinliği için. }
    function IsFirstConfigItem(AItem: TWPItem): Boolean;
    function IsLastConfigItem(AItem: TWPItem): Boolean;
    { Ayar değişikliğinin sonucu: hata varsa gösterir, yoksa panelleri yeniler. }
    procedure ConfigChanged(const AError: string);
    { Menü kurma yardımcıları (BadgeClicked içinde). }
    procedure MenuBegin;
    procedure MenuAdd(const ACaption: string; const AAction: TProc;
      AEnabled: Boolean = True; ADefault: Boolean = False);
    procedure MenuSeparator;
    procedure MenuShow(const AScreenPos: TPoint);
    { Menünün sonuna "Dil / Language" alt menüsünü ekler. }
    procedure AddLanguageMenu;
    { Yalnızca dil menüsünü gösterir (boş alana / sabit satıra sağ tık). }
    procedure ShowLanguageOnlyMenu(const AScreenPos: TPoint);
    { Dil değişince başlıktaki panel adını günceller (bulabilirse). }
    procedure UpdateCaption;
    { Liste üstüne arama kutusu ekler (HasSearch True ise). }
    procedure CreateSearchBox;
    procedure SearchChanged(Sender: TObject);
    procedure SearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    { Panelde arama kutusu olsun mu; varsayılan: hayır. }
    function HasSearch: Boolean; virtual;
    function SearchHint: string; virtual;
  public
    constructor Create(const AID, AName: string; AModel: TWPModel;
      AViewMode: TWelcomePageViewMode; AIconStockId: Integer);
    destructor Destroy; override;
    procedure Refresh;
    procedure Shutdown; virtual;
    // INTAWelcomePagePlugin
    function GetPluginID: string;
    function GetPluginName: string;
    function GetPluginVisible: Boolean;
    // INTAWelcomePageContentPluginCreator
    function GetView: TFrame;
    function CreateView: TFrame;
    procedure DestroyView;
    function GetIcon: TGraphicArray;
    function GetIconIndex: Integer;
    procedure SetIconIndex(const Value: Integer);
    // INTAWelcomePageNotifier
    procedure BeforeWelcomePageDestroy;
    procedure BeforePluginClose(const PluginID: string);
    procedure BeforePluginDestroy(const PluginID: string);
    // INTAWelcomePagePluginNotifier
    procedure ViewShow(Sender: TWinControl);
    procedure ViewHide;
    procedure ViewResize(AColumnSpan, ARowSpan: Integer);

    property ID: string read FID;
    property Model: TWPModel read FModel;
  end;

{ --- Projeler --- }

  TGitJob = record
    Item: IInterface;
    Dir: string;
    Fetch: Boolean;
    Seq: Integer;
  end;

  TProjectsModel = class(TWPModel)
  private
    FLock: TCriticalSection;
    FJobs: TList<TGitJob>;
    FWorkerRunning: Boolean;
    FWorker: ITask;
    FWatcher: TRepoWatcher;
    FFetchTimer: TTimer;
    FFetchMinutes: Integer;
    FWatch: Boolean;
    FFolderImage: Integer;
    procedure EnsureWorker;
    procedure WorkerLoop;
    procedure ApplyResult(const AJob: TGitJob; const AStatus: TGitStatus;
      const AFetchError: string);
    procedure RepoChanged(const ADir: string);
    procedure FetchTimerTick(Sender: TObject);
    procedure ConfigureBackground;
  protected
    procedure Populate; override;
    procedure AfterLoad; override;
    function ItemMatches(AItem: TWPItem; const ALowerText: string): Boolean; override;
    function CreateNoMatchItem: TWPItem; override;
  public
    constructor Create;
    destructor Destroy; override;
    { Öğenin git durumunu (isteğe bağlı fetch ile) arka planda tazeler. }
    procedure RequestRefresh(AItem: TWPItem; AFetch: Boolean);
    procedure RefreshAllGit(AFetch: Boolean);
    procedure StopLoading; override;
    procedure Shutdown; override;
  end;

  TProjectsPlugin = class(TWPPlugin)
  private
    FRangeTask: ITask;
    function ProjectsModel: TProjectsModel;
    procedure ShowCommitsMenu(AItem: TWPItem; const ATitle: string;
      const ACommits: TArray<TGitCommit>; const APos: TPoint);
    procedure ShowFilesMenu(AItem: TWPItem; const APos: TPoint);
    procedure ShowRangeMenu(AItem: TWPItem; const ARange, ATitle: string;
      const APos: TPoint);
    procedure AddCommonItems(AItem: TWPItem);
    procedure ShowAddMenu(const APos: TPoint; AWithLanguage: Boolean = False);
    procedure AddProjectFile(const APath: string);
  protected
    procedure ExecuteItem(AItem: TWPItem); override;
    procedure ItemAdditionalClick(Sender: TObject; ItemIndex: Integer); override;
    procedure ItemContextMenu(AItem: TWPItem; const AScreenPos: TPoint); override;
    function RichItemHeight: Integer; override;
    function HasSearch: Boolean; override;
    function SearchHint: string; override;
    procedure DrawItemBadges(AItem: TWPItem; ACanvas: TCanvas; AX, AY, ARight: Integer;
      AScale: Single); override;
    procedure BadgeClicked(AItem: TWPItem; ATag: TBadgeTag; const AScreenPos: TPoint); override;
  public
    constructor Create;
    procedure Shutdown; override;
  end;

{ --- Son açılan projeler --- }

  TRecentModel = class(TWPModel)
  protected
    procedure Populate; override;
  end;

  TRecentPlugin = class(TWPPlugin)
  protected
    procedure ExecuteItem(AItem: TWPItem); override;
    procedure ItemAdditionalClick(Sender: TObject; ItemIndex: Integer); override;
    procedure ItemContextMenu(AItem: TWPItem; const AScreenPos: TPoint); override;
  public
    constructor Create;
  end;

var
  { IDE welcome page'i yok ettiyse True; artık servise dokunmayız. }
  GWelcomePageDestroyed: Boolean = False;
  { Paket kaldırılıyorsa True; kuyruktaki işler hiçbir şey yapmaz. }
  GShuttingDown: Boolean = False;

{ Ayar değişikliği / son açılan liste değişikliği sonrası kayıtlı tüm
  panelleri yeniler. }
var
  GRefreshAll: TProc = nil;

implementation

uses
  System.Math, System.IOUtils, Winapi.ShellAPI, Vcl.FileCtrl,
  Vcl.Dialogs, Vcl.Clipbrd,
  ToolsAPI, BarutAliWP.Config, BarutAliWP.Icons, BarutAliWP.Recent, BarutAliWP.Lang;

const
  CMD_EDIT_CONFIG = 'barutali:edit-config';
  CMD_ADD_PROJECT = 'barutali:add-project';
  CMD_CLEAR_RECENT = 'barutali:clear-recent';
  SEP = '   ·   ';
  FIRST_FETCH_DELAY_MS = 20000;
  IDE_TEXT_EXTS: array[0..17] of string = ('.pas', '.dfm', '.fmx', '.dpr', '.dpk',
    '.dproj', '.groupproj', '.inc', '.txt', '.md', '.json', '.xml', '.sql', '.ini',
    '.rc', '.cpp', '.h', '.bat');

type
  TControlListAccess = class(TControlList);

procedure ShowError(const AMsg: string);
begin
  MessageDlg(AMsg, mtWarning, [mbOK], 0);
end;

procedure ShellOpen(const ATarget: string; const AParams: string = '');
begin
  if ShellExecute(0, 'open', PChar(ATarget), PChar(AParams), nil, SW_SHOWNORMAL) <= 32 then
    ShowError(Tx('Açılamadı:') + sLineBreak + ATarget);
end;

procedure OpenInIDE(const AFileName: string);
var
  AS_: IOTAActionServices;
begin
  if Supports(BorlandIDEServices, IOTAActionServices, AS_) then
    AS_.OpenFile(AFileName)
  else
    ShellOpen(AFileName);
end;

procedure ShowInExplorer(const APath: string);
begin
  if FileExists(APath) then
    ShellOpen('explorer.exe', '/select,"' + APath + '"')
  else if System.SysUtils.DirectoryExists(APath) then
    ShellOpen(APath)
  else
    ShowError(Tx('Bulunamadı:') + sLineBreak + APath);
end;

function IsIDEFile(const AFile: string): Boolean;
var
  Ext, E: string;
begin
  Ext := LowerCase(ExtractFileExt(AFile));
  for E in IDE_TEXT_EXTS do
    if Ext = E then
      Exit(True);
  Result := False;
end;

{ Döngü içinde anonim metod yakalaması her turda aynı değişkeni paylaşır;
  değeri parametreyle yakalamak için bu üreticiler kullanılır. }
function CopyTextAction(const AText: string): TProc;
begin
  Result :=
    procedure
    begin
      Clipboard.AsText := AText;
    end;
end;

function OpenFileAction(const AFile: string): TProc;
begin
  Result :=
    procedure
    begin
      if FileExists(AFile) then
        OpenInIDE(AFile)
      else
        ShowInExplorer(ExtractFileDir(AFile));
    end;
end;

function ExplorerAction(const APath: string): TProc;
begin
  Result :=
    procedure
    begin
      ShowInExplorer(APath);
    end;
end;

{ Tek alanlı giriş; iptal ya da boş değer False döner. }
function AskText(const ACaption, APrompt: string; var AValue: string): Boolean;
begin
  Result := InputQuery(ACaption, APrompt, AValue) and (Trim(AValue) <> '');
  AValue := Trim(AValue);
end;

function Confirm(const AMsg: string): Boolean;
begin
  Result := MessageDlg(AMsg, mtConfirmation, [mbYes, mbNo], 0, mbNo) = mrYes;
end;

function PickFile(const ATitle, AFilter: string; out AFile: string;
  const AInitialDir: string = ''): Boolean;
var
  D: TOpenDialog;
begin
  D := TOpenDialog.Create(nil);
  try
    D.Title := ATitle;
    D.Filter := AFilter;
    D.InitialDir := AInitialDir;
    D.Options := D.Options + [ofFileMustExist, ofPathMustExist];
    Result := D.Execute;
    if Result then
      AFile := D.FileName;
  finally
    D.Free;
  end;
end;

function PickFolder(const ATitle: string; out AFolder: string): Boolean;
var
  D: TFileOpenDialog;
begin
  D := TFileOpenDialog.Create(nil);
  try
    D.Title := ATitle;
    D.Options := D.Options + [fdoPickFolders, fdoPathMustExist];
    Result := D.Execute;
    if Result then
      AFolder := D.FileName;
  finally
    D.Free;
  end;
end;

{ Menü başlıklarında & kısayol işareti olmasın. }
function MenuText(const S: string): string;
begin
  Result := S.Replace('&', '&&');
end;

{ ---------------------------------------------------------------- TWPItem }

constructor TWPItem.Create(const ATitle, ADescription, ATarget: string; AImageIndex: Integer);
begin
  inherited Create;
  FTitle := ATitle;
  FDescription := ADescription;
  FTarget := ATarget;
  FImageIndex := AImageIndex;
  FAdditionalImageIndex := -1;
  FConfigIndex := -1;
  FEnabled := True;
end;

function TWPItem.GetTitle: string;
begin
  Result := FTitle;
end;

procedure TWPItem.SetTitle(const Value: string);
begin
  FTitle := Value;
end;

function TWPItem.GetDescription: string;
begin
  if FRich or (FStatus = '') then
    Result := FDescription
  else if FDescription = '' then
    Result := FStatus
  else
    Result := FStatus + SEP + FDescription;
end;

procedure TWPItem.SetDescription(const Value: string);
begin
  FDescription := Value;
end;

function TWPItem.GetImageIndex: Integer;
begin
  Result := FImageIndex;
end;

procedure TWPItem.SetImageIndex(const Value: Integer);
begin
  FImageIndex := Value;
end;

function TWPItem.GetAdditionalImageIndex: Integer;
begin
  Result := FAdditionalImageIndex;
end;

procedure TWPItem.SetAdditionalImageIndex(const Value: Integer);
begin
  FAdditionalImageIndex := Value;
end;

function TWPItem.GetEnabled: Boolean;
begin
  Result := FEnabled;
end;

procedure TWPItem.SetEnabled(const Value: Boolean);
begin
  FEnabled := Value;
end;

function IsLocalPath(const S: string): Boolean;
begin
  Result := ((Length(S) > 2) and (S[2] = ':')) or S.StartsWith('\\');
end;

{ Sığmazsa yolun ortası kısaltılır; düz metin görünümünde durum metni her
  zaman tam görünür. }
function TWPItem.GetAdjustedDescription(ACanvas: TCanvas; ARect: TRect): string;
var
  Prefix: string;
  Avail: Integer;
begin
  Result := GetDescription;
  if (ACanvas = nil) or (ARect.Width <= 0) or (ACanvas.TextWidth(Result) <= ARect.Width) then
    Exit;
  if FRich then
  begin
    if IsLocalPath(FDescription) then
      Result := MinimizeName(FDescription, ACanvas, ARect.Width);
    Exit;
  end;
  if FStatus <> '' then
    Prefix := FStatus + SEP
  else
    Prefix := '';
  Avail := ARect.Width - ACanvas.TextWidth(Prefix);
  if (FDescription = '') or (Avail < ACanvas.TextWidth('...') * 3) then
    Exit;
  if IsLocalPath(FDescription) then
    Result := Prefix + MinimizeName(FDescription, ACanvas, Avail);
end;

{ --------------------------------------------------------------- TWPModel }

constructor TWPModel.Create;
begin
  inherited Create;
  FData := TInterfaceList.Create;
  FAll := TInterfaceList.Create;
  FImages := TImageCollection.Create(nil);
end;

destructor TWPModel.Destroy;
begin
  FOnChanged := nil;
  FOnLoadingFinished := nil;
  FData := nil;
  FAll := nil;
  FNoMatchItem := nil;
  FImages.Free;
  inherited;
end;

function TWPModel.AddItem(const ATitle, ADescription, ATarget: string;
  AImageIndex: Integer): TWPItem;
begin
  Result := TWPItem.Create(ATitle, ADescription, ATarget, AImageIndex);
  Result.Rich := FRichItems;
  FAll.Add(INTAWelcomePageModelItemData(Result));
end;

procedure TWPModel.SetRichItems(const Value: Boolean);
var
  I: Integer;
begin
  FRichItems := Value;
  for I := 0 to AllCount - 1 do
    if AllItem(I) <> nil then
      AllItem(I).Rich := Value;
  if (FNoMatchItem <> nil) and ((FNoMatchItem as TObject) is TWPItem) then
    TWPItem(FNoMatchItem as TObject).Rich := Value;
end;

function TWPModel.ItemMatches(AItem: TWPItem; const ALowerText: string): Boolean;
begin
  Result := AnsiLowerCase(AItem.GetTitle).Contains(ALowerText) or
    AnsiLowerCase(AItem.FDescription).Contains(ALowerText);
end;

function TWPModel.CreateNoMatchItem: TWPItem;
begin
  Result := nil;
end;

{ Görünen listeyi (FData) yeniden kurar. FData'nın kendisi korunur: IDE
  GetData ile aldığı referansı tutabilir. Arama metni boşluklarla
  kelimelere bölünür; öğe her kelimeyi (sırası fark etmeksizin) içermelidir.
  Sabit satırlar (AlwaysVisible) her zaman sonda görünür. }
procedure TWPModel.ApplyFilter;
var
  Words: TArray<string>;
  W: string;
  I, Matched: Integer;
  It, NoMatch: TWPItem;
  Ok: Boolean;
begin
  Words := AnsiLowerCase(Trim(FFilter)).Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
  FData.Clear;
  Matched := 0;
  for I := 0 to AllCount - 1 do
  begin
    It := AllItem(I);
    if (It = nil) or It.AlwaysVisible then
      Continue;
    Ok := True;
    for W in Words do
      if not ItemMatches(It, W) then
      begin
        Ok := False;
        Break;
      end;
    if Ok then
    begin
      FData.Add(FAll[I]);
      Inc(Matched);
    end;
  end;
  if (Length(Words) > 0) and (Matched = 0) then
  begin
    if FNoMatchItem = nil then
    begin
      NoMatch := CreateNoMatchItem;
      if NoMatch <> nil then
      begin
        NoMatch.Rich := FRichItems;
        FNoMatchItem := INTAWelcomePageModelItemData(NoMatch);
      end;
    end;
    if FNoMatchItem <> nil then
    begin
      // Açıklamada aranan metin görünsün (her aramada güncellenir).
      TWPItem(FNoMatchItem as TObject).SetDescription(Format(
        Tx('"%s" ile eşleşen proje yok · aramayı temizlemek için Esc'), [Trim(FFilter)]));
      FData.Add(FNoMatchItem);
    end;
  end;
  for I := 0 to AllCount - 1 do
  begin
    It := AllItem(I);
    if (It <> nil) and It.AlwaysVisible then
      FData.Add(FAll[I]);
  end;
end;

procedure TWPModel.SetFilter(const AText: string);
begin
  if AText = FFilter then
    Exit;
  FFilter := AText;
  if not FLoaded then
    Exit; // LoadData süzgeci uygular
  ApplyFilter;
  // IDE listesi satır sayısını yükleme bittiğinde okur.
  if Assigned(FOnLoadingFinished) then
    FOnLoadingFinished();
  DoChanged;
end;

procedure TWPModel.AfterLoad;
begin
end;

procedure TWPModel.DoChanged;
begin
  if Assigned(FOnChanged) then
    FOnChanged();
end;

function TWPModel.Count: Integer;
begin
  Result := FData.Count;
end;

function TWPModel.ItemAt(const AList: IInterfaceList; AIndex: Integer): TWPItem;
var
  Intf: INTAWelcomePageModelItemData;
begin
  Result := nil;
  if (AIndex >= 0) and (AIndex < AList.Count) and
     Supports(AList[AIndex], INTAWelcomePageModelItemData, Intf) and
     ((Intf as TObject) is TWPItem) then
    Result := TWPItem(Intf as TObject);
end;

function TWPModel.Item(AIndex: Integer): TWPItem;
begin
  Result := ItemAt(FData, AIndex);
end;

function TWPModel.AllCount: Integer;
begin
  Result := FAll.Count;
end;

function TWPModel.AllItem(AIndex: Integer): TWPItem;
begin
  Result := ItemAt(FAll, AIndex);
end;

function TWPModel.GetData: IInterfaceList;
begin
  Result := FData;
end;

function TWPModel.GetStatusMessage: string;
begin
  Result := FStatusMessage;
end;

function TWPModel.GetImageCollection: TImageCollection;
begin
  Result := FImages;
end;

function TWPModel.GetIsDataLoaded: Boolean;
begin
  Result := FLoaded;
end;

procedure TWPModel.LoadData;
begin
  if FLoaded then
  begin
    if Assigned(FOnLoadingFinished) then
      FOnLoadingFinished();
    Exit;
  end;
  FStatusMessage := '';
  try
    Populate;
  except
    on E: Exception do
      FStatusMessage := E.Message;
  end;
  ApplyFilter;
  FLoaded := True;
  if Assigned(FOnLoadingFinished) then
    FOnLoadingFinished();
  AfterLoad;
end;

procedure TWPModel.RefreshData;
begin
  StopLoading;
  FLoaded := False;
  FData.Clear;
  FAll.Clear;
  FNoMatchItem := nil; // resim indeksi temizlenen koleksiyona aitti
  FImages.Images.Clear;
  LoadData;
  DoChanged;
end;

procedure TWPModel.StopLoading;
begin
end;

procedure TWPModel.Shutdown;
begin
  FOnChanged := nil;
  StopLoading;
end;

procedure TWPModel.SetOnLoadingFinished(const AProc: TProc);
begin
  FOnLoadingFinished := AProc;
end;

{ -------------------------------------------------------------- TWPPlugin }

constructor TWPPlugin.Create(const AID, AName: string; AModel: TWPModel;
  AViewMode: TWelcomePageViewMode; AIconStockId: Integer);
begin
  inherited Create;
  FID := AID;
  FNameKey := AName;
  FModel := AModel;
  FModelIntf := AModel;
  FViewMode := AViewMode;
  FIconIndex := -1;
  FIconStockId := AIconStockId;
end;

destructor TWPPlugin.Destroy;
begin
  Shutdown;
  inherited;
end;

{ Paket kaldırılırken: arka plan işini durdur, bağlantıları kes. }
procedure TWPPlugin.Shutdown;
begin
  UnhookList;
  if FModel <> nil then
    FModel.Shutdown;
  FreeAndNil(FPopup);
  FMenuActions := nil;
  // Başlık ikonları welcome page'e verildi; sahipliği belirsiz olduğundan
  // (çifte serbest bırakma riski) burada free edilmiyor — küçük, tek seferlik.
  FIcon := nil;
end;

procedure TWPPlugin.ModelChanged;
var
  LV: INTAWelcomePageDataPluginListView;
begin
  if GShuttingDown or GWelcomePageDestroyed or (FView = nil) then
    Exit;
  if Supports(FView, INTAWelcomePageDataPluginListView, LV) then
    LV.Invalidate
  else
    FView.Invalidate;
end;

procedure TWPPlugin.Refresh;
begin
  UpdateCaption;
  if FModel <> nil then
    FModel.RefreshData;
end;

{ Başlık IDE'nin çerçevesinde çizilir ve adı yalnızca oluşturulurken alır.
  Dil değişince, eski adı taşıyan etiketi (liste satırları hariç) bulup
  yeni adı yazarız; bulunamazsa ad, Welcome Page yeniden açılınca güncellenir. }
procedure TWPPlugin.UpdateCaption;
var
  NewName: string;

  function Walk(AControl: TControl): Boolean;
  var
    I: Integer;
  begin
    Result := False;
    if AControl = FList then
      Exit; // satır başlıkları (lblTitle) panel adı değil
    if (AControl is TCustomLabel) and (TLabel(AControl).Caption = FShownName) then
    begin
      TLabel(AControl).Caption := NewName;
      Exit(True);
    end;
    if AControl is TWinControl then
      for I := 0 to TWinControl(AControl).ControlCount - 1 do
        if Walk(TWinControl(AControl).Controls[I]) then
          Exit(True);
  end;

begin
  if FSearch <> nil then
    FSearch.TextHint := SearchHint; // dil değişmiş olabilir
  NewName := GetPluginName;
  if (NewName = FShownName) or (FView = nil) or GWelcomePageDestroyed then
    Exit;
  try
    // Başlık çerçevesi bizim frame'imizin üstünde (Parent zincirinde) olabilir.
    if ((FView.Parent <> nil) and Walk(FView.Parent)) or Walk(FView) then
      FShownName := NewName;
  except
    // başlık bulunamaması/değişmemesi işlevi etkilemez
  end;
end;

{ Dil seçimi: ayarı yazar, dili hemen uygular, panelleri yeniler. }
function LanguageAction(const ACode: string): TProc;
begin
  Result :=
    procedure
    var
      Err: string;
    begin
      Err := SetLanguageSetting(ACode);
      if Err <> '' then
      begin
        ShowError(Tx('Ayar dosyası güncellenemedi:') + sLineBreak + Err);
        Exit;
      end;
      ApplyLanguage(ACode);
      if Assigned(GRefreshAll) then
        GRefreshAll();
    end;
end;

procedure TWPPlugin.AddLanguageMenu;
var
  Parent: TMenuItem;
  Current, Caption: string;
  L: TWPLang;

  procedure AddChoice(const ACaption, ACode: string);
  var
    MI: TMenuItem;
  begin
    MI := TMenuItem.Create(FPopup);
    MI.Caption := MenuText(ACaption);
    MI.RadioItem := True;
    MI.GroupIndex := 1;
    MI.Checked := Current = ACode;
    MI.Tag := Length(FMenuActions);
    MI.OnClick := MenuClick;
    FMenuActions := FMenuActions + [LanguageAction(ACode)];
    Parent.Add(MI);
  end;

begin
  if FPopup = nil then
    MenuBegin;
  Current := ConfiguredLanguage;
  if (Current <> LANG_AUTO) and (Length(Current) > 2) then
    Current := Copy(Current, 1, 2); // "pt-BR" -> "pt"
  // İngilizce dışında "Language" de yazılır: yanlış/anlaşılmayan bir dil
  // seçildiyse de menü bulunabilsin.
  Caption := Tx('Dil');
  if ActiveLang <> wlEN then
    Caption := Caption + ' / Language';
  MenuSeparator;
  Parent := TMenuItem.Create(FPopup);
  Parent.Caption := Caption;
  FPopup.Items.Add(Parent);
  AddChoice(Tx('Otomatik (Windows dili)'), LANG_AUTO);
  Parent.NewBottomLine;
  for L := Low(TWPLang) to High(TWPLang) do
    AddChoice(LANG_NAMES[L], LANG_CODES[L]);
end;

procedure TWPPlugin.ShowLanguageOnlyMenu(const AScreenPos: TPoint);
begin
  MenuBegin;
  AddLanguageMenu;
  MenuShow(AScreenPos);
end;

function TWPPlugin.GetPluginID: string;
begin
  Result := FID;
end;

function TWPPlugin.GetPluginName: string;
begin
  Result := Tx(FNameKey);
end;

function TWPPlugin.GetPluginVisible: Boolean;
begin
  Result := True;
end;

function TWPPlugin.GetView: TFrame;
begin
  Result := FView;
end;

{ Delphi 13'te CreateListViewFrame doğrudan TWPPluginListView döndürür.
  DİKKAT: Bu sınıf yalnızca son arayüzü (INTAWelcomePageDataPluginListView)
  kayıtlı tutar; ...280/...370 ata GUID'leriyle Supports başarısız olur.
  Sürüm değişirse diye ClientFrame ve alt kontroller de taranır. }
function FindListViewComponent(AFrame: TFrame): TComponent;

  function Search(AComp: TComponent; ADepth: Integer): TComponent;
  var
    I: Integer;
  begin
    Result := nil;
    if (AComp = nil) or (ADepth > 6) then
      Exit;
    if Supports(AComp, INTAWelcomePageDataPluginListView) then
      Exit(AComp);
    if AComp is TWinControl then
      for I := 0 to TWinControl(AComp).ControlCount - 1 do
      begin
        Result := Search(TWinControl(AComp).Controls[I], ADepth + 1);
        if Result <> nil then
          Exit;
      end;
  end;

var
  CF: INTAWelcomePageCaptionFrame;
begin
  Result := nil;
  if AFrame = nil then
    Exit;
  if Supports(AFrame, INTAWelcomePageDataPluginListView) then
    Exit(AFrame);
  if Supports(AFrame, INTAWelcomePageCaptionFrame, CF) and (CF.ClientFrame <> nil) and
     Supports(CF.ClientFrame, INTAWelcomePageDataPluginListView) then
    Exit(CF.ClientFrame);
  Result := Search(AFrame, 0);
end;

{ Liste bulunamazsa çerçevenin kontrol ağacını ayar klasöründeki debug.log'a yazar. }
procedure DumpControlTree(AFrame: TFrame; const APluginID: string);
var
  SL: TStringList;

  procedure Walk(AControl: TControl; const AIndent: string);
  var
    I: Integer;
    Intfs: string;
  begin
    Intfs := '';
    if Supports(AControl, INTAWelcomePageCaptionFrame) then
      Intfs := Intfs + ' [CaptionFrame]';
    if Supports(AControl, INTAWelcomePageDataPluginListView) then
      Intfs := Intfs + ' [ListView]';
    SL.Add(AIndent + AControl.ClassName + ' ' + AControl.Name + Intfs);
    if AControl is TWinControl then
      for I := 0 to TWinControl(AControl).ControlCount - 1 do
        Walk(TWinControl(AControl).Controls[I], AIndent + '  ');
  end;

var
  FN: string;
begin
  try
    SL := TStringList.Create;
    try
      FN := ExtractFilePath(ConfigFileName) + 'debug.log';
      // 256 KB'ı aşan eski kayıt atılır; dosya sınırsız büyümesin.
      if FileExists(FN) and (TFile.GetSize(FN) < 256 * 1024) then
        SL.LoadFromFile(FN, TEncoding.UTF8);
      SL.Add(Format('--- %s  %s: liste görünümü bulunamadı', [DateTimeToStr(Now), APluginID]));
      if AFrame <> nil then
        Walk(AFrame, '')
      else
        SL.Add('(frame nil)');
      SL.SaveToFile(FN, TEncoding.UTF8);
    finally
      SL.Free;
    end;
  except
    // teşhis kaydı asla IDE'yi bozmasın
  end;
end;

function FindChild(AParent: TControl; const AName: string; AClass: TClass): TControl;
var
  I: Integer;
begin
  Result := nil;
  if AParent = nil then
    Exit;
  if ((AName = '') or SameText(AParent.Name, AName)) and
     ((AClass = nil) or AParent.InheritsFrom(AClass)) then
    Exit(AParent);
  if AParent is TWinControl then
    for I := 0 to TWinControl(AParent).ControlCount - 1 do
    begin
      Result := FindChild(TWinControl(AParent).Controls[I], AName, AClass);
      if Result <> nil then
        Exit;
    end;
end;

function TWPPlugin.CreateView: TFrame;
var
  LV: INTAWelcomePageDataPluginListView;
  ListComp: TComponent;
begin
  if FView = nil then
  begin
    // Welcome page kapatılıp yeniden açıldıysa servis yine canlıdır; bayrak
    // kalırsa ModelChanged hiç çizim yaptırmaz ve kancalar geri verilmez.
    GWelcomePageDestroyed := False;
    // Son açılan liste oturum boyunca değişir; her görünümde registry'den tazele.
    if (FModel is TRecentModel) and FModel.GetIsDataLoaded then
      FModel.RefreshData;
    FShownName := GetPluginName;
    FView := WelcomePagePluginService.CreateListViewFrame(FID, FShownName, FViewMode, FModelIntf);
    ListComp := FindListViewComponent(FView);
    if Supports(ListComp, INTAWelcomePageDataPluginListView, LV) then
    begin
      LV.SetOnItemDblClick(ItemDblClick);
      LV.SetOnItemAdditionalClick(ItemAdditionalClick);
      HookList(ListComp);
      if FList <> nil then
        LV.ItemHeight := RichItemHeight
      else
        LV.ItemHeight := TWelcomePageMetrics.ListView.MediumItemHeight;
    end
    else
      DumpControlTree(FView, FID);
    if HasSearch then
      CreateSearchBox;
    FModel.OnChanged := ModelChanged;
    if not FModel.GetIsDataLoaded then
      FModel.LoadData;
  end;
  Result := FView;
end;

function TWPPlugin.HasSearch: Boolean;
begin
  Result := False;
end;

function TWPPlugin.SearchHint: string;
begin
  Result := '';
end;

procedure TWPPlugin.CreateSearchBox;
var
  Theming: IOTAIDEThemingServices;
begin
  if FView = nil then
    Exit;
  try
    FSearch := TSearchBox.Create(FView);
    FSearch.Name := '';
    FSearch.Parent := FView;
    FSearch.Align := alTop;
    FSearch.Top := 0; // varsa diğer üst hizalı kontrollerin üstünde
    FSearch.AlignWithMargins := True;
    FSearch.Margins.SetBounds(FView.ScaleValue(12), FView.ScaleValue(6),
      FView.ScaleValue(12), FView.ScaleValue(4));
    FSearch.TextHint := SearchHint;
    FSearch.Text := FModel.Filter; // görünüm yeniden açıldıysa arama korunur
    FSearch.OnChange := SearchChanged;
    FSearch.OnInvokeSearch := SearchChanged;
    FSearch.OnKeyDown := SearchKeyDown;
    if Supports(BorlandIDEServices, IOTAIDEThemingServices, Theming) and
       Theming.IDEThemingEnabled then
      Theming.ApplyTheme(FSearch);
  except
    // arama kutusu kurulamazsa panel aramasız çalışır
    FreeAndNil(FSearch);
  end;
end;

procedure TWPPlugin.SearchChanged(Sender: TObject);
begin
  if (FSearch <> nil) and (FModel <> nil) and not GShuttingDown then
    FModel.SetFilter(FSearch.Text);
end;

{ Esc aramayı temizler; aşağı ok listeye geçer. }
procedure TWPPlugin.SearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if FSearch = nil then
    Exit;
  case Key of
    VK_ESCAPE:
      if FSearch.Text <> '' then
      begin
        FSearch.Text := ''; // OnChange süzgeci kaldırır
        Key := 0;
      end;
    VK_DOWN:
      if (FList <> nil) and FList.CanFocus then
      begin
        FList.SetFocus;
        Key := 0;
      end;
  end;
end;

procedure TWPPlugin.DestroyView;
begin
  FSearch := nil; // frame'in sahipliğinde; onunla birlikte serbest kalır
  UnhookList;
  if FModel <> nil then
    FModel.OnChanged := nil;
  FreeAndNil(FView);
end;

{ IDE'nin liste kontrolüne (TControlList) çizim ve fare kancası takar. }
procedure TWPPlugin.HookList(AListView: TComponent);
begin
  FList := nil;
  if AListView is TControl then
    FList := TControlList(FindChild(TControl(AListView), '', TControlList));
  FModel.RichItems := FList <> nil;
  if FList = nil then
    Exit;
  FTitleLabel := FindChild(FList, 'lblTitle', TLabel);
  FDescLabel := FindChild(FList, 'lblDescription', TLabel);
  FButton := FindChild(FList, 'clbtnAdditional', nil);
  if FDescLabel is TLabel then
    TLabel(FDescLabel).WordWrap := False;
  FOldBefore := FList.OnBeforeDrawItem;
  FOldAfter := FList.OnAfterDrawItem;
  FOldMouseMove := FList.OnMouseMove;
  FOldMouseUp := FList.OnMouseUp;
  FOldCursor := FList.Cursor;
  FList.OnBeforeDrawItem := ListBeforeDrawItem;
  FList.OnAfterDrawItem := ListAfterDrawItem;
  FList.OnMouseMove := ListMouseMove;
  FList.OnMouseUp := ListMouseUp;
end;

{ Liste yaşıyorsa olayları geri verir; her durumda referansları bırakır. }
procedure TWPPlugin.UnhookList;
begin
  if (FList <> nil) and (FView <> nil) and not GWelcomePageDestroyed then
  begin
    FList.OnBeforeDrawItem := FOldBefore;
    FList.OnAfterDrawItem := FOldAfter;
    FList.OnMouseMove := FOldMouseMove;
    FList.OnMouseUp := FOldMouseUp;
  end;
  FList := nil;
  FTitleLabel := nil;
  FDescLabel := nil;
  FButton := nil;
end;

function TWPPlugin.RichItemHeight: Integer;
begin
  Result := 70;
end;

{ IDE kendi yerleşimini yaptıktan sonra başlık ve açıklamayı üste toplarız;
  altta etiket satırı için yer açılır. }
procedure TWPPlugin.ListBeforeDrawItem(AIndex: Integer; ACanvas: TCanvas;
  ARect: TRect; AState: TOwnerDrawState);
begin
  if Assigned(FOldBefore) then
    FOldBefore(AIndex, ACanvas, ARect, AState);
  if (FTitleLabel = nil) or (FDescLabel = nil) or (FList = nil) then
    Exit;
  FTitleLabel.Top := FList.ScaleValue(10);
  FDescLabel.Top := FTitleLabel.Top + FTitleLabel.Height + FList.ScaleValue(1);
end;

procedure TWPPlugin.ListAfterDrawItem(AIndex: Integer; ACanvas: TCanvas;
  ARect: TRect; AState: TOwnerDrawState);
var
  It: TWPItem;
  X, Y, Right, BadgeH: Integer;
  Scale: Single;
begin
  if Assigned(FOldAfter) then
    FOldAfter(AIndex, ACanvas, ARect, AState);
  if GShuttingDown or (FList = nil) then
    Exit;
  It := FModel.Item(AIndex);
  if It = nil then
    Exit;
  Scale := FList.CurrentPPI / 96;
  if FDescLabel <> nil then
    X := FDescLabel.Left
  else
    X := ARect.Left + FList.ScaleValue(64);
  if (FButton <> nil) and FButton.Visible and (FButton.Left > X) and (FViewMode <> vmListShort) then
    Right := FButton.Left - FList.ScaleValue(8)
  else
    Right := ARect.Right - FList.ScaleValue(12);
  BadgeH := GitBadgeHeight(ACanvas, Scale);
  if FDescLabel <> nil then
    Y := FDescLabel.Top + FDescLabel.Height + FList.ScaleValue(6)
  else
    Y := FList.ScaleValue(44);
  Y := Min(Y, ARect.Bottom - BadgeH - FList.ScaleValue(6));
  try
    DrawItemBadges(It, ACanvas, X, Y, Right, Scale);
  except
    // çizim hatası listeyi bozmasın
  end;
end;

procedure TWPPlugin.DrawItemBadges(AItem: TWPItem; ACanvas: TCanvas; AX, AY,
  ARight: Integer; AScale: Single);
begin
  AItem.Hits := nil;
  DrawBadges(ACanvas, AX, AY, ARight, AScale, AItem.Badges);
end;

{ Liste koordinatındaki noktanın hangi satırın hangi etiketine düştüğü. }
function TWPPlugin.HitAt(X, Y: Integer; out AIndex: Integer; out ATag: TBadgeTag): Boolean;
var
  R: TRect;
  P: TPoint;
  It: TWPItem;
  Hit: TBadgeHit;
  Slop: Integer;
begin
  Result := False;
  ATag := btNone;
  AIndex := -1;
  if FList = nil then
    Exit;
  AIndex := TControlListAccess(FList).ItemAtPos(X, Y, R);
  if AIndex < 0 then
    Exit;
  It := FModel.Item(AIndex);
  if (It = nil) or (Length(It.Hits) = 0) then
    Exit;
  P := Point(X - R.Left - FList.ItemMargins.Left, Y - R.Top - FList.ItemMargins.Top);
  Slop := FList.ScaleValue(2);
  for Hit in It.Hits do
    if Rect(Hit.Rect.Left - Slop, Hit.Rect.Top - Slop, Hit.Rect.Right + Slop,
         Hit.Rect.Bottom + Slop).Contains(P) then
    begin
      ATag := Hit.Tag;
      Exit(True);
    end;
end;

procedure TWPPlugin.ListMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  Idx: Integer;
  Tag: TBadgeTag;
begin
  if Assigned(FOldMouseMove) then
    FOldMouseMove(Sender, Shift, X, Y);
  if FList = nil then
    Exit;
  if HitAt(X, Y, Idx, Tag) then
    FList.Cursor := crHandPoint
  else
    FList.Cursor := FOldCursor;
end;

procedure TWPPlugin.ListMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  Idx: Integer;
  Tag: TBadgeTag;
  It: TWPItem;
begin
  if Assigned(FOldMouseUp) then
    FOldMouseUp(Sender, Button, Shift, X, Y);
  if FList = nil then
    Exit;
  if Button = mbRight then
  begin
    var R: TRect;
    Idx := TControlListAccess(FList).ItemAtPos(X, Y, R);
    It := FModel.Item(Idx);
    if It <> nil then
      ItemContextMenu(It, FList.ClientToScreen(Point(X, Y)))
    else
      ShowLanguageOnlyMenu(FList.ClientToScreen(Point(X, Y))); // boş alan
    Exit;
  end;
  if (Button <> mbLeft) or not HitAt(X, Y, Idx, Tag) then
    Exit;
  It := FModel.Item(Idx);
  if It <> nil then
    BadgeClicked(It, Tag, FList.ClientToScreen(Point(X, Y)));
end;

procedure TWPPlugin.BadgeClicked(AItem: TWPItem; ATag: TBadgeTag; const AScreenPos: TPoint);
begin
end;

procedure TWPPlugin.ItemContextMenu(AItem: TWPItem; const AScreenPos: TPoint);
begin
  ShowLanguageOnlyMenu(AScreenPos);
end;

function TWPPlugin.IsFirstConfigItem(AItem: TWPItem): Boolean;
var
  I: Integer;
begin
  for I := 0 to FModel.AllCount - 1 do
    if (FModel.AllItem(I) <> nil) and (FModel.AllItem(I).ConfigIndex >= 0) then
      Exit(FModel.AllItem(I) = AItem);
  Result := True;
end;

function TWPPlugin.IsLastConfigItem(AItem: TWPItem): Boolean;
var
  I: Integer;
begin
  for I := FModel.AllCount - 1 downto 0 do
    if (FModel.AllItem(I) <> nil) and (FModel.AllItem(I).ConfigIndex >= 0) then
      Exit(FModel.AllItem(I) = AItem);
  Result := True;
end;

procedure TWPPlugin.ConfigChanged(const AError: string);
begin
  // Hata olsa da listeyi tazeleriz: dosya dışarıdan değiştiyse panel güncel
  // kayıtları gösterir ve kullanıcı işlemi yeniden deneyebilir.
  if AError <> '' then
    ShowError(Tx('Ayar dosyası güncellenemedi:') + sLineBreak + AError);
  if Assigned(GRefreshAll) then
    GRefreshAll()
  else
    Refresh;
end;

procedure TWPPlugin.MenuBegin;
begin
  if FPopup = nil then
    FPopup := TPopupMenu.Create(nil);
  FPopup.Items.Clear;
  FMenuActions := nil;
end;

procedure TWPPlugin.MenuAdd(const ACaption: string; const AAction: TProc;
  AEnabled, ADefault: Boolean);
var
  MI: TMenuItem;
begin
  MI := TMenuItem.Create(FPopup);
  MI.Caption := ACaption;
  MI.Enabled := AEnabled and Assigned(AAction);
  MI.Default := ADefault;
  MI.Tag := Length(FMenuActions);
  MI.OnClick := MenuClick;
  FMenuActions := FMenuActions + [AAction];
  FPopup.Items.Add(MI);
end;

procedure TWPPlugin.MenuSeparator;
begin
  if (FPopup <> nil) and (FPopup.Items.Count > 0) then
    FPopup.Items.NewBottomLine;
end;

procedure TWPPlugin.MenuShow(const AScreenPos: TPoint);
var
  Theming: IOTAIDEThemingServices;
begin
  if (FPopup = nil) or (FPopup.Items.Count = 0) then
    Exit;
  try
    if Supports(BorlandIDEServices, IOTAIDEThemingServices, Theming) and
       Theming.IDEThemingEnabled then
      Theming.ApplyTheme(FPopup);
  except
  end;
  FPopup.Popup(AScreenPos.X, AScreenPos.Y);
end;

procedure TWPPlugin.MenuClick(Sender: TObject);
var
  Idx: Integer;
  Action: TProc;
begin
  Idx := TMenuItem(Sender).Tag;
  if (Idx < 0) or (Idx > High(FMenuActions)) then
    Exit;
  Action := FMenuActions[Idx];
  if Assigned(Action) then
    // Menü kapanıp olaydan çıktıktan sonra çalıştır.
    TThread.ForceQueue(nil,
      procedure
      begin
        if not GShuttingDown then
          Action();
      end);
end;

function TWPPlugin.GetIcon: TGraphicArray;
var
  G: TGraphic;
begin
  if FIcon = nil then
  begin
    G := StockIconGraphic(FIconStockId);
    if G <> nil then
      FIcon := [G];
  end;
  Result := FIcon;
end;

function TWPPlugin.GetIconIndex: Integer;
begin
  Result := FIconIndex;
end;

procedure TWPPlugin.SetIconIndex(const Value: Integer);
begin
  FIconIndex := Value;
end;

procedure TWPPlugin.BeforeWelcomePageDestroy;
begin
  FSearch := nil; // frame'i (ve kutuyu) welcome page yok ediyor
  GWelcomePageDestroyed := True;
  if FModel <> nil then
    FModel.OnChanged := nil;
  UnhookList;
  FView := nil; // frame'i welcome page yok ediyor
end;

procedure TWPPlugin.BeforePluginClose(const PluginID: string);
begin
end;

procedure TWPPlugin.BeforePluginDestroy(const PluginID: string);
begin
  if SameText(PluginID, FID) and (FModel <> nil) then
    FModel.OnChanged := nil;
end;

procedure TWPPlugin.ViewShow(Sender: TWinControl);
begin
end;

procedure TWPPlugin.ViewHide;
begin
end;

procedure TWPPlugin.ViewResize(AColumnSpan, ARowSpan: Integer);
begin
end;

procedure TWPPlugin.ItemDblClick(Sender: TObject; ItemIndex: Integer);
var
  It: TWPItem;
begin
  It := FModel.Item(ItemIndex);
  if It <> nil then
    ExecuteItem(It);
end;

procedure TWPPlugin.ItemAdditionalClick(Sender: TObject; ItemIndex: Integer);
begin
  ItemDblClick(Sender, ItemIndex);
end;

{ ---------------------------------------------------------- TProjectsModel }

constructor TProjectsModel.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FJobs := TList<TGitJob>.Create;
  FWatch := True;
end;

destructor TProjectsModel.Destroy;
begin
  Shutdown;
  FJobs.Free;
  FLock.Free;
  inherited;
end;

procedure TProjectsModel.Populate;
var
  Cfg: TWPConfig;
  P: TWPProject;
  It: TWPItem;
  Img: Integer;
  Root, Desc: string;
begin
  Cfg := LoadConfig;
  FFetchMinutes := Cfg.AutoFetchMinutes;
  FWatch := Cfg.WatchRepos;
  FFolderImage := AddStockIcon(Images, SIID_FOLDER);
  if Cfg.Error <> '' then
  begin
    AddItem(Tx('Ayar dosyası okunamadı'), Cfg.Error, CMD_EDIT_CONFIG,
      AddStockIcon(Images, SIID_WARNING)).AlwaysVisible := True;
    Exit;
  end;
  for P in Cfg.Projects do
  begin
    Img := AddProjectIcon(Images, P.Path, P.Icon);
    if Img < 0 then
      Img := AddFileIcon(Images, P.Path);
    It := AddItem(P.Name, P.Path, P.Path, Img);
    It.ConfigIndex := P.ConfigIndex;
    It.HasCustomIcon := P.Icon <> '';
    It.AdditionalImageIndex := FFolderImage;
    It.RepoDir := P.RepoDir;
    Root := FindRepoRoot(It.RepoDir);
    if Root <> '' then
      It.WatchDir := Root
    else
      It.WatchDir := It.RepoDir;
    if not FileExists(P.Path) then
    begin
      It.Status := Tx('dosya bulunamadı');
      It.GitState := gsMissing;
    end
    else
    begin
      It.Status := Tx('git durumu okunuyor…');
      It.GitState := gsLoading;
    end;
  end;
  if Length(Cfg.Projects) = 0 then
    Desc := Tx('Henüz proje yok · IDE''de açık projeyi tek tıkla ya da dosyadan ekleyin')
  else
    Desc := Tx('IDE''de açık projeyi tek tıkla ya da dosyadan ekleyin · düzenlemek için sağ tıklayın');
  AddItem(Tx('Proje ekle…'), Desc, CMD_ADD_PROJECT, AddPlusIcon(Images)).AlwaysVisible := True;
end;

{ Projeler adı, yolu ve (okunduysa) git branch'i ile aranır. }
function TProjectsModel.ItemMatches(AItem: TWPItem; const ALowerText: string): Boolean;
begin
  Result := inherited ItemMatches(AItem, ALowerText) or
    ((AItem.GitState = gsReady) and AnsiLowerCase(AItem.Git.Branch).Contains(ALowerText));
end;

function TProjectsModel.CreateNoMatchItem: TWPItem;
begin
  Result := TWPItem.Create(Tx('Eşleşen proje yok'), '', '', AddStockIcon(Images, SIID_FIND));
end;

procedure TProjectsModel.AfterLoad;
begin
  RefreshAllGit(False);
  ConfigureBackground;
end;

{ Repo izleyiciyi ve fetch zamanlayıcısını ayarlara göre kurar. }
procedure TProjectsModel.ConfigureBackground;
var
  Dirs: TArray<string>;
  I: Integer;
  It: TWPItem;
  D: string;
  Seen: TDictionary<string, Boolean>;
begin
  if GShuttingDown then
    Exit;

  Seen := TDictionary<string, Boolean>.Create;
  try
    for I := 0 to AllCount - 1 do
    begin
      It := AllItem(I);
      if (It = nil) or (It.GitState = gsMissing) or (It.WatchDir = '') then
        Continue;
      D := LowerCase(ExcludeTrailingPathDelimiter(It.WatchDir));
      if not Seen.ContainsKey(D) then
      begin
        Seen.Add(D, True);
        Dirs := Dirs + [It.WatchDir];
      end;
    end;
  finally
    Seen.Free;
  end;

  if FWatch and (Length(Dirs) > 0) then
  begin
    if FWatcher = nil then
      FWatcher := TRepoWatcher.Create(RepoChanged);
    FWatcher.SetDirs(Dirs);
  end
  else if FWatcher <> nil then
    FWatcher.SetDirs(nil);

  if (FFetchMinutes > 0) and (Length(Dirs) > 0) then
  begin
    if FFetchTimer = nil then
    begin
      FFetchTimer := TTimer.Create(nil);
      FFetchTimer.OnTimer := FetchTimerTick;
      // İlk fetch IDE açıldıktan kısa süre sonra, sonra periyodik.
      FFetchTimer.Interval := FIRST_FETCH_DELAY_MS;
    end;
    FFetchTimer.Enabled := True;
  end
  else if FFetchTimer <> nil then
    FFetchTimer.Enabled := False;
end;

procedure TProjectsModel.FetchTimerTick(Sender: TObject);
begin
  FFetchTimer.Interval := Cardinal(EnsureRange(FFetchMinutes, 1, MAX_FETCH_MINUTES)) * 60 * 1000;
  if not GShuttingDown then
    RefreshAllGit(True);
end;

procedure TProjectsModel.RepoChanged(const ADir: string);
var
  I: Integer;
  It: TWPItem;
begin
  if GShuttingDown then
    Exit;
  for I := 0 to AllCount - 1 do
  begin
    It := AllItem(I);
    if (It <> nil) and SameText(ExcludeTrailingPathDelimiter(It.WatchDir),
         ExcludeTrailingPathDelimiter(ADir)) then
      RequestRefresh(It, False);
  end;
end;

procedure TProjectsModel.RefreshAllGit(AFetch: Boolean);
var
  I: Integer;
  It: TWPItem;
begin
  for I := 0 to AllCount - 1 do
  begin
    It := AllItem(I);
    if (It <> nil) and (It.GitState <> gsMissing) and (It.RepoDir <> '') and
       FileExists(It.Target) then
      RequestRefresh(It, AFetch);
  end;
end;

{ Aynı öğe için kuyrukta bekleyen iş varsa yenisiyle birleştirilir; sonuç
  yalnızca en son isteğin sırası (GitSeq) tutuyorsa uygulanır. }
procedure TProjectsModel.RequestRefresh(AItem: TWPItem; AFetch: Boolean);
var
  Job: TGitJob;
  I: Integer;
  Intf: IInterface;
begin
  if GShuttingDown or (AItem = nil) or (AItem.RepoDir = '') then
    Exit;
  AItem.GitSeq := AItem.GitSeq + 1;
  Intf := INTAWelcomePageModelItemData(AItem);
  Job.Item := Intf;
  Job.Dir := AItem.RepoDir;
  Job.Fetch := AFetch;
  Job.Seq := AItem.GitSeq;
  FLock.Enter;
  try
    for I := FJobs.Count - 1 downto 0 do
      if FJobs[I].Item = Intf then
      begin
        Job.Fetch := Job.Fetch or FJobs[I].Fetch;
        FJobs.Delete(I);
      end;
    FJobs.Add(Job);
  finally
    FLock.Leave;
  end;
  EnsureWorker;
end;

procedure TProjectsModel.EnsureWorker;
var
  Start: Boolean;
begin
  FLock.Enter;
  try
    Start := not FWorkerRunning;
    if Start then
      FWorkerRunning := True;
  finally
    FLock.Leave;
  end;
  if Start then
    FWorker := TTask.Run(WorkerLoop);
end;

{ Arka plan: kuyruktaki işleri sırayla yürütür (aynı anda tek git süreci).
  Aynı klasörü bekleyen diğer işler (aynı repodaki projeler) de birlikte
  alınır; git bir kez çalışır, sonuç hepsine uygulanır. }
procedure TProjectsModel.WorkerLoop;
var
  Batch: TArray<TGitJob>;
  Job: TGitJob;
  Dir: string;
  Fetch, Has: Boolean;
  St: TGitStatus;
  FetchErr: string;
  I: Integer;
begin
  while True do
  begin
    Batch := nil;
    Fetch := False;
    FLock.Enter;
    try
      Has := (FJobs.Count > 0) and not GShuttingDown;
      if Has then
      begin
        Dir := FJobs[0].Dir;
        for I := FJobs.Count - 1 downto 0 do
          if SameText(ExcludeTrailingPathDelimiter(FJobs[I].Dir),
               ExcludeTrailingPathDelimiter(Dir)) then
          begin
            Fetch := Fetch or FJobs[I].Fetch;
            Batch := [FJobs[I]] + Batch;
            FJobs.Delete(I);
          end;
      end
      else
        FWorkerRunning := False;
    finally
      FLock.Leave;
    end;
    if not Has then
      Exit;

    // Beklenmeyen bir hata işçiyi öldürmesin: FWorkerRunning True kalır ve
    // oturumun geri kalanında hiçbir git yenilemesi yapılmazdı.
    try
      FetchErr := '';
      if Fetch then
        FetchErr := GitFetch(Dir);
      if GShuttingDown then
        Exit;
      St := GetGitStatus(Dir);
    except
      on E: Exception do
      begin
        St := Default(TGitStatus);
        St.Error := E.Message;
      end;
    end;
    if GShuttingDown then
      Exit;
    // Fetch yapıldıysa repo için yapılmıştır: tüm öğelerin fetch hatası
    // güncellenir. Yapılmadıysa öğelerin önceki fetch hatası korunur.
    for Job in Batch do
    begin
      var J := Job;
      J.Fetch := Fetch;
      ApplyResult(J, St, FetchErr);
    end;
  end;
end;

procedure TProjectsModel.ApplyResult(const AJob: TGitJob; const AStatus: TGitStatus;
  const AFetchError: string);
var
  Keep: IInterface;
begin
  Keep := Self; // kuyruk çalışana kadar model yaşasın
  TThread.Queue(nil,
    procedure
    var
      Intf: INTAWelcomePageModelItemData;
      It: TWPItem;
    begin
      if GShuttingDown then
        Exit;
      if Supports(AJob.Item, INTAWelcomePageModelItemData, Intf) then
      begin
        It := TWPItem(Intf as TObject);
        if It.GitSeq = AJob.Seq then
        begin
          It.Git := AStatus;
          It.GitState := gsReady;
          It.Status := AStatus.ToText;
          if AJob.Fetch then
            It.FetchError := AFetchError;
          DoChanged;
        end;
      end;
      Keep := nil;
    end);
end;

{ Bekleyen işleri iptal eder; çalışan iş bitince sonucu sıra numarası
  tutmadığı için uygulanmaz. UI'ı bloklamaz. }
procedure TProjectsModel.StopLoading;
begin
  FLock.Enter;
  try
    FJobs.Clear;
  finally
    FLock.Leave;
  end;
end;

{ Paket kaldırılırken: izleyici, zamanlayıcı ve git süreçleri durdurulur. }
procedure TProjectsModel.Shutdown;
begin
  inherited Shutdown;
  FreeAndNil(FFetchTimer);
  if FWatcher <> nil then
  begin
    FWatcher.Stop;
    FreeAndNil(FWatcher);
  end;
  GGitCancel := True;
  if FWorker <> nil then
  begin
    try
      FWorker.Wait(10000);
    except
    end;
    FWorker := nil;
  end;
end;

{ --------------------------------------------------------- TProjectsPlugin }

constructor TProjectsPlugin.Create;
begin
  // Ad Türkçe anahtar olarak verilir; GetPluginName onu aktif dile çevirir.
  inherited Create('BarutAli.WelcomePage.Projects', 'Favori Projelerim', TProjectsModel.Create,
    vmListButton, SIID_STACK);
end;

{ Model git süreçlerini iptal eder (GGitCancel); commit aralığı okuyan iş de
  paket kodu boşaltılmadan önce bitmiş olmalı. }
procedure TProjectsPlugin.Shutdown;
begin
  inherited Shutdown;
  if FRangeTask <> nil then
  begin
    try
      FRangeTask.Wait(10000);
    except
    end;
    FRangeTask := nil;
  end;
end;

function TProjectsPlugin.ProjectsModel: TProjectsModel;
begin
  Result := TProjectsModel(Model);
end;

function TProjectsPlugin.HasSearch: Boolean;
begin
  Result := True;
end;

function TProjectsPlugin.SearchHint: string;
begin
  Result := Tx('Projelerde ara (ad, yol, branch)…');
end;

function TProjectsPlugin.RichItemHeight: Integer;
begin
  Result := 76;
end;

procedure TProjectsPlugin.DrawItemBadges(AItem: TWPItem; ACanvas: TCanvas; AX, AY,
  ARight: Integer; AScale: Single);
var
  Hits: TArray<TBadgeHit>;
begin
  if AItem.GitState = gsNone then
  begin
    AItem.Hits := nil;
    Exit;
  end;
  DrawGitBadges(ACanvas, AX, AY, ARight, AScale, AItem.GitState, AItem.Git,
    AItem.FetchError, Hits);
  AItem.Hits := Hits;
end;

procedure TProjectsPlugin.ExecuteItem(AItem: TWPItem);
var
  AS_: IOTAActionServices;
begin
  if AItem.Target = '' then
    Exit; // "eşleşen proje yok" bilgi satırı
  if AItem.Target = CMD_ADD_PROJECT then
  begin
    ShowAddMenu(Mouse.CursorPos);
    Exit;
  end;
  if AItem.Target = CMD_EDIT_CONFIG then
  begin
    OpenInIDE(ConfigFileName);
    Exit;
  end;
  if not FileExists(AItem.Target) then
  begin
    ShowError(Tx('Proje dosyası bulunamadı:') + sLineBreak + AItem.Target);
    Exit;
  end;
  if Supports(BorlandIDEServices, IOTAActionServices, AS_) then
    AS_.OpenProject(AItem.Target, True);
end;

{ Sağdaki klasör düğmesi: dosyayı Explorer'da seçili göster. }
procedure TProjectsPlugin.ItemAdditionalClick(Sender: TObject; ItemIndex: Integer);
var
  It: TWPItem;
begin
  It := Model.Item(ItemIndex);
  if (It = nil) or (It.Target = '') then
    Exit;
  if It.Target = CMD_ADD_PROJECT then
    ShowAddMenu(Mouse.CursorPos)
  else if It.Target = CMD_EDIT_CONFIG then
    ShowInExplorer(ConfigFileName)
  else if FileExists(It.Target) then
    ShowInExplorer(It.Target)
  else
    ShowInExplorer(ExtractFileDir(It.Target));
end;

{ Seçilen proje dosyasını adı sorularak listeye ekler. }
procedure TProjectsPlugin.AddProjectFile(const APath: string);
var
  Name: string;
begin
  if ProjectExists(APath) then
  begin
    ShowError(Tx('Bu proje zaten listede:') + sLineBreak + APath);
    Exit;
  end;
  Name := ChangeFileExt(ExtractFileName(APath), '');
  if not AskText(Tx('Proje ekle'), Tx('Listede görünecek ad:'), Name) then
    Exit;
  ConfigChanged(AddProject(Name, APath));
end;

{ IDE'de açık proje grubu / aktif proje tek tıkla, ya da dosyadan seçerek. }
procedure TProjectsPlugin.ShowAddMenu(const APos: TPoint; AWithLanguage: Boolean);

  procedure AddOption(const ALabel, AFile: string);
  begin
    if (AFile = '') or not FileExists(AFile) then
      Exit;
    if ProjectExists(AFile) then
      MenuAdd(MenuText(Format(Tx('%s  —  %s   (zaten listede)'), [ALabel, ExtractFileName(AFile)])),
        nil, False)
    else
    begin
      var F := AFile;
      MenuAdd(MenuText(Format('%s  —  %s', [ALabel, ExtractFileName(AFile)])),
        procedure
        begin
          AddProjectFile(F);
        end);
    end;
  end;

var
  MS: IOTAModuleServices;
  Group: IOTAProjectGroup;
  Proj: IOTAProject;
  Self_: TProjectsPlugin;
begin
  Self_ := Self;
  MenuBegin;
  MenuAdd(Tx('Projeyi listeye ekle'), nil, False);
  MenuSeparator;
  if Supports(BorlandIDEServices, IOTAModuleServices, MS) then
  begin
    Group := MS.MainProjectGroup;
    if Group <> nil then
      AddOption(Tx('Açık proje grubu'), Group.FileName);
    Proj := MS.GetActiveProject;
    if Proj <> nil then
      AddOption(Tx('Aktif proje'), Proj.FileName);
  end;
  MenuAdd(Tx('Dosyadan seç…'),
    procedure
    var
      F: string;
    begin
      if PickFile(Tx('Listeye eklenecek proje'),
           Tx('Delphi projeleri') + ' (*.groupproj;*.dproj;*.dpk)|*.groupproj;*.dproj;*.dpk|' +
           Tx('Tüm dosyalar') + ' (*.*)|*.*', F) then
        Self_.AddProjectFile(F);
    end);
  if AWithLanguage then
    AddLanguageMenu;
  MenuShow(APos);
end;

{ Proje satırına sağ tık: aç, düzenle, taşı, kaldır + git komutları. }
procedure TProjectsPlugin.ItemContextMenu(AItem: TWPItem; const AScreenPos: TPoint);
var
  ItemRef: IInterface;
  Idx: Integer;
  Name, Path: string;
  Self_: TProjectsPlugin;
begin
  if AItem.Target = CMD_ADD_PROJECT then
  begin
    ShowAddMenu(AScreenPos, True);
    Exit;
  end;
  if AItem.ConfigIndex < 0 then
  begin
    ShowLanguageOnlyMenu(AScreenPos); // ör. "ayar dosyası okunamadı" satırı
    Exit;
  end;
  ItemRef := INTAWelcomePageModelItemData(AItem);
  Self_ := Self;
  Idx := AItem.ConfigIndex;
  Name := AItem.GetTitle;
  Path := AItem.Target;
  MenuBegin;
  MenuAdd(Tx('Aç'),
    procedure
    begin
      Self_.ExecuteItem(TWPItem(ItemRef as TObject));
    end, FileExists(Path), True);
  MenuAdd(Tx('Explorer''da göster'), ExplorerAction(Path));
  MenuSeparator;
  MenuAdd(Tx('Adını değiştir…'),
    procedure
    var
      V: string;
    begin
      V := Name;
      if AskText(Tx('Adını değiştir'), Tx('Listede görünecek ad:'), V) and (V <> Name) then
        Self_.ConfigChanged(SetEntryField(KEY_PROJECTS, Idx, Path, 'name', V));
    end);
  MenuAdd(Tx('İkon seç…'),
    procedure
    var
      F: string;
    begin
      if PickFile(Tx('Proje ikonu'), Tx('İkonlar') + ' (*.ico;*.exe)|*.ico;*.exe', F, ExtractFileDir(Path)) then
        Self_.ConfigChanged(SetEntryField(KEY_PROJECTS, Idx, Path, 'icon', F));
    end);
  MenuAdd(Tx('Varsayılan ikona dön (exe ikonu)'),
    procedure
    begin
      Self_.ConfigChanged(SetEntryField(KEY_PROJECTS, Idx, Path, 'icon', ''));
    end, AItem.HasCustomIcon);
  MenuAdd(Tx('Yukarı taşı'),
    procedure
    begin
      Self_.ConfigChanged(MoveEntry(KEY_PROJECTS, Idx, -1, Path));
    end, not IsFirstConfigItem(AItem));
  MenuAdd(Tx('Aşağı taşı'),
    procedure
    begin
      Self_.ConfigChanged(MoveEntry(KEY_PROJECTS, Idx, +1, Path));
    end, not IsLastConfigItem(AItem));
  MenuSeparator;
  MenuAdd(Tx('Listeden kaldır…'),
    procedure
    begin
      if Confirm(Format(Tx('"%s" listeden kaldırılsın mı?') + sLineBreak +
           Tx('(Proje dosyalarına dokunulmaz.)'), [Name])) then
        Self_.ConfigChanged(RemoveEntry(KEY_PROJECTS, Idx, Path));
    end);
  if AItem.GitState = gsReady then
    AddCommonItems(AItem);
  AddLanguageMenu;
  MenuShow(AScreenPos);
end;

{ Menülerin altındaki ortak komutlar. }
procedure TProjectsPlugin.AddCommonItems(AItem: TWPItem);
var
  ItemRef: IInterface;
  Model_: TProjectsModel;
  Dir: string;
begin
  ItemRef := INTAWelcomePageModelItemData(AItem); // menü açıkken öğe yaşasın
  Model_ := ProjectsModel;
  Dir := AItem.WatchDir;
  MenuSeparator;
  MenuAdd(Tx('Şimdi fetch et'),
    procedure
    begin
      Model_.RequestRefresh(TWPItem(ItemRef as TObject), True);
    end);
  MenuAdd(Tx('Git durumunu yenile'),
    procedure
    begin
      Model_.RequestRefresh(TWPItem(ItemRef as TObject), False);
    end);
  MenuAdd(Tx('Repo klasörünü aç'),
    procedure
    begin
      ShowInExplorer(Dir);
    end);
end;

procedure TProjectsPlugin.ShowCommitsMenu(AItem: TWPItem; const ATitle: string;
  const ACommits: TArray<TGitCommit>; const APos: TPoint);
var
  C: TGitCommit;
begin
  MenuBegin;
  MenuAdd(ATitle, nil, False);
  MenuSeparator;
  if Length(ACommits) = 0 then
    MenuAdd(Tx('(commit yok)'), nil, False);
  for C in ACommits do
    MenuAdd(MenuText(Format('%s    %s    · %s', [C.Hash, C.Subject, RelativeTimeText(C.Time)])),
      CopyTextAction(C.Hash));
  if Length(ACommits) > 0 then
    MenuAdd(Tx('(tıklanan commit''in hash''i panoya kopyalanır)'), nil, False);
  AddCommonItems(AItem);
  MenuShow(APos);
end;

procedure TProjectsPlugin.ShowFilesMenu(AItem: TWPItem; const APos: TPoint);
const
  MAX_MENU_FILES = 40;
var
  F: TGitFile;
  Root, Full, Sym, Caption: string;
  N: Integer;
begin
  Root := AItem.Git.Root;
  if Root = '' then
    Root := AItem.RepoDir;
  MenuBegin;
  MenuAdd(Format(Tx('Değişen dosyalar (%d)'), [AItem.Git.Changes]), nil, False);
  MenuSeparator;
  N := 0;
  for F in AItem.Git.Files do
  begin
    if N = MAX_MENU_FILES then
    begin
      MenuAdd(TxN('… ve %d dosya daha', AItem.Git.Changes - N), nil, False);
      Break;
    end;
    Inc(N);
    case F.Code of
      'M': Sym := '~';
      'A': Sym := '+';
      'D': Sym := '−';
      'R', 'C': Sym := '→';
      '?': Sym := '?';
      'U': Sym := '!';
    else
      Sym := F.Code;
    end;
    Caption := Sym + '   ' + F.Path;
    if F.Staged then
      Caption := Caption + '   ' + Tx('(hazır)');
    Full := TPath.Combine(Root, F.Path.Replace('/', '\'));
    if F.Code = 'D' then
      MenuAdd(MenuText(Caption + '   ' + Tx('(silindi)')), nil, False)
    else if IsIDEFile(Full) then
      MenuAdd(MenuText(Caption), OpenFileAction(Full))
    else
      MenuAdd(MenuText(Caption), ExplorerAction(Full));
  end;
  AddCommonItems(AItem);
  MenuShow(APos);
end;

{ Aralıktaki commit'leri arka planda okur, hazır olunca menüyü gösterir;
  git yavaşsa IDE donmaz. }
procedure TProjectsPlugin.ShowRangeMenu(AItem: TWPItem; const ARange, ATitle: string;
  const APos: TPoint);
var
  PluginRef, ItemRef: IInterface;
  Dir: string;
begin
  PluginRef := Self; // iş bitene kadar plugin ve öğe yaşasın
  ItemRef := INTAWelcomePageModelItemData(AItem);
  Dir := AItem.RepoDir;
  Screen.Cursor := crAppStart;
  FRangeTask := TTask.Run(
    procedure
    var
      Commits: TArray<TGitCommit>;
    begin
      try
        Commits := GitLogRange(Dir, ARange);
      except
        Commits := nil;
      end;
      TThread.Queue(nil,
        procedure
        begin
          Screen.Cursor := crDefault;
          if not GShuttingDown then
            TProjectsPlugin(PluginRef as TObject).ShowCommitsMenu(
              TWPItem(ItemRef as TObject), ATitle, Commits, APos);
          PluginRef := nil;
          ItemRef := nil;
        end);
    end);
end;

procedure TProjectsPlugin.BadgeClicked(AItem: TWPItem; ATag: TBadgeTag; const AScreenPos: TPoint);
begin
  case ATag of
    btChanges:
      ShowFilesMenu(AItem, AScreenPos);
    btBranch, btCommits:
      ShowCommitsMenu(AItem, Format(Tx('Son commit''ler · %s'), [AItem.Git.Branch]),
        AItem.Git.Commits, AScreenPos);
    btAhead:
      ShowRangeMenu(AItem, '@{u}..HEAD',
        Format(Tx('Push bekleyen commit''ler (%d)'), [AItem.Git.Ahead]), AScreenPos);
    btBehind:
      ShowRangeMenu(AItem, 'HEAD..@{u}',
        Format(Tx('Pull bekleyen commit''ler (%d)'), [AItem.Git.Behind]), AScreenPos);
    btFetchError:
      ShowError(Tx('Son otomatik fetch başarısız oldu:') + sLineBreak + sLineBreak +
        AItem.FetchError + sLineBreak + sLineBreak +
        Tx('Kimlik bilgisi gerekiyorsa bir kez komut satırından "git fetch" çalıştırın.'));
  end;
end;

{ ------------------------------------------------------------ TRecentModel }

procedure TRecentModel.Populate;
var
  Paths: TArray<string>;
  Path, Ext, Name: string;
  It: TWPItem;
  Img, FolderImg: Integer;
  Exists: Boolean;
begin
  FolderImg := AddStockIcon(Images, SIID_FOLDER);
  Paths := LoadRecentProjects;
  for Path in Paths do
  begin
    Exists := FileExists(Path);
    Img := -1;
    if Exists then
      Img := AddProjectIcon(Images, Path, '');
    if Img < 0 then
      Img := AddFileIcon(Images, Path);
    Name := ChangeFileExt(ExtractFileName(Path), '');
    It := AddItem(Name, Path, Path, Img);
    It.AdditionalImageIndex := FolderImg;
    Ext := UpperCase(Copy(ExtractFileExt(Path), 2, MaxInt));
    if not Exists then
      It.Badges := [TBadgeSpec.Make(Tx('bulunamadı'), C_RED)]
    else if Ext <> '' then
      It.Badges := [TBadgeSpec.Make(Ext, C_GRAY)];
  end;
  if Length(Paths) = 0 then
    AddItem(Tx('Son açılan proje yok'),
      Tx('IDE''de bir proje açtığınızda burada görünür'),
      '', AddStockIcon(Images, SIID_INFO))
  else
    AddItem(Tx('Listeyi temizle…'),
      Tx('IDE''nin son açılan projeler listesini (File > Reopen) boşaltır'),
      CMD_CLEAR_RECENT, AddStockIcon(Images, SIID_DELETE));
end;

{ ----------------------------------------------------------- TRecentPlugin }

constructor TRecentPlugin.Create;
begin
  inherited Create('BarutAli.WelcomePage.Recent', 'Son Açılan Projeler', TRecentModel.Create,
    vmListButton, SIID_FOLDEROPEN);
end;

procedure TRecentPlugin.ExecuteItem(AItem: TWPItem);
var
  AS_: IOTAActionServices;
begin
  if AItem.Target = CMD_CLEAR_RECENT then
  begin
    if not Confirm(Tx('IDE''nin son açılan projeler listesi (File > Reopen) temizlensin mi?')) then
      Exit;
    ClearRecentProjects;
    // Panel(ler) listeyi registry'den yeniden okusun; tıklama olayının dışında.
    TThread.ForceQueue(nil,
      procedure
      begin
        if not GShuttingDown and Assigned(GRefreshAll) then
          GRefreshAll();
      end);
    Exit;
  end;
  if AItem.Target = '' then
    Exit;
  if not FileExists(AItem.Target) then
  begin
    ShowError(Tx('Proje dosyası bulunamadı:') + sLineBreak + AItem.Target);
    Exit;
  end;
  if Supports(BorlandIDEServices, IOTAActionServices, AS_) then
    AS_.OpenProject(AItem.Target, True);
end;

{ Sağdaki klasör düğmesi: dosyayı Explorer'da seçili göster. }
procedure TRecentPlugin.ItemAdditionalClick(Sender: TObject; ItemIndex: Integer);
var
  It: TWPItem;
begin
  It := Model.Item(ItemIndex);
  if It = nil then
    Exit;
  if (It.Target = CMD_CLEAR_RECENT) or (It.Target = '') then
    ItemDblClick(Sender, ItemIndex)
  else if FileExists(It.Target) then
    ShowInExplorer(It.Target)
  else
    ShowInExplorer(ExtractFileDir(It.Target));
end;

{ Proje satırına sağ tık: aç, Explorer, favorilere ekle, listeden kaldır. }
procedure TRecentPlugin.ItemContextMenu(AItem: TWPItem; const AScreenPos: TPoint);
var
  ItemRef: IInterface;
  Path, Name: string;
  Self_: TRecentPlugin;
begin
  if (AItem.Target = CMD_CLEAR_RECENT) or (AItem.Target = '') then
  begin
    ShowLanguageOnlyMenu(AScreenPos);
    Exit;
  end;
  ItemRef := INTAWelcomePageModelItemData(AItem);
  Self_ := Self;
  Path := AItem.Target;
  Name := AItem.GetTitle;
  MenuBegin;
  MenuAdd(Tx('Aç'),
    procedure
    begin
      Self_.ExecuteItem(TWPItem(ItemRef as TObject));
    end, FileExists(Path), True);
  MenuAdd(Tx('Explorer''da göster'), ExplorerAction(Path));
  MenuSeparator;
  if ProjectExists(Path) then
    MenuAdd(Tx('Favorilerde'), nil, False)
  else
    MenuAdd(Tx('Favorilere ekle…'),
      procedure
      var
        V: string;
      begin
        V := Name;
        if AskText(Tx('Favorilere ekle'), Tx('Listede görünecek ad:'), V) then
          Self_.ConfigChanged(AddProject(V, Path));
      end);
  MenuSeparator;
  MenuAdd(Tx('Bu projeyi listeden kaldır'),
    procedure
    begin
      RemoveRecentProject(Path);
      TThread.ForceQueue(nil,
        procedure
        begin
          if not GShuttingDown and Assigned(GRefreshAll) then
            GRefreshAll();
        end);
    end);
  AddLanguageMenu;
  MenuShow(AScreenPos);
end;

end.
