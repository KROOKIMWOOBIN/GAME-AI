# 잔불의 서약 · Ember Oath

마을에서 출발해 숲과 폐성을 탐험하는 한국어 오프라인 덱 빌딩 로그라이트 RPG입니다. 적은 최근 행동에 반응하며, 다음 행동을 미리 보여줍니다. 외부 AI API·계정·인터넷 연결 없이 실행합니다.


## 실행

**[Windows 설치 파일 다운로드 (.exe)](https://github.com/KROOKIMWOOBIN/2026-ai-project/releases/latest/download/EmberOath-Setup.exe)** · [설치 없이 실행하는 ZIP](https://github.com/KROOKIMWOOBIN/2026-ai-project/releases/latest/download/EmberOath-1.4.0-windows-x64.zip)

배포 버전: **[잔불의 서약 1.4.0](https://github.com/KROOKIMWOOBIN/2026-ai-project/releases/tag/ember-oath-v1.4.0)**. 현재 저장소는 비공개이므로 다운로드하려면 GitHub 로그인과 저장소 접근 권한이 필요합니다. 로컬 빌드 결과는 `dist/EmberOath-Setup.exe`와 `dist/EmberOath-1.4.0-windows-x64.zip`에 있습니다.

설치 파일을 내려받아 실행하고 **설치**를 누르면 현재 사용자 계정에 설치되며 시작 메뉴와 선택한 바탕화면 바로가기가 생깁니다. 링크 클릭만으로 설치가 자동 실행되지는 않습니다. 제거는 Windows의 설치된 앱에서 할 수 있고 저장 데이터는 유지합니다. ZIP은 압축을 풀고 **EmberOath/EmberOath.exe**를 실행하세요. 개발 도구를 설치할 필요가 없습니다.

### 릴리스 갱신

같은 버전의 배포본을 다시 빌드하려면 **Actions → Publish Ember Oath release → Run workflow**를 실행하세요. 검사를 통과하면 `ember-oath-v1.4.0` 릴리스의 설치 EXE·ZIP·체크섬·기획서 PDF를 갱신하고 최신 릴리스로 지정합니다. README 버튼은 GitHub의 `releases/latest/download/파일명` 주소로 해당 설치 파일을 직접 내려받습니다.

직접 다운로드 주소 형식은 [GitHub 공식 안내](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases)를 따릅니다.

- Windows x64, OpenGL 3.3 지원 GPU. 검증 환경: Windows 11 Pro / GTX 1660 SUPER.
- 마우스로 조작합니다. 공격 카드 → 대상 적, 방어·회복 카드는 즉시 사용. 손패가 많으면 가로 스크롤합니다.
- **창 테두리·모서리를 드래그**해 가로·세로 크기를 자유롭게 바꿀 수 있습니다. 최대화도 지원하며, 화면 비율에 맞춰 UI가 확장됩니다. 최소 크기는 800×450입니다.
- 매 턴 에너지 3, 카드 5장. **턴 종료**를 누르면 예고한 적 행동이 실행됩니다.
- 숲 6지점과 폐성 6지점. 전투·이벤트·행상인·모닥불·정예·보스가 이어집니다.
- 출발 시 전술 후보 3개 중 하나와 축복을 고릅니다. 전투 후 카드 3개 중 하나 또는 재정비 2개 중 하나를 선택하거나 건너뜁니다. **덱 / 장비 / 유물**에서 새 장비를 착용합니다.
- 사망·승리·귀환 시 원정 물품을 잃고, 방문과 의뢰에 따른 잔불을 한 번 받습니다. 마을 NPC 세 명에게서 카드·축복·시장 기능을 해금합니다.
- 왕을 쓰러뜨리면 이야기가 끝납니다. 이후 새 시드로 다시 출발할 수 있습니다.

## 1.4 덱 관리와 결과 비교

- **카드 탐색**: 이름·효과·각인 검색, 공격·방어·상태·회복·드로우·소멸·강화 분류와 이름·비용·강화 정렬을 지원합니다. 덱과 모든 카드 더미에서 사용합니다.
- **덱 요약**: 평균 비용·비용별 장수·강화·소멸 수와 공격·방어·상태 구성을 보여줍니다. 덱·장비·유물 조합을 나누어 엽니다.
- **강화·제거 확인**: 카드를 고르고 설명을 확인한 뒤 확정합니다. 강화는 보장되는 수치만 미리 보여주고 무작위 각인을 미리 굴리지 않습니다. 정렬 후에도 원래 카드에 적용합니다.
- **전투 카드 상세**: 여러 적의 예상 피해·상태·반사·잔여 체력을 비교하고, 전투 체력 막대에도 예상치를 표시합니다.
- **보상 비교**: 같은 기술의 현재 강화·각인과 획득 후 덱 장수·평균 비용·구성 변화를 확인하고 상세 화면에서 획득합니다.

[덱 관리 설명](docs/덱관리.md) · [덱 검색](docs/screenshots/deck-browser.png) · [강화 미리 보기](docs/screenshots/upgrade-preview.png) · [적별 결과 비교](docs/screenshots/combat-card-comparison.png)

## 1.3 전투 연출과 UI/UX

- **순차 전투 연출**: 적이 하나씩 행동하고, 타격·방어·회복·회피·중독·출혈·가시 피해를 서로 다른 색과 합성 효과음으로 표시합니다. 타격 궤적·입자·피격 포즈·체력 막대와 안개·빗줄기를 더했습니다.
- **사용 전 예상 결과**: 카드를 선택한 뒤 적에 마우스를 올리면 약화·취약·관통·회피·반사까지 반영한 피해와 상태 변화를 보여줍니다. 실제 전투의 복사본으로 계산해 원정·난수를 바꾸지 않습니다.
- **전투 기록과 더미 확인**: 최근 50개 기록을 저장하고 뽑기·버림·소멸 카드를 확인합니다. 뽑기 더미는 이름순으로 표시해 다음 드로우 순서를 노출하지 않습니다.
- **보상 비교**: 카드 후보마다 덱 내 같은 기술의 수를 표시하고, 새 장비는 현재 장비와 나란히 비교하며 교체 시 얻고 잃는 수치를 보여줍니다.
- **조작과 접근성**: 1~9 카드 선택/사용, Space 턴 종료, Esc·우클릭 선택 취소. 설정에서 빠른 연출과 움직임 줄이기를 저장합니다. 연출 중 중복 입력을 막고 창 크기가 바뀌어도 이펙트가 위치를 따라갑니다.

[연출·조작 설명](docs/연출과조작.md) · [타격 이펙트](docs/screenshots/impact-effects.png) · [예상 결과](docs/screenshots/target-preview.png) · [장비 비교](docs/screenshots/equipment-compare.png)

## 1.2 전술과 재정비 확장

- **시작 전술 6종**: 순례자·돌격대·가시 파수꾼·독초술사·결투가·잿불 연구자. 무작위 후보 3개에서 12장 덱과 이익·대가를 보고 고릅니다. 축복을 받기 전까지 바꿀 수 있습니다.
- **재정비 5종**: 회복·추가 골드·강화·체력 5를 내고 제거·다음 전투 정찰. 카드 보상 대신 무작위 후보 2개에서 하나를 고릅니다. 제거·강화를 취소하면 원래 보상으로 돌아옵니다.
- **장비 6→12종, 옵션 3→10종**: 독·출혈·가시·회피·드로우·소멸 효과를 더합니다. 슬롯과 호환되는 옵션을 최대 2개 붙이고, 실제 수치를 표시합니다.
- **의뢰 3→9종**: 이벤트 방문·정예전·위험 경로·강화·장비 착용·누적 골드 획득을 추가합니다. 지도 연결을 따라 달성 가능한 의뢰만 배정합니다.
- **모닥불 정찰**: 회복·강화 대신 다음 전투 첫 턴 카드 +1장 / 시작 방어 +5. 보상 정찰과 합산해 카드 +2장 / 방어 +12까지 준비하고 다음 전투에서 한 번 소비합니다.
- **1.0·1.1 저장 호환**: 진행 중 원정은 시작 덱·콘텐츠 풀·옵션·난수 규칙을 유지하며 새 선택지는 다음 원정부터 적용합니다.

[시작 전술 화면](docs/screenshots/starting-styles.png) · [재정비 보상](docs/screenshots/salvage-reward.png) · [전체 확장 설명](docs/확장내역.md)

## 1.1 변칙 원정 확장

- **환경 6종**: 안개에서는 서로 회피를 얻고, 뇌우에서는 모두 체력을 잃습니다. 막마다 서로 다른 환경이 고정됩니다.
- **경로 징조 7종**: 매복·군집·금단의 유적·강철 행렬에서 위험과 추가 보상을 미리 확인하고 선택합니다. 위험 경로 승리마다 정산 잔불 +2.
- **적 특성 6종**: 철갑·독성·혈광·재생·잔영·불안정. 재의 왕은 다음 턴 시작에 체력이 절반 이하이면 한 번 각성합니다.
- **유물 조합 5종**: 유물 두 개를 모으면 추가 효과가 발동합니다. 인벤토리에서 부족한 유물과 조합 설명을 확인합니다.
- **계약 3종**과 이벤트 6종 추가. 최대 체력·첫 턴 약화·상점 가격을 대가로 원정 내 혜택을 받습니다.
- 카드 **32종**, 유물 **16종**, 이벤트 **18종**. 출혈·회피·가시·관통·정화를 활용하는 카드 8종을 추가했습니다.
- **1.0 저장 호환**: 마을 성장·손패·적 의도·제시된 보상을 유지합니다. 진행 중 원정의 카드 풀과 강화 각인도 기존 규칙으로 유지하고, 새 환경·징조는 다음 원정부터 적용합니다.

[변칙 원정 설명](docs/확장내역.md) · [유물 조합 화면](docs/screenshots/relic-synergies.png) · [군집 전투](docs/screenshots/swarm.png)

![잿골 마을](docs/screenshots/town.png)
![전투](docs/screenshots/combat.png)

## 저장과 이어하기

행동·보상 처리 후 자동 저장하고, 재실행하면 해당 화면에서 이어집니다. 진행 중 원정이 있으면 마을 대신 진행 화면이 바로 열립니다.

**설정 → 로컬 저장과 이어하기**에서 마지막 저장 시각과 실제 파일 경로를 확인하고, **지금 저장** 또는 **저장 폴더 열기**를 사용할 수 있습니다. 첫 실행 시 마을 기록도 생성합니다. 사이드바에 저장 상태를 표시하며, 저장 실패 시 오류를 알립니다. 종료 중 저장에 실패하면 재시도하거나 저장하지 않고 종료할 수 있습니다.

```text
%APPDATA%\Godot\app_userdata\잔불의 서약\ember-oath.json
```

단일 버전 저장에 영구 진행·원정·카드 각인·장비 옵션·제시된 보상·적 의도·난수 상태를 함께 보관합니다. 체크섬과 임시 파일 교체를 사용하며, 파일 손상 시 `.bak`의 마지막 검증된 저장으로 복구합니다. 두 사본 모두 손상되면 `.corrupt`로 원본을 보관하고 새 기록을 시작합니다.

직접 백업하려면 설정에서 저장 폴더를 열고 `ember-oath.json`을 다른 위치에 복사하세요. 다른 PC로 옮기거나 복원할 때는 게임을 종료한 상태에서 해당 PC의 같은 저장 위치에 복사합니다. 기존 파일은 별도로 보관하세요. 설치 폴더와 저장 폴더는 분리되어 있어 게임을 업데이트해도 진행이 유지됩니다.

## 개발과 검증

**Godot 4.7.2 표준판 / GDScript / Compatibility**. 버전과 다운로드 SHA-256은 [godot-lock.json](scripts/godot-lock.json)에 고정했습니다. 첫 개발 환경 설정에만 네트워크가 필요합니다. PowerShell 7 권장.

```powershell
# 엔진·Windows 내보내기 템플릿 다운로드 및 체크섬 확인
.\scripts\setup-godot.ps1
$godotPath = '.\.tools\godot\Godot_v4.7.2-stable_win64_console.exe'
& $godotPath --headless --editor --path . --import --quit
& $godotPath --path .

# 규칙·저장·생성·AI·100개 원정 자동 검사
& $godotPath --headless --path . --script tests/run_tests.gd

# 같은 시드와 플레이어 정책으로 점수 AI / 무작위 AI 비교
& $godotPath --headless --path . --script tests/benchmark.gd

# 실제 데스크톱·OpenGL 창에서 마우스 입력, 완주, 사망, 스크린샷, 크기 변경
& $godotPath --path . --script tests/ui_test.gd -- --save-file user://ui-initial.json

# 검사 후 EXE·배포 ZIP·설치 프로그램 생성
.\scripts\package-windows.ps1
.\scripts\verify-distribution.ps1 -CheckWindow
.\scripts\verify-installer.ps1

# 한글 8쪽 PDF 재생성 (게임 실행에는 불필요; Chrome/Edge 필요)
npm ci
npm run docs
```

## 구성

| 파일 | 역할 |
| --- | --- |
| `game/data/content.json`, `expansion.json`, `expansion2.json` | 카드 32, 적 7, 유물 16, 장비 12, 이벤트 18, 환경·징조·특성·계약·조합·전술·재정비·의뢰 |
| `game/core/variants.gd` | 시드 고정 환경·징조, 적 특성, 유물 조합과 계약 |
| `game/data/version.json` | 게임·설치 프로그램·배포 파일의 버전과 콘텐츠 수 |
| `game/core/combat_engine.gd` | `apply(command)` 전투 상태 변경과 연출 이벤트 반환 |
| `game/core/enemy_policy.gd` | `choose(observation, rng)` 공개 관측에 따른 행동 점수 |
| `game/core/session.gd` | 마을·축복·지도·상점·보상·원정 정산 |
| `game/core/expedition.gd` | 2막 지도, 연결과 휴식 보장, 의뢰 진행 |
| `game/core/save_store.gd` | 버전·검증·원자적 교체·백업 복구 |
| `game/core/dice.gd` | 명시적 정수 PRNG, 지도·보상·전투·AI 난수 분리 |
| `game/ui/` | 한국어 화면, 대상 선택, 도트 포즈 연출, 합성 효과음 |
| `game/ui/combat_presenter.gd`, `battle_fx.gd` | 읽기 전용 결과 미리 보기, 순차 이펙트와 숫자 표시 |
| `game/ui/card_browser.gd`, `card_browser_model.gd` | 검색·분류·정렬·덱 요약, 원래 위치를 보존하는 카드 선택 |

기존 다빈치 코드 구현은 Git 커밋 `2046b7c` 이전 이력에 보존되어 있습니다.

[기획서](docs/기획서.md) · [PDF](docs/기획서.pdf) · [검증 기록](docs/검증결과.md) · [AI 원시 CSV](docs/ai-benchmark.csv) · [자산과 생성 프롬프트](docs/자산기록.md) · [라이선스](THIRD-PARTY-NOTICES.txt)

원정 시간 목표는 20~30분입니다. 자동 플레이의 턴 수를 바탕으로 조정했으며, 사람을 대상으로 한 20~30분 측정은 아직 수행하지 않았습니다. 실제 창 자동 검증과 사람의 플레이테스트는 구별하여 [검증 기록](docs/검증결과.md)에 기재합니다.
