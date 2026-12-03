unit BarutAliWP.Lang;

{ Dil desteği. Kaynak metinler Türkçedir ve sözlükte ANAHTAR olarak kullanılır:
  Tx('Proje ekle…') aktif dildeki karşılığı döndürür. Çeviri yoksa İngilizceye,
  o da yoksa Türkçe metnin kendisine düşer; böylece eksik bir çeviri arayüzü
  bozmaz. Biçim dizgilerinde (%s, %d) yer tutucular çevirilerde korunur:
  Format(Tx('Değişen dosyalar (%d)'), [N]). Sayıya göre tekil/çoğul değişen
  metinler için TxN('%d gün önce', N) kullanılır (tekil biçimler AddOne'da).

  Aktif dil paket yüklenirken belirlenir:
    1. config.json'daki "language" ("tr", "en", "de", "ru", "pt"),
    2. yoksa ya da "auto" ise Windows arayüz dili,
    3. desteklenmeyen bir dilse İngilizce.
  Panellerdeki "Dil / Language" menüsü ApplyLanguage ile dili oturum içinde
  hemen değiştirir (ayar config.json'a da yazılır).

  Sözlük yüklemede kurulur, sonra yalnızca okunur. Aktif dil değişebildiği
  için Tx/TxN onu bir kez okur; arka plan git thread'lerinden çağrılmaları
  güvenlidir. }

interface

type
  TWPLang = (wlTR, wlEN, wlDE, wlRU, wlPT);

{ Türkçe kaynak metni aktif dile çevirir. }
function Tx(const S: string): string;
{ Sayılı metin: Format(Tx(S), [N]), ama N tekil sayılıyorsa (çoğu dilde
  N = 1; Rusçada 1, 21, 31…) dilin tekil biçimi kullanılır. Türkçede sayıdan
  sonra isim tekil kaldığı için kaynak metin tek biçimlidir. }
function TxN(const S: string; N: Integer): string;
function ActiveLang: TWPLang;

{ config.json'daki dil ayarı: 'tr', 'en', ... ya da 'auto' (yoksa/boşsa). }
function ConfiguredLanguage: string;
{ Aktif dili hemen değiştirir; 'auto' Windows dilini seçer. config.json'a
  yazmaz (bkz. BarutAliWP.Config.SetLanguageSetting). }
procedure ApplyLanguage(const ACode: string);

const
  LANG_AUTO = 'auto';
  LANG_CODES: array[TWPLang] of string = ('tr', 'en', 'de', 'ru', 'pt');
  { Dil seçim menüsünde her dil kendi adıyla görünür. }
  LANG_NAMES: array[TWPLang] of string = ('Türkçe', 'English', 'Deutsch',
    'Русский', 'Português');

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, System.RegularExpressions,
  System.Generics.Collections, Winapi.Windows, BarutAliWP.Config;

var
  GActive: TWPLang = wlTR;
  { Türkçe anahtar -> [EN, DE, RU, PT] }
  GTable: TDictionary<string, TArray<string>> = nil;
  { Sayılı anahtarların tekil biçimleri -> [EN, DE, RU, PT]; boşsa çoğul
    (GTable) biçimi kullanılır. }
  GOne: TDictionary<string, TArray<string>> = nil;

function ActiveLang: TWPLang;
begin
  Result := GActive;
end;

{ ALang dilinde çeviri. Dil parametre olarak alınır: ana thread aktif dili
  değiştirirken arka plan thread'i yarı yolda farklı bir dil görmesin. }
function TxIn(const S: string; ALang: TWPLang): string;
var
  Arr: TArray<string>;
begin
  Result := S;
  if (ALang = wlTR) or (GTable = nil) or not GTable.TryGetValue(S, Arr) then
    Exit;
  // Arr: [EN, DE, RU, PT]  ->  indeks = Ord(dil) - 1
  if Arr[Ord(ALang) - 1] <> '' then
    Result := Arr[Ord(ALang) - 1]
  else if Arr[0] <> '' then
    Result := Arr[0];
end;

function Tx(const S: string): string;
begin
  Result := TxIn(S, GActive);
end;

function IsSingular(N: Integer; ALang: TWPLang): Boolean;
begin
  if ALang = wlRU then
    Result := (Abs(N) mod 10 = 1) and (Abs(N) mod 100 <> 11)
  else
    Result := Abs(N) = 1;
end;

function TxN(const S: string; N: Integer): string;
var
  Arr: TArray<string>;
  Fmt: string;
  L: TWPLang;
begin
  L := GActive;
  Fmt := TxIn(S, L);
  if (L <> wlTR) and IsSingular(N, L) and (GOne <> nil) and
     GOne.TryGetValue(S, Arr) and (Arr[Ord(L) - 1] <> '') then
    Fmt := Arr[Ord(L) - 1];
  Result := Format(Fmt, [N]);
end;

function CodeToLang(const ACode: string; out ALang: TWPLang): Boolean;
var
  L: TWPLang;
  C: string;
begin
  C := LowerCase(Trim(ACode));
  // "pt-BR", "en_US" gibi biçimleri de kabul et
  if Length(C) > 2 then
    C := Copy(C, 1, 2);
  for L := Low(TWPLang) to High(TWPLang) do
    if C = LANG_CODES[L] then
    begin
      ALang := L;
      Exit(True);
    end;
  Result := False;
end;

{ Windows arayüz dilinin birincil dil kimliğine göre. }
function WindowsLang: TWPLang;
begin
  case GetUserDefaultUILanguage and $3FF of
    $1F: Result := wlTR; // LANG_TURKISH
    $07: Result := wlDE; // LANG_GERMAN
    $19: Result := wlRU; // LANG_RUSSIAN
    $16: Result := wlPT; // LANG_PORTUGUESE
  else
    Result := wlEN;
  end;
end;

{ config.json'daki "language" değerini, // yorum satırlarını atlayarak okur.
  Config birimini (LoadConfig) kullanmayız: o da Tx() çağırır. }
function ConfigLanguage: string;
var
  Lines: TArray<string>;
  Line: string;
  M: TMatch;
begin
  Result := '';
  try
    if not TFile.Exists(ConfigFileName) then
      Exit;
    Lines := TFile.ReadAllLines(ConfigFileName, TEncoding.UTF8);
  except
    Exit;
  end;
  for Line in Lines do
  begin
    if Line.TrimLeft.StartsWith('//') then
      Continue;
    M := TRegEx.Match(Line, '"language"\s*:\s*"([^"]*)"', [roIgnoreCase]);
    if M.Success then
      Exit(M.Groups[1].Value);
  end;
end;

function ConfiguredLanguage: string;
begin
  Result := LowerCase(Trim(ConfigLanguage));
  if Result = '' then
    Result := LANG_AUTO;
end;

procedure ApplyLanguage(const ACode: string);
var
  L: TWPLang;
begin
  if (ACode = '') or SameText(ACode, LANG_AUTO) then
    L := WindowsLang
  else if not CodeToLang(ACode, L) then
    L := wlEN; // tanınmayan açık kod: İngilizce (belgelenen davranış)
  GActive := L; // tek atama: okuyan thread ya eskiyi ya yeniyi görür
end;

procedure ResolveLanguage;
begin
  // Eski ELAS klasöründen taşınacak ayar varsa dil de oradan okunsun.
  MigrateLegacyConfig;
  ApplyLanguage(ConfigLanguage);
end;

procedure Add(const ATR, AEN, ADE, ARU, APT: string);
begin
  GTable.AddOrSetValue(ATR, [AEN, ADE, ARU, APT]);
end;

{ Sayılı anahtarın tekil biçimleri; çoğul biçim aynı anahtarla Add'de. }
procedure AddOne(const ATR, AEN, ADE, ARU, APT: string);
begin
  GOne.AddOrSetValue(ATR, [AEN, ADE, ARU, APT]);
end;

procedure BuildTable;
begin
  GTable := TDictionary<string, TArray<string>>.Create;
  GOne := TDictionary<string, TArray<string>>.Create;

  // --- Panel adları
  Add('Favori Projelerim', 'My Favorite Projects', 'Meine Lieblingsprojekte',
    'Избранные проекты', 'Meus Projetos Favoritos');
  Add('Son Açılan Projeler', 'Recent Projects', 'Zuletzt geöffnete Projekte',
    'Недавние проекты', 'Projetos Recentes');

  // --- Genel diyaloglar
  Add('Açılamadı:', 'Could not open:', 'Konnte nicht geöffnet werden:',
    'Не удалось открыть:', 'Não foi possível abrir:');
  Add('Bulunamadı:', 'Not found:', 'Nicht gefunden:', 'Не найдено:', 'Não encontrado:');
  Add('Ayar dosyası güncellenemedi:', 'Could not update the settings file:',
    'Einstellungsdatei konnte nicht aktualisiert werden:',
    'Не удалось обновить файл настроек:',
    'Não foi possível atualizar o arquivo de configurações:');
  Add('Ayar dosyası okunamadı', 'Could not read the settings file',
    'Einstellungsdatei konnte nicht gelesen werden',
    'Не удалось прочитать файл настроек',
    'Não foi possível ler o arquivo de configurações');
  Add('Listede görünecek ad:', 'Name shown in the list:',
    'In der Liste angezeigter Name:', 'Имя в списке:', 'Nome exibido na lista:');
  Add('Proje dosyası bulunamadı:', 'Project file not found:',
    'Projektdatei nicht gefunden:', 'Файл проекта не найден:',
    'Arquivo de projeto não encontrado:');
  Add('Tüm dosyalar', 'All files', 'Alle Dateien', 'Все файлы', 'Todos os arquivos');

  // --- Favori Projelerim
  Add('dosya bulunamadı', 'file not found', 'Datei nicht gefunden', 'файл не найден',
    'arquivo não encontrado');
  Add('git durumu okunuyor…', 'reading git status…', 'Git-Status wird gelesen…',
    'чтение состояния git…', 'lendo status do git…');
  Add('Henüz proje yok · IDE''de açık projeyi tek tıkla ya da dosyadan ekleyin',
    'No projects yet · add the project open in the IDE with one click, or from a file',
    'Noch keine Projekte · das in der IDE geöffnete Projekt per Klick oder aus einer Datei hinzufügen',
    'Проектов пока нет · добавьте открытый в IDE проект одним щелчком или из файла',
    'Nenhum projeto ainda · adicione o projeto aberto na IDE com um clique ou de um arquivo');
  Add('IDE''de açık projeyi tek tıkla ya da dosyadan ekleyin · düzenlemek için sağ tıklayın',
    'Add the project open in the IDE with one click, or from a file · right-click to edit',
    'Das in der IDE geöffnete Projekt per Klick oder aus einer Datei hinzufügen · Rechtsklick zum Bearbeiten',
    'Добавьте открытый в IDE проект одним щелчком или из файла · правый щелчок для правки',
    'Adicione o projeto aberto na IDE com um clique ou de um arquivo · clique direito para editar');
  Add('Proje ekle…', 'Add project…', 'Projekt hinzufügen…', 'Добавить проект…',
    'Adicionar projeto…');
  Add('Proje ekle', 'Add project', 'Projekt hinzufügen', 'Добавить проект',
    'Adicionar projeto');
  Add('Bu proje zaten listede:', 'This project is already in the list:',
    'Dieses Projekt ist bereits in der Liste:', 'Этот проект уже в списке:',
    'Este projeto já está na lista:');
  Add('Projeyi listeye ekle', 'Add project to the list', 'Projekt zur Liste hinzufügen',
    'Добавить проект в список', 'Adicionar projeto à lista');
  Add('Açık proje grubu', 'Open project group', 'Geöffnete Projektgruppe',
    'Открытая группа проектов', 'Grupo de projetos aberto');
  Add('Aktif proje', 'Active project', 'Aktives Projekt', 'Активный проект', 'Projeto ativo');
  Add('Dosyadan seç…', 'Choose from file…', 'Aus Datei wählen…', 'Выбрать из файла…',
    'Escolher de arquivo…');
  Add('Listeye eklenecek proje', 'Project to add to the list',
    'Zur Liste hinzuzufügendes Projekt', 'Проект для добавления в список',
    'Projeto a adicionar à lista');
  Add('Delphi projeleri', 'Delphi projects', 'Delphi-Projekte', 'Проекты Delphi',
    'Projetos Delphi');
  Add('%s  —  %s   (zaten listede)', '%s  —  %s   (already in list)',
    '%s  —  %s   (bereits in der Liste)', '%s  —  %s   (уже в списке)',
    '%s  —  %s   (já na lista)');
  Add('Aç', 'Open', 'Öffnen', 'Открыть', 'Abrir');
  Add('Explorer''da göster', 'Show in Explorer', 'Im Explorer anzeigen',
    'Показать в проводнике', 'Mostrar no Explorer');
  Add('Adını değiştir…', 'Rename…', 'Umbenennen…', 'Переименовать…', 'Renomear…');
  Add('Adını değiştir', 'Rename', 'Umbenennen', 'Переименовать', 'Renomear');
  Add('İkon seç…', 'Choose icon…', 'Symbol wählen…', 'Выбрать значок…', 'Escolher ícone…');
  Add('Proje ikonu', 'Project icon', 'Projektsymbol', 'Значок проекта', 'Ícone do projeto');
  Add('İkonlar', 'Icons', 'Symbole', 'Значки', 'Ícones');
  Add('Varsayılan ikona dön (exe ikonu)', 'Revert to default icon (exe icon)',
    'Standardsymbol wiederherstellen (EXE-Symbol)',
    'Вернуть значок по умолчанию (значок exe)', 'Voltar ao ícone padrão (ícone do exe)');
  Add('Yukarı taşı', 'Move up', 'Nach oben', 'Переместить вверх', 'Mover para cima');
  Add('Aşağı taşı', 'Move down', 'Nach unten', 'Переместить вниз', 'Mover para baixo');
  Add('Listeden kaldır…', 'Remove from list…', 'Aus Liste entfernen…',
    'Удалить из списка…', 'Remover da lista…');
  Add('"%s" listeden kaldırılsın mı?', 'Remove "%s" from the list?',
    '"%s" aus der Liste entfernen?', 'Удалить «%s» из списка?', 'Remover "%s" da lista?');
  Add('(Proje dosyalarına dokunulmaz.)', '(Project files are not touched.)',
    '(Projektdateien werden nicht verändert.)', '(Файлы проекта не затрагиваются.)',
    '(Os arquivos do projeto não são alterados.)');

  // --- Git menüleri
  Add('Şimdi fetch et', 'Fetch now', 'Jetzt fetchen', 'Выполнить fetch сейчас',
    'Fazer fetch agora');
  Add('Git durumunu yenile', 'Refresh git status', 'Git-Status aktualisieren',
    'Обновить состояние git', 'Atualizar status do git');
  Add('Repo klasörünü aç', 'Open repository folder', 'Repository-Ordner öffnen',
    'Открыть папку репозитория', 'Abrir pasta do repositório');
  Add('(commit yok)', '(no commits)', '(keine Commits)', '(нет коммитов)', '(nenhum commit)');
  Add('(tıklanan commit''in hash''i panoya kopyalanır)',
    '(the clicked commit''s hash is copied to the clipboard)',
    '(der Hash des angeklickten Commits wird in die Zwischenablage kopiert)',
    '(хеш выбранного коммита копируется в буфер обмена)',
    '(o hash do commit clicado é copiado para a área de transferência)');
  Add('Değişen dosyalar (%d)', 'Changed files (%d)', 'Geänderte Dateien (%d)',
    'Изменённые файлы (%d)', 'Arquivos alterados (%d)');
  Add('… ve %d dosya daha', '… and %d more files', '… und %d weitere Dateien',
    '… и ещё файлов: %d', '… e mais %d arquivos');
  Add('(hazır)', '(staged)', '(bereitgestellt)', '(в индексе)', '(preparado)');
  Add('(silindi)', '(deleted)', '(gelöscht)', '(удалён)', '(excluído)');
  Add('Son commit''ler · %s', 'Recent commits · %s', 'Letzte Commits · %s',
    'Последние коммиты · %s', 'Commits recentes · %s');
  Add('Push bekleyen commit''ler (%d)', 'Commits waiting to push (%d)',
    'Zu pushende Commits (%d)', 'Коммиты, ожидающие push (%d)',
    'Commits aguardando push (%d)');
  Add('Pull bekleyen commit''ler (%d)', 'Commits waiting to pull (%d)',
    'Zu pullende Commits (%d)', 'Коммиты, ожидающие pull (%d)',
    'Commits aguardando pull (%d)');
  Add('Son otomatik fetch başarısız oldu:', 'The last automatic fetch failed:',
    'Der letzte automatische Fetch ist fehlgeschlagen:',
    'Последний автоматический fetch не удался:', 'O último fetch automático falhou:');
  Add('Kimlik bilgisi gerekiyorsa bir kez komut satırından "git fetch" çalıştırın.',
    'If credentials are required, run "git fetch" once from the command line.',
    'Falls Anmeldedaten nötig sind, einmal "git fetch" in der Kommandozeile ausführen.',
    'Если нужны учётные данные, один раз выполните "git fetch" в командной строке.',
    'Se forem necessárias credenciais, execute "git fetch" uma vez na linha de comando.');

  // --- Son Açılan Projeler
  Add('bulunamadı', 'not found', 'nicht gefunden', 'не найден', 'não encontrado');
  Add('Son açılan proje yok', 'No recent projects', 'Keine zuletzt geöffneten Projekte',
    'Нет недавних проектов', 'Nenhum projeto recente');
  Add('IDE''de bir proje açtığınızda burada görünür',
    'Projects you open in the IDE appear here',
    'In der IDE geöffnete Projekte erscheinen hier',
    'Здесь появятся проекты, открытые в IDE',
    'Os projetos abertos na IDE aparecem aqui');
  Add('Listeyi temizle…', 'Clear list…', 'Liste leeren…', 'Очистить список…',
    'Limpar lista…');
  Add('IDE''nin son açılan projeler listesini (File > Reopen) boşaltır',
    'Empties the IDE''s recent projects list (File > Reopen)',
    'Leert die Liste der zuletzt geöffneten Projekte der IDE (File > Reopen)',
    'Очищает список недавних проектов IDE (File > Reopen)',
    'Esvazia a lista de projetos recentes da IDE (File > Reopen)');
  Add('IDE''nin son açılan projeler listesi (File > Reopen) temizlensin mi?',
    'Clear the IDE''s recent projects list (File > Reopen)?',
    'Liste der zuletzt geöffneten Projekte der IDE (File > Reopen) leeren?',
    'Очистить список недавних проектов IDE (File > Reopen)?',
    'Limpar a lista de projetos recentes da IDE (File > Reopen)?');
  Add('Favorilerde', 'In favorites', 'In Favoriten', 'В избранном', 'Nos favoritos');
  Add('Favorilere ekle…', 'Add to favorites…', 'Zu Favoriten hinzufügen…',
    'Добавить в избранное…', 'Adicionar aos favoritos…');
  Add('Favorilere ekle', 'Add to favorites', 'Zu Favoriten hinzufügen',
    'Добавить в избранное', 'Adicionar aos favoritos');
  Add('Bu projeyi listeden kaldır', 'Remove this project from the list',
    'Dieses Projekt aus der Liste entfernen', 'Удалить этот проект из списка',
    'Remover este projeto da lista');

  // --- Git etiketleri (GitDraw)
  Add('git okunuyor…', 'reading git…', 'Git wird gelesen…', 'чтение git…', 'lendo git…');
  Add('git deposu değil', 'not a git repository', 'kein Git-Repository',
    'не репозиторий git', 'não é um repositório git');
  Add('temiz', 'clean', 'sauber', 'чисто', 'limpo');
  Add('!%d çakışma', '!%d conflicts', '!%d Konflikte', '!%d конфликт.', '!%d conflitos');
  Add('+%d hazır', '+%d staged', '+%d bereit', '+%d в индексе', '+%d preparados');
  Add('~%d değişti', '~%d modified', '~%d geändert', '~%d изменено', '~%d modificados');
  Add('?%d yeni', '?%d new', '?%d neu', '?%d новых', '?%d novos');
  Add('upstream yok', 'no upstream', 'kein Upstream', 'нет upstream', 'sem upstream');
  Add('fetch hatası', 'fetch error', 'Fetch-Fehler', 'ошибка fetch', 'erro de fetch');

  // --- Git durumu / zaman (Git)
  Add('klasör yok', 'folder missing', 'Ordner fehlt', 'папка отсутствует', 'pasta ausente');
  Add('git bulunamadı', 'git not found', 'Git nicht gefunden', 'git не найден',
    'git não encontrado');
  Add('git çalıştırılamadı', 'could not run git', 'Git konnte nicht ausgeführt werden',
    'не удалось запустить git', 'não foi possível executar o git');
  Add('git zaman aşımı', 'git timed out', 'Git-Zeitüberschreitung', 'тайм-аут git',
    'tempo esgotado do git');
  Add('fetch zaman aşımı', 'fetch timed out', 'Fetch-Zeitüberschreitung',
    'тайм-аут fetch', 'tempo esgotado do fetch');
  Add('fetch başarısız (kod %d)', 'fetch failed (code %d)',
    'Fetch fehlgeschlagen (Code %d)', 'fetch не удался (код %d)', 'fetch falhou (código %d)');
  Add('az önce', 'just now', 'gerade eben', 'только что', 'agora mesmo');
  Add('%d dk önce', '%d min ago', 'vor %d Min.', '%d мин назад', 'há %d min');
  Add('%d saat önce', '%d h ago', 'vor %d Std.', '%d ч назад', 'há %d h');
  Add('%d gün önce', '%d days ago', 'vor %d Tagen', '%d дн. назад', 'há %d dias');
  Add('%d ay önce', '%d months ago', 'vor %d Monaten', '%d мес. назад', 'há %d meses');
  Add('%d yıl önce', '%d years ago', 'vor %d Jahren', '%d г. назад', 'há %d anos');
  Add('%d değişiklik', '%d changes', '%d Änderungen', 'изменений: %d', '%d alterações');

  // --- Ayar dosyası (Config)
  Add('Kök eleman bir JSON nesnesi değil.', 'The root element is not a JSON object.',
    'Das Wurzelelement ist kein JSON-Objekt.',
    'Корневой элемент не является объектом JSON.', 'O elemento raiz não é um objeto JSON.');
  Add('Ayar dosyasının kökü bir JSON nesnesi değil.',
    'The root of the settings file is not a JSON object.',
    'Die Wurzel der Einstellungsdatei ist kein JSON-Objekt.',
    'Корень файла настроек не является объектом JSON.',
    'A raiz do arquivo de configurações não é um objeto JSON.');
  Add('Kayıt ayar dosyasında bulunamadı; dosya başka yerde değişmiş olabilir. Liste yenilendi, tekrar deneyin.',
    'Entry not found in the settings file; it may have been changed elsewhere. The list was refreshed, try again.',
    'Eintrag nicht in der Einstellungsdatei gefunden; sie wurde evtl. extern geändert. Liste aktualisiert, bitte erneut versuchen.',
    'Запись не найдена в файле настроек; возможно, он изменён извне. Список обновлён, попробуйте ещё раз.',
    'Entrada não encontrada no arquivo de configurações; pode ter sido alterado. A lista foi atualizada, tente novamente.');

  // --- Arama
  Add('Projelerde ara (ad, yol, branch)…', 'Search projects (name, path, branch)…',
    'Projekte suchen (Name, Pfad, Branch)…', 'Поиск проектов (имя, путь, ветка)…',
    'Pesquisar projetos (nome, caminho, branch)…');
  Add('Eşleşen proje yok', 'No matching projects', 'Keine passenden Projekte',
    'Нет подходящих проектов', 'Nenhum projeto correspondente');
  Add('"%s" ile eşleşen proje yok · aramayı temizlemek için Esc',
    'No project matches "%s" · press Esc to clear the search',
    'Kein Projekt passt zu "%s" · Esc löscht die Suche',
    'Нет проектов, соответствующих «%s» · Esc очищает поиск',
    'Nenhum projeto corresponde a "%s" · Esc limpa a pesquisa');

  // --- Dil menüsü
  Add('Dil', 'Language', 'Sprache', 'Язык', 'Idioma');
  Add('Otomatik (Windows dili)', 'Automatic (Windows language)',
    'Automatisch (Windows-Sprache)', 'Автоматически (язык Windows)',
    'Automático (idioma do Windows)');

  // --- Varsayılan config.json içeriği (ilk açılışta aktif dilde yazılır)
  Add('Rapor modülü', 'Report module', 'Berichtsmodul', 'Модуль отчётов',
    'Módulo de relatórios');
  Add('arayüz dili: "tr", "en", "de", "ru", "pt" ya da "auto" (Windows diline göre)',
    'interface language: "tr", "en", "de", "ru", "pt" or "auto" (follows Windows)',
    'Oberflächensprache: "tr", "en", "de", "ru", "pt" oder "auto" (nach Windows)',
    'язык интерфейса: "tr", "en", "de", "ru", "pt" или "auto" (как в Windows)',
    'idioma da interface: "tr", "en", "de", "ru", "pt" ou "auto" (segue o Windows)');
  Add('otomatik fetch aralığı (dakika); 0: kapalı',
    'automatic fetch interval (minutes); 0: off',
    'Intervall für automatisches Fetch (Minuten); 0: aus',
    'интервал автоматического fetch (минуты); 0: выкл.',
    'intervalo do fetch automático (minutos); 0: desligado');
  Add('repo klasörlerindeki değişiklikleri anında yansıt',
    'reflect changes in repository folders immediately',
    'Änderungen in Repository-Ordnern sofort anzeigen',
    'сразу отражать изменения в папках репозиториев',
    'refletir imediatamente as alterações nas pastas dos repositórios');

  // --- Tekil biçimler (TxN; N tekilken). Boş: çoğul biçim yeterli.
  AddOne('%d gün önce', '%d day ago', 'vor %d Tag', '', 'há %d dia');
  AddOne('%d ay önce', '%d month ago', 'vor %d Monat', '', 'há %d mês');
  AddOne('%d yıl önce', '%d year ago', 'vor %d Jahr', '', 'há %d ano');
  AddOne('%d değişiklik', '%d change', '%d Änderung', '', '%d alteração');
  AddOne('… ve %d dosya daha', '… and %d more file', '… und %d weitere Datei', '',
    '… e mais %d arquivo');
  AddOne('!%d çakışma', '!%d conflict', '!%d Konflikt', '', '!%d conflito');
  AddOne('+%d hazır', '', '', '', '+%d preparado');
  AddOne('~%d değişti', '', '', '', '~%d modificado');
  AddOne('?%d yeni', '', '', '?%d новый', '?%d novo');
end;

initialization
  BuildTable;
  ResolveLanguage;

finalization
  FreeAndNil(GOne);
  FreeAndNil(GTable);

end.
