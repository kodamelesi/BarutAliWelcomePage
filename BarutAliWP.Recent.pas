unit BarutAliWP.Recent;

{ IDE'nin "son acilan projeler" (File > Reopen > Projects) listesini registry'den
  okur, temizler ve tek tek kayit siler. Liste HKCU altinda,
  IOTAServices.GetBaseRegistryKey ile donen anahtarin "\Closed Projects" alt
  anahtarinda File_0, File_1 ... degerlerinde tutulur. Her deger
  "TBaseProject,'<yol>',1,1,1,1,1" bicimindedir; yolu tek tirnaklar arasindan
  ayiklariz. Islemler ana thread'den (panel populate / menu) cagrilir. }

interface

{ Son acilan proje yollarini, listedeki (en yeni ustte) sirayla dondurur. }
function LoadRecentProjects: TArray<string>;
{ Tum File_* degerlerini siler ("Max Closed Files" korunur). }
procedure ClearRecentProjects;
{ Verilen yola sahip kaydi listeden cikarir, kalanlari yeniden numaralandirir. }
procedure RemoveRecentProject(const APath: string);

implementation

uses
  System.SysUtils, System.Classes, System.Generics.Collections,
  System.Generics.Defaults, Winapi.Windows, System.Win.Registry, ToolsAPI;

const
  RECENT_SUBKEY = '\Closed Projects';
  VALUE_PREFIX = 'File_';

type
  TRecentEntry = record
    Index: Integer;
    Raw: string;   // registry'deki ham deger (yeniden yazarken korunur)
    Path: string;  // tek tirnaklar arasindan ayiklanmis proje yolu
  end;

{ IDE'nin taban registry anahtari, orn. "Software\Embarcadero\BDS\37.0".
  -r anahtariyla alternatif registry kullaniliyorsa onu da dogru dondurur. }
function BaseKey: string;
var
  Svc: IOTAServices;
begin
  Result := '';
  if Supports(BorlandIDEServices, IOTAServices, Svc) then
    Result := Svc.GetBaseRegistryKey;
end;

{ "TBaseProject,'D:\...\x.dproj',1,1,..." icinden ilk tek tirnak cifti
  arasindaki yolu alir. }
function ExtractQuotedPath(const AValue: string): string;
var
  P1, P2: Integer;
begin
  Result := '';
  P1 := AValue.IndexOf('''');
  if P1 < 0 then
    Exit;
  P2 := AValue.IndexOf('''', P1 + 1);
  if P2 < 0 then
    Exit;
  Result := AValue.Substring(P1 + 1, P2 - P1 - 1);
end;

{ "File_<n>" adindaki n'i dondurur; eslesmezse -1. }
function FileIndex(const AName: string): Integer;
begin
  Result := -1;
  if AName.StartsWith(VALUE_PREFIX, True) then
    if not TryStrToInt(AName.Substring(Length(VALUE_PREFIX)), Result) then
      Result := -1;
end;

{ Acik anahtardaki File_* degerlerini indekse gore sirali okur. }
function ReadEntries(AReg: TRegistry): TArray<TRecentEntry>;
var
  Names: TStringList;
  N: string;
  Idx: Integer;
  E: TRecentEntry;
  List: TList<TRecentEntry>;
begin
  List := TList<TRecentEntry>.Create;
  Names := TStringList.Create;
  try
    AReg.GetValueNames(Names);
    for N in Names do
    begin
      Idx := FileIndex(N);
      if Idx < 0 then
        Continue;
      E.Index := Idx;
      E.Raw := AReg.ReadString(N);
      E.Path := ExtractQuotedPath(E.Raw);
      List.Add(E);
    end;
    List.Sort(TComparer<TRecentEntry>.Construct(
      function(const L, R: TRecentEntry): Integer
      begin
        Result := L.Index - R.Index;
      end));
    Result := List.ToArray;
  finally
    Names.Free;
    List.Free;
  end;
end;

{ Acik anahtardaki tum File_* degerlerini siler. }
procedure DeleteAllFileValues(AReg: TRegistry);
var
  Names: TStringList;
  N: string;
begin
  Names := TStringList.Create;
  try
    AReg.GetValueNames(Names);
    for N in Names do
      if FileIndex(N) >= 0 then
        AReg.DeleteValue(N);
  finally
    Names.Free;
  end;
end;

function LoadRecentProjects: TArray<string>;
var
  Reg: TRegistry;
  Key: string;
  E: TRecentEntry;
begin
  Result := nil;
  Key := BaseKey;
  if Key = '' then
    Exit;
  Reg := TRegistry.Create(KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKeyReadOnly(Key + RECENT_SUBKEY) then
      for E in ReadEntries(Reg) do
        if E.Path <> '' then
          Result := Result + [E.Path];
  finally
    Reg.Free;
  end;
end;

procedure ClearRecentProjects;
var
  Reg: TRegistry;
  Key: string;
begin
  Key := BaseKey;
  if Key = '' then
    Exit;
  Reg := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKey(Key + RECENT_SUBKEY, False) then
      DeleteAllFileValues(Reg);
  finally
    Reg.Free;
  end;
end;

procedure RemoveRecentProject(const APath: string);
var
  Reg: TRegistry;
  Key: string;
  Entries, Kept: TArray<TRecentEntry>;
  E: TRecentEntry;
  I: Integer;
begin
  Key := BaseKey;
  if (Key = '') or (APath = '') then
    Exit;
  Reg := TRegistry.Create(KEY_READ or KEY_WRITE);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if not Reg.OpenKey(Key + RECENT_SUBKEY, False) then
      Exit;
    Entries := ReadEntries(Reg);
    Kept := nil;
    for E in Entries do
      if not SameText(E.Path, APath) then
        Kept := Kept + [E];
    if Length(Kept) = Length(Entries) then
      Exit; // yol bulunamadi, listeye dokunma
    DeleteAllFileValues(Reg);
    for I := 0 to High(Kept) do
      Reg.WriteString(VALUE_PREFIX + IntToStr(I), Kept[I].Raw);
  finally
    Reg.Free;
  end;
end;

end.
