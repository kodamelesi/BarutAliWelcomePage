unit BarutAliWP.Icons;

{ Windows shell ikonlarını (dosya ikonu, stok ikonlar, IDE image list) welcome
  page listelerinin kullandığı TImageCollection'a PNG olarak ekler. Böylece
  paket ayrı resim kaynağı taşımadan IDE ile uyumlu ikonlar gösterir.
  Ana thread'den çağrılmalıdır. }

interface

uses
  Winapi.Windows, Vcl.Graphics, Vcl.ImageCollection;

{ HICON'u koleksiyona ekler, indeksini döndürür (-1: başarısız). Icon yok edilmez. }
function AddHIcon(AImages: TImageCollection; const AName: string; AIcon: HICON): Integer;
{ Dosyanın/klasörün shell ikonunu ekler; dosya yoksa uzantıya göre genel ikon. }
function AddFileIcon(AImages: TImageCollection; const APath: string): Integer;
{ Projenin uygulama ikonunu ekler: AOverride (.ico/.exe/.dll) verilmişse o,
  yoksa dproj'daki <Icon_MainIcon>; .groupproj için gruptaki ilk projeninki.
  Bulunamazsa -1 döner. }
function AddProjectIcon(AImages: TImageCollection; const AProjectPath, AOverride: string): Integer;
{ "Ekle" satırlarının ikonu (pakete gömülü Assets\AddButton.png). }
function AddPlusIcon(AImages: TImageCollection): Integer;
{ SIID_* stok ikonunu ekler. }
function AddStockIcon(AImages: TImageCollection; AStockId: Integer): Integer;
{ Panel başlığı için stok ikondan TWICImage üretir (nil: başarısız). }
function StockIconGraphic(AStockId: Integer): TGraphic;

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, System.RegularExpressions,
  Winapi.ShellAPI, Winapi.ShlObj, Winapi.Wincodec,
  BarutAliWP.Assets;

function HIconToWic(AIcon: HICON): TWICImage;
var
  Bmp: IWICBitmap;
begin
  Result := nil;
  if (AIcon = 0) or (TWICImage.ImagingFactory = nil) then
    Exit;
  if Failed(TWICImage.ImagingFactory.CreateBitmapFromHICON(AIcon, Bmp)) then
    Exit;
  Result := TWICImage.Create;
  Result.Handle := Bmp;
  Result.ImageFormat := wifPng;
end;

var
  GNameCounter: Integer = 0;

function AddHIcon(AImages: TImageCollection; const AName: string; AIcon: HICON): Integer;
var
  Img: TWICImage;
  MS: TMemoryStream;
  UniqueName: string;
begin
  Result := -1;
  Img := HIconToWic(AIcon);
  if Img = nil then
    Exit;
  MS := TMemoryStream.Create;
  try
    try
      Img.SaveToStream(MS);
      MS.Position := 0;
      // Add() aynı isimli kaydı tekrar kullanır; her resme benzersiz ad veriyoruz.
      Inc(GNameCounter);
      UniqueName := Format('%s#%d', [AName, GNameCounter]);
      AImages.Add(UniqueName, MS);
      Result := AImages.GetIndexByName(UniqueName);
    except
      Result := -1;
    end;
  finally
    MS.Free;
    Img.Free;
  end;
end;

function AddFileIcon(AImages: TImageCollection; const APath: string): Integer;
var
  Info: TSHFileInfo;
  Flags, Attr: UINT;
begin
  Result := -1;
  Flags := SHGFI_ICON or SHGFI_LARGEICON;
  Attr := 0;
  if not FileExists(APath) and not DirectoryExists(APath) then
  begin
    Flags := Flags or SHGFI_USEFILEATTRIBUTES;
    if ExtractFileExt(APath) = '' then
      Attr := FILE_ATTRIBUTE_DIRECTORY
    else
      Attr := FILE_ATTRIBUTE_NORMAL;
  end;
  FillChar(Info, SizeOf(Info), 0);
  if SHGetFileInfo(PChar(APath), Attr, Info, SizeOf(Info), Flags) = 0 then
    Exit;
  try
    Result := AddHIcon(AImages, APath, Info.hIcon);
  finally
    DestroyIcon(Info.hIcon);
  end;
end;

const
  PROJECT_ICON_SIZE = 48;

{ .ico dosyasından ya da .exe/.dll'in ilk ikon kaynağından büyük boy ikon yükler. }
function LoadIconFile(const AFile: string): HICON;
var
  Ext: string;
  Large, Small: HICON;
begin
  Result := 0;
  if not FileExists(AFile) then
    Exit;
  Ext := LowerCase(ExtractFileExt(AFile));
  if Ext = '.ico' then
    Result := LoadImage(0, PChar(AFile), IMAGE_ICON, PROJECT_ICON_SIZE,
      PROJECT_ICON_SIZE, LR_LOADFROMFILE)
  else if (Ext = '.exe') or (Ext = '.dll') then
  begin
    Large := 0;
    Small := 0;
    if SHDefExtractIcon(PChar(AFile), 0, 0, Large, Small,
         MakeLong(PROJECT_ICON_SIZE, 16)) = S_OK then
    begin
      Result := Large;
      if Small <> 0 then
        DestroyIcon(Small);
    end;
  end;
end;

{ Dosyadaki eşleşen tüm değerleri (belge sırasıyla) döndürür. Makro ayıklama
  çağırana bırakılır. }
function AllXmlValues(const AText, APattern: string): TArray<string>;
var
  M: TMatch;
  V: string;
begin
  Result := [];
  for M in TRegEx.Matches(AText, APattern, [roIgnoreCase]) do
    if M.Groups.Count > 1 then
    begin
      V := Trim(M.Groups[1].Value);
      if V <> '' then
        Result := Result + [V];
    end;
end;

{ Projenin ikon dosyasını bulur. dproj'daki Icon_MainIcon yolları bazen dproj
  klasörüne, bazen repo köküne (üst klasöre) göre yazılır ve dproj onlarca
  (config × platform) kayıt içerebilir; bu yüzden her değeri sırayla, dproj
  klasöründen başlayıp üst klasörlere ve salt dosya adına göre deneriz ve
  GERÇEKTEN VAR OLAN ilk dosyayı döndürürüz. groupproj için alt projeleri
  sırayla dener. Bulamazsa '' döner (çağıran genel ikona düşer). }
function ResolveProjectIconFile(const AProjectPath: string; ADepth: Integer = 0): string;
var
  Text, Dir, Raw, Value, Cand, BaseDir, Parent, ProjName: string;
  I: Integer;
begin
  Result := '';
  if (ADepth > 3) or not FileExists(AProjectPath) then
    Exit;
  try
    Text := TFile.ReadAllText(AProjectPath);
  except
    Exit;
  end;
  Dir := ExtractFilePath(AProjectPath);
  ProjName := ChangeFileExt(ExtractFileName(AProjectPath), '');
  if SameText(ExtractFileExt(AProjectPath), '.groupproj') then
  begin
    for Value in AllXmlValues(Text, '<Projects\s+Include="([^"]+)"') do
      if Pos('$(', Value) = 0 then
      begin
        Result := ResolveProjectIconFile(TPath.GetFullPath(TPath.Combine(Dir, Value)), ADepth + 1);
        if Result <> '' then
          Exit;
      end;
    Exit;
  end;
  for Raw in AllXmlValues(Text, '<Icon_MainIcon>([^<]+)</Icon_MainIcon>') do
  try
    // $(ProjectName) sık kullanılır (ör. MAUI/FMX artwork); onu açarız,
    // $(BDS) gibi başka bir makro kalırsa bu değeri atlarız.
    Value := StringReplace(Raw, '$(ProjectName)', ProjName, [rfReplaceAll, rfIgnoreCase]);
    if Pos('$(', Value) > 0 then
      Continue;
    if TPath.IsPathRooted(Value) then
    begin
      if FileExists(Value) then
        Exit(TPath.GetFullPath(Value));
      Continue;
    end;
    BaseDir := ExcludeTrailingPathDelimiter(Dir);
    for I := 0 to 3 do
    begin
      if BaseDir = '' then
        Break;
      Cand := TPath.GetFullPath(TPath.Combine(BaseDir, Value));
      if FileExists(Cand) then
        Exit(Cand);
      Parent := ExtractFileDir(BaseDir);
      if (Parent = '') or SameText(Parent, BaseDir) then
        Break;
      BaseDir := Parent;
    end;
    // Son çare: yalnızca dosya adı, dproj klasöründe.
    Cand := TPath.GetFullPath(TPath.Combine(Dir, ExtractFileName(Value)));
    if FileExists(Cand) then
      Exit(Cand);
  except
    // bozuk/aşırı uzun yol: sıradaki değere geç
  end;
end;

{ .ico dosyasını kendimiz ayrıştırırız: modern ikonlar PNG sıkıştırmalı girişler
  içerir ve LoadImage bunları her zaman açamaz. PROJECT_ICON_SIZE'a en yakın
  (tercihen daha büyük) giriş seçilir; PNG ise doğrudan koleksiyona eklenir,
  BMP ise CreateIconFromResourceEx ile HICON'a çevrilir. }
function AddIcoFile(AImages: TImageCollection; const AFile: string): Integer;
type
  TIcoDirEntry = packed record
    Width, Height, ColorCount, Reserved: Byte;
    Planes, BitCount: Word;
    BytesInRes, ImageOffset: Cardinal;
  end;
var
  Data: TBytes;
  Count, I, Best, Size, BestSize, BestBits, Bits: Integer;
  Entry: TIcoDirEntry;
  Entries: array of TIcoDirEntry;
  MS: TMemoryStream;
  Icon: HICON;
  Name: string;

  function Score(ASize: Integer): Integer;
  begin
    // Hedefe eşit veya büyük olanlar tercih edilir (küçültmek büyütmekten iyi).
    if ASize >= PROJECT_ICON_SIZE then
      Result := ASize - PROJECT_ICON_SIZE
    else
      Result := (PROJECT_ICON_SIZE - ASize) * 4;
  end;

begin
  Result := -1;
  try
    Data := TFile.ReadAllBytes(AFile);
  except
    Exit;
  end;
  if (Length(Data) < 6) or (PWord(@Data[2])^ <> 1) then
    Exit;
  Count := PWord(@Data[4])^;
  if (Count = 0) or (Length(Data) < 6 + Count * SizeOf(TIcoDirEntry)) then
    Exit;
  SetLength(Entries, Count);
  Best := -1;
  BestSize := 0;
  BestBits := 0;
  for I := 0 to Count - 1 do
  begin
    Move(Data[6 + I * SizeOf(TIcoDirEntry)], Entry, SizeOf(Entry));
    Entries[I] := Entry;
    if (Int64(Entry.ImageOffset) + Entry.BytesInRes > Length(Data)) or (Entry.BytesInRes = 0) then
      Continue;
    Size := Entry.Width;
    if Size = 0 then
      Size := 256;
    Bits := Entry.BitCount;
    if (Best < 0) or (Score(Size) < Score(BestSize)) or
       ((Score(Size) = Score(BestSize)) and (Bits > BestBits)) then
    begin
      Best := I;
      BestSize := Size;
      BestBits := Bits;
    end;
  end;
  if Best < 0 then
    Exit;

  Entry := Entries[Best];
  Inc(GNameCounter);
  Name := Format('%s#%d', [AFile, GNameCounter]);
  // PNG imzası: 89 50 4E 47
  if (Entry.BytesInRes > 8) and (Data[Entry.ImageOffset] = $89) and
     (Data[Entry.ImageOffset + 1] = $50) and (Data[Entry.ImageOffset + 2] = $4E) then
  begin
    MS := TMemoryStream.Create;
    try
      MS.WriteBuffer(Data[Entry.ImageOffset], Entry.BytesInRes);
      MS.Position := 0;
      try
        AImages.Add(Name, MS);
        Result := AImages.GetIndexByName(Name);
      except
        Result := -1;
      end;
    finally
      MS.Free;
    end;
    Exit;
  end;

  Icon := CreateIconFromResourceEx(@Data[Entry.ImageOffset], Entry.BytesInRes, True,
    $00030000, BestSize, BestSize, LR_DEFAULTCOLOR);
  if Icon = 0 then
    Exit;
  try
    Result := AddHIcon(AImages, AFile, Icon);
  finally
    DestroyIcon(Icon);
  end;
end;

function AddProjectIcon(AImages: TImageCollection; const AProjectPath, AOverride: string): Integer;
var
  IconFile: string;
  Icon: HICON;
begin
  Result := -1;
  IconFile := AOverride;
  if IconFile = '' then
    IconFile := ResolveProjectIconFile(AProjectPath)
  else if not TPath.IsPathRooted(IconFile) then
    IconFile := TPath.GetFullPath(TPath.Combine(ExtractFilePath(AProjectPath), IconFile));
  if SameText(ExtractFileExt(IconFile), '.ico') then
  begin
    Result := AddIcoFile(AImages, IconFile);
    if Result >= 0 then
      Exit;
  end;
  Icon := LoadIconFile(IconFile);
  if Icon = 0 then
    Exit;
  try
    Result := AddHIcon(AImages, IconFile, Icon);
  finally
    DestroyIcon(Icon);
  end;
end;

{ Pakete gömülü Assets\AddButton.png'yi (48x48 RGBA) koleksiyona ekler. }
function AddPlusIcon(AImages: TImageCollection): Integer;
var
  MS: TMemoryStream;
  UniqueName: string;
begin
  MS := TMemoryStream.Create;
  try
    MS.WriteBuffer(ADD_BUTTON_PNG[0], Length(ADD_BUTTON_PNG));
    MS.Position := 0;
    Inc(GNameCounter);
    UniqueName := Format('add#%d', [GNameCounter]);
    try
      AImages.Add(UniqueName, MS);
      Result := AImages.GetIndexByName(UniqueName);
    except
      Result := -1;
    end;
  finally
    MS.Free;
  end;
end;

function GetStockHIcon(AStockId: Integer): HICON;
var
  Info: TSHStockIconInfo;
begin
  FillChar(Info, SizeOf(Info), 0);
  Info.cbSize := SizeOf(Info);
  if Succeeded(SHGetStockIconInfo(AStockId, SHGSI_ICON or SHGSI_LARGEICON, Info)) then
    Result := Info.hIcon
  else
    Result := 0;
end;

function AddStockIcon(AImages: TImageCollection; AStockId: Integer): Integer;
var
  Icon: HICON;
begin
  Icon := GetStockHIcon(AStockId);
  if Icon = 0 then
    Exit(-1);
  try
    Result := AddHIcon(AImages, 'stock' + IntToStr(AStockId), Icon);
  finally
    DestroyIcon(Icon);
  end;
end;

function StockIconGraphic(AStockId: Integer): TGraphic;
var
  Icon: HICON;
begin
  Icon := GetStockHIcon(AStockId);
  try
    Result := HIconToWic(Icon);
  finally
    if Icon <> 0 then
      DestroyIcon(Icon);
  end;
end;

end.
