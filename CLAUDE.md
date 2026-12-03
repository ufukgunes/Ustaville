# CLAUDE.md — Ustaville

> Bu dosya Claude Code için çalışma talimatıdır. `C:\Repos\Ustaville\CLAUDE.md` olarak kaydet.
> Claude Code her oturumda bu dosyayı okur ve buradaki kurallara göre çalışır.
> Kardeş proje: **Mahallo** (`C:\Repos\Mahallo`). Görsel üretim araçları orada durur ve iki proje tarafından ortak kullanılır (§4).

---

## 0. Proje özeti

**Ustaville**, 6–10 yaş çocukların komşuları için çılgın ve eğlenceli evler tasarlayıp inşa ettiği, internetsiz çalışan bir mobil oyundur (Android + iOS, Godot 4, 2D).

- **Ana fikir:** Bulmaca inşaatın kendisidir. Oda arsaya sığdırılarak alan hesaplanır, elektrik devresi kurulunca lambalar yanar, ev bitince Deprem Masası'nda sallanarak test edilir.
- **Önce eğlence:** Bu bir eğitim uygulaması değil, zekâ isteyen bir oyun. Çocuk "ders" hissettiği anda oyunu bırakır.
- **Gelir:** İlk ev ücretsizdir. "Usta Kutusu" tek seferlik satın alınır, "Dünya Evleri" paketleri ayrıca satılır. Prototipte satın alma yok.
- **Mahallo ile ilişki:** Aynı yayıncı, aynı renk paleti, aynı görsel üretim süreci. Kod ve proje ayrıdır.

### Değişmez kurallar

