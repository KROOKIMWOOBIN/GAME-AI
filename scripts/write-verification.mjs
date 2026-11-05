import fs from 'node:fs/promises';
import path from 'node:path';
import crypto from 'node:crypto';

const root = path.resolve(import.meta.dirname, '..');
const readJSON = async name => JSON.parse((await fs.readFile(path.join(root, name), 'utf8')).replace(/^\uFEFF/, ''));
const version = await readJSON('game/data/version.json');
const zipName = `EmberOath-${version.version}-windows-x64.zip`;
const tests = await readJSON('artifacts/tests.json');
const ui = await readJSON('artifacts/ui-tests.json');
const ai = await readJSON('artifacts/ai-benchmark.json');
const distribution = await readJSON('docs/distribution-smoke.json');
const installer = await readJSON('docs/installer-smoke.json');
const setup = await fs.readFile(path.join(root, 'dist/EmberOath-Setup.exe'));
const zip = await fs.readFile(path.join(root, 'dist', zipName));
const outcomes = {};
for (const run of tests.runs) outcomes[run.outcome] = (outcomes[run.outcome] ?? 0) + 1;
const wins = tests.runs.filter(r => r.outcome === 'victory');
const mean = key => (wins.reduce((sum, r) => sum + r[key], 0) / wins.length).toFixed(2);
const totals = ai.totals;
const duels = ai.duels_per_policy;
const styleNames = (await readJSON('game/data/expansion2.json')).styles;
const styleOutcomes = Object.fromEntries(styleNames.map(s => [s.id,{name:s.name,victory:0,death:0,stalled:0}]));
for (const run of tests.runs) styleOutcomes[run.style][run.outcome]++;
const summary = {
  generated_at: new Date().toISOString(), engine: tests.engine, version: version.version,
  checks: { passed: tests.passed, failed: tests.failed }, ui,
  expeditions: { outcomes, styles: styleOutcomes, winning_mean_turns: Number(mean('turns')), winning_mean_actions: Number(mean('actions')) },
  ai, distribution, installer,
  setup: { name: 'EmberOath-Setup.exe', bytes: setup.length, sha256: crypto.createHash('sha256').update(setup).digest('hex') },
  zip: { name: zipName, bytes: zip.length, sha256: crypto.createHash('sha256').update(zip).digest('hex') },
  limitations: ['No timed human playtest; 20–30 minutes is a target, not a measured result.', 'Remote CI and publication status are recorded separately in GitHub Actions and Releases.', 'Windows 10 and non-NVIDIA hardware were not tested.']
};
await fs.writeFile(path.join(root, 'docs/verification-summary.json'), JSON.stringify(summary, null, 2) + '\n');
await fs.copyFile(path.join(root, 'artifacts/tests.json'), path.join(root, 'docs/rules-test-results.json'));

