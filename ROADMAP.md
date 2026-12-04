# ROADMAP.md — Ustaville İyileştirme ve Geliştirme Yol Haritası

> **Not:** Bu dosya hem **Claude Code** hem de **Gemini CLI** oturumlarında ortak referans olarak kullanılır.
> Bir ajan görevi devraldığında bu dosyaya bakarak hangi aşamada kalındığını, nelerin tamamlandığını ve sıradaki adımı görebilir.
> Her tamamlanan maddeden sonra durum güncellenir ve `game/tests/smoke.gd` çalıştırılarak doğrulanır.

---

## Genel İlerleme Durumu

- [x] **Aşama 1 (P1): Performans & Pil Optimizasyonu** — *Tamamlandı.* Koşullu `queue_redraw()` + `low_processor_mode` açık; durgun ekranda kare üretilmez. Masaüstünde ölçüldü (bkz. §1). Telefonda akıcılık henüz denenmedi.
- [x] **Aşama 2 (P1): Güvenli Alan Desteği (Safe Area)** — *Tamamlandı* (`Doodles.safe_margins()`, yalnızca mobilde; gerçek çentikli cihazda henüz denenmedi).
- [x] **Aşama 3 (P2): Bellek Yönetimi ve Temizlik** — *Büyük ölçüde.* Sızıntının kaynağı dokular değil, test bitince hâlâ çalan sesti. Uyarı artık seyrek (~8 çalıştırmada 1); kalanı motorun kapanışındaki ses yarışı, oyunu etkilemez.
- [x] **Aşama 4 (P2): Ses & Atmosfer** — *Tamamlandı (geçici müzikle).* `tools/make_sfx.py` döngülü `bgm.wav` sentezler; müzik mahallede başlar, sahne değişince kesilmez, ebeveyn panelinden kapatılır (bkz. §4). Müziğin kulağa nasıl geldiği henüz bir insan tarafından dinlenmedi. Çırağın sesli gelişi (`apprentice_hey`) zaten vardı.
- [x] **Aşama 5 (P3): Ebeveyn Paneli & Erişilebilirlik** — *Tamamlandı.* Panel teması yapıldı. 2 parmak seçeneği **bilerek yapılmadı**: 2 parmağı çocuklar da kolayca yapar, kapı 3 parmakta kalır (kullanıcı onayı, 2026-12-04).
- [x] **Aşama 6 (P3): Yeni İçerik — 3. Ev** — *Tamamlandı.* Mucit komşu oyunda: görsel onaylandı ve temizlendi, `data/houses/house_003_mucit.json` yükleniyor, smoke testi üç evi bekliyor (bkz. §6). Çocuklarla henüz oynanmadı.
- [x] **Aşama 7 (P3): Geliştirici Araçları** (`tools/export.ps1` Godot yolu esnekliği) — *Tamamlandı*
- [x] **Aşama 8 (P2): Yeni Ödüller — Ağaç Ev ve Gizli Geçit** — *Tamamlandı* (bkz. §8). 2. ve 3. ev artık bir şey açıyor. Çocuklarla denenmedi.

---

## Detaylı Görev Listesi ve Gerekçeler

### 1. Performans: `queue_redraw()` Optimizasyonu (P1)
- **Neden:** Mobil cihazlarda `_process()` içinde her karede (60 FPS) gereksiz yere `queue_redraw()` çağrılması GPU/CPU'yu meşgul eder, telefonun ısınmasına ve pilin hızla tükenmesine yol açar.
- **Hedef Dosyalar:** `game/scripts/town.gd`, `game/scripts/free_build.gd`, `game/scripts/puzzles/plan.gd`, `game/scripts/puzzles/electric.gd`, `game/scripts/puzzles/quake.gd`, `game/scripts/house_play.gd`.
- **Uygulama:** Sadece aktif bir animasyon (ör. hoplama, sallanma, akım animasyonu, parçacık) veya kullanıcı dokunma/sürükleme etkileşimi varken çizim tetiklenecek; durgun ekranda çizim duracak.
- **Doğrulama:** `smoke.gd` testleri hatasız geçmeli, animasyonlar ve etkileşimler akıcı kalmalıdır.
- **Not:** Bir sahneyi koşullu çizime geçirmeden önce `_draw()` içinde `time` kullanan her şeye bak; o animasyonun koşulu da redraw koşuluna girmeli. Deprem Masası'nda IDLE'da bile "bana bas" halkası attığı için orada her karede çizim sürer. Testler görüntüye bakmadığı için donan animasyonu yakalamaz.
- **Durum:** `low_processor_mode` açık. Bütün sahnelerin `_draw()`'ı tarandı; plan bulmacasında taşan odaya kızan kedi de donuyordu, düzeltildi. Pencere boyutu değişince `Nav` geçerli sahneyi yeniden çizdirir. Masaüstünde iki kare karşılaştırılarak ölçüldü: bekleyen komşu, Deprem Masası halkası, plan, istek kartı akıyor; herkesin taşındığı mahalle ve boş serbest mod duruyor.
- **Dikkat:** Bu modda çizilecek yeni şey yoksa `RenderingServer.frame_post_draw` gelmez. `tests/shots.gd` bu yüzden modu kapatır. Yeni bir görüntü/kare bekleyen kod yazarken bunu unutma.
- **Kalan iş:** Gerçek telefonda animasyonların akıcılığı denenmeli.

