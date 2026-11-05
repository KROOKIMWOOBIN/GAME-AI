param([switch]$CheckWindow)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$contentVersion = Get-Content -LiteralPath (Join-Path $projectRoot 'game/data/version.json') -Raw | ConvertFrom-Json
$smokeRoot = Join-Path $projectRoot 'artifacts/배포 검사 공백'
New-Item -ItemType Directory -Force $smokeRoot | Out-Null
Expand-Archive -LiteralPath (Join-Path $projectRoot "dist/EmberOath-$($contentVersion.version)-windows-x64.zip") -DestinationPath $smokeRoot -Force
$exePath = Join-Path $smokeRoot 'EmberOath/EmberOath.exe'
$resultPath = Join-Path $smokeRoot 'smoke.json'
$stdoutPath = Join-Path $smokeRoot 'stdout.txt'
$stderrPath = Join-Path $smokeRoot 'stderr.txt'
$savedPathValue = $env:PATH
try {
    $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
    $proc = Start-Process -FilePath $exePath -ArgumentList @('--headless','--','--save-file','user://portable-smoke.json','--smoke-test',('"'+$resultPath+'"')) -WindowStyle Hidden -PassThru -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
    if (-not $proc.WaitForExit(30000)) { $proc.Kill(); throw 'Portable smoke timed out' }
    if ($proc.ExitCode -ne 0) { throw "Portable smoke exit $($proc.ExitCode)" }
    $result = Get-Content -LiteralPath $resultPath -Raw | ConvertFrom-Json
    if (-not $result.ok -or $result.cards -ne $contentVersion.card_count -or $result.game_version -ne $contentVersion.version -or $result.phase -ne 'combat') { throw 'Portable smoke failed' }
    if ($result.equipment -ne $contentVersion.equipment_count -or $result.styles -ne $contentVersion.style_count -or $result.quests -ne $contentVersion.quest_count -or $result.salvages -ne $contentVersion.salvage_count) { throw 'Expansion content is missing from the exported game' }
    if ((Get-Content -LiteralPath $stderrPath -Raw) -match '(SCRIPT ERROR|ERROR:)') { throw 'Runtime errors in exported game' }
    $resumePath = Join-Path $smokeRoot 'resume.json'
    $resumeProcess = Start-Process -FilePath $exePath -ArgumentList @('--headless','--','--save-file','user://portable-smoke.json','--smoke-test',('"'+$resumePath+'"'),'--resume-probe') -WindowStyle Hidden -PassThru -RedirectStandardError (Join-Path $smokeRoot 'resume-stderr.txt')
    if (-not $resumeProcess.WaitForExit(30000)) { $resumeProcess.Kill(); throw 'Portable resume timed out' }
    if ($resumeProcess.ExitCode -ne 0) { throw 'Portable resume failed' }
    $resumed = Get-Content -LiteralPath $resumePath -Raw | ConvertFrom-Json
    if (-not $resumed.ok -or -not $resumed.resumed -or $resumed.fingerprint -ne $result.fingerprint) { throw 'Save state differs after process restart' }
    $result | Add-Member -NotePropertyName restart_verified -NotePropertyValue $true
    if ($CheckWindow) {
        if (-not ('EmberWindowProbe' -as [type])) {
            Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class EmberWindowProbe {
    public static string Trace = "";
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
    public delegate bool EnumProc(IntPtr handle, IntPtr state);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc callback, IntPtr state);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr handle, out uint processId);
    [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr handle, out Rect rectangle);
    [DllImport("user32.dll", EntryPoint="GetWindowLongPtrW")] static extern IntPtr GetWindowLongPtr(IntPtr handle, int index);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr handle, IntPtr after, int x, int y, int width, int height, uint flags);
    static IntPtr Find(int processId) {
        IntPtr found = IntPtr.Zero;
        EnumWindows((handle, state) => {
            uint owner; Rect rectangle;
            GetWindowThreadProcessId(handle, out owner);
            if (owner == processId && GetClientRect(handle, out rectangle) && rectangle.Right >= 800 && rectangle.Bottom >= 450 && (GetWindowLongPtr(handle,-16).ToInt64() & 0x40000) != 0) found = handle;
            return true;
        }, IntPtr.Zero);
        return found;
    }
    public static bool HasWindow(int processId) {
        return Find(processId) != IntPtr.Zero;
    }
    public static bool CanResize(int processId) {
        IntPtr handle = Find(processId);
        long style = handle == IntPtr.Zero ? 0 : GetWindowLongPtr(handle, -16).ToInt64();
        Trace = "handle=" + handle + " style=" + style.ToString("X");
        if (handle == IntPtr.Zero || (style & 0x40000) == 0) return false;
        Rect before, after;
        GetClientRect(handle, out before);
        if (!SetWindowPos(handle, IntPtr.Zero, 0, 0, 1100, 820, 0x16)) { Trace += " SetWindowPos failed"; return false; }
        System.Threading.Thread.Sleep(200);
        GetClientRect(handle, out after);
        Trace += " before=" + before.Right + "x" + before.Bottom + " after=" + after.Right + "x" + after.Bottom;
        return before.Right != after.Right && before.Bottom != after.Bottom;
    }
}
'@
        }
        $windowProcess = Start-Process -FilePath $exePath -ArgumentList @('--','--save-file','user://portable-smoke.json') -WindowStyle Hidden -PassThru
        try {
            $windowProcess.WaitForInputIdle(15000) | Out-Null
            for ($attempt = 0; $attempt -lt 30; $attempt++) {
                Start-Sleep -Milliseconds 200
                $windowProcess.Refresh()
                if ($windowProcess.HasExited -or [EmberWindowProbe]::HasWindow($windowProcess.Id)) { break }
            }
            if ($windowProcess.HasExited -or -not [EmberWindowProbe]::HasWindow($windowProcess.Id)) { throw 'Exported game has no native window' }
            if (-not [EmberWindowProbe]::CanResize($windowProcess.Id)) { throw ('Native resize check failed: ' + [EmberWindowProbe]::Trace) }
            $result | Add-Member -NotePropertyName native_resize_verified -NotePropertyValue $true
        } finally { if (-not $windowProcess.HasExited) { $windowProcess.Kill() } }
    }
    $result | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $projectRoot 'docs/distribution-smoke.json') -Encoding utf8
    Write-Output 'PASS: Korean/space path, embedded resources, isolated PATH, combat and user save round trip'
} finally { $env:PATH = $savedPathValue }
