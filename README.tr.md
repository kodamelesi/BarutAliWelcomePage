# BarutAliWelcomePage — RAD Studio 13 Welcome Page Eklentisi

[English](README.md)

RAD Studio'nun Welcome Page'ine iki panel ekler. Paneller resmi
`ToolsAPI.WelcomePage` API'si ve IDE'nin kendi liste görünümüyle
(`CreateListViewFrame`) yapıldığı için temaya ve arka plana uyar; her satırın
altına renkli, kenarları yumuşatılmış (GDI+) etiketler çizilir.

| Panel | İçerik | Çift tık | Sağdaki düğme |
|---|---|---|---|
| **Favori Projelerim** | config.json'daki proje/gruplar, exe ikonu, canlı git durumu | Projeyi açar | Dosyayı Explorer'da gösterir |
| **Son Açılan Projeler** | IDE'nin File → Reopen listesindeki son projeler (registry'den okunur) | Projeyi açar | Dosyayı Explorer'da gösterir |

## Kurulum (bir kez)

1. RAD Studio'da `BarutAliWelcomePage.dpk`'yı açın.
2. Project Manager'da pakete sağ tık → **Install**.
3. Welcome Page'i açın (View → Welcome Page). Paneller görünmüyorsa
   sağ üstteki **Edit Layout** ile "Available Plugins" listesinden
   sürükleyip yerleştirin; yerleşimi IDE kendisi hatırlar.

Kaldırmak için: Component → Install Packages → BarutAliWelcomePage → Remove.

> **Eski "ELAS Welcome Page" sürümünden geçiş:** Önce eski paketi kaldırın
> (Component → Install Packages → *ElasWelcomePage* → Remove), sonra
> `BarutAliWelcomePage.dpk`'yı kurun. İkisi birlikte kurulu kalırsa paneller
> iki kez görünür. Ayarlarınız (`%APPDATA%\ELAS\WelcomePage\config.json`) ilk
> açılışta `%APPDATA%\BarutAli\WelcomePage`'e kendiliğinden kopyalanır. Panel
> kimlikleri değiştiği için panelleri **Edit Layout** ile bir kez yeniden
> yerleştirmeniz gerekir.

## Favori Projelerim panelinden düzenleme

JSON'a dokunmadan projeler panelden yönetilebilir; değişiklikler
`config.json`'a yazılır ve paneller kendiliğinden yenilenir.

- **Proje ekle…** (listenin altındaki satır): IDE'de açık **proje grubunu** ya da
  **aktif projeyi** tek tıkla ekler, ya da **Dosyadan seç…** ile
  `.groupproj` / `.dproj` / `.dpk` seçilir. Listede görünecek ad sorulur;
  zaten listede olan proje tekrar eklenmez.
- **Proje satırına sağ tık:** Aç, Explorer'da göster, adını değiştir,
  ikon seç / varsayılan (exe) ikonuna dön, yukarı / aşağı taşı,
  listeden kaldır (proje dosyalarına dokunulmaz) ve git komutları.
Her işlem, hedef kaydın yolunu doğrular: dosya panel yenilenmeden elle
değiştirildiyse yanlış kayda dokunulmaz; uyarı gösterilir ve paneller
kendiliğinden yenilenir, işlemi tekrar denemeniz yeterlidir.

### Arama

Listenin üstündeki arama kutusu, yazdıkça projeleri süzer. Proje adında,
yolunda ve git branch'inde büyük/küçük harf ayırmadan arar; birden fazla
kelime yazılırsa hepsi (sırası fark etmeksizin) eşleşmelidir (ör. `erp dev`).
**Esc** aramayı temizler, **↓** listeye geçer. *Proje ekle…* satırı her zaman
görünür; arama açıkken de tüm projelerin git durumu güncellenmeye devam eder.

## Son Açılan Projeler

IDE'nin **File → Reopen → Projects** listesini doğrudan Windows registry'sinden
(`IOTAServices.GetBaseRegistryKey` altındaki `\Closed Projects`) okur; ayrı bir
ayar tutmaz. Panel her açıldığında liste yeniden okunur, böylece oturum boyunca
açtığınız projeler güncel kalır.

- **Çift tık / sağ tık → Aç:** projeyi IDE'de açar. Sağdaki klasör düğmesi
  dosyayı Explorer'da gösterir.
