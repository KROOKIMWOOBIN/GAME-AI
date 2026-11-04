param([string]$ZipPath, [switch]$CheckWindow)
$ErrorActionPreference = 'Stop'
$projectRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
Set-Location -LiteralPath $projectRoot
if (-not $ZipPath) {
    $appVersion = ([xml](Get-Content -LiteralPath 'pom.xml' -Raw)).project.version
    $ZipPath = "dist\DaVinciCode-$appVersion-windows-x64.zip"
}
$zip = [IO.Path]::GetFullPath((Join-Path $projectRoot $ZipPath))
if (-not (Test-Path -LiteralPath $zip)) { throw "ZIP 없음: $zip" }
$expected = ((Get-Content -LiteralPath (Join-Path (Split-Path $zip) 'SHA256SUMS.txt') -Raw).Trim() -split '\s+')[0]
$actual = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
if ($actual -ne $expected) { throw '배포 ZIP 체크섬 불일치' }
# A unique path containing both spaces and Korean characters also verifies portable path handling.
$testRoot = Join-Path $projectRoot ('target\portable test 한글 ' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $testRoot -Force | Out-Null
Expand-Archive -LiteralPath $zip -DestinationPath $testRoot
$exe = Join-Path $testRoot 'DaVinciCode\DaVinciCode.exe'
$resultFile = Join-Path $testRoot 'smoke-result.txt'
$oldPath = $env:PATH
$oldJavaHome = $env:JAVA_HOME
$oldJreHome = $env:JRE_HOME
$oldJavaOptions = $env:JAVA_TOOL_OPTIONS
$oldJdkOptions = $env:JDK_JAVA_OPTIONS
$oldPackageDebug = $env:JPACKAGE_DEBUG
$oldLauncherDebug = $env:_JAVA_LAUNCHER_DEBUG
try {
    $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
    Remove-Item Env:JAVA_HOME,Env:JRE_HOME,Env:JAVA_TOOL_OPTIONS,Env:JDK_JAVA_OPTIONS -ErrorAction SilentlyContinue
    if (Get-Command java -ErrorAction SilentlyContinue) { throw 'PATH에 외부 Java가 남아 있습니다.' }
    $env:JPACKAGE_DEBUG = 'true'
    $env:_JAVA_LAUNCHER_DEBUG = 'true'
    $stdoutFile = Join-Path $projectRoot 'target\distribution-stdout.txt'
    $stderrFile = Join-Path $projectRoot 'target\distribution-stderr.txt'
    $process = Start-Process -FilePath $exe -ArgumentList @('--smoke-test', ('"' + $resultFile + '"')) -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdoutFile -RedirectStandardError $stderrFile
    $null = $process.Handle # Keep the native exit-code handle open even for a very short process.
    if (-not $process.WaitForExit(30000)) { $process.Kill(); throw '배포 EXE 실행 시간 초과' }
    if ($process.ExitCode -ne 0) {
        Get-Content -LiteralPath $stdoutFile,$stderrFile -Encoding UTF8
        if (Test-Path -LiteralPath $resultFile) { Get-Content -LiteralPath $resultFile -Encoding UTF8 }
        throw "배포 EXE 실패: $($process.ExitCode)"
    }
    $env:JPACKAGE_DEBUG = $oldPackageDebug
    $env:_JAVA_LAUNCHER_DEBUG = $oldLauncherDebug
    if (-not (Test-Path -LiteralPath $resultFile)) { throw '배포 EXE 결과 파일 누락' }
    $result = Get-Content -LiteralPath $resultFile -Raw -Encoding UTF8
    if ($result -notmatch 'PASS: 20 completed games') { throw '전체 경기 검사 실패' }
    if ($result -notmatch 'DaVinciCode\\runtime') { throw '동봉한 런타임을 사용하지 않았습니다.' }
    $report = "ZIP SHA256: $actual`nExternal java command: absent`n" + $result
    if ($CheckWindow) {
        Add-Type @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class DaVinciWindowProbe {
    private delegate bool Callback(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] private static extern bool EnumWindows(Callback c, IntPtr l);
    [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] private static extern int GetWindowText(IntPtr h, StringBuilder t, int n);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    public static IntPtr Find(uint processId) {
        IntPtr found = IntPtr.Zero;
        EnumWindows((h, l) => {
            uint p; GetWindowThreadProcessId(h, out p);
            if (p == processId) {
                var text = new StringBuilder(512); GetWindowText(h, text, 512);
                if (text.ToString().Contains("다빈치 코드")) { found = h; return false; }
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }
}
'@
        for ($launch = 1; $launch -le 2; $launch++) {
            $ui = Start-Process -FilePath $exe -PassThru -WindowStyle Hidden
            $ready = $false
            for ($attempt = 0; $attempt -lt 50; $attempt++) {
                Start-Sleep -Milliseconds 100
                $ui.Refresh()
                if ($ui.HasExited) { throw '배포 GUI가 예기치 않게 종료되었습니다.' }
                $windowHandle = [DaVinciWindowProbe]::Find($ui.Id)
                # The Windows jpackage launcher creates a child instance to host the JVM.
                if ($windowHandle -eq [IntPtr]::Zero) {
                    $children = Get-CimInstance Win32_Process -Filter "ParentProcessId = $($ui.Id)"
                    foreach ($child in $children) {
                        $windowHandle = [DaVinciWindowProbe]::Find($child.ProcessId)
                        if ($windowHandle -ne [IntPtr]::Zero) { break }
                    }
                }
                if ($windowHandle -ne [IntPtr]::Zero) { $ready = $true; break }
            }
            if (-not $ready) { $ui.Kill(); throw '배포 GUI 창을 확인할 수 없습니다.' }
            $report += "GUI launch $launch`: Korean Swing window created (hidden launch)`n"
            if (-not [DaVinciWindowProbe]::PostMessage($windowHandle, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $ui.Kill(); throw '배포 GUI 종료 요청 실패'
            }
            if (-not $ui.WaitForExit(10000)) { $ui.Kill(); throw '배포 GUI가 종료되지 않았습니다.' }
            if ($ui.ExitCode -ne 0) { throw '배포 GUI 비정상 종료' }
        }
    }
    $report += "Network adapter: unchanged; physical disconnection not tested`n"
    [IO.File]::WriteAllText((Join-Path $projectRoot 'docs\distribution-smoke.txt'), $report, [Text.UTF8Encoding]::new($false))
    Write-Output $report
} finally {
    $env:PATH = $oldPath
    $env:JAVA_HOME = $oldJavaHome
    $env:JRE_HOME = $oldJreHome
    $env:JAVA_TOOL_OPTIONS = $oldJavaOptions
    $env:JDK_JAVA_OPTIONS = $oldJdkOptions
    $env:JPACKAGE_DEBUG = $oldPackageDebug
    $env:_JAVA_LAUNCHER_DEBUG = $oldLauncherDebug
}
