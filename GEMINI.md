# GEMINI.md — Ustaville

Bu dosya **Gemini CLI** için çalışma talimatıdır. Ustaville projesindeki tüm mimari, tasarım ve mühendislik kurallarını tanımlar.

---

## 0. Proje Özeti

**Ustaville**, 6–10 yaş arası çocukların komşuları için çılgın ve eğlenceli evler tasarlayıp inşa ettiği, internetsiz çalışan bir mobil oyundur (Android + iOS, Godot 4, 2D).

- **Ana Fikir:** Bulmaca inşaatın kendisidir. Oda arsaya sığdırılarak alan hesaplanır, elektrik devresi kurulunca lambalar yanar, ev bitince Deprem Masası'nda sallanarak test edilir.
- **Önce Eğlence:** Bu bir eğitim uygulaması değil, zekâ isteyen bir oyundur. Çocuk "ders" hissettiği anda oyunu bırakır.
- **Kardeş Proje:** **Mahallo** (`C:\Repos\Mahallo`). Görsel üretim araçları (`tools\art\`) orada bulunur ve ortak kullanılır. Kod ve proje depoları ayrıdır.

---

## 1. Değişmez Kurallar

1. **Uygulama çalışırken hiçbir API çağrılmaz:** Gemini yalnızca geliştirme araçlarında kullanılır. `game\` klasöründe ağ kodu bulunamaz (`HTTPRequest`, `HTTPClient`, `WebSocket` kesinlikle yasaktır).
2. **Üçüncü taraf SDK eklenmez:** Analytics, reklam, crash reporting ve Firebase dahil hiçbir harici SDK kullanılmaz. Tek istisna mağazaların yerel satın alma eklentileridir.
3. **API anahtarları koda, loga ya da git'e girmez:** Anahtarlar sadece `.env` dosyasında tutulur ve `.env` dosyası her zaman `.gitignore` kapsamındadır.
4. **Prompt'larda telifli isim yasaktır:** Görsel prompt'larında var olan hiçbir stüdyo, sanatçı, marka veya karakter adı geçemez.
5. **Önce Eğlence kuralları (§5) tavizsiz uygulanır:** Bir mekanik veya özellik bu kurallarla çelişiyorsa kullanıcı uyarılır ve eğlenceli bir alternatif önerilir.
6. **Mahallo deposu izinsiz değiştirilmez:** Ortak araçlara dokunmak gerekiyorsa önce neyin değişeceği kullanıcıya bildirilir ve onay istenir.

---

## 2. Geliştirme Ortamı & Komutlar

- **İşletim Sistemi:** Windows (PowerShell).
- **Proje Dizini:** `C:\Repos\Ustaville`
- **Oyun Motoru:** Godot 4.x (Standart sürüm, .NET değil, 2D).
- **Görsel Üretim Betiği:** `.\tools\gen.ps1` (Mahallo'daki python sanal ortamını ve araçlarını kullanır).
- **Ağ Kodu Denetimi:**
  ```powershell
  # game/ klasöründe herhangi bir ağ çağrısı olmadığını doğrulamak için:
  Get-ChildItem -Path game\scripts -Recurse -Filter *.gd | Select-String -Pattern "HTTPRequest|HTTPClient|WebSocket|StreamPeerTCP"
  ```
- **Ses Üretim Aracı:** `python tools\make_sfx.py`
- **Sprite Bölme Aracı:** `python tools\split_sprite.py`

---

## 3. Klasör Yapısı

```
C:\Repos\Ustaville\
├── GEMINI.md                 # Bu dosya
├── CLAUDE.md                 # Claude Code talimatları
├── .env                      # API anahtarları (git'e girmez)
├── .gitignore
├── art\
│   ├── STYLE.md              # Ustaville stil kılavuzu ve renk paleti
│   ├── prompts\              # Görsel üretim prompt şablonları
│   │   ├── characters\       # usta, çırak, komşular
│   │   ├── house\            # duvar, çatı, kapı, pencere, rampa vb.
│   │   ├── electric\         # pil, kablo, anahtar, lamba, disko topu
│   │   ├── quake\            # deprem masası, destek kirişleri
│   │   └── scenes\           # mahalle, arsa, ev kesiti
│   ├── refs\                 # Onaylı karakter referansları
│   ├── raw\                  # Ham AI çıktıları (git'e girmez)
│   ├── approved\             # Onaylanmış görseller
│   ├── clean\                # Arka planı temizlenmiş görseller
│   └── log.jsonl             # Üretim ve harcama logları
├── data\
│   └── houses\               # Ev veri dosyaları (JSON)
├── game\                     # Godot 4 projesi (Ağ kodu YOK)
│   ├── project.godot
│   ├── assets\               # Oyunda kullanılan temizlenmiş görseller
│   ├── audio\                # SFX ses dosyaları (.wav)
│   ├── scenes\               # .tscn sahneleri (bulmacalar, menüler, sokak)
│   ├── scripts\              # GDScript kodları (.gd)
│   └── tests\                # Birim ve entegrasyon testleri
└── tools\
    ├── gen.ps1               # Mahallo görsel üretim köprüsü
    ├── export.ps1            # Godot dışa aktarma yardımcısı
    ├── make_sfx.py           # SFX üretim betiği
    └── split_sprite.py       # Sprite ayrıştırma betiği
```

---

## 4. Görsel ve Sanat Stili Kuralları

- **Renk Paleti & Stil:** `art\STYLE.md` içinde tanımlanmıştır. Sıcak, şakacı, çizgi film-çocuk kitabı arası bir estetik.
- **Palet Renkleri:** Krem (`#FFF6E9`), Simit (`#C98A4B`), Domates (`#E5624B`), Zeytin (`#8DB36B`), Gökyüzü (`#8CC7E0`), Ayçiçeği (`#F4C95D`), Erik (`#7A5C8E`), Mürekkep Kontur (`#3D2E2A`), Tuğla (`#B5553C`), Beton (`#A9A39A`).
- **Perspektif Yok:** Düz önden veya yandan görünüm. Evler kesit şeklinde çizilir (içi görünen bebek evi).
- **İzole Varlıklar:** Tekil nesneler düz `#FF00FF` arka plan üzerinde üretilir; arka plan sonradan temizlenir.
- **Görsel Üretim Akışı:** `raw` → Model/Agent incelemesi → Kullanıcı onayı (`approved`) → Arka plan temizliği (`clean`) → `game\assets`.

---

## 5. Önce Eğlence İlkeleri

Tüm ekranlar ve mekanikler şu ilkelere göre tasarlanmalıdır:
1. **Zamanın çoğu oyun:** Kurmak, süslemek, yıkmak ve evde oynamak ana odak noktasıdır. Bulmacalar kısa tutulur (~30–90 saniye).
2. **Ödev/Ders gibi görünmez:** Başlangıçta ekranda sayı veya işlem yer almaz. Sayılar mekanik kavrandıkça doğal biçimde görünür.
3. **Eğlenceli sonuç:** Her çözümde ışıklar yanar, disko topu iner, parti başlar veya komşu kaydıraktan kayar. Yıldız, puan veya skorbord yoktur.
4. **Hata cezalandırılmaz, komiktir:** Can, süre kısıtı ve olumsuz "yanlış" sesi yoktur.
5. **Takılma önleme (Çırak Yardımı):** Çocuk 3 kez üst üste yapamazsa veya 60 saniye hareketsiz kalırsa Çırak gelir ("Ben yapayım mı?") ve işi komik, yarım yamalak şekilde çözerek akışı devam ettirir.
6. **Yazısız yönlendirme:** Çocuk ekranında "ders", "beceri", "doğru/yanlış" kelimeleri ve metin talimatı bulunmaz. Yönlendirme ses, animasyon ve jestlerle sağlanır.
7. **Büyük Dokunma Alanları:** UI elemanları en az ~120 px olmalı; tek parmakla dokunma ve sürükleme desteklenmelidir.

---

## 6. Oyun Mimarisi ve Bulmaca Motoru

- **Veri Odaklı Tasarım:** Yeni evler `data\houses\*.json` dosyalarıyla tanımlanır; kod değişikliği gerektirmez.
- **Ana Sahneler:**
  - `town.tscn`: Mahalle sokağı, arsalar, komşu istekleri.
  - `request_card.tscn`: Yazısız, simgelerle komşu ihtiyaçları (yatak, rampa, kedi vb.).
  - `puzzles\plan.tscn`: Alan/oda yerleşim bulmacası.
  - `puzzles\electric.tscn`: Devre tamamlama bulmacası (pil, kablo, anahtar, lambalar).
  - `puzzles\quake.tscn`: Deprem Masası (çapraz destekler, çatı ağırlığı, fiziksel test).
  - `house_play.tscn`: Tamamlanan evin içinde serbest etkileşim ve komşuların yaşaması.
  - `free_build.tscn`: Kilidi açılan parçalarla serbest inşa modu.
  - `parent_gate.tscn` & `parent_panel.tscn`: Ebeveyn kilidi ve ilerleme paneli.
- **Kritik Scriptler:**
  - `save.gd`: `user://save.json` dosyasına atomik yazma (temp dosya + rename) ve yedekleme mekanizması.
  - `house_data.gd`: Ev JSON verilerini okur ve şemayı doğrular.
  - `helper_apprentice.gd`: Çırağın devreye girme süresini ve davranışlarını yönetir.
  - `sfx.gd`: Yumuşak, çakışmayan ses yöneticisi.
- **Deprem Masası & Fizik:**
  - Deterministik olmalıdır: Aynı yerleşim her seferinde aynı sonucu verir.
  - Rastgelelik yoktur; tutarsız fizik durumlarında kural tabanlı sonuç ve animasyon kullanılır.
  - Gerçekçi yıkım, enkaz veya korku öğesi bulunmaz; çatı şapka gibi uçar, duvarlar yumuşakça devrilir.

---

## 7. Kodlama ve Kalite Standartları

- **GDScript Standartları:** GDScript 4 kurallarına ve statik tip ipuçlarına (`var x: int = 0`) uyulur.
- **Hata Toleransı:** Mobil cihazlarda beklenmeyen çökmeler (crash) yaşanmaması için null kontrolleri ve varsayılan değerler eksiksiz tanımlanır.
- **Ses ve Görsel Geri Bildirim:** Her kullanıcı dokunuşuna bir ses (`sfx.gd`) ve mikro animasyonla (tween, scale pop) anında yanıt verilir.
- **Doğrulama:**
  - Kod değişikliklerinden sonra ağ çağrısı yapılmadığı denetlenir.
  - Yapılan değişiklikler Godot sahneleri ve test betikleri ile doğrulanır.