- **Satıra sağ tık:** Aç, Explorer'da göster, **Favorilere ekle…** (projeyi
  Favori Projelerim'e taşır), **Bu projeyi listeden kaldır** (yalnızca o kaydı siler).
- **Listeyi temizle…** (panelin son satırı): IDE'nin son açılan projeler
  listesinin tamamını boşaltır (önce onay sorulur).
- Bulunamayan dosyalar kırmızı `bulunamadı`, diğerleri uzantı etiketiyle
  (`DPROJ`, `GROUPPROJ`, `DPK`…) gösterilir.

> **Not:** Temizleme/kaldırma registry kaydını hemen değiştirir ve panel anında
> yenilenir. IDE'nin kendi **File → Reopen** menüsü listeyi bellekte tuttuğu için
> ancak IDE yeniden başlatıldığında tam güncellenir; bazı durumlarda IDE kapanırken
> kendi bellekteki listesini registry'ye geri yazabilir.

## Ayar dosyası

`%APPDATA%\BarutAli\WelcomePage\config.json`. İlk açılışta örnek içerikle
oluşturulur. Elle yapılan değişiklikler, panelden yapılan bir sonraki işlemde
ya da IDE yeniden başlatıldığında okunur. Dosya okunamazsa panelde
**Ayar dosyası okunamadı** satırı çıkar; tıklayınca dosya IDE'de açılır.

Panelden yapılan ilk değişiklikten önce bir kez `config.json.bak` yedeği
alınır. Panel dosyayı yeniden yazarken satır başı `//` yorumları kaybolur;
diğer anahtarlar ve `%APPDATA%` gibi değişkenli yollar olduğu gibi korunur.

```jsonc
{
  "projects": [
    { "name": "ERP", "path": "D:\\Projeler\\ERP\\ERP.groupproj" },
    // repo verilmezse proje dosyasının klasörü kullanılır (alt klasör de olur)
    { "name": "Rapor", "path": "D:\\Projeler\\Rapor\\Rapor.dproj", "repo": "D:\\Projeler" },
    // ikon verilmezse dproj'daki Icon_MainIcon (exe ikonu) kullanılır
    { "name": "Servis", "path": "D:\\Projeler\\Servis\\Servis.dproj", "icon": "Servis.ico" }
  ],
  "language": "auto",       // tr, en, de, ru, pt ya da auto (Windows dili)
  "autoFetchMinutes": 15,   // 0: otomatik fetch kapalı
  "watchRepos": true        // repo değişikliklerini anında yansıt
}
```

- Yalnızca **Favori Projelerim** paneli `config.json`'u kullanır; **Son Açılan
  Projeler** paneli IDE'nin registry listesinden okur, ayar dosyasına bakmaz.
- Satır başındaki `//` yorumlarına izin verilir.
- Yollarda `%USERPROFILE%`, `%APPDATA%` gibi ortam değişkenleri
  kullanılabilir; dosya ekipte paylaşılabilir.

## Arayüz dili

Paneller **Türkçe, İngilizce, Almanca, Rusça ve Portekizce** gösterilebilir
(panel adları, menüler, iletiler, git etiketleri ve göreli zamanlar).

**Dili değiştirmek:** iki panelden birinde herhangi bir satıra ya da listenin
boş alanına **sağ tıklayın → Dil / Language** ve dili seçin (*Otomatik
(Windows dili)*, Türkçe, English, Deutsch, Русский, Português). Seçim hemen
uygulanır ve `config.json`'a yazılır; IDE'yi yeniden başlatmak gerekmez.
Menü başlığı, seçili dil İngilizce değilse "Language" kelimesini de içerir;
böylece anlamadığınız bir dil seçilse bile menü bulunabilir.

Elle düzenlemek isterseniz:

- `config.json`'daki `"language"` anahtarı: `"tr"`, `"en"`, `"de"`, `"ru"`,
  `"pt"` (`"pt-BR"` gibi bölge ekleri de kabul edilir).
- Anahtar yoksa ya da `"auto"` ise Windows'un arayüz dili kullanılır; bu beş
  dilden biri değilse İngilizce seçilir. Tanınmayan bir kod (ör. `"fr"`)
  yazılırsa da İngilizce kullanılır.
- Sayılı metinler dile göre tekil/çoğul gösterilir (`1 day ago` / `2 days ago`,
  `+1 preparado` / `+2 preparados`; Rusçada 1, 21, 31… tekil sayılır).