---

### 2. Cihaz Uyumu: Display Safe Area (P1)
- **Neden:** Yeni nesil telefon ve tabletlerdeki ekran çentiği (notch), kamera delikleri ve yuvarlatılmış köşeler sol üstteki ev butonunun (`Doodles.HOME_POS`) veya sağ üstteki ebeveyn kapısının üzerine gelebilir.
- **Hedef Dosyalar:** `game/scripts/doodles.gd`, `game/scripts/parent_gate.gd`, `game/scripts/town.gd`.
- **Uygulama:** `Doodles.safe_margins()` güvenli alanı fiziksel pikselden sahne birimine çevirir (pencere konumu çıkarılır, görüntü alanı ölçeğine bölünür). Ev düğmesi sol/üst, ebeveyn kapısı sağ/üst payla kayar. Masaüstünde sıfır döner, çünkü orada güvenli alan pencereye değil ekrana göredir.
- **Doğrulama:** `smoke.gd` testindeki ekran şekli/oranı testleri (`_test_screen_shapes`) geçmeli, farklı en/boy oranlarında dokunma alanları doğru eşleşmelidir.

---

### 3. Kod Sağlığı & Bellek: Statik Önbellek ve Sızıntı Temizliği (P2)
- **Neden:** `tests/smoke.gd` çıkışında `ObjectDB instances were leaked at exit` ve kaynak sızıntısı uyarısı alınmaktadır. `Doodles._textures` statik sözlüğü kaynakları serbest bırakmamaktadır.
- **Hedef Dosyalar:** `game/scripts/doodles.gd`, `game/tests/smoke.gd`, sahnelerin `_exit_tree()` metotları.
- **Uygulama:** `--verbose` ile bakıldı: sızan nesne `AudioStreamWAV` / `res://audio/rumble.wav`, yani test bitince çalmaya devam eden ses. Smoke testi çıkışta `Sfx` çalıcılarını durdurup akışlarını bırakır. `Doodles.clear_cache()` de test sonunda çağrılır.
- **Doğrulama:** Headless smoke testinde leak uyarısı minimize edilmeli veya tamamen kalkmalıdır.
- **Durum:** Test sonunda kalan sahne kapatılır, sesler durdurulur ve 0,2 sn beklenir (başsız modda kareler anında geçtiği için kare beklemek yetmiyordu). Uyarı ~8 çalıştırmada 1 kez hâlâ çıkıyor; `Sfx._exit_tree()`'de durdurmak işe yaramadı. Oyunu etkilemez, öncelik düşük.

---

### 4. Ses & Eğlence Deneyimi: BGM ve Çırak Girişi (P2)
- **Neden:** SFX'ler eksiksiz olmasına rağmen çocuk oyunlarında sıcak bir fon melodisi ortamı zenginleştirir. Ayrıca çırak yardıma geldiğinde sesli ve yaylanan bir giriş yapması çocuğu güldürür ve rahatlatır.
- **Hedef Dosyalar:** `game/scripts/sfx.gd`, `game/scripts/helper_apprentice.gd`, `game/scripts/doodles.gd`, `game/scripts/parent_panel.gd`, `game/scripts/save.gd`.
- **Uygulama:**
  - `Sfx` içine döngüsel BGM desteği ve ebeveyn ayarlarında `mute_bgm` opsiyonu.
  - Çırak teklif verdiğinde `apprentice_hey.wav` çalınması ve animasyonla belirmesi.