1. **Uygulama çalışırken hiçbir API çağrılmaz.** Gemini yalnızca geliştirme araçlarında kullanılır. `game\` klasöründe ağ kodu bulunmaz (`HTTPRequest`, `HTTPClient`, WebSocket yasak).
2. **Uygulamaya üçüncü taraf SDK eklenmez.** Analytics, reklam, crash reporting ve Firebase dahil. Tek istisna mağazaların kendi satın alma eklentileridir.
3. **API anahtarı asla koda, loga ya da git'e girmez.** Anahtar yalnızca `.env` dosyasında durur ve `.env` her zaman `.gitignore` içindedir.
4. **Görsel prompt'larında var olan hiçbir stüdyo, sanatçı, marka ya da karakter adı geçmez.**
5. **Önce eğlence kuralları (§6) her tasarım kararında uygulanır.** Bir özellik bu kurallarla çelişiyorsa Claude Code bunu kullanıcıya söyler ve bir alternatif önerir.
6. **Mahallo deposunda değişiklik yapmadan önce kullanıcıya sorulur.** Ortak araçlara dokunmak gerekiyorsa önce ne değişeceği gösterilir.

---

## 1. Ortam

- İşletim sistemi: **Windows**. Komutlar PowerShell ile yazılır.
- Proje klasörü: `C:\Repos\Ustaville`
- Kardeş proje: `C:\Repos\Mahallo`. Görsel üretim araçları `C:\Repos\Mahallo\tools\art\` altında durur.
- Python sanal ortamını etkinleştirme: `.\.venv\Scripts\Activate.ps1`
- Godot 4.x (standart sürüm, .NET değil). Komut satırından çalıştırılabilir olmalı; `godot` PATH'te değilse Claude Code tam yolunu kullanıcıya sorar.

---

## 2. İlk oturum: yapılacaklar listesi

Claude Code bu listeyi sırayla uygular ve her adımın sonunda kısa bir rapor verir. Kullanıcının elle yapması gereken bir adıma gelince durur ve ne yapılacağını tek cümleyle söyler.

### 2.1 Kullanıcının elle yapacakları

- [ ] Mahallo'da Gemini kurulumunun çalıştığından emin ol (Mahallo'da kredi aktive edildi, API anahtarı alındı, test görseli üretildi).
- [ ] `C:\Repos\Ustaville\.env` dosyasını oluştur. Anahtar Mahallo'dakiyle aynı olabilir:
  ```
  GEMINI_API_KEY=buraya_anahtar
  IMAGE_MODEL=
  IMAGE_MODEL_PRO=
  MONTHLY_BUDGET_USD=4
  ```
  `IMAGE_MODEL` ve `IMAGE_MODEL_PRO` değerlerini Mahallo'daki `.env` dosyasından kopyala.
- [ ] **Bütçe notu:** Google AI Pro'nun aylık 10 $ kredisi iki proje arasında ortak. Örneğin Mahallo'ya 6 $, Ustaville'e 4 $ ayır; iki `MONTHLY_BUDGET_USD` değerinin toplamı 10'u geçmesin.

### 2.2 Claude Code'un yapacakları

1. `C:\Repos\Mahallo\tools\art\generate.py` dosyasını oku. Betik `--root <proje klasörü>` parametresini destekliyor mu kontrol et:
   - **Destekliyorsa:** Bu parametreyle `.env`, `art\STYLE.md`, `art\log.jsonl` ve çıktı klasörleri verilen projeden okunur ve yazılır. Doğrudan kullan.
   - **Desteklemiyorsa:** Kullanıcıya şunu öner: "generate.py, budget.py, cutout.py ve approve.py betiklerine `--root` parametresi ekleyeyim. Varsayılan değer betiğin kendi projesi olsun ki Mahallo'daki kullanım değişmesin." Onay gelirse ekle ve Mahallo'da `--dry-run` ile bir kez test et.
2. Ustaville'in klasör yapısını oluştur (§3).
3. `.gitignore` dosyasını yaz: `.env`, `art/raw/`, `__pycache__/`, `game/.godot/`.
4. `art\STYLE.md` dosyasını §5'teki içerikle oluştur.
5. Kısa bir PowerShell yardımcısı yaz: `tools\gen.ps1`. Bu betik `C:\Repos\Mahallo\.venv` ortamını kullanıp `generate.py`'yi `--root C:\Repos\Ustaville` ile çağırır, kalan parametreleri olduğu gibi iletir. Böylece Ustaville için ayrı bir Python ortamı gerekmez.
6. **Bağlantı testi:** `art\prompts\characters\usta.md` dosyasından bir görsel üret, `art\raw\` altına kaydet, açıp incele ve kullanıcıya göster.
7. Godot projesinin iskeletini kur (§7).
8. Kısa bir özet yaz: ne kuruldu, ne test edildi, sırada ne var.

---

## 3. Klasör yapısı

```
C:\Repos\Ustaville\
├── CLAUDE.md
├── .env                      # git'e girmez
├── .gitignore
├── art\
│   ├── STYLE.md              # Ustaville stil kılavuzu
│   ├── prompts\
│   │   ├── characters\       # usta, çırak, komşular
│   │   ├── house\            # duvar, çatı, kapı, pencere, rampa...
│   │   ├── electric\         # pil, kablo, anahtar, lamba, disko topu
│   │   ├── quake\            # deprem masası, destek kirişleri
│   │   └── scenes\           # mahalle, arsa, ev içi
│   ├── refs\                 # onaylı karakter referansları
│   ├── raw\                  # ham çıktılar (git'e girmez)
│   ├── approved\
│   ├── clean\
│   └── log.jsonl
├── tools\
│   └── gen.ps1               # Mahallo'daki generate.py'yi --root ile çağırır
├── data\
│   └── houses\               # her ev bir JSON dosyası (§8.1)
└── game\                     # Godot 4 projesi (ağ kodu YOK)
    ├── project.godot
    ├── assets\
    ├── scenes\
    ├── scripts\
    └── audio\
```

---

## 4. Görsel üretim (Mahallo'dan ortak)

Görsel üretimin bütün kuralları Mahallo'nun `CLAUDE.md` dosyasında (§4–§5) anlatılır ve Ustaville için de aynen geçerlidir. Özet:

- **Varsayılan model ucuz olandır.** Pro model yalnızca kullanıcı açıkça isterse kullanılır.
- **Önce `--dry-run`:** Birleşmiş prompt ve tahmini maliyet gösterilir; 5'ten fazla görsel üretilecekse kullanıcıdan onay alınır.
- **Akış:** `raw` → Claude Code inceler → kullanıcı onaylar (`approved`) → arka plan temizlenir (`clean`) → elle son dokunuş yapılır → `game\assets`.
- **Tekil nesneler** düz #FF00FF arka plan üzerinde üretilir; arka plan sonradan silinir.
- **Karakterlerin** ilk onaylı görseli `refs\` klasörüne konur ve o karakterin sonraki tüm üretimlerinde referans olarak verilir.
- Aynı varlık için en fazla 3 deneme yapılır, sonra kullanıcıya sorulur.

Örnek çağrı:

```powershell
.\tools\gen.ps1 --prompt-file art\prompts\characters\usta.md --out art\raw\characters\usta --n 2 --dry-run
```

---

## 5. `art\STYLE.md` içeriği

Bu bölümü olduğu gibi `art\STYLE.md` dosyasına yaz.

```markdown
# Ustaville Stil Kılavuzu

