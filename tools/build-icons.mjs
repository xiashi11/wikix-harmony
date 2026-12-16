// Generates WikiX icon PNGs from inline SVG using headless Edge/Chrome.
// Usage: node tools/build-icons.mjs
import { mkdirSync, writeFileSync, existsSync, rmSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { join, resolve } from 'node:path';
import { tmpdir } from 'node:os';

const root = resolve(import.meta.dirname, '..');

// Hoefler Text W, outline from Wikimedia Commons "Wikipedia's W.svg" (128×128).
const W = 'M 120.85,29.21 C 120.85,29.62 120.72,29.99 120.47,30.33 C 120.21,30.66 119.94,30.83 119.63,30.83 C 117.14,31.07 115.09,31.87 113.51,33.24 C 111.92,34.6 110.29,37.21 108.6,41.05 L 82.8,99.19 C 82.63,99.73 82.16,100 81.38,100 C 80.77,100 80.3,99.73 79.96,99.19 L 65.49,68.93 L 48.85,99.19 C 48.51,99.73 48.04,100 47.43,100 C 46.69,100 46.2,99.73 45.96,99.19 L 20.61,41.05 C 19.03,37.44 17.36,34.92 15.6,33.49 C 13.85,32.06 11.4,31.17 8.27,30.83 C 8,30.83 7.74,30.69 7.51,30.4 C 7.27,30.12 7.15,29.79 7.15,29.42 C 7.15,28.47 7.42,28 7.96,28 C 10.22,28 12.58,28.1 15.05,28.3 C 17.34,28.51 19.5,28.61 21.52,28.61 C 23.58,28.61 26.01,28.51 28.81,28.3 C 31.74,28.1 34.34,28 36.6,28 C 37.14,28 37.41,28.47 37.41,29.42 C 37.41,30.36 37.24,30.83 36.91,30.83 C 34.65,31 32.87,31.58 31.57,32.55 C 30.27,33.53 29.62,34.81 29.62,36.4 C 29.62,37.21 29.89,38.22 30.43,39.43 L 51.38,86.74 L 63.27,64.28 L 52.19,41.05 C 50.2,36.91 48.56,34.23 47.28,33.03 C 46,31.84 44.06,31.1 41.46,30.83 C 41.22,30.83 41,30.69 40.78,30.4 C 40.56,30.12 40.45,29.79 40.45,29.42 C 40.45,28.47 40.68,28 41.16,28 C 43.42,28 45.49,28.1 47.38,28.3 C 49.2,28.51 51.14,28.61 53.2,28.61 C 55.22,28.61 57.36,28.51 59.62,28.3 C 61.95,28.1 64.24,28 66.5,28 C 67.04,28 67.31,28.47 67.31,29.42 C 67.31,30.36 67.15,30.83 66.81,30.83 C 62.29,31.14 60.03,32.42 60.03,34.68 C 60.03,35.69 60.55,37.26 61.6,39.38 L 68.93,54.26 L 76.22,40.65 C 77.23,38.73 77.74,37.11 77.74,35.79 C 77.74,32.69 75.48,31.04 70.96,30.83 C 70.55,30.83 70.35,30.36 70.35,29.42 C 70.35,29.08 70.45,28.76 70.65,28.46 C 70.86,28.15 71.06,28 71.26,28 C 72.88,28 74.87,28.1 77.23,28.3 C 79.49,28.51 81.35,28.61 82.8,28.61 C 83.84,28.61 85.38,28.52 87.4,28.35 C 89.96,28.12 92.11,28 93.83,28 C 94.23,28 94.43,28.4 94.43,29.21 C 94.43,30.29 94.06,30.83 93.32,30.83 C 90.69,31.1 88.57,31.83 86.97,33.01 C 85.37,34.19 83.37,36.87 80.98,41.05 L 71.26,59.02 L 84.42,85.83 L 103.85,40.65 C 104.52,39 104.86,37.48 104.86,36.1 C 104.86,32.79 102.6,31.04 98.08,30.83 C 97.67,30.83 97.47,30.36 97.47,29.42 C 97.47,28.47 97.77,28 98.38,28 C 100.03,28 101.99,28.1 104.25,28.3 C 106.34,28.51 108.1,28.61 109.51,28.61 C 111,28.61 112.72,28.51 114.67,28.3 C 116.7,28.1 118.52,28 120.14,28 C 120.61,28 120.85,28.4 120.85,29.21 z';

const w = (size, scale, dark) => {
  const c = size / 2;
  return `<g transform="translate(${c} ${c}) scale(${scale}) translate(-64 -64)" fill-rule="evenodd">
    <path d="${W}" transform="translate(1.5 2.6)" fill="url(#accent)"/>
    <path d="${W}" fill="${dark ? 'url(#ink)' : 'url(#ink)'}"/>
  </g>`;
};

const defs = (dark) => `<defs>
  <linearGradient id="accent" gradientUnits="userSpaceOnUse" x1="0" y1="28" x2="0" y2="100">
    <stop offset="0" stop-color="${dark ? '#5C8CFF' : '#2F5BFF'}" stop-opacity="0.35"/>
    <stop offset="0.62" stop-color="${dark ? '#5C8CFF' : '#2F5BFF'}" stop-opacity="0.9"/>
    <stop offset="1" stop-color="${dark ? '#8FC4FF' : '#2F5BFF'}"/>
  </linearGradient>
  <linearGradient id="ink" gradientUnits="userSpaceOnUse" x1="0" y1="28" x2="0" y2="100">
    ${dark ? '<stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#DDE8FF"/>'
           : '<stop offset="0" stop-color="#141B26"/><stop offset="1" stop-color="#070A0F"/>'}
  </linearGradient>
</defs>`;

const bgDefs = `<defs>
  <linearGradient id="bg" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="1024" y2="1024">
    <stop offset="0" stop-color="#FFFFFF"/>
    <stop offset="1" stop-color="#E8EEF8"/>
  </linearGradient>
</defs>`;

const svg = (size, body) => `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 ${size} ${size}">${body}</svg>`;

const iconTile = (dark) => svg(1024, `${dark
  ? `<defs><linearGradient id="bg" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="0" y2="1024"><stop offset="0" stop-color="#182232"/><stop offset="1" stop-color="#080B11"/></linearGradient></defs>`
  : bgDefs}
  <rect width="1024" height="1024" rx="224" fill="url(#bg)"/>
  ${defs(dark)}${w(1024, 5.35, dark)}`);

const foreground = svg(1024, `${defs(false)}${w(1024, 5.35, false)}`);
const darkForeground = svg(1024, `${defs(true)}${w(1024, 5.35, true)}`);
const background = svg(1024, `${bgDefs}<rect width="1024" height="1024" fill="url(#bg)"/>`);
const markLight = svg(512, `${defs(false)}${w(512, 3.78, false)}`);
const markDark = svg(512, `${defs(true)}${w(512, 3.78, true)}`);

const jobs = [
  { file: 'AppScope/resources/base/media/foreground.png', svg: foreground, transparent: true },
  { file: 'AppScope/resources/base/media/background.png', svg: background, transparent: false },
  { file: 'entry/src/main/resources/base/media/foreground.png', svg: foreground, transparent: true },
  { file: 'entry/src/main/resources/base/media/background.png', svg: background, transparent: false },
  { file: 'entry/src/main/resources/base/media/wikix_mark.png', svg: markLight, transparent: true },
  { file: 'entry/src/main/resources/dark/media/wikix_mark.png', svg: markDark, transparent: true }
];

const candidates = [process.env.BROWSER, 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe', 'C:/Program Files/Microsoft/Edge/Application/msedge.exe', 'C:/Program Files/Google/Chrome/Application/chrome.exe'].filter(Boolean);
const browser = candidates.find((p) => existsSync(p));
if (!browser) throw new Error('Edge or Chrome not found; set BROWSER env var.');

const tmp = join(tmpdir(), 'wikix-icons');
mkdirSync(tmp, { recursive: true });
for (const job of jobs) {
  const size = job.file.includes('wikix_mark') ? 512 : 1024;
  const html = `<!doctype html><style>html,body{margin:0;width:${size}px;height:${size}px;background:transparent;overflow:hidden}svg{display:block}</style>${job.svg}`;
  const page = join(tmp, 'icon.html');
  writeFileSync(page, html);
  const out = resolve(root, job.file);
  rmSync(out, { force: true });
  const args = ['--headless=new', '--disable-gpu', '--hide-scrollbars', `--window-size=${size},${size}`, '--force-device-scale-factor=1', `--screenshot=${out}`];
  if (job.transparent) args.push('--default-background-color=00000000');
  args.push('file:///' + page.replace(/\\/g, '/'));
  const res = spawnSync(browser, args, { encoding: 'utf8' });
  if (res.status !== 0 || !existsSync(out)) throw new Error(`Render failed: ${job.file}\n${res.stderr}`);
  console.log('wrote', job.file);
}
rmSync(tmp, { recursive: true, force: true });