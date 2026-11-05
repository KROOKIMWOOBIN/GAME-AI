param()
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$lock = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'godot-lock.json') -Raw | ConvertFrom-Json
$toolsPath = Join-Path $projectRoot '.tools'
New-Item -ItemType Directory -Force $toolsPath | Out-Null
$baseUrl = "https://github.com/godotengine/godot/releases/download/$($lock.version)-stable"
foreach ($artifact in @(@{Name=$lock.engine; Hash=$lock.engine_sha256},@{Name=$lock.templates; Hash=$lock.templates_sha256})) {
    $archivePath = Join-Path $toolsPath $artifact.Name
    if (-not (Test-Path -LiteralPath $archivePath)) {
        Invoke-WebRequest -Uri "$baseUrl/$($artifact.Name)" -OutFile $archivePath -UseBasicParsing
    }
    if ((Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash.ToLowerInvariant() -ne $artifact.Hash) { throw "Checksum mismatch: $archivePath" }
}
Expand-Archive -LiteralPath (Join-Path $toolsPath $lock.engine) -DestinationPath (Join-Path $toolsPath 'godot') -Force
Add-Type -AssemblyName System.IO.Compression.FileSystem
$templatePath = Join-Path $toolsPath 'templates'
New-Item -ItemType Directory -Force $templatePath | Out-Null
$zip = [IO.Compression.ZipFile]::OpenRead((Join-Path $toolsPath $lock.templates))
try {
    foreach ($entry in $zip.Entries) {
        if ($entry.Name -in @('windows_release_x86_64.exe','windows_debug_x86_64.exe','version.txt')) {
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,(Join-Path $templatePath $entry.Name),$true)
        }
    }
} finally { $zip.Dispose() }
$enginePath = Join-Path $toolsPath "godot/Godot_v$($lock.version)-stable_win64_console.exe"
$engineVersion = & $enginePath --version
if (-not $engineVersion.StartsWith('4.7.2.stable')) { throw 'Wrong engine version' }
if ((Get-Content -LiteralPath (Join-Path $templatePath 'version.txt') -Raw).Trim() -ne '4.7.2.stable') { throw 'Wrong template version' }
Write-Output "Godot $engineVersion ready (checksums verified)"