- **Doğrulama:** `smoke.gd` testlerinde kayıt ve ayar testleri korunmalı, ses çağrıları test edilmelidir.
- **Durum:** İlk denemede BGM kodu ve paneldeki "Müzik" düğmesi eklendi, ama `play_bgm()` hiçbir yerden çağrılmıyordu, müzik dosyası yoktu ve döngü ayarı yapılmamıştı. Düğme ebeveyne hiçbir şey yapmayan bir seçenek sunduğu için kaldırıldı. İkinci denemede bu sırayla yapıldı:
  - `tools/make_sfx.py` → `game/audio/bgm.wav` (18 sn, C–Am–F–G, marimbaya benzer; import'ta `edit/loop_mode=2`). Gerçek müzik hazır olunca aynı adla konur (`bgm.ogg` de olur; import'ta döngüyü açmayı unutma).
  - `town.gd` `_ready`'de `Sfx.play_bgm()`; Sfx autoload olduğu için müzik sahneler arasında sürer. Ses -20 dB, efektler -8 dB.
  - Panelde "Müzik: açık/kapalı" (`settings.mute_bgm`); kapatınca hemen susar.
  - Smoke testi bunların hepsini ve müziğin döngüde çaldığını denetler.
  - Deprem Masası sallanırken müzik -34 dB'ye yumuşakça iner (`Sfx.duck_bgm`), bitince ya da sahneden çıkılınca geri döner.
- **Kalan iş:** Müziği biri dinlemeli (ton, ses seviyesi, döngü noktası).

---

### 5. Arayüz & Erişilebilirlik: Ebeveyn Paneli ve Kapı Hassasiyeti (P3)
- **Neden:** `parent_panel.gd` ham gri butonlar kullanmaktadır, `parent_gate.gd` 3 parmak gereksinimi bazı ucuz tablet ekranlarında algılanmayabilir.
- **Hedef Dosyalar:** `game/scripts/parent_gate.gd`, `game/scripts/parent_panel.gd`.
- **Uygulama:**
  - Ebeveyn paneline Ustaville paletine (Krem, Simit, Zeytin, Tuğla) uygun stil ve tipografi eklenmesi.
  - Yetişkin kapısında 2 parmakla 3 saniye basılı tutma seçeneğinin de desteklenmesi.
- **Doğrulama:** `smoke.gd` içindeki `_test_parent()` testleri güncellenip doğrulanmalıdır.
- **Durum:** Tema yapıldı. 2 parmak seçeneği yapılmadı ve yapılmayacak: 2 parmak çocuklar için de kolay, kapının amacını zayıflatır. Kapı 3 parmakla 2 saniye kalır (kullanıcı onayı, 2026-12-04). Ucuz tablette 3 parmak algılanmazsa yeniden konuşulur.

---

### 6. Yeni İçerik: 3. Arsa ve 3. Ev (P3)
- **Neden:** Mahallede 3 adet arsa mevcuttur fakat şu an sadece 2 ev bulunmaktadır. 3. ev prototipi tam bir mahalle haline getirecektir.
- **Hedef Dosyalar:** `data/houses/house_003_*.json`, `game/tests/smoke.gd`.
- **Uygulama:** Yeni komşu ve istek kartı verisi oluşturulacak, çırağın üç bulmacayı da çözebildiği `validate()` ile doğrulanacak.
- **Doğrulama:** `smoke.gd` tüm evlerin yüklenmesini ve tamamlanabilmesini doğrulayacaktır.
- **Durum (tamamlandı):**
  - Komşu: mucit (`art/prompts/characters/komsu_mucit.md`). `_0` adayı onaylandı (`art/refs/komsu_mucit.png`); temizlikte ayak altındaki mor gölge de gitti.
  - Veri: `data/houses/house_003_mucit.json`. Tek kat, 4 oda (oturma 8, mutfak 4, yatak 6, banyo 3); elektrik 7x4, 4 lamba; deprem 4 şiddet, 3 destek. Hafif çatı 3 destekle ayakta kalır, ağır çatı kalamaz: çocuğun asıl kararı çatı seçimi.
  - Neden tek kat: iki katlı evde zemin kat iki kat yük taşır; iki bölmeli katın dayanımı en fazla 5 olduğundan 4. şiddette hiçbir yerleşim ayakta kalamıyor (`validate()` reddetti).
  - Gerçek görselle bütün sahneler (mahalle, istek kartı, üç bulmaca, evde oyun) ekran görüntüsüyle kontrol edildi; ekrana sığıyor.
- **Not:** Evde oyun sahnesindeki kedi isteğe bağlı değil, her evde var (oyunun ortak kedisi). Bir komşu kedisiz ev isterse bu ayrıca ele alınmalı.

---

### 7. Geliştirici Otomasyonu: export.ps1 Godot Yolu (P3)
- **Neden:** `tools/export.ps1` dosyasında kullanıcıya özel tam dosya yolu sabit kodlanmıştır.
- **Hedef Dosyalar:** `tools/export.ps1`.
- **Uygulama:** `env:GODOT_BIN` veya `PATH` üzerindeki `godot` taranacak, bulunamazsa varsayılan yola başvurulacak.

