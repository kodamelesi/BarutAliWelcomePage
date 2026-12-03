unit BarutAliWP.Register;

{ BarutAli Welcome Page eklentisinin IDE kaydı. Welcome page servisi
  (WelcomePageIDE370.bpl) bizim paketimizden sonra yüklenebildiği için servis
  hazır değilse kısa aralıklarla yeniden dener. }

interface

procedure Register;

implementation

uses
  System.SysUtils, System.Classes, Vcl.ExtCtrls,
  ToolsAPI.WelcomePage, BarutAliWP.Plugins;

type
  TRetryHandler = class
    procedure Tick(Sender: TObject);
  end;

var
  GPlugins: TArray<TWPPlugin>;
  GPluginIntfs: TArray<INTAWelcomePagePlugin>;
  GRegistered: Boolean = False;
  GTimer: TTimer = nil;
  GRetryHandler: TRetryHandler = nil;
  GRetryCount: Integer = 0;

const
  RETRY_INTERVAL_MS = 500;
  RETRY_MAX = 120; // ~60 sn

procedure RefreshAll;
var
  P: TWPPlugin;
begin
  for P in GPlugins do
    P.Refresh;
end;

function TryRegister: Boolean;
var
  P: TWPPlugin;
begin
  Result := GRegistered;
  if Result or GShuttingDown or not Assigned(WelcomePagePluginService) then
    Exit;

  GPlugins := [TProjectsPlugin.Create, TRecentPlugin.Create];
  SetLength(GPluginIntfs, Length(GPlugins));
  for var I := 0 to High(GPlugins) do
    GPluginIntfs[I] := GPlugins[I]; // referans sayacı plugin'leri yaşatır

  for P in GPlugins do
    WelcomePagePluginService.RegisterPluginCreator(P);
  GRefreshAll := RefreshAll;
  GRegistered := True;
  Result := True;
end;

procedure StopTimer;
begin
  FreeAndNil(GTimer);
  FreeAndNil(GRetryHandler);
end;

procedure TRetryHandler.Tick(Sender: TObject);
begin
  Inc(GRetryCount);
  if TryRegister or (GRetryCount >= RETRY_MAX) then
    // Olay işleyicisinin içinden timer'ı serbest bırakmamak için ertele.
    TThread.ForceQueue(nil, StopTimer);
end;

procedure Register;
begin
  if TryRegister then
    Exit;
  GRetryHandler := TRetryHandler.Create;
  GTimer := TTimer.Create(nil);
  GTimer.Interval := RETRY_INTERVAL_MS;
  GTimer.OnTimer := GRetryHandler.Tick;
  GTimer.Enabled := True;
end;

procedure UnregisterAll;
var
  P: TWPPlugin;
begin
  GShuttingDown := True;
  GRefreshAll := nil;
  StopTimer;

  for P in GPlugins do
    P.Shutdown; // git taramasını bitir

  if GRegistered and not GWelcomePageDestroyed and Assigned(WelcomePagePluginService) then
    for P in GPlugins do
      try
        WelcomePagePluginService.UnRegisterPlugin(P.ID);
      except
        // IDE kapanırken servis yarı yıkılmış olabilir
      end;

  // Kuyrukta bekleyen (bu paketin kodunu çalıştıracak) işleri şimdi boşalt;
  // GShuttingDown sayesinde hiçbiri bir şey yapmaz.
  CheckSynchronize;

  GPlugins := nil;
  GPluginIntfs := nil;
  GRegistered := False;
end;

initialization

finalization
  UnregisterAll;

end.