const doc = `# 《잔불의 서약》 검증 기록

생성: ${summary.generated_at} / Godot ${tests.engine} / Windows 11 Pro 10.0.26200 / ${ui.renderer} / Compatibility OpenGL 3.3.

**규칙 ${tests.passed.toLocaleString('en-US')}개 통과, ${tests.failed}개 실패. 실제 창 검사 ${ui.failures.length}개 실패.** 아래 결과는 자동 검사와 실제 Windows 창의 자동 입력 결과다. 사람을 대상으로 한 20~30분 플레이 시간 측정은 수행하지 않았다.

[기계 판독 요약](verification-summary.json) · [전체 규칙 결과와 100개 원정](rules-test-results.json) · [AI ${duels*2}전 원시 CSV](ai-benchmark.csv) · [배포 실행 결과](distribution-smoke.json) · [설치·제거 결과](installer-smoke.json)

## 규칙·생성·저장

| 범위 | 확인한 내용 |
| --- | --- |
| 전투 | 비용 부족·잘못된 대상 거부, 에너지와 드로우, 재섞기·소멸, 약화·취약·중독, 승패·사망 이후 입력 차단 |
| 무한 행동 | 에너지·드로우 결합 카드는 소멸, 손패 10·에너지 8·사용 카드 30 상한, 강화 중복 불가 |
| 생성 | 500개 지도에서 모든 연결의 보스 도달, 휴식 선택 가능, 같은 시드 재현, 의뢰 목표를 충족할 전투·보상 기회 |
| 옵션 | 16,000개 카드 생성·강화 조합의 호환성·고정성, 6,000개 장비의 반올림 범위·옵션 수, 별도 1,200개 장비의 슬롯 호환·중복 검사 |
| 확장 | 250개 시드의 환경·징조·정예 특성, 출혈·회피·가시·관통·정화, 보스 각성, 위험 보상과 계약 중복 거부 |
| 전술·재정비 | 500개 시드의 전술 전환·의뢰 배정과 모든 경로 열거 비교, 재정비 5종·200개 후보 쌍, 카드 선택 중 저장·취소·체력 비용·중복 거부·정찰 상한과 1회 소비 |
| 미리 보기·표시 | 400개 카드/상태 조합의 전투·난수 불변과 실제 결과 일치, 반사·출혈 사망 경고, 방어 흡수 메타데이터, 더미 순서 숨김·원본 불변, 합성 효과음 9종 PCM 검사 |
| 덱 탐색·확정 | 100개 무작위 덱의 검색·다중어·효과 분류·비용 정렬·평균/비용 분포·원래 카드 위치 보존, 모든 카드 강화 보장 효과와 원본/난수 불변 |
| 호환 | 1.0.0·1.1.0 태그 소스로 생성한 실제 전투·보상 저장, 강화 각 30개·1.1 장비 120개·상점 품목·가격·난수 상태 일치 |
| 저장 | 전투 중 상태, 손패·의도·난수와 제시된 보상 복원, 같은 입력 후 동일 상태 |
| 복구 | 체크섬이 손상된 본 저장을 검증된 백업으로 복구하고 다시 저장 |
| 지급 | 오래된 화면 세대의 보상 입력 거부, 귀환 정산과 재시작 후 중복 지급 차단, 물품 소멸, 해금 중복 결제 차단 |
| AI | 저체력 회복, 방어 파괴, 아군 지원, 지원 대상 사망 시 방어 6, 손패·뽑기 순서 변경에도 동일 의도 |

저장 복원에서 JSON의 정수/실수 타입 차이를 정규화해 정확한 상태 비교를 보장했다. AI 난수를 카드 재섞기 난수에서 분리했다. 전투 시작 회복도 원정 체력 표시와 일치하도록 확인했다.

## 실제 창과 크기 변경

Godot의 Windows 네이티브 창에서 **마우스 이벤트 ${ui.clicks}회**로 도움말·설정·출발·전술·축복·지도·카드·적 대상·턴 종료·재정비·취소·확정·정찰·장비 비교/착용·기록·더미 확인·마을 복귀를 확인했다. 1~9 선택, Esc 취소/닫기, Space 단일 턴 종료도 키 이벤트로 검사했다. 같은 창에서 생산 코드 명령 ${ui.route_actions}개로 시드 3의 보스를 처치하고, 별도 원정에서 카드를 쓰지 않아 사망·정산을 확인했다. 완주 전체가 사람의 마우스 플레이였다는 의미는 아니다.

총 ${ui.screenshots.length}회 화면을 캡처했다. 대기·공격·피격·쓰러짐과 한국어를 육안 검수했고, 스프라이트 사이 이펙트 혼입을 수정한 뒤 다시 확인했다. 1.3의 작은 전투 영역에서는 8명 × 4포즈가 모두 세로 경계 안에 들어오는지 추가로 자동 검사했다.

- [마을](screenshots/town.png), [축복](screenshots/blessing.png), [지도](screenshots/map.png), [전투](screenshots/combat.png).
- [공격·피격](screenshots/combat-hit.png), [적 공격](screenshots/enemy-action.png), [상점](screenshots/shop.png), [보상](screenshots/reward.png).
- [보스 승리](screenshots/victory.png), [사망](screenshots/death.png), [작은 창](screenshots/combat-small.png).
- [1100×820](screenshots/resize-1100x820.png), [1440×700](screenshots/resize-1440x700.png), [800×450](screenshots/resize-800x450.png), [1000×1000](screenshots/resize-1000x1000.png).
- [적 3마리](screenshots/swarm.png), [원정 효과](screenshots/run-effects.png), [유물 조합](screenshots/relic-synergies.png). 세 번째 적 대상 선택과 대상 영역 비중첩도 검사했다.
- [전술 선택](screenshots/starting-styles.png), [재정비 후보](screenshots/salvage-reward.png), [제거 대상 선택](screenshots/salvage-card-choice.png). 긴 의뢰를 표시하는 사이드바는 스크롤해 작은 창에서도 하단 안내를 유지한다.
- [타격 연출](screenshots/impact-effects.png), [예상 결과](screenshots/target-preview.png), [전투 기록](screenshots/combat-log.png), [더미](screenshots/draw-pile.png), [장비 비교](screenshots/equipment-compare.png), [보상 장비 착용](screenshots/equipment-reward-compare.png), [설정](screenshots/settings.png).
- [연출 도중 크기 변경](screenshots/effect-resize.png): 이펙트가 장면의 새 위치를 따라가는지, 연출 중 행동 입력이 거부되는지, 연출이 끝나기 전에 결과·손패·난수·화면 세대가 저장되어 있는지 확인했다. 빠른 연출과 움직임 줄이기 설정의 저장·적용·복귀도 검사했다.
- [덱 검색·분류](screenshots/deck-browser.png), [정렬 후 제거 확정](screenshots/deck-search-choice.png), [최소 창의 확정 버튼](screenshots/deck-choice-small.png), [강화 보장 효과](screenshots/upgrade-preview.png), [적별 비교](screenshots/combat-card-comparison.png), [보상과 덱 비교](screenshots/reward-card-comparison.png). 원래 카드에만 강화·제거가 적용되는지, 보상 상세에서 카드가 한 번만 추가되는지, 검색 중 전투 단축키가 실행되지 않는지 확인했다.

창 테두리의 크기 조절과 최대화를 활성화했다. 최소 크기는 800×450이며 가로·세로 비율에 맞춰 UI를 확장한다. 위 창 크기 모두에서 턴 종료 버튼과 상태 안내가 뷰포트 안에 있음을 검사했다. 배포 EXE에서는 Win32 크기 조절 테두리 스타일과 실제 창 크기 변경도 확인했다. 네이티브 창의 스타일과 크기 변경 검사이며, OS 커서를 이용한 장시간 수동 드래그 측정은 아니다.

## AI 비교

기본 4종과 환경·특성·새 카드 조합 4종 × 100개 시드 × 두 정책, 총 ${duels*2}전. 같은 시작 시드·덱과 결정적인 플레이어 정책을 사용했다. AI 난수는 재섞기에서 분리되어 정책에 따른 난수 소비 차이가 카드 순서를 바꾸지 않는다.

| 지표 (정책당 ${duels}전) | 점수 AI | 무작위 합법 행동 AI |
| --- | --- | --- |
| 적 승리 | ${totals.scored.enemy_wins} / ${duels} (${(totals.scored.enemy_wins / duels*100).toFixed(2)}%) | ${totals.random.enemy_wins} / ${duels} (${(totals.random.enemy_wins / duels*100).toFixed(2)}%) |
| 플레이어 평균 남은 체력 | ${(totals.scored.hero_hp / duels).toFixed(2)} | ${(totals.random.hero_hp / duels).toFixed(2)} |
| 평균 전투 턴 | ${(totals.scored.turns / duels).toFixed(2)} | ${(totals.random.turns / duels).toFixed(2)} |
| 80턴 제한 도달 | ${totals.scored.timeouts ?? 0} | ${totals.random.timeouts ?? 0} |

이 자동 정책에서는 점수 AI가 더 많은 승리를 얻고 플레이어 체력을 더 소모시켰다. 특정 덱·정책·만남의 결과이며, 모든 사람에게 더 강하다는 결론은 내리지 않는다. 원시 CSV에는 결정 명령 수와 실행 시간도 남긴다.

## 원정 길이와 밸런스

시드 1~100의 동일 자동 플레이: **승리 ${outcomes.victory ?? 0}, 사망 ${outcomes.death ?? 0}, 중단 ${outcomes.stalled ?? 0}**. 완료 원정 평균 ${mean('turns')}회 턴 종료, ${mean('actions')}개 상태 명령이다. 플레이 정책은 회복·중독·힘과 장비를 우선하는 비교적 강한 자동 정책이므로 이 승률을 초보자 승률로 해석하지 않는다.

| 기본 선택 전술 | 승리 | 사망 | 중단 |
| --- | --- | --- | --- |
${Object.values(styleOutcomes).map(s => `| ${s.name} | ${s.victory} | ${s.death} | ${s.stalled} |`).join('\n')}

전술별 시드와 환경·보상은 서로 다르므로 이 표는 동등 조건의 전술 우열 비교가 아니다. 완주 정책은 카드 보상을 택하며, 재정비 5종은 별도 규칙 검사와 실제 창에서 검증했다.

턴당 30~45초와 경로·보상 판단 약 5분을 가정하면 현재 평균 턴 수에서 대략 ${(Number(mean('turns'))*0.5+5).toFixed(0)}~${(Number(mean('turns'))*0.75+5).toFixed(0)}분이다. 이는 시간 추정이며 실제 사람의 플레이 시간을 측정한 값이 아니다. **20~30분 목표의 최종 확인과 난이도 조정에는 별도 사람 플레이테스트가 남아 있다.**

## Windows 배포

- 엔진·템플릿 4.7.2와 SHA-256을 고정했다. 게임 데이터·글꼴·도트 자산을 EXE에 내장했다.
- ZIP을 한글·공백 경로에 풀고 PATH를 Windows 시스템 폴더로 제한했다. 외부 Godot·Java·Node·Python 없이 실행했다.
- 배포 EXE에서 카드 사용·적 행동 후 전투 2턴을 저장하고 종료했다. 별도 프로세스 재실행 후 손패·의도·난수를 포함한 상태 지문 일치를 확인했다: **${distribution.restart_verified ? '통과' : '미완료'}**.
- 실제 배포 창의 Win32 크기 조절 테두리와 크기 변경: **${distribution.native_resize_verified ? '통과' : '미완료'}**.
- 설치 EXE의 현재 사용자 설치·한글/공백 경로·시작 메뉴·실행·제거·세이브 보존: **${installer.ok ? '통과' : '미완료'}**.
- 설치 파일: **${summary.setup.name}**, ${(setup.length / 1024 / 1024).toFixed(2)} MiB. SHA-256: ${summary.setup.sha256}.
- 파일: **${summary.zip.name}**, ${(zip.length / 1024 / 1024).toFixed(2)} MiB.
- SHA-256: ${summary.zip.sha256}.

Godot MIT와 구성 요소 고지, Noto SIL OFL 원문, 플레이 안내를 ZIP에 동봉한다. GitHub Actions는 규칙·AI 비교·배포 검사를 실행한다. 원격 CI와 게시 상태는 [Actions 기록](https://github.com/KROOKIMWOOBIN/2026-ai-project/actions)과 [최신 릴리스](https://github.com/KROOKIMWOOBIN/2026-ai-project/releases/latest)에서 확인한다. Windows 10과 다른 GPU 제조사 환경은 아직 확인하지 않았다.

## 재현

~~~powershell
.\\scripts\\package-windows.ps1
& .\\.tools\\godot\\Godot_v4.7.2-stable_win64_console.exe --headless --path . --script tests/benchmark.gd
& .\\.tools\\godot\\Godot_v4.7.2-stable_win64_console.exe --path . --script tests/ui_test.gd -- --save-file user://ui-initial.json
.\\scripts\\verify-distribution.ps1 -CheckWindow
.\\scripts\\verify-installer.ps1
python scripts/audit-assets.py  # 개발용 선택 검사, Pillow 필요
npm run report
npm run docs
~~~
`;
await fs.writeFile(path.join(root, 'docs/검증결과.md'), doc);
console.log(`Verification report: ${tests.passed} passed; restart=${distribution.restart_verified}; native resize=${distribution.native_resize_verified}`);
