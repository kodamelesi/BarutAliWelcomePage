unit BarutAliWP.Watcher;

{ Repo klasörlerini (alt klasörleriyle) Windows dosya değişikliği bildirimleriyle
  izler; polling yapmaz. Bir klasörde değişiklik olunca DEBOUNCE_MS kadar
  sessizlik beklenir, sonra OnChanged ana thread'de o klasörle çağrılır.
  Branch değişimi (.git\HEAD), commit, stage, fetch ve dosya kaydı bu yolla
  yakalanır. }

interface

uses
  System.Classes, System.SysUtils, System.SyncObjs, System.Math, Winapi.Windows;

type
  TRepoChangedEvent = reference to procedure(const ADir: string);

  TRepoWatcher = class(TThread)
  private
    FDirs: TArray<string>;
    FWake: TEvent;
    FLock: TCriticalSection;
    FDirsChanged: Boolean;
    FOnChanged: TRepoChangedEvent;
  protected
    procedure Execute; override;
  public
    constructor Create(const AOnChanged: TRepoChangedEvent);
    destructor Destroy; override;
    { İzlenecek klasörleri değiştirir (thread-safe). }
    procedure SetDirs(const ADirs: TArray<string>);
    { Thread'i durdurur ve bitmesini bekler. }
    procedure Stop;
  end;

implementation

const
  DEBOUNCE_MS = 1500;
  MAX_DIRS = MAXIMUM_WAIT_OBJECTS - 1; // biri uyandırma olayı için

constructor TRepoWatcher.Create(const AOnChanged: TRepoChangedEvent);
begin
  FWake := TEvent.Create(nil, False, False, '');
  FLock := TCriticalSection.Create;
  FOnChanged := AOnChanged;
  FreeOnTerminate := False;
  inherited Create(False);
end;

destructor TRepoWatcher.Destroy;
begin
  Stop;
  inherited;
  FWake.Free;
  FLock.Free;
end;

procedure TRepoWatcher.Stop;
begin
  if not Finished then
  begin
    Terminate;
    FWake.SetEvent;
    WaitFor;
  end;
end;

procedure TRepoWatcher.SetDirs(const ADirs: TArray<string>);
begin
  FLock.Enter;
  try
    FDirs := Copy(ADirs);
    FDirsChanged := True;
  finally
    FLock.Leave;
  end;
  FWake.SetEvent;
end;

procedure TRepoWatcher.Execute;
var
  Dirs: TArray<string>;
  Handles: array of THandle;
  HandleDirs: TArray<string>;
  Pending: array of UInt64; // son değişiklik zamanı, 0 = yok
  WaitHandles: array of THandle;
  I, Count: Integer;
  R: DWORD;
  Now_, Timeout: UInt64;

  procedure CloseAll;
  var
    J: Integer;
  begin
    for J := 0 to High(Handles) do
      if Handles[J] <> INVALID_HANDLE_VALUE then
        FindCloseChangeNotification(Handles[J]);
    Handles := nil;
    HandleDirs := nil;
    Pending := nil;
  end;

  procedure OpenAll;
  var
    J: Integer;
    H: THandle;
  begin
    CloseAll;
    for J := 0 to Min(High(Dirs), MAX_DIRS - 1) do
    begin
      if not DirectoryExists(Dirs[J]) then
        Continue;
      H := FindFirstChangeNotification(PChar(Dirs[J]), True,
        FILE_NOTIFY_CHANGE_FILE_NAME or FILE_NOTIFY_CHANGE_DIR_NAME or
        FILE_NOTIFY_CHANGE_LAST_WRITE);
      if H = INVALID_HANDLE_VALUE then
        Continue;
      Handles := Handles + [H];
      HandleDirs := HandleDirs + [Dirs[J]];
    end;
    SetLength(Pending, Length(Handles));
  end;

  procedure Notify(const ADir: string);
  var
    Cb: TRepoChangedEvent;
  begin
    Cb := FOnChanged;
    if Assigned(Cb) then
      TThread.Queue(nil,
        procedure
        begin
          Cb(ADir);
        end);
  end;

begin
  NameThreadForDebugging('BarutAli WelcomePage RepoWatcher');
  try
    while not Terminated do
    begin
      FLock.Enter;
      try
        if FDirsChanged then
        begin
          Dirs := Copy(FDirs);
          FDirsChanged := False;
          OpenAll;
        end;
      finally
        FLock.Leave;
      end;

      Count := Length(Handles);
      SetLength(WaitHandles, Count + 1);
      WaitHandles[0] := FWake.Handle;
      for I := 0 to Count - 1 do
        WaitHandles[I + 1] := Handles[I];

      // Bekleyen bildirim varsa en yakın debounce bitimine kadar bekle.
      Timeout := INFINITE;
      Now_ := GetTickCount64;
      for I := 0 to Count - 1 do
        if Pending[I] <> 0 then
        begin
          if Pending[I] + DEBOUNCE_MS <= Now_ then
            Timeout := 0
          else if Pending[I] + DEBOUNCE_MS - Now_ < Timeout then
            Timeout := Pending[I] + DEBOUNCE_MS - Now_;
        end;

      R := WaitForMultipleObjects(Count + 1, @WaitHandles[0], False, DWORD(Timeout));
      if Terminated then
        Break;
      if R = WAIT_FAILED then
      begin
        // Geçersiz tutamaç vb.: meşgul döngüye girmeden bekle, listeyi yeniden kur.
        FLock.Enter;
        FDirsChanged := True;
        FLock.Leave;
        FWake.WaitFor(1000);
        Continue;
      end;
      if (R > WAIT_OBJECT_0) and (R <= WAIT_OBJECT_0 + DWORD(Count)) then
      begin
        I := R - WAIT_OBJECT_0 - 1;
        Pending[I] := GetTickCount64;
        if not FindNextChangeNotification(Handles[I]) then
        begin
          // Klasör silinmiş olabilir; tüm listeyi yeniden kur.
          FLock.Enter;
          FDirsChanged := True;
          FLock.Leave;
        end;
      end;

      Now_ := GetTickCount64;
      for I := 0 to High(Pending) do
        if (Pending[I] <> 0) and (Pending[I] + DEBOUNCE_MS <= Now_) then
        begin
          Pending[I] := 0;
          Notify(HandleDirs[I]);
        end;
    end;
  finally
    CloseAll;
  end;
end;

end.
