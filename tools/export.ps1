# Test icin Android APK uretir: build\ustaville-debug.apk
#
#   .\tools\export.ps1
#   .\tools\export.ps1 -Godot "C:\yol\Godot_console.exe"
#
# Adimlar: ev verisini game\data\houses altina kopyalar (APK yalnizca game\ icini
# paketler), testleri calistirir, ag kodu olmadigini dogrular, APK'yi uretir.
param(
    [string]$Godot = ''
)
$ErrorActionPreference = 'Stop'

if (-not $Godot) {
    if ($env:GODOT_BIN -and (Test-Path $env:GODOT_BIN)) {
        $Godot = $env:GODOT_BIN
    } elseif (Get-Command 'godot' -ErrorAction SilentlyContinue) {
        $Godot = (Get-Command 'godot').Source
    } elseif (Test-Path 'C:\Users\ugunes\Tools\godot\Godot_v4.7.2-stable_win64_console.exe') {
        $Godot = 'C:\Users\ugunes\Tools\godot\Godot_v4.7.2-stable_win64_console.exe'
    }
}

$root = Split-Path -Parent $PSScriptRoot
$game = Join-Path $root 'game'
$apk = Join-Path $root 'build\ustaville-debug.apk'
if (-not $Godot -or -not (Test-Path $Godot)) { throw "Godot bulunamadi: $Godot (-Godot ile yolunu ver ya da GODOT_BIN ayarla)" }

# 1) Ev verisi
$target = Join-Path $game 'data\houses'
if (Test-Path $target) { Remove-Item -Recurse -Force $target }
New-Item -ItemType Directory -Force $target | Out-Null
Copy-Item (Join-Path $root 'data\houses\*.json') $target
Write-Host "Ev verisi kopyalandi: $((Get-ChildItem $target).Count) dosya"

# 2) Ag kodu kontrolu (CLAUDE.md, degismez kural 1)
$hits = Get-ChildItem (Join-Path $game 'scripts') -Recurse -Filter *.gd | Select-String -Pattern 'HTTP|WebSocket'
if ($hits) { $hits | ForEach-Object { Write-Host $_ }; throw 'game\scripts icinde ag kodu var; APK uretilmedi.' }

# 3) Testler
& $Godot --headless --path $game --import 2>&1 | Out-Null
$test = & $Godot --headless --path $game -s res://tests/smoke.gd 2>&1
if ($LASTEXITCODE -ne 0) { $test | Select-String 'HATA' | ForEach-Object { Write-Host $_ }; throw 'Testler gecmedi; APK uretilmedi.' }
Write-Host 'Testler gecti'

# 4) APK
New-Item -ItemType Directory -Force (Split-Path $apk) | Out-Null
if (Test-Path $apk) { Remove-Item $apk }
& $Godot --headless --path $game --export-debug 'Android' $apk 2>&1 | Select-String -Pattern 'ERROR|WARNING: .*export' | ForEach-Object { Write-Host $_ }
if (-not (Test-Path $apk)) { throw 'APK uretilemedi.' }
Write-Host ("APK hazir: {0} ({1:N1} MB)" -f $apk, ((Get-Item $apk).Length / 1MB))