- `config.json` ilk kez oluşturulurken içindeki açıklama satırları aktif dilde
  yazılır.
- Elle yapılan değişiklik IDE yeniden başlatıldığında okunur; menüden
  seçmek anında geçerlidir.
- Panel başlıkları da anında çevrilir; IDE başlığı bulamazsa yeni ad, Welcome
  Page bir sonraki açılışında görünür.
- Bir metnin çevirisi eksikse İngilizcesi, o da yoksa Türkçesi gösterilir.

## Proje ikonları

İkon verilmemiş projelerde `.dproj` içindeki tüm `Icon_MainIcon` kayıtları
sırayla denenir: `$(ProjectName)` açılır, başka makro içeren değerler atlanır,
yol önce `.dproj`'un klasörüne, bulunamazsa üst klasörlere (en fazla 3 kademe;
repo köküne göre yazılmış yollar için) göre çözülür. Grup projelerinde alt
projelerin ikonlarına bakılır. Hiçbiri bulunamazsa varsayılan ikon kullanılır.

## Git durumu

Git etiketleri yalnızca **Favori Projelerim** panelinde gösterilir.

| Etiket | Anlamı | Tıklayınca |
|---|---|---|
| mavi, dal simgeli | Aktif branch | Son 10 commit |
| yeşil `✓ temiz` | Değişiklik yok | — |
| yeşil `+N hazır` | Index'e eklenmiş (commit'e hazır) dosya | Değişen dosyalar |
| turuncu `~N değişti` | Çalışma ağacında değişmiş dosya | Değişen dosyalar |
| gri `?N yeni` | Takip edilmeyen dosya | Değişen dosyalar |
| kırmızı `!N çakışma` | Birleştirme çakışması | Değişen dosyalar |
| mavi `↑N` | Push bekleyen commit | Bu commit'ler |
| mor `↓N` | Pull bekleyen commit | Bu commit'ler |
| kırmızı `fetch hatası` | Son otomatik fetch başarısız | Hata metni |
| soluk metin | Son commit zamanı ve mesajı | Son 10 commit |

- **Değişen dosyalar menüsü:** Delphi dosyaları (`.pas`, `.dfm`, `.dproj`…)
  IDE'de açılır, diğerleri Explorer'da gösterilir.
- **Commit menüleri:** Tıklanan commit'in kısa hash'i panoya kopyalanır.
- Tüm menülerin altında **Şimdi fetch et**, **Git durumunu yenile** ve
  **Repo klasörünü aç** bulunur.

### Ne zaman yenilenir?

- **Anında (izleme):** Repo klasörleri Windows dosya değişikliği bildirimleriyle
  izlenir (polling yok). Branch değiştirme, commit, stage, dosya kaydı ya da
  dış bir araçtan yapılan git işlemi 1,5 sn sessizlikten sonra yansır.
- **Periyodik fetch:** IDE açıldıktan 20 sn sonra ve ardından her
  `autoFetchMinutes` dakikada bir arka planda `git fetch` yapılır; böylece
  `↓` sayısı güncel kalır. Fetch hiçbir parola/istem penceresi açmaz; kimlik
  bilgisi kayıtlı değilse sessizce başarısız olur ve `fetch hatası` etiketi çıkar.
- Git komutları tek bir arka plan kuyruğunda sırayla çalışır; IDE'yi
  bekletmez. Durum için 8 sn, fetch için 60 sn zaman aşımı vardır.
- `git.exe` PATH'te ya da `%ProgramFiles%\Git\cmd` altında aranır.

Etiketler IDE'nin liste kontrolüne çizim kancasıyla eklenir; IDE'nin iç yapısı
değişirse paneller otomatik olarak düz metin görünümüne döner.

## Notlar

- Paket yalnızca Delphi 13 (BDS 37.0) için derlenir, Win32 design-time paketidir.
- Welcome page servisi paketimizden sonra yüklenirse kayıt 60 sn boyunca
  yarım saniyede bir yeniden denenir.
- Paket kaldırılırken izleyici durdurulur ve çalışan git süreçleri sonlandırılır.
- `*.bpl`, `*.dcu`, `*.res` derleme çıktısıdır; commit etmeyin.

## Lisans

[MIT](LICENSE) © 2026 BarutAli
