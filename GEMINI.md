# GEMINI.md — Ustaville

Bu dosya **Gemini CLI** için çalışma talimatıdır.

## Önce bunları oku

1. **`CLAUDE.md`**: Projenin tek kural kaynağı. Değişmez kurallar (§0), görsel üretim
   (§4–5), önce eğlence kuralları (§6), Godot iskeleti (§7) ve bulmacalar (§8) oradadır
   ve Gemini için de aynen geçerlidir. Bu dosyayla çeliştiği bir yer olursa
   **CLAUDE.md geçerlidir**. Kuralları buraya kopyalama: kopyalar zamanla ayrışır.
2. **`ROADMAP.md`**: Ortak iş listesi. Nerede kalındığı, neyin yapılıp neyin
   yapılmadığı ve nedenleri oradadır.

## Komutlar (Windows, PowerShell)

```powershell
# Godot PATH'te değilse: $env:GODOT_BIN ya da tam yol
$godot = 'C:\Users\ugunes\Tools\godot\Godot_v4.7.2-stable_win64_console.exe'

# Testler (her değişiklikten sonra; "SONUÇ: TAMAM" görülmeli)
& $godot --headless --path game -s res://tests/smoke.gd

# Ekran görüntüleri (pencere açar; görsel değişikliklerden sonra bak)
& $godot --path game -s res://tests/shots.gd -- <çıktı klasörü>

# Ağ kodu denetimi (boş dönmeli)
Get-ChildItem game\scripts -Recurse -Filter *.gd | Select-String 'HTTP|WebSocket|StreamPeerTCP'

# APK (testleri ve ağ denetimini de çalıştırır)
.\tools\export.ps1

# Görsel üretim (önce --dry-run; bkz. CLAUDE.md §4)
.\tools\gen.ps1 --prompt-file art\prompts\...\x.md --out art\raw\...\x --n 2 --dry-run
```

## Çalışma kuralları (bu projede yaşanan hatalardan)

- **Doğrulamadığın şeyi "tamamlandı" diye işaretleme.** ROADMAP'te `[x]` koymadan
  önce özelliğin gerçekten çalıştığını gör. Eklenen ama hiçbir yerden çağrılmayan
  kod, çalışan bir özellik değildir.
- **Ekranda gördüğünü değiştirdiysen ekran görüntüsüne bak.** `smoke.gd` görüntüye
  bakmaz; donan bir animasyonu ya da üst üste binen bir yazıyı yakalamaz.
- **Koşullu çizim (`queue_redraw`)**: Oyun `low_processor_mode` ile çalışır. Bir
  sahnede çizimi koşula bağlamadan önce `_draw()` içinde `time` kullanan her şeyi
  bul; o animasyonun koşulu da redraw koşuluna girmeli. Yönlendirme animasyonları
  (ör. Deprem Masası'nın "bana bas" halkası) donarsa çocuk ne yapacağını bilemez.
- **Birimler**: `DisplayServer` fiziksel piksel verir, sahneler 1920×1080 tasarım
  birimiyle çizer. Çentik payı için `Doodles.safe_margins()` kullan.
- **Ebeveyne işlevsiz seçenek gösterme.** Panele düğme eklemeden önce arkasındaki
  özelliğin uçtan uca çalıştığından emin ol.
- **Küçük commit'ler**: Her konu ayrı commit. Birden çok işi tek commit'e koyma.
- **Mahallo deposuna** (`C:\Repos\Mahallo`) dokunmadan önce kullanıcıya sor.
