param()
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path -LiteralPath (Join-Path $projectRoot 'dist/EmberOath/EmberOath.exe'))) { throw 'Build the game with package-windows.ps1 first' }
$lock = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'nsis-lock.json') -Raw | ConvertFrom-Json
$archivePath = Join-Path $projectRoot ".tools/$($lock.archive)"
if (-not (Test-Path -LiteralPath $archivePath)) { Invoke-WebRequest -Uri $lock.url -OutFile $archivePath -UseBasicParsing }
if ((Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash.ToLowerInvariant() -ne $lock.sha256) { throw 'NSIS checksum mismatch' }
$compilerRoot = Join-Path $projectRoot '.tools/nsis'
Expand-Archive -LiteralPath $archivePath -DestinationPath $compilerRoot -Force
$compilerPath = Join-Path $compilerRoot "nsis-$($lock.version)/makensis.exe"
& $compilerPath /V2 /WX /INPUTCHARSET UTF8 "/DPROJECT_ROOT=$projectRoot" (Join-Path $PSScriptRoot 'installer.nsi')
if ($LASTEXITCODE -ne 0) { throw 'Installer compilation failed' }
$setupPath = Join-Path $projectRoot 'dist/EmberOath-Setup.exe'
$hash = (Get-FileHash -LiteralPath $setupPath -Algorithm SHA256).Hash.ToLowerInvariant()
$sumsPath = Join-Path $projectRoot 'dist/SHA256SUMS.txt'
$lines = @(Get-Content -LiteralPath $sumsPath | Where-Object { $_ -notmatch 'EmberOath-Setup.exe' })
$lines += "$hash  EmberOath-Setup.exe"
$lines | Set-Content -LiteralPath $sumsPath -Encoding ascii
Write-Output "Installer ready: $setupPath"
