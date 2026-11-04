import fs from 'node:fs/promises';
import os from 'node:os';
const rows = (await fs.readFile('docs/benchmark.csv', 'utf8')).trim().split(/\r?\n/);
const keys = rows.shift().split(',');
const records = rows.map(r => Object.fromEntries(r.split(',').map((v, i) => [keys[i], v])));
const labels = { AGGRESSIVE: '공격형', BALANCED: '균형형', CAUTIOUS: '신중형' };
let text = `실측: 성향별 ${records.filter(r => r.personality === 'AGGRESSIVE').length}경기, 총 ${records.length}경기. 시드 20261104부터 증가하며 실험군 좌석을 0~3으로 순환했다. JVM 예열 40경기는 집계에서 제외했다.\n\n`;
text += '| 전략 | 승률 | 정답률 | 평균 추측 판단 시간 |\n| --- | --- | --- | --- |\n';
for (const [kind, label] of Object.entries(labels)) {
  const games = records.filter(r => r.personality === kind);
  const sum = key => games.reduce((a, r) => a + Number(r[key]), 0);
  const wins = games.filter(r => r.won === 'true').length;
  const attempts = sum('attempts');
  text += `| ${label} | ${(100 * wins / games.length).toFixed(2)}% (${wins}/${games.length}) | ${(100 * sum('hits') / attempts).toFixed(2)}% | ${(sum('guess_nanos') / sum('decisions') / 1e6).toFixed(4)} ms |\n`;
  text += `| 같은 경기의 무작위 AI 합계 | ${(100 * (games.length - wins) / (games.length * 3)).toFixed(2)}% (1인 평균) | ${(100 * sum('baseline_hits') / sum('baseline_attempts')).toFixed(2)}% | ${(sum('baseline_guess_nanos') / sum('baseline_decisions') / 1e6).toFixed(4)} ms |\n`;
}
text += `\n측정 환경: ${os.type()} ${os.arch()}, ${os.cpus()[0].model.trim()}, Java 21.0.13, 단일 프로세스. 시간은 화면 지연·뽑기·배치 및 계속 여부 판단을 제외한 추측 결정의 평균이며 하드웨어와 JVM 상태에 따라 달라진다.\n\n`;
text += '각 행의 무작위 AI 승률은 동일 실험에서 세 상대의 총 승리를 3×경기 수로 나눈 값이다. 정답률과 시간은 세 상대의 시도 수를 합산해 계산했다. 실험군은 후보 수로 대상까지 고르는 반면 기준 AI는 대상을 무작위로 고른다. 성향별 실험은 대응 시드를 사용하지만 행동에 따라 전개가 달라지므로 성향의 일반적인 우열을 확정하지 않는다.\n';
const doc = await fs.readFile('docs/기획서.md', 'utf8');
await fs.writeFile('docs/기획서.md', doc.replace(/<!-- benchmark:start -->[\s\S]*?<!-- benchmark:end -->/, `<!-- benchmark:start -->\n${text}\n<!-- benchmark:end -->`));
console.log(text);
