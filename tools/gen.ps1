# Mahallo'daki ortak gorsel araclarini Ustaville icin calistirir.
#
#   .\tools\gen.ps1 --prompt-file art\prompts\characters\usta.md --out art\raw\characters\usta --n 2 --dry-run
#   .\tools\gen.ps1 budget
#   .\tools\gen.ps1 approve art\raw\characters\usta_x.png usta --character
#   .\tools\gen.ps1 cutout art\approved\usta.png
#
# Ilk parametre budget / approve / cutout ise o arac, degilse generate.py calisir.
# Butun parametreler oldugu gibi iletilir; goreli yollar Ustaville kokune goredir.
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$mahallo = 'C:\Repos\Mahallo'
$python = Join-Path $mahallo 'tools\.venv\Scripts\python.exe'

$tool = 'generate'
$rest = $args
if ($args.Count -gt 0 -and $args[0] -in @('generate', 'budget', 'approve', 'cutout')) {
    $tool = $args[0]
    $rest = @($args | Select-Object -Skip 1)
}
$script = Join-Path $mahallo "tools\art\$tool.py"

if (-not (Test-Path $python)) { throw "Mahallo Python ortami bulunamadi: $python" }
if (-not (Test-Path $script)) { throw "Arac bulunamadi: $script" }

Push-Location $root
try {
    & $python $script --root $root @rest
    $code = $LASTEXITCODE
}
finally {
    Pop-Location
}
exit $code
