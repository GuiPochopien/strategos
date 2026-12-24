# Puxa a versão nova do GitHub e abre o app no Chrome, ligado ao Supabase.
# Na primeira vez pergunta a URL e a chave publicável e guarda em supabase.local.json
# (fica só no seu computador: o arquivo está no .gitignore).
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

git pull

$cfg = Join-Path $PSScriptRoot 'supabase.local.json'
if (-not (Test-Path $cfg)) {
  $url = Read-Host 'URL do Supabase (https://....supabase.co)'
  $chave = Read-Host 'Chave publicavel (publishable/anon)'
  @{ url = $url.Trim(); chave = $chave.Trim() } | ConvertTo-Json | Set-Content $cfg
}
$c = Get-Content $cfg -Raw | ConvertFrom-Json

flutter pub get
flutter run -d chrome --dart-define=SUPABASE_URL=$($c.url) --dart-define=SUPABASE_KEY=$($c.chave)
