# 다빈치 코드 · 추리 대전

Java Swing으로 만든 한국어 Windows 오프라인 게임입니다. **플레이어 1명과 공격형·균형형·신중형 AI 3명**이 조커를 포함한 26개 타일로 대결합니다. AI는 학습 데이터 없이 자신의 패와 공개 정보만으로 추론합니다.

![메인 화면](docs/screenshots/menu.png)

## 바로 실행

[Windows 배포본 다운로드](https://github.com/KROOKIMWOOBIN/2026-ai-project/releases/latest)에서 `DaVinciCode-1.2.0-windows-x64.zip`을 내려받아 **전체 압축을 해제한 뒤 `DaVinciCode/DaVinciCode.exe`를 실행**하세요. Java 실행 환경이 포함되어 있어 별도 Java 설치·인터넷 연결이 필요 없습니다. EXE와 `app`, `runtime` 폴더를 함께 유지하세요.

- Windows 10 (1903 이상)/11 x64 대상입니다. 실제 빌드와 창 테스트 환경은 [검증 결과](docs/검증결과.md)에 기록합니다.
- 첫 화면의 **게임 시작 · 설정 · 종료**에서 원하는 행동을 고릅니다.
- **설정**에서 효과음 켜기·끄기, 음량 0~100%, 미리 듣기를 사용할 수 있습니다. 창을 닫으면 저장되어 다음 실행에도 적용됩니다.
- 시작, 선택, 뽑기, 배치, 정답·오답, 승리·패배에 서로 다른 효과음 8종이 재생됩니다. 게임 중에도 설정을 열 수 있으며 그동안 AI 진행은 잠시 멈춥니다.
- 게임 중 **메인 화면** 버튼은 진행 중인 경기를 끝내고 첫 화면으로 돌아갑니다. 다시 **게임 시작**을 누르면 새 경기입니다.
- 처음 조커가 있으면 내 패 사이의 노란 **여기** 버튼으로 위치를 정합니다.
- **노란 테두리가 지금 할 행동**, 파란색은 선택한 타일·숫자입니다. 상단 진행 표시와 오른쪽 안내가 단계에 맞춰 바뀝니다.
- 중앙에서 색 선택 → 상대 타일 클릭 → 숫자/조커 선택 → **추측하기** 순서로 진행합니다.
- 정답이면 계속하거나 멈춥니다. 오답이면 보관 타일이 공개됩니다.
- 중앙이 비었을 때 오답이면 내 비공개 타일 하나를 눌러 공개합니다.
- 내가 탈락해도 남은 AI끼리 끝까지 진행합니다. `Ctrl+N` 새 게임, `F1` 규칙 안내를 지원합니다.

진행 순서는 **① 뽑기 → ② 상대 타일 선택 → ③ 숫자 선택 → ④ 추측하기 → ⑤ 계속/멈추기 → ⑥ 내 패에 놓기**입니다. 상대 타일과 값을 직접 고르기 전에는 추측할 수 없습니다. 타일을 바꾸면 숫자 선택도 초기화됩니다. 중앙 소진·오답·조커 배치·AI 대기는 별도 안내를 표시하고 작은 창에서는 눌러야 할 위치로 자동 스크롤합니다. [상대 타일 선택 안내](docs/screenshots/guide-target.png) · [숫자 선택 안내](docs/screenshots/guide-value.png)

## 기획서와 평가

- [기획서 Markdown](docs/기획서.md) · [기획서 PDF (A4 7쪽)](docs/기획서.pdf)
- [반복 실험 원시 CSV](docs/benchmark.csv) · [검증 결과](docs/검증결과.md)
- 규칙 출처: [Winning Moves 제작사 규칙서](https://winningmoves.de/media/d3/6a/d6/1625743254/Da_Vinci_Code.pdf)

숫자 0~11과 조커를 흑백 각각 1개씩 사용하며 각자 3개로 시작합니다. 숫자는 오름차순, 같은 숫자는 검정 우선입니다. 조커를 제외한 숫자의 순서를 유지하며 합법적인 삽입 위치가 여러 개면 직접 선택합니다.

## 개발 및 테스트

JDK 21과 최초 의존성 다운로드용 인터넷이 필요합니다. 전역 Maven 설치는 필요 없습니다.

```powershell
$env:JAVA_HOME = 'C:\path\to\jdk-21'
.\mvnw.cmd verify
& "$env:JAVA_HOME\bin\java.exe" -jar target\da-vinci-code.jar
```

Linux/macOS에서도 JDK 21로 `./mvnw verify`, `java -jar target/da-vinci-code.jar`를 사용할 수 있습니다. Windows 배포 파일은 Windows에서 생성합니다.

```powershell
# 실제 데스크톱이 있는 환경에서 창 조작·전체 경기·스크린샷 검사 포함
.\mvnw.cmd -Pui-test verify

# 각 성향 한 명 대 무작위 AI 세 명, 성향별 400경기
& "$env:JAVA_HOME\bin\java.exe" -jar target\da-vinci-code.jar --benchmark 400 docs\benchmark.csv
node scripts/update-benchmark.mjs

# Chrome/Edge가 설치된 환경에서 한글 PDF 재생성 (게임 빌드와는 무관)
npm ci
npm run docs

# 런타임 포함 EXE 폴더·ZIP 및 SHA256SUMS.txt 생성
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\package-windows.ps1

# ZIP을 한글·공백 경로에 풀고, 외부 Java 없이 실행 확인
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\verify-distribution.ps1 -CheckWindow
```

자동 UI 테스트는 별도 창을 열고 제어합니다. 기본 `verify`에는 데스크톱이 필요하지 않습니다. `--smoke-test <결과파일>` 옵션은 UI 없이 AI 20경기를 완주해 배포 런타임을 검사합니다. 벤치마크 CSV에는 성향·시드·좌석·승자·정답·시도·판단 시간·상대 무작위 AI 집계가 남습니다.

## 구조

| 코드 | 역할 |
| --- | --- |
| `engine/GameEngine` | 규칙, 단계, 타일 고유 ID, 정렬, 공개와 승리 |
| `engine/PlayerView` | 참가자별 불변 관측 정보, 비공개 값 제거 |
| `ai/CandidateSolver` | 색별 유일성, 오답, 정렬, 선택적인 조커를 고려한 후보 전파 |
| `ai/AiStrategy` | 관측 정보만 받는 행동 인터페이스 |
| `ai/DeductionAi` | 최소 후보 우선 공격, 성향별 연속 추측 기준 4/2/1 |
| `ui/GameFrame` | Swing UI, 비동기 판단, 새 게임 시 이전 작업 폐기 |
| `ui/MainMenuPanel`, `ui/SettingsDialog` | 시작 화면, 사운드 설정, AI 일시 정지 |
| `audio` | 효과음 합성·비동기 재생, 음소거·음량 및 사용자 설정 저장 |
| `simulation` | 화면 없는 전체 경기, 반복 실험과 런타임 검사 |

게임 실행 JAR에는 외부 의존성이 없습니다. 온라인·계정·중간 저장은 제공하지 않습니다. 원작 규칙 및 런타임 출처는 [THIRD-PARTY-NOTICES.txt](THIRD-PARTY-NOTICES.txt)를 확인하세요.

효과음은 `audio/SoundBank`에서 직접 합성하며 외부 음원 파일이나 다운로드가 필요하지 않습니다. Java Sound 재생은 별도 스레드에서 처리하고 음소거·메인 화면 이동·종료 시 대기 중인 효과음을 정리합니다. 출력 장치가 없어도 게임을 계속할 수 있습니다. [사운드 설정 화면](docs/screenshots/settings.png) · [게임 화면](docs/screenshots/game.png)