## Duygu
Sıcak, şakacı, biraz çılgın. Bir çocuk kitabı ile bir çizgi film arasında.
Mahallo'nun kardeşi ama daha büyük çocuklar için: daha çok detay, daha çok hareket,
daha çok mizah. Bebeksi değil.

## Görünüm
- Düz renk alanları, çok hafif kâğıt dokusu.
- Yumuşak köşeli şekiller; ama Mahallo'dan biraz daha net çizgiler ve daha çok detay.
- Sıcak koyu kahve kontur (#3D2E2A), yaklaşık 3 px.
- Tek tonlu, yumuşak gölge serbest.
- Düz önden ya da yandan görünüm. Evler kesit gibi çizilir: bir duvarı kaldırılmış,
  içi görünen bebek evi tarzı.
- Karakterler: kafa:gövde ≈ 1:2 (Mahallo'dan daha uzun), ifadeli yüzler, büyük
  jestler. Usta: kararlı ve neşeli. Çırak: sakar ve sevimli, kaskı hep yamuk.
- Metin, harf, rakam, logo yok.

## Palet (Mahallo ile aynı + 2 renk)
| Ad            | Hex     |
|---------------|---------|
| Krem (zemin)  | #FFF6E9 |
| Simit         | #C98A4B |
| Domates       | #E5624B |
| Zeytin        | #8DB36B |
| Gökyüzü       | #8CC7E0 |
| Ayçiçeği      | #F4C95D |
| Erik          | #7A5C8E |
| Mürekkep      | #3D2E2A |
| Tuğla         | #B5553C |
| Beton         | #A9A39A |

## Teknik
- Tekil nesneler ve karakterler: düz #FF00FF arka plan, nesne ortada, kenarda boşluk.
- Sahne arka planları: 16:9, kenardan kenara.
- Ev parçaları (duvar, çatı, kapı, pencere) aynı ölçek ve aynı ışık yönüyle üretilir;
  oyunda birleştirilecekleri için perspektif kesinlikle yok.
- Animasyon gereken karakterler: kafa, gövde ve kollar ayrı parçalar halinde.

## Prompt öneki
Playful children's game illustration for ages 6 to 10. Warm, funny and slightly
wacky, not babyish. Flat color areas with a very subtle paper texture, clean soft-cornered
shapes, warm dark-brown outline (#3D2E2A). Strictly limited palette: cream #FFF6E9,
bread brown #C98A4B, tomato red #E5624B, olive green #8DB36B, sky blue #8CC7E0,
sunflower yellow #F4C95D, plum #7A5C8E, brick red #B5553C, concrete grey #A9A39A.
Flat front or side view, no perspective, no 3D, at most one soft single-tone shadow.
No text, no letters, no numbers, no logos.

## Yasak
- Var olan stüdyo, sanatçı, marka veya karakter adları.
- Gerçekçi yıkım, yaralı insan, korku öğesi. Deprem sahnelerinde bile sadece komik,
  zararsız sallanma ve çökme (çatı şapka gibi uçar, kimse zarar görmez).
- Gerçek kişiler ve çocuk fotoğrafları.
```

### İlk görsel listesi (prototip)

| Klasör | Varlıklar |
|---|---|
| `characters\` | `usta.md` (ana karakter, baretli, alet kemerli), `cirak.md` (sakar çırak, kaskı yamuk), `komsu_teyze.md` (yaşlı, bastonlu), `komsu_aile.md` (anne, baba, çocuk, kedi) |
| `house\` | `wall_brick.md`, `wall_window.md`, `door.md`, `door_wide.md`, `ramp.md`, `roof_light.md`, `roof_heavy.md`, `floor_tile.md`, `brace.md` (çapraz destek) |
| `electric\` | `battery.md`, `wire_straight.md`, `wire_corner.md`, `switch.md`, `bulb_off.md`, `bulb_on.md`, `disco_ball.md` |
| `quake\` | `quake_table.md` (komik, büyük, butonlu bir sallama masası) |
| `scenes\` | `town_bg.md` (mahalle sokağı, boş arsalar), `plot_grid_bg.md` (kareli arsa, üstten görünüş), `house_cutaway_bg.md` (içi görünen boş ev kesiti) |

---

## 6. Önce eğlence kuralları

Her ekran ve her bulmaca bu kurallara göre tasarlanır. Claude Code yeni bir özellik yazmadan önce kendine şu soruyu sorar: "Bu bir oyuncak gibi mi, yoksa ödev gibi mi?"

1. Zamanın çoğu oyun: kurmak, süslemek, yıkmak, evde oynamak. Bulmacalar kısa olur, yaklaşık 30–90 saniye.
2. Bulmaca soru gibi görünmez. Başta ekranda sayı ya da işlem yok. Sayılar, çocuk mekaniği kavradıktan sonra yavaş yavaş görünür hale gelir.
3. Her çözümün eğlenceli bir sonucu olur: ışıklar yanar, parti başlar, komşu kaydıraktan kayar. Puan ve yıldız yok.
4. Hata komiktir, cezalandırılmaz. Can, süre ve "yanlış" sesi yok.
5. Kimse takılıp kalmaz. Çocuk üst üste 3 kez başaramazsa ya da 60 saniye hareketsiz kalırsa çırak gelir: "Ben yapayım mı?" İşi komik ve yarım yamalak yapar, oyun devam eder.
6. Serbest mod her zaman açık. Bulmacalar özel eşyalar açar (kaydırak, gizli geçit, disko topu, ağaç ev).
7. Çocuk ekranında "ders", "beceri", "doğru/yanlış" kelimeleri ve yazılı talimat yok. Yönlendirme ses, animasyon ve el işaretiyle yapılır.

---

## 7. Godot prototip iskeleti

**Amaç:** 6–10 yaş arası çocuklarla oynatılabilecek bir ev ve üç bulmaca. Ölçtüğümüz tek şey: ev bitince çocuk kendiliğinden "bir ev daha" diyor mu?

- **Proje ayarları:** Godot 4.x, 2D. Temel çözünürlük 1920×1080, yatay ekran. `stretch mode = canvas_items`, `aspect = expand`.
- **Sahneler:**
  - `scenes\town.tscn`: Mahalle sokağı. Boş arsalar ve yapılmış evler; komşu bir arsaya gelip istek balonu gösterir.
  - `scenes\request_card.tscn`: Komşunun isteği yazısız, resimlerle anlatılır: 3 yatak simgesi, tekerlekli sandalye simgesi (= rampa ve geniş kapı), kedi simgesi.
  - `scenes\puzzles\plan.tscn`: Plan bulmacası (§8.2).
  - `scenes\puzzles\electric.tscn`: Elektrik bulmacası (§8.3).
  - `scenes\puzzles\quake.tscn`: Deprem Masası (§8.4).
  - `scenes\house_play.tscn`: Bitmiş evin kesiti. Komşular evde yaşar; çocuk eşyaları sürükler, ışıkları açıp kapatır, kediyle oynar.
  - `scenes\free_build.tscn`: Serbest mod. Bütün açılmış parçalarla sınırsız kurma.
  - `scenes\parent_gate.tscn`: Yetişkin kapısı (Mahallo'daki ile aynı mantık).
  - `scenes\parent_panel.tscn`: Taslak ebeveyn paneli. Prototipte sadece hangi bulmacaların çözüldüğünü listeler.
- **Scriptler:**
  - `scripts\save.gd`: `user://save.json` dosyasına atomik yazma (önce geçici dosya, sonra yeniden adlandırma) ve bir önceki kaydın yedeği. Kayıtta `version` alanı bulunur.
  - `scripts\house_data.gd`: `data\houses\*.json` dosyalarını okur ve doğrular.
  - `scripts\helper_apprentice.gd`: Çırağın ne zaman geleceğini ve ne yapacağını yönetir (§6.5).
  - `scripts\sfx.gd`: Yumuşak ses çalıcı; aynı ses üst üste binmez.
- **Etkileşim:** Dokunma alanları en az ~120 px; sadece tek parmakla dokunma ve sürükleme. Her dokunuşa ses ve animasyonla karşılık verilir.

---

## 8. Bulmaca motoru ve ilk üç bulmaca

### 8.1 Veriyle çalışan motor

Yeni bir ev eklemek **kod değil, veri** işi olmalı. Her ev bir JSON dosyasıdır:

```json
{
  "id": "house_001_teyze",
  "neighbor": "komsu_teyze",
  "request": { "bedrooms": 1, "single_floor": true, "ramp": true, "pet": null },
  "plan": { "grid": [8, 6], "rooms": [ { "type": "bedroom", "min_cells": 6 }, { "type": "kitchen", "min_cells": 4 }, { "type": "bath", "min_cells": 3 } ] },
  "electric": { "grid": [6, 4], "battery": [0, 1], "bulbs": [[5, 0], [5, 3]], "available": { "wire_straight": 6, "wire_corner": 4, "switch": 1 } },
  "quake": { "levels": 3, "brace_budget": 3 },
  "rewards": ["slide", "disco_ball"],
  "age_variants": { "6-7": { "show_numbers": false }, "8-10": { "show_numbers": true } }
}
```

İlk sürümde 1 ev yeter. Motor 3 eve kadar ölçeklenebilecek şekilde yazılır.

### 8.2 Plan bulmacası

- Üstten görünen kareli bir arsa. Odalar, sürüklenebilir dikdörtgen bloklardır; köşesinden çekilerek büyütülüp küçültülür.
- Komşunun isteği tutunca (oda sayısı ve en az büyüklük) kapı yeri parlar ve ev yükselir.
- **6–7 yaş:** Odanın içinde sayı yok; oda yeterince büyük olunca içindeki mobilya rahatça sığar, küçükse mobilya sıkışıp komik bir şekilde taşar.
- **8–10 yaş:** Odanın üzerinde "3 × 2 = 6" gibi değerler görünür; komşu "en az 6 kare" ister.
- Arsa taşarsa duvar komşunun bahçesine taşar ve kedi kızgın bakar (komik hata).

### 8.3 Elektrik bulmacası

- Duvarın içi röntgen gibi görünür. Kareli bir alana pil, düz kablo, köşe kablo ve anahtar yerleştirilir.
- Devre kapanınca akım kablolardan parlayarak akar, lambalar yanar. Son lamba yanınca disko topu iner ve parti başlar.
- Anahtar yerleştirilmişse çocuk ışıkları açıp kapatabilir.
- Açık devrede kıvılcım çıkar ve kedinin tüyleri kabarır (zararsız, komik).
- **İleri seviye** (prototipte yok, motor izin versin): seri / paralel bağlama; bir lamba sönünce diğerlerine ne olur?

### 8.4 Deprem Masası

- Bitmiş evin kesiti büyük, komik bir sallama masasının üzerine konur.
- Çocuk, sınırlı sayıdaki çapraz desteği istediği duvarlara sürükler ve hafif ya da ağır çatıdan birini seçer.
- Büyük düğmeye basınca masa 3 şiddette sallanır.
  - **Ayakta kalırsa:** "Güvenli" damgası vurulur, komşu sevinçle taşınır.
  - **Çökerse:** Çatı şapka gibi uçar, duvarlar yumuşakça devrilir, kimse zarar görmez. Usta bir ipucu gösterir: destek koyulmayan duvarı parlatır.
- **Fizik:** Godot `RigidBody2D` ve joint'ler. Sonuç deterministik olmalı: aynı yerleşim her seferinde aynı sonucu verir. Rastgelelik yok, sabit adımlı fizik.
- **Basit kural setiyle başla:** Destek, joint sertliğini artırır; ağır çatı üst kısmı zorlar; simetri dengeyi artırır. Fizik tutarsız davranırsa kural tabanlı bir sonuç hesaplayıp animasyonu ona göre oynat.
- **Hassasiyet:** Ebeveyn panelinde "Deprem Masası'nı gizle" seçeneği bulunur. Gerçekçi yıkım sesi ya da görüntüsü yok.

---

## 9. Çalışma tarzı

- Her büyük adımdan önce kısa bir plan yaz, sonra uygula.
- Ürettiğin her görseli açıp kendin incele. İncelemediğin görseli "hazır" diye bildirme.
- Kodu küçük commit'lerle ilerlet.
- Belirsiz bir tasarım kararında iki seçenek hazırla ve hangisini önerdiğini söyle.
- Mahallo deposuna dokunman gerekirse önce sor (§0, kural 6).

## 10. Bitti tanımı (prototip)

- [ ] `tools\gen.ps1` çalışıyor; görseller Ustaville'in kendi `art\` klasörüne yazılıyor, bütçe ayrı tutuluyor.
- [ ] §5'teki ilk görsel listesi onaylandı ve temizlendi.
- [ ] Bir ev baştan sona oynanıyor: istek kartı → Plan → Elektrik → Deprem Masası → taşınma → evde serbest oyun.
- [ ] Çırak yardımı, komik hatalar ve ödüller (kaydırak, disko topu) çalışıyor.
- [ ] Kayıt sistemi uygulamayı kapatıp açınca ilerlemeyi koruyor.
- [ ] `game\` içinde ağ kodu yok (`Select-String -Path game\scripts\* -Pattern "HTTP"` boş dönüyor).
- [ ] 6–10 yaş arası 5–10 çocukla test için APK hazır.
