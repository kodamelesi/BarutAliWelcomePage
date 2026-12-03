unit BarutAliWP.Config;

{ Welcome page panellerinin ayar dosyası:
    %APPDATA%\BarutAli\WelcomePage\config.json
  Dosya yoksa ilk açılışta varsayılan içerikle oluşturulur. Yollar ve
  hedefler içinde %ORTAM_DEGISKENI% kullanılabilir; böylece dosya ekipte
  paylaşılabilir. }

interface

type
  TWPProject = record
    Name: string;
    Path: string;   // .groupproj / .dproj / .dpk
    Repo: string;   // git klasörü; boşsa Path'in klasörü kullanılır
    Icon: string;   // .ico/.exe; boşsa dproj'daki Icon_MainIcon kullanılır
    ConfigIndex: Integer; // "projects" dizisindeki sırası (düzenleme için)
    function RepoDir: string;
  end;

  TWPConfig = record
    Projects: TArray<TWPProject>;
    AutoFetchMinutes: Integer; // 0: otomatik fetch kapalı
    WatchRepos: Boolean;       // repo klasörlerindeki değişiklikleri izle
    Error: string;        // okuma hatası varsa açıklaması
  end;

function ConfigFileName: string;
{ Eski "ELAS" ayar klasöründeki config.json'u yeni klasöre bir kez taşır. }
procedure MigrateLegacyConfig;
{ Dosya yoksa (eski ayarı taşıyarak ya da varsayılan içerikle) oluşturur. }
procedure EnsureConfigFile;
function LoadConfig: TWPConfig;
function ExpandEnv(const S: string): string;

const
  KEY_PROJECTS = 'projects';
  MAX_FETCH_MINUTES = 24 * 60;

{ Ayar dosyasını değiştirme işlemleri. Hepsi dosyayı okur, JSON üzerinde
  yerinde değiştirir (diğer anahtarlar ve %DEĞİŞKEN%li yollar korunur) ve
  girintili olarak geri yazar. Başarılıysa '' döner, yoksa hata metni.
  İlk yazımdan önce bir kez config.json.bak yedeği alınır (// yorum satırları
  JSON'da saklanamadığı için ilk kayıtta kaybolur). }
function AddProject(const AName, APath: string): string;
{ AMatch: kaydın yolu ("path", ortam değişkenleri açılmış); dosya
  panel yenilenmeden elle değiştirildiyse yanlış kayda dokunulmasın diye. }
function RemoveEntry(const AKey: string; AIndex: Integer; const AMatch: string): string;
function MoveEntry(const AKey: string; AIndex, ADelta: Integer; const AMatch: string): string;
{ AValue boşsa alan silinir. }
function SetEntryField(const AKey: string; AIndex: Integer; const AMatch, AField,
  AValue: string): string;
{ "language" anahtarını yazar ('tr', 'en', ..., 'auto'); anahtar yerinde
  güncellenir, yoksa eklenir. }
function SetLanguageSetting(const ACode: string): string;
{ Yol (ortam değişkenleri açılmış hâliyle) listede var mı? }
function ProjectExists(const APath: string): Boolean;

implementation

uses
  System.SysUtils, System.IOUtils, System.JSON, System.Math, Winapi.Windows, BarutAliWP.Lang;

{ İlk açılışta yazılan örnek içerik; yorumlar aktif dilde. }
function DefaultConfig: string;
begin
  Result :=
    '{' + sLineBreak +
    '  "projects": [' + sLineBreak +
    '    // { "name": "ERP", "path": "D:\\Projeler\\ERP\\ERP.groupproj" },' + sLineBreak +
    '    // { "name": "' + Tx('Rapor modülü') +
      '", "path": "D:\\Projeler\\Rapor\\Rapor.dproj", "repo": "D:\\Projeler" }' + sLineBreak +
    '  ],' + sLineBreak +
    '  // ' + Tx('arayüz dili: "tr", "en", "de", "ru", "pt" ya da "auto" (Windows diline göre)') + sLineBreak +
    '  "language": "auto",' + sLineBreak +
    '  // ' + Tx('otomatik fetch aralığı (dakika); 0: kapalı') + sLineBreak +
    '  "autoFetchMinutes": 15,' + sLineBreak +
    '  // ' + Tx('repo klasörlerindeki değişiklikleri anında yansıt') + sLineBreak +
    '  "watchRepos": true' + sLineBreak +
    '}' + sLineBreak;
end;

function ExpandEnv(const S: string): string;
var
  Len: DWORD;
begin
  if Pos('%', S) = 0 then
    Exit(S);
  Len := ExpandEnvironmentStrings(PChar(S), nil, 0);
  if Len = 0 then
    Exit(S);
  SetLength(Result, Len);
  ExpandEnvironmentStrings(PChar(S), PChar(Result), Len);
  SetLength(Result, Len - 1);
end;

function TWPProject.RepoDir: string;
begin
  if Repo <> '' then
    Result := Repo
  else
    Result := ExtractFileDir(Path);
end;

function ConfigFileName: string;
begin
  Result := TPath.Combine(TPath.Combine(ExpandEnv('%APPDATA%'), 'BarutAli\WelcomePage'),
    'config.json');
end;

{ Eklenti önceden "ELAS Welcome Page" adıyla dağıtıldı; ayarları
  %APPDATA%\ELAS\WelcomePage altındaydı. Yeni klasörde ayar yoksa eski
  config.json (ve yedeği) bir kez kopyalanır; eski klasöre dokunulmaz. }
procedure MigrateLegacyConfig;
const
  FILES: array[0..1] of string = ('config.json', 'config.json.bak');
var
  NewDir, OldDir, F: string;
begin
  try
    NewDir := ExtractFileDir(ConfigFileName);
    if TFile.Exists(TPath.Combine(NewDir, 'config.json')) then
      Exit;
    OldDir := TPath.Combine(ExpandEnv('%APPDATA%'), 'ELAS\WelcomePage');
    if not TFile.Exists(TPath.Combine(OldDir, 'config.json')) then
      Exit;
    ForceDirectories(NewDir);
    for F in FILES do
      if TFile.Exists(TPath.Combine(OldDir, F)) and
         not TFile.Exists(TPath.Combine(NewDir, F)) then
        TFile.Copy(TPath.Combine(OldDir, F), TPath.Combine(NewDir, F));
  except
    // taşınamazsa varsayılan ayarlarla devam edilir
  end;
end;

procedure EnsureConfigFile;
var
  FN: string;
begin
  MigrateLegacyConfig;
  FN := ConfigFileName;
  if TFile.Exists(FN) then
    Exit;
  ForceDirectories(ExtractFileDir(FN));
  TFile.WriteAllText(FN, DefaultConfig, TEncoding.UTF8);
end;

{ JSON standardı yorum satırına izin vermez; elle düzenlemeyi kolaylaştırmak
  için satır başındaki // yorumlarını ayrıştırmadan önce atıyoruz. }
function StripLineComments(const S: string): string;
var
  Lines: TArray<string>;
  SB: TStringBuilder;
  L: string;
begin
  Lines := S.Split([#10]);
  SB := TStringBuilder.Create;
  try
    for L in Lines do
      if not L.TrimLeft.StartsWith('//') then
        SB.Append(L).Append(#10);
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function Str(const AObj: TJSONObject; const AName: string): string;
var
  V: TJSONValue;
begin
  V := AObj.GetValue(AName);
  if (V <> nil) and not (V is TJSONNull) then
    Result := V.Value
  else
    Result := '';
end;

function LoadConfig: TWPConfig;
var
  Root: TJSONValue;
  Obj: TJSONObject;
  Arr: TJSONArray;
  Item: TJSONValue;
  P: TWPProject;
  I: Integer;
begin
  Result := Default(TWPConfig);
  Result.AutoFetchMinutes := 15;
  Result.WatchRepos := True;
  try
    EnsureConfigFile;
    Root := TJSONObject.ParseJSONValue(
      StripLineComments(TFile.ReadAllText(ConfigFileName, TEncoding.UTF8)), False, True);
  except
    on E: Exception do
    begin
      Result.Error := E.Message;
      Exit;
    end;
  end;

  try
    if not (Root is TJSONObject) then
    begin
      Result.Error := Tx('Kök eleman bir JSON nesnesi değil.');
      Exit;
    end;
    Obj := TJSONObject(Root);

    if Obj.TryGetValue<TJSONArray>(KEY_PROJECTS, Arr) then
      for I := 0 to Arr.Count - 1 do
        if Arr.Items[I] is TJSONObject then
        begin
          Item := Arr.Items[I];
          P.ConfigIndex := I;
          P.Name := Str(TJSONObject(Item), 'name');
          P.Path := ExpandEnv(Str(TJSONObject(Item), 'path'));
          P.Repo := ExpandEnv(Str(TJSONObject(Item), 'repo'));
          P.Icon := ExpandEnv(Str(TJSONObject(Item), 'icon'));
          if P.Name = '' then
            P.Name := ChangeFileExt(ExtractFileName(P.Path), '');
          if P.Path <> '' then
            Result.Projects := Result.Projects + [P];
        end;

    if Obj.GetValue('autoFetchMinutes') is TJSONNumber then
      // En fazla bir gün: timer aralığı (ms) taşmasın.
      Result.AutoFetchMinutes := EnsureRange(
        TJSONNumber(Obj.GetValue('autoFetchMinutes')).AsInt, 0, MAX_FETCH_MINUTES);
    if Obj.GetValue('watchRepos') is TJSONBool then
      Result.WatchRepos := TJSONBool(Obj.GetValue('watchRepos')).AsBoolean;
  finally
    Root.Free;
  end;
end;

{ ----------------------------------------------------------- yazma işlemleri }

type
  TConfigEdit = reference to procedure(ARoot: TJSONObject);

function ModifyConfig(const AEdit: TConfigEdit): string;
var
  FN, Text: string;
  Root: TJSONValue;
begin
  Result := '';
  FN := ConfigFileName;
  try
    EnsureConfigFile;
    if not TFile.Exists(FN + '.bak') then
      TFile.Copy(FN, FN + '.bak');
    Text := TFile.ReadAllText(FN, TEncoding.UTF8);
    Root := TJSONObject.ParseJSONValue(StripLineComments(Text), False, True);
    try
      if not (Root is TJSONObject) then
        raise Exception.Create(Tx('Ayar dosyasının kökü bir JSON nesnesi değil.'));
      AEdit(TJSONObject(Root));
      TFile.WriteAllText(FN, TJSONObject(Root).Format(2) + sLineBreak, TEncoding.UTF8);
    finally
      Root.Free;
    end;
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

function GetArray(ARoot: TJSONObject; const AKey: string): TJSONArray;
begin
  if not ARoot.TryGetValue<TJSONArray>(AKey, Result) then
  begin
    ARoot.RemovePair(AKey).Free;
    Result := TJSONArray.Create;
    ARoot.AddPair(AKey, Result);
  end;
end;

function CheckIndex(AArr: TJSONArray; AIndex: Integer; const AMatch: string): TJSONObject;
var
  Actual: string;
begin
  if (AIndex >= 0) and (AIndex < AArr.Count) and (AArr.Items[AIndex] is TJSONObject) then
  begin
    Result := TJSONObject(AArr.Items[AIndex]);
    Actual := Str(Result, 'path');
    if (AMatch = '') or SameText(ExpandEnv(Actual), AMatch) then
      Exit;
  end;
  raise Exception.Create(Tx('Kayıt ayar dosyasında bulunamadı; dosya başka yerde değişmiş olabilir. Liste yenilendi, tekrar deneyin.'));
end;

function AddProject(const AName, APath: string): string;
begin
  Result := ModifyConfig(
    procedure(ARoot: TJSONObject)
    var
      O: TJSONObject;
    begin
      O := TJSONObject.Create;
      O.AddPair('name', AName);
      O.AddPair('path', APath);
      GetArray(ARoot, KEY_PROJECTS).AddElement(O);
    end);
end;

function RemoveEntry(const AKey: string; AIndex: Integer; const AMatch: string): string;
begin
  Result := ModifyConfig(
    procedure(ARoot: TJSONObject)
    var
      Arr: TJSONArray;
    begin
      Arr := GetArray(ARoot, AKey);
      CheckIndex(Arr, AIndex, AMatch);
      Arr.Remove(AIndex).Free;
    end);
end;

{ TJSONArray'de ekleme/yer değiştirme olmadığından dizi kopyalarla yeniden kurulur. }
function MoveEntry(const AKey: string; AIndex, ADelta: Integer; const AMatch: string): string;
begin
  Result := ModifyConfig(
    procedure(ARoot: TJSONObject)
    var
      Arr, NewArr: TJSONArray;
      Order: TArray<Integer>;
      I, Target, Tmp: Integer;
    begin
      Arr := GetArray(ARoot, AKey);
      CheckIndex(Arr, AIndex, AMatch);
      // Hedef: ADelta yönündeki bir sonraki nesne (yorum/boş öğeler atlanır)
      Target := AIndex;
      repeat
        Inc(Target, Sign(ADelta));
      until (Target < 0) or (Target >= Arr.Count) or (Arr.Items[Target] is TJSONObject);
      if (Target < 0) or (Target >= Arr.Count) then
        Exit; // zaten başta/sonda
      SetLength(Order, Arr.Count);
      for I := 0 to High(Order) do
        Order[I] := I;
      Tmp := Order[AIndex];
      Order[AIndex] := Order[Target];
      Order[Target] := Tmp;
      NewArr := TJSONArray.Create;
      for I in Order do
        NewArr.AddElement(TJSONValue(Arr.Items[I].Clone));
      // Anahtarın yerini korumak için değer yerinde değiştirilir.
      ARoot.Get(AKey).JsonValue := NewArr;
    end);
end;

function SetEntryField(const AKey: string; AIndex: Integer; const AMatch, AField,
  AValue: string): string;
begin
  Result := ModifyConfig(
    procedure(ARoot: TJSONObject)
    var
      O: TJSONObject;
    begin
      O := CheckIndex(GetArray(ARoot, AKey), AIndex, AMatch);
      O.RemovePair(AField).Free;
      if AValue <> '' then
        O.AddPair(AField, AValue);
    end);
end;

function SetLanguageSetting(const ACode: string): string;
begin
  Result := ModifyConfig(
    procedure(ARoot: TJSONObject)
    var
      Pair: TJSONPair;
    begin
      Pair := ARoot.Get('language');
      if Pair <> nil then
        Pair.JsonValue := TJSONString.Create(ACode) // eskisini serbest bırakır
      else
        ARoot.AddPair('language', ACode);
    end);
end;

function ProjectExists(const APath: string): Boolean;
var
  P: TWPProject;
begin
  for P in LoadConfig.Projects do
    if SameText(ExpandFileName(P.Path), ExpandFileName(APath)) then
      Exit(True);
  Result := False;
end;

end.