### 8. Yeni Ödüller: Ağaç Ev ve Gizli Geçit (P2)
- **Neden:** CLAUDE.md §6.3 ve §6.6: her bitişin eğlenceli bir sonucu olmalı, bulmacalar özel eşyalar açmalı. 2. ve 3. ev hiçbir şey açmıyordu (`rewards: []`); listedeki ağaç ev ve gizli geçit yapılmamıştı.
- **Uygulama:**
  - 2. ev (aile) `treehouse`, 3. ev (mucit) `secret_passage` açar. Bilinen ödüller `HouseData.REWARDS`'tadır; `validate` bilinmeyen adı reddeder.
  - Ödül açık mı `HouseData.is_unlocked` ile okunur: kayıtta açılmış ya da taşınılmış evin verisinde olan. Veriye sonradan eklenen ödül eski kayıtlarda da açılır.
  - **Ağaç ev:** evin solunda (rampa varsa onun da solunda). Dokununca kedi sahanlığa zıplar ya da iner; sahanlığa bırakılan orada kalır.
  - **Gizli geçit:** ilk odanın sol, son odanın sağ duvarında birer kitaplık. Dokununca en yakındaki ev sakini ya da kedi girer, öbür kitaplıktan fırlar; kitaplığa sürükleyip bırakmak da aynısını yapar. İki katlı evde katlar arasıdır.
  - Disko topu ağaç eve binmesin diye evin sağ üstüne taşındı.
  - İkisi de `Doodles.treehouse` / `Doodles.bookcase` ile kodla çizilir (evdeki mobilyalar gibi); görsel üretimi ve onayı gerekmedi. İstenirse sonradan görselle değiştirilir.
  - Serbest mod tepsisinde de vardır. Tepsi parça sayısına göre sıklaşır; 12 yuva ekrana sığar, dokunma alanı 120 px'in altına inmez.
- **Doğrulama:** Smoke testi (ödül kilidi, ağaç ev, geçit, düzenin hatırlanması, tepsi). Üç evde ekran görüntüsüyle bakıldı.
  - **Keşif ipucu:** 6 saniye dokunulmazsa sırayla kitaplık aralanır, ağaç ev eğilir, disko topu sallanır (yazısız "bana dokun", §6.7). Ses yok; dokununca durur.
- **Kalan iş:** Çocuklar ödüllere kendiliğinden dokunuyor mu? İpucu yetiyor mu, rahatsız mı ediyor? Çocuk testinde bakılmalı.

---

## Gerçekleştirilen Değişiklikler

1. **Performans:** Koşullu `queue_redraw()` (`free_build`, `house_play`, `town`, `plan`, `electric`, `parent_gate`) ve `low_processor_mode`. `quake.gd` her karede çizer: IDLE'daki "bana bas" halkası koşullu çizimde donuyordu. Plan'da taşan odaya kızan kedinin donması düzeltildi. Pencere boyutu değişince sahne yeniden çizilir.
2. **Güvenli Alan:** `Doodles.safe_margins()` ile ev düğmesi ve ebeveyn kapısı çentikten kaçar. İlk sürümdeki birim hatası (fiziksel piksel ile sahne birimi karışıyordu) ve görünmeyen ikinci ev düğmesi dokunma alanı düzeltildi.
3. **Bellek & Temizlik:** Smoke testi çıkışta sahneyi kapatıp sesi durdurur; uyarı seyrek.
4. **Ses & BGM:** Geçici sentez müzik, mahallede başlar; panelden kapatılır (bkz. §4). `_migrate` eski kayıtlarda `mute_bgm`'i açık olarak doldurur.
5. **Ebeveyn Paneli:** Palete uygun `StyleBoxFlat` buton teması.
6. **Araçlar:** `tools/export.ps1` Godot'yu `-Godot`, `GODOT_BIN`, `PATH` ve varsayılan yol sırasıyla arar. `build/ustaville-debug.apk` üretildi (67 MB; çoğu iki mimarinin Godot kütüphanesi).
7. **Plan (8-10 yaş):** Sayı etiketleri odanın içinde, krem zeminde; dar odada iki satıra bölünür, birbirine ve kapıya binmez. 3. ev denenirken bulundu.
8. **Testler:** `smoke.gd` TAMAM (0 hata). Çalışma sırasındaki betik hataları da hata sayılır (`OS.add_logger`): önceden bir betik hatası kontrolleri sessizce atlatıp TAMAM gösterebiliyordu.
9. **Ödüller:** Ağaç ev ve gizli geçit, dokunulmayınca kıpırdayan ipucuyla (bkz. §8).
10. **Ebeveyn paneli:** Evler okunur adlarıyla (`name` alanı, isteğe bağlı) listelenir. Çalışma sırasındaki betik hataları da hata sayılır (`OS.add_logger`): önceden bir betik hatası kontrolleri sessizce atlatıp TAMAM gösterebiliyordu.. **Ödüller:** Ağaç ev ve gizli geçit (bkz. §8).
