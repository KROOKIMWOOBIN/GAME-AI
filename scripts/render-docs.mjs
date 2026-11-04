import fs from 'node:fs/promises';
import path from 'node:path';
import { chromium } from 'playwright-core';
import { marked } from 'marked';
import { getDocument } from 'pdfjs-dist/legacy/build/pdf.mjs';

const root = path.resolve(import.meta.dirname, '..');
const markdown = await fs.readFile(path.join(root, 'docs/기획서.md'), 'utf8');
const candidates = [process.env.BROWSER_PATH,
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  '/usr/bin/google-chrome', '/usr/bin/chromium'].filter(Boolean);
let executablePath;
for (const candidate of candidates) {
  try { await fs.access(candidate); executablePath = candidate; break; } catch { /* try next installed browser */ }
}
if (!executablePath) throw new Error('Chrome/Edge 경로를 BROWSER_PATH에 지정하세요.');
const sheets = markdown.split(/<!--\s*pagebreak\s*-->/).map(m => `<section class="sheet">${marked.parse(m)}</section>`).join('\n');
const html = `<!doctype html><html lang="ko"><head><meta charset="utf-8"><title>다빈치 코드 기획서</title>
<style>
@page { size: A4; }
* { box-sizing: border-box; }
body { color: #202b38; font: 10.2pt/1.6 'Malgun Gothic', 'Noto Sans CJK KR', sans-serif; margin: 0; }
.sheet { break-after: page; } .sheet:last-child { break-after: auto; }
h1 { font-size: 34pt; letter-spacing: -1px; color: #172331; margin: 2mm 0 2mm; }
h2 { font-size: 17pt; color: #172331; border-bottom: 2px solid #ba904c; padding-bottom: 3mm; margin: 0 0 5mm; }
h3 { font-size: 11.8pt; margin: 5mm 0 2mm; color: #21394c; }
p { margin: 2.5mm 0; } ul, ol { padding-left: 5.4mm; margin: 2.5mm 0; } li { margin: 1.5mm 0; }
table { border-collapse: collapse; width: 100%; font-size: 9pt; margin: 3mm 0; }
th, td { padding: 2.1mm 2.5mm; border-bottom: 1px solid #d7dee5; text-align: left; }
th { background: #edf1f4; color: #172331; } tr { break-inside: avoid; }
pre { padding: 3mm; background: #f0f3f6; font: 8.2pt/1.6 Consolas, 'Malgun Gothic', monospace; border-left: 2px solid #ba904c; }
code { font: 9pt Consolas, 'Malgun Gothic', monospace; } pre code { font: inherit; }
a { color: #235d88; overflow-wrap: anywhere; } strong { color: #172331; }
@media screen { body { max-width: 176mm; margin: 12mm auto; } .sheet { margin-bottom: 14mm; } }
</style></head><body>${sheets}</body></html>`;
const renderDir = path.join(root, 'docs/.render');
await fs.mkdir(renderDir, { recursive: true });
await fs.writeFile(path.join(renderDir, '기획서.html'), html);
const browser = await chromium.launch({ executablePath, headless: true });
try {
  const page = await browser.newPage();
  await page.setContent(html, { waitUntil: 'load' });
  await page.evaluate(() => document.fonts.ready);
  const pdfPath = path.join(root, 'docs/기획서.pdf');
  await page.pdf({ path: pdfPath, format: 'A4', printBackground: true,
    margin: { top: '17mm', bottom: '18mm', left: '17mm', right: '17mm' },
    displayHeaderFooter: true, headerTemplate: '<span></span>',
    footerTemplate: '<div style="font-family:Arial;font-size:8px;color:#76818d;width:100%;padding:0 17mm;display:flex;justify-content:space-between"><span>DA VINCI CODE · PROJECT PROPOSAL</span><span class="pageNumber"></span></div>' });
  const pdf = await getDocument({ data: new Uint8Array(await fs.readFile(pdfPath)), useSystemFonts: true }).promise;
  if (pdf.numPages !== 7) throw new Error(`7쪽 예상, 실제 ${pdf.numPages}쪽. 레이아웃을 확인하세요.`);
  for (let i = 1; i <= pdf.numPages; i++) {
    const p = await pdf.getPage(i);
    const text = (await p.getTextContent()).items.map(item => item.str).join(' ');
    if (!/[가-힣]/.test(text) || text.length < 200) throw new Error(`${i}쪽 한글 텍스트가 누락되었습니다.`);
    console.log(`PDF page ${i}: ${text.length} text characters`);
  }
  console.log(`기획서 PDF 생성 및 한글 텍스트 확인: ${pdfPath} (7 pages)`);
} finally { await browser.close(); }
