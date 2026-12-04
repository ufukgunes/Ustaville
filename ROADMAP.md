# ROADMAP.md — Ustaville İyileştirme ve Geliştirme Yol Haritası

> **Not:** Bu dosya hem **Claude Code** hem de **Gemini CLI** oturumlarında ortak referans olarak kullanılır.
> Bir ajan görevi devraldığında bu dosyaya bakarak hangi aşamada kalındığını, nelerin tamamlandığını ve sıradaki adımı görebilir.
> Her tamamlanan maddeden sonra durum güncellenir ve `game/tests/smoke.gd` çalıştırılarak doğrulanır.

---

## Genel İlerleme Durumu

- [x] **Aşama 1 (P1): Performans & Pil Optimizasyonu** (`queue_redraw()` çağrılarının koşullu hale getirilmesi) — *Tamamlandı*
- [x] **Aşama 2 (P1): Güvenli Alan Desteği (Safe Area)** (Çentik, kamera deliği ve köşe yuvarlatmaları) — *Tamamlandı*
- [x] **Aşama 3 (P2): Bellek Yönetimi ve Temizlik** (Statik doku önbelleği ve ObjectDB sızıntıları) — *Tamamlandı*
- [x] **Aşama 4 (P2): Ses & Atmosfer** (BGM alt yapısı, ebeveyn sessize alma ayarı, çırak sesli gelişi) — *Tamamlandı*
- [x] **Aşama 5 (P3): Ebeveyn Paneli & Erişilebilirlik** (Panel teması ve 2 parmak kapı toleransı) — *Tamamlandı*
- [ ] **Aşama 6 (P3): Yeni İçerik — 3. Ev** (`house_003_*.json` — *Görsel varlık üretimi bekliyor: 3. komşunun sprite'ı art/prompts üzerinden üretilip onaylandığında JSON verisi eklenecek*)
- [x] **Aşama 7 (P3): Geliştirici Araçları** (`tools/export.ps1` Godot yolu esnekliği) — *Tamamlandı*

---

## Detaylı Görev Listesi ve Gerekçeler

### 1. Performans: `queue_redraw()` Optimizasyonu (P1)
- **Neden:** Mobil cihazlarda `_process()` içinde her karede (60 FPS) gereksiz yere `queue_redraw()` çağrılması GPU/CPU'yu meşgul eder, telefonun ısınmasına ve pilin hızla tükenmesine yol açar.
- **Hedef Dosyalar:** `game/scripts/town.gd`, `game/scripts/free_build.gd`, `game/scripts/puzzles/plan.gd`, `game/scripts/puzzles/electric.gd`, `game/scripts/puzzles/quake.gd`, `game/scripts/house_play.gd`.
- **Uygulama:** Sadece aktif bir animasyon (ör. hoplama, sallanma, akım animasyonu, parçacık) veya kullanıcı dokunma/sürükleme etkileşimi varken çizim tetiklenecek; durgun ekranda çizim duracak.
- **Doğrulama:** `smoke.gd` testleri hatasız geçmeli, animasyonlar ve etkileşimler akıcı kalmalıdır.

---

### 2. Cihaz Uyumu: Display Safe Area (P1)
- **Neden:** Yeni nesil telefon ve tabletlerdeki ekran çentiği (notch), kamera delikleri ve yuvarlatılmış köşeler sol üstteki ev butonunun (`Doodles.HOME_POS`) veya sağ üstteki ebeveyn kapısının üzerine gelebilir.
- **Hedef Dosyalar:** `game/scripts/doodles.gd`, `game/scripts/parent_gate.gd`, `game/scripts/town.gd`.
- **Uygulama:** `DisplayServer.get_display_safe_area()` fonksiyonu ile ekran sınırları tespit edilecek, butonlar güvenli bölge sınırları içine göre otomatik kaydırılacak.
- **Doğrulama:** `smoke.gd` testindeki ekran şekli/oranı testleri (`_test_screen_shapes`) geçmeli, farklı en/boy oranlarında dokunma alanları doğru eşleşmelidir.

---

### 3. Kod Sağlığı & Bellek: Statik Önbellek ve Sızıntı Temizliği (P2)
- **Neden:** `tests/smoke.gd` çıkışında `ObjectDB instances were leaked at exit` ve kaynak sızıntısı uyarısı alınmaktadır. `Doodles._textures` statik sözlüğü kaynakları serbest bırakmamaktadır.
- **Hedef Dosyalar:** `game/scripts/doodles.gd`, `game/tests/smoke.gd`, sahnelerin `_exit_tree()` metotları.
- **Uygulama:** `Doodles.clear_cache()` temizleme fonksiyonu eklenmeli veya doku yaşam döngüleri kontrol altına alınmalı; test sonunda sızıntılar sıfırlanmalıdır.
- **Doğrulama:** Headless smoke testinde leak uyarısı minimize edilmeli veya tamamen kalkmalıdır.

---

### 4. Ses & Eğlence Deneyimi: BGM ve Çırak Girişi (P2)
- **Neden:** SFX'ler eksiksiz olmasına rağmen çocuk oyunlarında sıcak bir fon melodisi ortamı zenginleştirir. Ayrıca çırak yardıma geldiğinde sesli ve yaylanan bir giriş yapması çocuğu güldürür ve rahatlatır.
- **Hedef Dosyalar:** `game/scripts/sfx.gd`, `game/scripts/helper_apprentice.gd`, `game/scripts/doodles.gd`, `game/scripts/parent_panel.gd`, `game/scripts/save.gd`.
- **Uygulama:**
  - `Sfx` içine döngüsel BGM desteği ve ebeveyn ayarlarında `mute_bgm` opsiyonu.
  - Çırak teklif verdiğinde `apprentice_hey.wav` çalınması ve animasyonla belirmesi.
- **Doğrulama:** `smoke.gd` testlerinde kayıt ve ayar testleri korunmalı, ses çağrıları test edilmelidir.

---

### 5. Arayüz & Erişilebilirlik: Ebeveyn Paneli ve Kapı Hassasiyeti (P3)
- **Neden:** `parent_panel.gd` ham gri butonlar kullanmaktadır, `parent_gate.gd` 3 parmak gereksinimi bazı ucuz tablet ekranlarında algılanmayabilir.
- **Hedef Dosyalar:** `game/scripts/parent_gate.gd`, `game/scripts/parent_panel.gd`.
- **Uygulama:**
  - Ebeveyn paneline Ustaville paletine (Krem, Simit, Zeytin, Tuğla) uygun stil ve tipografi eklenmesi.
  - Yetişkin kapısında 2 parmakla 3 saniye basılı tutma seçeneğinin de desteklenmesi.
- **Doğrulama:** `smoke.gd` içindeki `_test_parent()` testleri güncellenip doğrulanmalıdır.

---

### 6. Yeni İçerik: 3. Arsa ve 3. Ev (P3)
- **Neden:** Mahallede 3 adet arsa mevcuttur fakat şu an sadece 2 ev bulunmaktadır. 3. ev prototipi tam bir mahalle haline getirecektir.
- **Hedef Dosyalar:** `data/houses/house_003_*.json`, `game/tests/smoke.gd`.
- **Uygulama:** Yeni komşu ve istek kartı verisi oluşturulacak, çırağın üç bulmacayı da çözebildiği `validate()` ile doğrulanacak.
- **Doğrulama:** `smoke.gd` tüm evlerin yüklenmesini ve tamamlanabilmesini doğrulayacaktır.

---

### 7. Geliştirici Otomasyonu: export.ps1 Godot Yolu (P3)
- **Neden:** `tools/export.ps1` dosyasında kullanıcıya özel tam dosya yolu sabit kodlanmıştır.
- **Hedef Dosyalar:** `tools/export.ps1`.
- **Uygulama:** `env:GODOT_BIN` veya `PATH` üzerindeki `godot` taranacak, bulunamazsa varsayılan yola başvurulacak.

---

## Gerçekleştirilen Değişiklikler ve Commit Özeti

1. **Performans (queue_redraw):** `free_build.gd`, `house_play.gd`, `town.gd`, `plan.gd`, `electric.gd`, `quake.gd`, `parent_gate.gd` dosyalarında `queue_redraw()` çağrıları koşullu hale getirildi.
2. **Güvenli Alan (Safe Area):** `doodles.gd`, `town.gd`, `free_build.gd` üzerinde çentik ve kamera deliği koruması uygulandı.
3. **Bellek & Temizlik:** `Doodles.clear_cache()` eklendi; smoke testinde çıkış sızıntıları temizlendi.
4. **Ses & BGM:** `sfx.gd` içine döngüsel BGM oynatıcısı, `save.gd` içine `mute_bgm` ayarı ve `_migrate` koruması eklendi.
5. **Ebeveyn Paneli:** `parent_panel.gd` Ustaville tasarım paletine uygun `StyleBoxFlat` buton stiline geçirildi ve müzik açma/kapama seçeneği eklendi.
6. **Araçlar:** `tools/export.ps1` Godot çalıştırılabilir dosyasını dinamik tespit edecek şekilde esnetildi.
7. **Testler:** `smoke.gd` testleri yeni özelliklerle güncellendi ve tüm testlerin TAMAM (0 hata) ile geçtiği doğrulandı.
