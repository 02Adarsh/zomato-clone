# One-shot backend runner for Windows (no venv activation needed).
#   powershell -ExecutionPolicy Bypass -File scripts\run-backend.ps1
$ErrorActionPreference = "Stop"
$backend = Join-Path $PSScriptRoot "..\backend"
Set-Location $backend

Write-Host "==> backend folder: $backend" -ForegroundColor Cyan

if (-not (Test-Path ".\.venv\Scripts\python.exe")) {
    Write-Host "==> creating virtual environment (.venv)" -ForegroundColor Cyan
    python -m venv .venv
}
$py = ".\.venv\Scripts\python.exe"

Write-Host "==> installing dependencies (first run takes a few minutes)" -ForegroundColor Cyan
& $py -m pip install --upgrade pip --quiet
& $py -m pip install -r requirements.txt --quiet

if (-not (Test-Path ".env")) {
    Copy-Item ".env.example" ".env"
    Write-Host "==> created .env from .env.example" -ForegroundColor Cyan
}

Write-Host "==> migrating database" -ForegroundColor Cyan
& $py manage.py migrate --noinput

$ip = (Get-NetIPAddress -AddressFamily IPv4 |
       Where-Object { $_.IPAddress -notmatch '^(127\.|169\.254\.)' -and $_.PrefixOrigin -ne 'WellKnown' } |
       Select-Object -First 1).IPAddress

Write-Host ""
Write-Host "  App   : http://localhost:8000" -ForegroundColor Green
if ($ip) { Write-Host "  Phone : http://${ip}:8000   (same Wi-Fi pe)" -ForegroundColor Green }
Write-Host "  Login : Open the app and use email OTP" -ForegroundColor Green
Write-Host ""

& $py manage.py runserver 0.0.0.0:8000
