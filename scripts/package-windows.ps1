param([switch]$SkipBuild)
$ErrorActionPreference = 'Stop'
$projectRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
Set-Location -LiteralPath $projectRoot
if (-not $env:JAVA_HOME) { throw 'JDK 21 경로를 JAVA_HOME에 지정하세요.' }
$jdkRoot = [IO.Path]::GetFullPath($env:JAVA_HOME)
$appVersion = ([xml](Get-Content -LiteralPath 'pom.xml' -Raw)).project.version
foreach ($tool in @('java.exe','jlink.exe','jpackage.exe')) {
    if (-not (Test-Path -LiteralPath (Join-Path $jdkRoot "bin\$tool"))) { throw "JDK 도구 없음: $tool" }
}
$version = & (Join-Path $jdkRoot 'bin\java.exe') --version | Out-String
if ($version -notmatch '(openjdk|java) 21\.') { throw 'JDK 21이 필요합니다.' }
if (-not $SkipBuild) {
    & .\mvnw.cmd -B verify
    if ($LASTEXITCODE -ne 0) { throw 'Maven 검증 실패' }
}
$distRoot = Join-Path $projectRoot 'dist'
$workRoot = Join-Path $projectRoot 'target\windows-package'
# Delete only two fixed, resolved children inside this project. Never touch an arbitrary caller path.
foreach ($fixedPath in @($distRoot, $workRoot)) {
    $resolved = [IO.Path]::GetFullPath($fixedPath)
    if (-not $resolved.StartsWith($projectRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw "프로젝트 밖의 경로를 거부했습니다: $resolved"
    }
    if (Test-Path -LiteralPath $resolved) { Remove-Item -LiteralPath $resolved -Recurse -Force }
    New-Item -ItemType Directory -Path $resolved -Force | Out-Null
}
$inputDir = Join-Path $workRoot 'input'
New-Item -ItemType Directory -Path $inputDir | Out-Null
Copy-Item -LiteralPath 'target\da-vinci-code.jar' -Destination $inputDir
$runtimeDir = Join-Path $workRoot 'runtime'
& (Join-Path $jdkRoot 'bin\jlink.exe') --add-modules java.desktop,java.logging --strip-debug --no-header-files --no-man-pages --compress=2 --output $runtimeDir
if ($LASTEXITCODE -ne 0) { throw 'jlink 실패' }
& (Join-Path $jdkRoot 'bin\jpackage.exe') --type app-image --name DaVinciCode --app-version $appVersion --vendor KROOKIMWOOBIN --description 'Da Vinci Code - Offline Deduction Game' --input $inputDir --main-jar da-vinci-code.jar --main-class kr.krookim.davinci.Main --runtime-image $runtimeDir --dest $distRoot --java-options '-Dfile.encoding=UTF-8'
if ($LASTEXITCODE -ne 0) { throw 'jpackage 실패' }
$appDir = Join-Path $distRoot 'DaVinciCode'
& (Join-Path $PSScriptRoot 'set-launcher-utf8.ps1') -Path (Join-Path $appDir 'DaVinciCode.exe')
Copy-Item -LiteralPath 'docs\기획서.pdf' -Destination $appDir
$instructions = @'
다빈치 코드 · Windows x64

1. ZIP 전체를 원하는 폴더에 압축 해제하세요.
2. DaVinciCode 폴더의 DaVinciCode.exe를 실행하세요.
3. 별도 Java 설치나 인터넷 연결은 필요하지 않습니다.

첫 화면: [게임 시작] [설정] [종료]
[설정]에서 효과음 켜기/끄기, 음량과 미리 듣기를 사용할 수 있습니다.
설정은 창을 닫으면 저장됩니다. 게임 중 [설정]을 열면 AI 진행이 잠시 멈춥니다.

EXE, app, runtime 폴더를 함께 유지하세요. EXE만 복사하면 실행할 수 없습니다.
규칙은 게임의 [규칙 안내] 버튼 또는 동봉 기획서를 확인하세요.
노란 테두리가 지금 할 행동입니다. 상단 단계 표시와 오른쪽 안내를 따라 진행하세요.
초기 조커가 있으면 내 패 사이의 노란 [여기] 버튼을 먼저 선택하세요.

Java runtime: Eclipse Temurin 21 (OpenJDK), GPLv2 with Classpath Exception.
라이선스 파일은 runtime/legal 및 THIRD-PARTY-NOTICES.txt를 확인하세요.
'@
[IO.File]::WriteAllText((Join-Path $appDir '시작하기.txt'), $instructions, [Text.UTF8Encoding]::new($true))
Copy-Item -LiteralPath 'THIRD-PARTY-NOTICES.txt' -Destination $appDir
# jlink preserves module license files; include the complete distribution's licensing notice as well.
foreach ($notice in @('NOTICE','LICENSE')) {
    $source = Join-Path $jdkRoot $notice
    if (Test-Path -LiteralPath $source) { Copy-Item -LiteralPath $source -Destination (Join-Path $appDir "OpenJDK-$notice.txt") }
}
$zip = Join-Path $distRoot "DaVinciCode-$appVersion-windows-x64.zip"
Compress-Archive -LiteralPath $appDir -DestinationPath $zip -CompressionLevel Optimal
$hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
[IO.File]::WriteAllText((Join-Path $distRoot 'SHA256SUMS.txt'), "$hash  $([IO.Path]::GetFileName($zip))`n", [Text.UTF8Encoding]::new($false))
Get-Item -LiteralPath $zip | Select-Object FullName, Length
Write-Output "SHA256: $hash"
