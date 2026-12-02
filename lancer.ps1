# Lance la Smart Greenhouse en local (API Symfony + app web Flutter) dans Docker,
# branchée sur la base PostgreSQL Render définie dans greenhouse_api/.env.local.
# Usage : clic droit > Exécuter avec PowerShell, ou  .\lancer.ps1
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$api  = Join-Path $root 'backend+flutter\greenhouse_api'
$web  = Join-Path $root 'backend+flutter\verdia_app\build\web'
$port = 18080

$line = Get-Content (Join-Path $api '.env.local') | Where-Object { $_ -match '^DATABASE_URL=' } | Select-Object -Last 1
if (-not $line) { throw 'DATABASE_URL introuvable dans greenhouse_api\.env.local' }
$db = ($line -replace '^DATABASE_URL=', '').Trim('"')

docker info *> $null
if ($LASTEXITCODE -ne 0) { throw 'Docker Desktop ne tourne pas : lance-le puis réessaie.' }

docker image inspect greenhouse-api:test *> $null
if ($LASTEXITCODE -ne 0) {
  Write-Host 'Construction de l''image (une seule fois, ~5 min)...'
  docker build --target api -t greenhouse-api:test $root
}

docker rm -f greenhouse-local *> $null
$secret = -join ((48..57) + (97..102) | Get-Random -Count 32 | ForEach-Object { [char]$_ })
docker run -d --name greenhouse-local -p "${port}:10000" `
  -e "DATABASE_URL=$db" -e "APP_SECRET=$secret" -e "JWT_PASSPHRASE=$secret$secret" `
  -e 'CORS_ALLOW_ORIGIN=^https?://(localhost|127\.0\.0\.1)(:[0-9]+)?$' greenhouse-api:test | Out-Null

Write-Host 'Démarrage du serveur...'
for ($i = 0; $i -lt 60; $i++) {
  Start-Sleep 2
  try { if ((Invoke-WebRequest "http://127.0.0.1:$port/api/health" -UseBasicParsing -TimeoutSec 3).StatusCode -eq 200) { break } } catch {}
}

if (Test-Path $web) {
  docker exec greenhouse-local rm -rf /var/www/html/public/app | Out-Null
  docker cp $web greenhouse-local:/var/www/html/public/app | Out-Null
  docker exec greenhouse-local chown -R www-data:www-data /var/www/html/public/app | Out-Null
}

Write-Host "Prêt : http://127.0.0.1:$port/app/   (API : http://127.0.0.1:$port/api/docs)"
Write-Host 'Arrêter : docker rm -f greenhouse-local'
Start-Process "http://127.0.0.1:$port/app/"
