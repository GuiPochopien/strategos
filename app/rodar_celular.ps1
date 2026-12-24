# Abre o app no navegador do celular, pela rede Wi-Fi de casa (o celular e o computador na mesma rede).
# Opção 1 (modo demonstração): não usa o Supabase; mostra as telas com respostas de exemplo e não grava nada.
# Opção 2: usa o Supabase, com a URL e a chave guardadas pelo rodar.bat (supabase.local.json).
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

git pull

Write-Host ''
Write-Host '1 = modo demonstração (sem Supabase, nada é gravado)'
Write-Host '2 = com o Supabase (o seu round de verdade)'
$opcao = Read-Host 'Escolha 1 ou 2'

$defines = @()
if ($opcao -eq '2') {
  $cfg = Join-Path $PSScriptRoot 'supabase.local.json'
  if (-not (Test-Path $cfg)) {
    $url = Read-Host 'URL do Supabase (https://....supabase.co)'
    $chave = Read-Host 'Chave publicavel (publishable/anon)'
    @{ url = $url.Trim(); chave = $chave.Trim() } | ConvertTo-Json | Set-Content $cfg
  }
  $c = Get-Content $cfg -Raw | ConvertFrom-Json
  $defines = @("--dart-define=SUPABASE_URL=$($c.url)", "--dart-define=SUPABASE_KEY=$($c.chave)")
}

# o endereço deste computador na rede de casa (o celular abre por ele)
$ips = Get-NetIPAddress -AddressFamily IPv4 |
  Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } |
  Select-Object -ExpandProperty IPAddress
$porta = 8080

Write-Host ''
Write-Host '================================================================'
Write-Host ' Quando aparecer "is being served at", abra no navegador do celular:'
foreach ($ip in $ips) { Write-Host "   http://${ip}:$porta" }
Write-Host ' (se aparecer mais de um endereço, o certo costuma começar com 192.168.)'
Write-Host ' Se o Windows perguntar sobre o firewall, clique em Permitir acesso.'
Write-Host ' Para parar: feche esta janela ou aperte q.'
Write-Host '================================================================'
Write-Host ''

flutter pub get
flutter run -d web-server --release --web-hostname 0.0.0.0 --web-port $porta @defines
