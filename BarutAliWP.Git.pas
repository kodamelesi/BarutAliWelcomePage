unit BarutAliWP.Git;

{ Git komutlarını arka planda, konsol penceresi açmadan çalıştırır.
  - GetGitStatus : branch, değişen dosyalar (türlerine göre), ileride/geride,
                   son commit'ler. Ağ erişimi yapmaz.
  - GitFetch     : "git fetch"; parola/istem penceresi açmaz, zaman aşımı var.
  - GitLogRange  : bir aralıktaki commit'ler (ör. upstream..HEAD = push bekleyenler).
  Tüm fonksiyonlar thread-safe'tir (yalnızca yerel durum kullanır). }

interface

type
  TGitFile = record
    Code: Char;      // M, A, D, R, C, ?, U (çakışma)
    Staged: Boolean; // index'te mi
    Path: string;    // repo köküne göre
  end;

  TGitCommit = record
    Hash: string;
    Time: TDateTime; // yerel saat
    Subject: string;
  end;

  TGitStatus = record
    IsRepo: Boolean;
    Root: string;         // repo kök klasörü
    Branch: string;
    Changes: Integer;     // toplam değişen dosya
    Staged: Integer;      // index'e eklenmiş (commit'e hazır)
    Modified: Integer;    // çalışma ağacında değişmiş
    Untracked: Integer;   // takip edilmeyen yeni dosya
    Conflicts: Integer;   // birleştirme çakışması
    Ahead: Integer;
    Behind: Integer;
    HasUpstream: Boolean;
    Error: string;
    Files: TArray<TGitFile>;     // en fazla MAX_FILES
    Commits: TArray<TGitCommit>; // son commit'ler (en yenisi başta)
    function LastCommitSubject: string;
    function LastCommitTime: TDateTime;
    function ToText: string;
  end;

var
  { True olunca çalışan tüm git süreçleri sonlandırılır (paket kaldırılırken). }
  GGitCancel: Boolean = False;

const
  MAX_FILES = 300;
  RECENT_COMMITS = 10;

function GetGitStatus(const ADir: string; ATimeoutMs: Cardinal = 8000): TGitStatus;
{ Hata yoksa '' döner. }
function GitFetch(const ADir: string; ATimeoutMs: Cardinal = 60000): string;
function GitLogRange(const ADir, ARange: string; AMax: Integer = 30): TArray<TGitCommit>;
{ ADir veya üst klasörlerinden .git içereni döndürür; yoksa ''. }
function FindRepoRoot(const ADir: string): string;

{ "3 dk önce", "2 saat önce", "5 gün önce" gibi. }
function RelativeTimeText(ATime: TDateTime): string;

implementation

uses
  System.SysUtils, System.Classes, System.DateUtils, Winapi.Windows, BarutAliWP.Lang;

var
  { Paket yüklenirken bir kez belirlenir, sonra yalnızca okunur: birden çok
    arka plan işinin aynı anda yazmasıyla string bozulmasın. }
  GGitExe: string;

function FindGitExe: string;
begin
  Result := GGitExe;
end;

function ResolveGitExe: string;
var
  Buf: array[0..MAX_PATH] of Char;
  FilePart: PChar;
  Candidate: string;
begin
  Result := '';
  if SearchPath(nil, 'git.exe', nil, MAX_PATH, Buf, FilePart) > 0 then
    Result := Buf
  else
  begin
    Candidate := GetEnvironmentVariable('ProgramFiles') + '\Git\cmd\git.exe';
    if FileExists(Candidate) then
      Result := Candidate;
  end;
end;

{ "AD=değer" girdisinin AD= kısmı (büyük harf); '=' ile başlayan gizli
  Windows girdilerinde (=C:=C:\...) ilk '=' atlanır. }
function EnvKey(const AEntry: string): string;
var
  P: Integer;
begin
  P := Pos('=', AEntry, 2);
  if P > 0 then
    Result := UpperCase(Copy(AEntry, 1, P))
  else
    Result := UpperCase(AEntry);
end;

{ Mevcut ortam + ek değişkenlerden CreateProcess için Unicode ortam bloğu.
  Ek değişkenlerle aynı adlı mevcut girdiler atlanır (yinelenen ad olmasın). }
function BuildEnvBlock(const AExtra: array of string): string;
var
  P, Start: PChar;
  Entry: string;
  SB: TStringBuilder;
  I: Integer;
  Overridden: Boolean;
begin
  SB := TStringBuilder.Create;
  try
    Start := GetEnvironmentStrings;
    try
      P := Start;
      while P^ <> #0 do
      begin
        Entry := P;
        Overridden := False;
        for I := 0 to High(AExtra) do
          if EnvKey(Entry) = EnvKey(AExtra[I]) then
          begin
            Overridden := True;
            Break;
          end;
        if not Overridden then
          SB.Append(Entry).Append(#0);
        Inc(P, Length(Entry) + 1);
      end;
    finally
      FreeEnvironmentStrings(Start);
    end;
    for I := 0 to High(AExtra) do
      SB.Append(AExtra[I]).Append(#0);
    SB.Append(#0);
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

{ Kapanınca içindeki tüm süreçleri öldüren bir Job Object; başarısızsa 0.
  Git\cmd\git.exe yalnızca bir başlatıcıdır: asıl git, git-remote-https ve
  ssh onun alt süreçleridir. Sadece başlatıcıyı sonlandırmak onları sahipsiz
  bırakırdı; job ile hepsi birlikte kapanır. }
function CreateKillOnCloseJob: THandle;
var
  Info: TJobObjectExtendedLimitInformation;
begin
  Result := CreateJobObject(nil, nil);
  if Result = 0 then
    Exit;
  FillChar(Info, SizeOf(Info), 0);
  Info.BasicLimitInformation.LimitFlags := JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
  if not SetInformationJobObject(Result, JobObjectExtendedLimitInformation,
       @Info, SizeOf(Info)) then
  begin
    CloseHandle(Result);
    Result := 0;
  end;
end;

{ Komutu çalıştırıp stdout+stderr'i döndürür. Sonuç: süreç çıkış kodu,
  -1 başlatılamadı, -2 zaman aşımı. }
function RunCapture(const AExe, AArgs, ADir: string; ATimeoutMs: Cardinal;
  out AOutput: string; const AEnv: string = ''): Integer;
var
  SA: TSecurityAttributes;
  ReadPipe, WritePipe: THandle;
  SI: TStartupInfo;
  PI: TProcessInformation;
  CmdLine: string;
  Buffer: array[0..4095] of Byte;
  Avail, BytesRead, ExitCode, Flags: DWORD;
  Bytes: TBytesStream;
  StartTick: UInt64;
  Done: Boolean;
  EnvPtr: Pointer;
  Job: THandle;

  procedure Drain;
  begin
    while PeekNamedPipe(ReadPipe, nil, 0, nil, @Avail, nil) and (Avail > 0) do
    begin
      if not ReadFile(ReadPipe, Buffer, SizeOf(Buffer), BytesRead, nil) or (BytesRead = 0) then
        Break;
      Bytes.WriteBuffer(Buffer, Integer(BytesRead));
    end;
  end;

begin
  AOutput := '';
  Result := -1;
  SA.nLength := SizeOf(SA);
  SA.bInheritHandle := True;
  SA.lpSecurityDescriptor := nil;
  // Geniş tampon: çok dosya değiştiğinde git, 50 ms'lik okuma aralıkları
  // arasında dolan pipe yüzünden beklemesin.
  if not CreatePipe(ReadPipe, WritePipe, @SA, 64 * 1024) then
    Exit;
  Bytes := TBytesStream.Create;
  Job := CreateKillOnCloseJob;
  try
    SetHandleInformation(ReadPipe, HANDLE_FLAG_INHERIT, 0);
    FillChar(SI, SizeOf(SI), 0);
    SI.cb := SizeOf(SI);
    SI.dwFlags := STARTF_USESTDHANDLES or STARTF_USESHOWWINDOW;
    SI.wShowWindow := SW_HIDE;
    SI.hStdOutput := WritePipe;
    SI.hStdError := WritePipe;
    SI.hStdInput := 0;
    CmdLine := '"' + AExe + '" ' + AArgs;
    UniqueString(CmdLine);
    Flags := CREATE_NO_WINDOW;
    // Job'a, alt süreç başlatamadan önce (askıdayken) bağlanır.
    if Job <> 0 then
      Flags := Flags or CREATE_SUSPENDED;
    EnvPtr := nil;
    if AEnv <> '' then
    begin
      Flags := Flags or CREATE_UNICODE_ENVIRONMENT;
      EnvPtr := PChar(AEnv);
    end;
    if not CreateProcess(nil, PChar(CmdLine), nil, nil, True, Flags,
        EnvPtr, PChar(ADir), SI, PI) then
    begin
      CloseHandle(WritePipe);
      CloseHandle(ReadPipe);
      Exit;
    end;
    CloseHandle(WritePipe);
    try
      if Job <> 0 then
      begin
        if not AssignProcessToJobObject(Job, PI.hProcess) then
        begin
          CloseHandle(Job);
          Job := 0;
        end;
        ResumeThread(PI.hThread);
      end;
      StartTick := GetTickCount64;
      Done := False;
      repeat
        Drain;
        case WaitForSingleObject(PI.hProcess, 50) of
          WAIT_OBJECT_0: Done := True;
        else
          if GGitCancel or (GetTickCount64 - StartTick > ATimeoutMs) then
          begin
            if Job <> 0 then
              TerminateJobObject(Job, 1) // başlatıcı + tüm alt süreçler
            else
              TerminateProcess(PI.hProcess, 1);
            Result := -2;
            Exit;
          end;
        end;
      until Done;
      Drain;
      GetExitCodeProcess(PI.hProcess, ExitCode);
      Result := Integer(ExitCode);
      AOutput := TEncoding.UTF8.GetString(Bytes.Bytes, 0, Integer(Bytes.Size));
    finally
      CloseHandle(PI.hThread);
      CloseHandle(PI.hProcess);
      CloseHandle(ReadPipe);
    end;
  finally
    // Kill-on-close: geride kalmış bir alt süreç varsa burada kapanır.
    if Job <> 0 then
      CloseHandle(Job);
    Bytes.Free;
  end;
end;

function FindRepoRoot(const ADir: string): string;
var
  D, Parent: string;
begin
  Result := '';
  D := ExcludeTrailingPathDelimiter(ADir);
  while D <> '' do
  begin
    // .git normal repoda klasör, worktree/submodule'de dosyadır
    if DirectoryExists(D + '\.git') or FileExists(D + '\.git') then
      Exit(D);
    Parent := ExcludeTrailingPathDelimiter(ExtractFileDir(D));
    if SameText(Parent, D) then
      Break;
    D := Parent;
  end;
end;

{ "a b c rest" içinde N alanı atlayıp kalanı döndürür. }
function SkipFields(const S: string; N: Integer): string;
var
  I, Count: Integer;
begin
  Count := 0;
  for I := 1 to Length(S) do
    if S[I] = ' ' then
    begin
      Inc(Count);
      if Count = N then
        Exit(Copy(S, I + 1, MaxInt));
    end;
  Result := '';
end;

{ %h TAB %ct TAB %s satırlarını çözer. }
function ParseCommits(const AOutput: string): TArray<TGitCommit>;
var
  Line: string;
  Parts: TArray<string>;
  C: TGitCommit;
begin
  Result := nil;
  for Line in AOutput.Split([#10]) do
  begin
    Parts := Line.TrimRight([#13]).Split([#9], 3);
    if Length(Parts) < 3 then
      Continue;
    C.Hash := Parts[0];
    C.Time := UnixToDateTime(StrToInt64Def(Parts[1], 0), False);
    C.Subject := Parts[2];
    Result := Result + [C];
  end;
end;

const
  LOG_FORMAT = '--format=%h%x09%ct%x09%s';

function GetGitStatus(const ADir: string; ATimeoutMs: Cardinal): TGitStatus;
var
  Exe, Output, Line, S: string;
  Code: Integer;
  Parts: TArray<string>;
  F: TGitFile;
  X, Y: Char;
begin
  Result := Default(TGitStatus);
  if (ADir = '') or not DirectoryExists(ADir) then
  begin
    Result.Error := Tx('klasör yok');
    Exit;
  end;
  Exe := FindGitExe;
  if Exe = '' then
  begin
    Result.Error := Tx('git bulunamadı');
    Exit;
  end;

  Code := RunCapture(Exe,
    '--no-optional-locks -c core.quotepath=false status --porcelain=v2 --branch',
    ADir, ATimeoutMs, Output);
  case Code of
    0: ;
    -1: begin Result.Error := Tx('git çalıştırılamadı'); Exit; end;
    -2: begin Result.Error := Tx('git zaman aşımı'); Exit; end;
  else
    // 128: git deposu değil
    Exit;
  end;

  Result.IsRepo := True;
  Result.Root := FindRepoRoot(ADir);
  for Line in Output.Split([#10]) do
  begin
    S := Line.TrimRight([#13]);
    if S = '' then
      Continue;
    if S.StartsWith('# branch.head ') then
      Result.Branch := Copy(S, Length('# branch.head ') + 1, MaxInt)
    else if S.StartsWith('# branch.upstream ') then
      Result.HasUpstream := True
    else if S.StartsWith('# branch.ab ') then
    begin
      Parts := Copy(S, Length('# branch.ab ') + 1, MaxInt).Split([' ']);
      if Length(Parts) = 2 then
      begin
        Result.Ahead := Abs(StrToIntDef(Parts[0], 0));
        Result.Behind := Abs(StrToIntDef(Parts[1], 0));
      end;
    end
    else if S[1] <> '#' then
    begin
      Inc(Result.Changes);
      F := Default(TGitFile);
      case S[1] of
        '?':
          begin
            Inc(Result.Untracked);
            F.Code := '?';
            F.Path := Copy(S, 3, MaxInt);
          end;
        'u':
          begin
            Inc(Result.Conflicts);
            F.Code := 'U';
            F.Path := SkipFields(S, 10);
          end;
        '1', '2':
          if Length(S) >= 4 then
          begin
            // "1 XY ..." : X = index, Y = çalışma ağacı; '.' değişiklik yok
            X := S[3];
            Y := S[4];
            if X <> '.' then
              Inc(Result.Staged);
            if Y <> '.' then
              Inc(Result.Modified);
            F.Staged := (X <> '.') and (Y = '.');
            if Y <> '.' then
              F.Code := Y
            else
              F.Code := X;
            if S[1] = '1' then
              F.Path := SkipFields(S, 8)
            else
            begin
              F.Path := SkipFields(S, 9);
              if Pos(#9, F.Path) > 0 then
                F.Path := Copy(F.Path, 1, Pos(#9, F.Path) - 1);
            end;
          end;
      end;
      if (F.Path <> '') and (Length(Result.Files) < MAX_FILES) then
        Result.Files := Result.Files + [F];
    end;
  end;
  if Result.Branch = '(detached)' then
    Result.Branch := 'detached HEAD';

  // Son commit'ler. Henüz commit yoksa git hata döner; önemli değil.
  if RunCapture(Exe, Format('--no-optional-locks log -%d %s', [RECENT_COMMITS, LOG_FORMAT]),
       ADir, ATimeoutMs, Output) = 0 then
    Result.Commits := ParseCommits(Output);
end;

function GitLogRange(const ADir, ARange: string; AMax: Integer): TArray<TGitCommit>;
var
  Exe, Output: string;
begin
  Result := nil;
  Exe := FindGitExe;
  if (Exe = '') or not DirectoryExists(ADir) then
    Exit;
  if RunCapture(Exe, Format('--no-optional-locks log -%d %s %s', [AMax, LOG_FORMAT, ARange]),
       ADir, 5000, Output) = 0 then
    Result := ParseCommits(Output);
end;

function GitFetch(const ADir: string; ATimeoutMs: Cardinal): string;
var
  Exe, Output: string;
  Code: Integer;
  Extra: TArray<string>;
begin
  Exe := FindGitExe;
  if Exe = '' then
    Exit(Tx('git bulunamadı'));
  if not DirectoryExists(ADir) then
    Exit(Tx('klasör yok'));
  // Hiçbir parola/istem penceresi açılmasın: kimlik bilgisi kayıtlı değilse
  // fetch sessizce başarısız olur.
  Extra := ['GIT_TERMINAL_PROMPT=0', 'GCM_INTERACTIVE=never'];
  // Kullanıcının kendi SSH ayarı (plink vb.) varsa ona dokunma.
  if (GetEnvironmentVariable('GIT_SSH_COMMAND') = '') and (GetEnvironmentVariable('GIT_SSH') = '') then
    Extra := Extra + ['GIT_SSH_COMMAND=ssh -o BatchMode=yes'];
  Code := RunCapture(Exe, '-c credential.interactive=never fetch --quiet --no-progress',
    ADir, ATimeoutMs, Output, BuildEnvBlock(Extra));
  case Code of
    0: Result := '';
    -1: Result := Tx('git çalıştırılamadı');
    -2: Result := Tx('fetch zaman aşımı');
  else
    Result := Output.Trim;
    if Result = '' then
      Result := Format(Tx('fetch başarısız (kod %d)'), [Code]);
  end;
end;

function RelativeTimeText(ATime: TDateTime): string;
var
  Mins: Int64;
begin
  if ATime = 0 then
    Exit('');
  Mins := MinutesBetween(Now, ATime);
  if Mins < 1 then
    Result := Tx('az önce')
  else if Mins < 60 then
    Result := Format(Tx('%d dk önce'), [Mins])
  else if Mins < 60 * 24 then
    Result := Format(Tx('%d saat önce'), [Mins div 60])
  else if Mins < 60 * 24 * 30 then
    Result := TxN('%d gün önce', Mins div (60 * 24))
  else if Mins < 60 * 24 * 365 then
    Result := TxN('%d ay önce', Mins div (60 * 24 * 30))
  else
    Result := TxN('%d yıl önce', Mins div (60 * 24 * 365));
end;

function TGitStatus.LastCommitSubject: string;
begin
  if Length(Commits) > 0 then
    Result := Commits[0].Subject
  else
    Result := '';
end;

function TGitStatus.LastCommitTime: TDateTime;
begin
  if Length(Commits) > 0 then
    Result := Commits[0].Time
  else
    Result := 0;
end;

function TGitStatus.ToText: string;
begin
  if not IsRepo then
  begin
    if Error <> '' then
      Result := 'git: ' + Error
    else
      Result := '';
    Exit;
  end;
  Result := Branch;
  if Changes = 0 then
    Result := Result + ' · ' + Tx('temiz')
  else
    Result := Result + ' · ' + TxN('%d değişiklik', Changes);
  if Ahead > 0 then
    Result := Result + Format(' · %d%s', [Ahead, #$2191]);   // ↑ push bekleyen
  if Behind > 0 then
    Result := Result + Format(' · %d%s', [Behind, #$2193]);  // ↓ pull bekleyen
end;

initialization
  GGitExe := ResolveGitExe;

end.
