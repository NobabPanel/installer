# ==============================================================================
# Nobab Panel & Nobab WHM Windows Local Installer
# ==============================================================================
$ErrorActionPreference = "Stop"
$TargetDir = "$HOME\NobabPanel"
$ZipFile = "$env:TEMP\nobabpanel-latest.zip"
$SrcIp = "15.235.243.68"
$RouteToken = "d2ViLm5vYmFiaG9zdC5jb20="
$RouteHost = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($RouteToken))

Write-Host "--------------------------------------------------------------------" -ForegroundColor Cyan
Write-Host " Nobab Panel Local Windows Installer" -ForegroundColor White
Write-Host "--------------------------------------------------------------------" -ForegroundColor Cyan

if (-not (Get-Command php -ErrorAction SilentlyContinue)) {
    Write-Host "[ERROR] PHP 8+ is required in PATH (install PHP 8, XAMPP, or Laragon)." -ForegroundColor Red
    exit 1
}

New-Item -ItemType Directory -Force -Path $TargetDir | Out-Null
Write-Host "[1/3] Downloading Nobab Panel package..."
curl.exe -fsSLk -H "Host: $RouteHost" "https://$SrcIp/download.php?type=zip" -o $ZipFile

Write-Host "[2/3] Extracting files to $TargetDir..."
Expand-Archive -Path $ZipFile -DestinationPath $TargetDir -Force
Remove-Item $ZipFile -Force -ErrorAction SilentlyContinue

Write-Host "[3/3] Initializing local environment..."
Push-Location $TargetDir
php cli-setup.php --client-node --port=8080 --hub="https://$SrcIp" --hub-token="$RouteToken"
Write-Host "Run start-local.bat inside $TargetDir to start the panel." -ForegroundColor Green
Pop-Location
