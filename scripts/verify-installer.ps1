param()
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$version = (Get-Content -LiteralPath (Join-Path $projectRoot 'game/data/version.json') -Raw | ConvertFrom-Json).version
$testRoot = [IO.Path]::GetFullPath((Join-Path $projectRoot 'artifacts/설치 검사 공백'))
if (-not $testRoot.StartsWith($projectRoot + [IO.Path]::DirectorySeparatorChar)) { throw 'Test installation path is outside workspace' }
$registryKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\EmberOath'
if (Test-Path -LiteralPath $registryKey) { throw 'An existing Ember Oath installation is present; installer smoke will not overwrite it' }
$installerPath = Join-Path $projectRoot 'dist/EmberOath-Setup.exe'
$savePath = Join-Path $env:APPDATA 'Godot/app_userdata/잔불의 서약/ember-oath.json'
$saveHash = if (Test-Path -LiteralPath $savePath) { (Get-FileHash -LiteralPath $savePath).Hash } else { $null }
$installed = $false
$probeSavePath = Join-Path $env:APPDATA 'Godot/app_userdata/잔불의 서약/installer-probe.json'
$probeSaveHash = $null
try {
    $process = Start-Process -FilePath $installerPath -ArgumentList "/S /D=$testRoot" -WindowStyle Hidden -PassThru
    if (-not $process.WaitForExit(60000)) { $process.Kill(); throw 'Installer timed out' }
    if ($process.ExitCode -ne 0) { throw 'Installer failed' }
    $installed = $true
    $gamePath = Join-Path $testRoot 'EmberOath.exe'
    if (-not (Test-Path -LiteralPath $gamePath) -or -not (Test-Path -LiteralPath $registryKey)) { throw 'Files or uninstall registration missing' }
    if ((Get-ItemProperty -LiteralPath $registryKey).DisplayVersion -ne $version) { throw 'Installer registered the wrong version' }
    $programsPath = [Environment]::GetFolderPath('Programs')
    if (-not (Test-Path -LiteralPath (Join-Path $programsPath '잔불의 서약/잔불의 서약.lnk'))) { throw 'Start menu shortcut missing' }
    $resultPath = Join-Path $projectRoot 'artifacts/installer-smoke.json'
    $game = Start-Process -FilePath $gamePath -ArgumentList @('--headless','--','--save-file','user://installer-probe.json','--smoke-test',('"'+$resultPath+'"')) -WindowStyle Hidden -PassThru
    if (-not $game.WaitForExit(30000)) { $game.Kill(); throw 'Installed game timed out' }
    if ($game.ExitCode -ne 0 -or -not (Get-Content -LiteralPath $resultPath -Raw | ConvertFrom-Json).ok) { throw 'Installed game failed' }
    $probeSaveHash = (Get-FileHash -LiteralPath $probeSavePath).Hash
} finally {
    if ($installed) {
        $uninstallerPath = Join-Path $testRoot 'Uninstall.exe'
        $removeProcess = Start-Process -FilePath $uninstallerPath -ArgumentList "/S _?=$testRoot" -WindowStyle Hidden -PassThru
        if (-not $removeProcess.WaitForExit(30000)) { $removeProcess.Kill(); throw 'Uninstall timed out' }
        if (Test-Path -LiteralPath (Join-Path $testRoot 'EmberOath.exe')) { throw 'Uninstall left the game executable' }
        if (Test-Path -LiteralPath $registryKey) { throw 'Uninstall left the registration' }
        if (Test-Path -LiteralPath $uninstallerPath) { Remove-Item -LiteralPath $uninstallerPath }
        if ((Test-Path -LiteralPath $testRoot) -and @(Get-ChildItem -LiteralPath $testRoot).Count -eq 0) { Remove-Item -LiteralPath $testRoot }
    }
}
if ($saveHash -and (Get-FileHash -LiteralPath $savePath).Hash -ne $saveHash) { throw 'Installer modified the player save' }
if (-not $probeSaveHash -or (Get-FileHash -LiteralPath $probeSavePath).Hash -ne $probeSaveHash) { throw 'Uninstall removed or modified the saved expedition' }
@{ok=$true;install=$true;start_menu=$true;play=$true;uninstall=$true;existing_save_preserved=$true;test_path=$testRoot} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $projectRoot 'docs/installer-smoke.json') -Encoding utf8
Write-Output 'PASS: per-user installer, Korean/space path, shortcut, play, uninstall, save preservation'
