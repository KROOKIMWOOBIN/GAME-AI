param([switch]$SkipTests)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$version = (Get-Content -LiteralPath (Join-Path $projectRoot 'game/data/version.json') -Raw | ConvertFrom-Json).version
Push-Location $projectRoot
try {
    & (Join-Path $PSScriptRoot 'setup-godot.ps1')
    $enginePath = Join-Path $projectRoot '.tools/godot/Godot_v4.7.2-stable_win64_console.exe'
    & $enginePath --headless --editor --path $projectRoot --import --quit
    if ($LASTEXITCODE -ne 0) { throw 'Godot import failed' }
    if (-not $SkipTests) {
        & $enginePath --headless --path $projectRoot --script tests/run_tests.gd
        if ($LASTEXITCODE -ne 0) { throw 'Rule tests failed' }
    }
    $outputPath = Join-Path $projectRoot 'dist/EmberOath'
    New-Item -ItemType Directory -Force $outputPath | Out-Null
    & $enginePath --headless --path $projectRoot --export-release 'Windows x64' (Join-Path $outputPath 'EmberOath.exe')
    if ($LASTEXITCODE -ne 0) { throw 'Windows export failed' }
    Copy-Item -LiteralPath (Join-Path $projectRoot 'THIRD-PARTY-NOTICES.txt') -Destination $outputPath
    Copy-Item -LiteralPath (Join-Path $projectRoot 'game/assets/FONT-LICENSE.txt') -Destination $outputPath
    Copy-Item -LiteralPath (Join-Path $projectRoot 'game/assets/GODOT-LICENSE.txt') -Destination $outputPath
    Copy-Item -LiteralPath (Join-Path $projectRoot 'game/assets/GODOT-COPYRIGHT.txt') -Destination $outputPath
    Copy-Item -LiteralPath (Join-Path $projectRoot 'docs/플레이 안내.txt') -Destination $outputPath
    $archiveName = "EmberOath-$version-windows-x64.zip"
    $archivePath = Join-Path $projectRoot "dist/$archiveName"
    Compress-Archive -Path $outputPath -DestinationPath $archivePath -Force
    $hash = (Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash.ToLowerInvariant()
    "$hash  $archiveName" | Set-Content -LiteralPath (Join-Path $projectRoot 'dist/SHA256SUMS.txt') -Encoding ascii
    & (Join-Path $PSScriptRoot 'package-installer.ps1')
    Copy-Item -LiteralPath (Join-Path $projectRoot 'docs/기획서.pdf') -Destination (Join-Path $projectRoot 'dist/EmberOath-Proposal-ko.pdf')
    Write-Output "Ready: $archivePath"
} finally { Pop-Location }
