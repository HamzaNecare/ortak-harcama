# Geliştirme ortamını başlatır: Docker Desktop + PostgreSQL.
#
#   powershell -ExecutionPolicy Bypass -File scripts\start-dev.ps1
#
# Docker Desktop 4.43'te bilinen bir hata var: önceki oturumdan kalan soket dosyaları
# (%LOCALAPPDATA%\Docker\run\dockerInference) silinemez hâle gelir ve Docker açılırken
# hata verip kapanır. Bu betik o klasörü kenara alır; Docker yenisini oluşturur.
# Kalıcı çözüm: Docker Desktop'ı güncellemek.

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot

function Test-Docker { & cmd /c "docker info --format {{.ServerVersion}} 2>nul" }

if (-not (Test-Docker)) {
    $run = Join-Path $env:LOCALAPPDATA "Docker\run"
    if (Test-Path (Join-Path $run "dockerInference")) {
        Get-Process | Where-Object { $_.ProcessName -match "^(Docker Desktop|com\.docker\.)" } |
            Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 3
        $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
        Rename-Item $run "run.old-$stamp"
        Write-Host "Kilitli Docker soket klasörü kenara alındı: run.old-$stamp"
    }
    Start-Process "C:\Program Files\Docker\Docker\Docker Desktop.exe"
    Write-Host -NoNewline "Docker bekleniyor"
    for ($i = 0; $i -lt 60 -and -not (Test-Docker); $i++) { Start-Sleep -Seconds 3; Write-Host -NoNewline "." }
    Write-Host ""
    if (-not (Test-Docker)) { throw "Docker başlatılamadı." }
}

docker compose -f (Join-Path $root "docker-compose.yml") up -d --wait db
Write-Host "PostgreSQL hazır. Arka uç: cd backend; .venv\Scripts\uvicorn app.main:app --reload"
