// Class emblems in the Pioneer's shield style (docs/specs/economy-rebalance.md, Part 1).
//
//   node tools/ui/class_emblems.mjs          writes the SVGs to assets/ui/icons/classes/
//   node tools/ui/class_emblems.mjs --png    also renders 256 px PNGs and a contact sheet
//                                            with headless Chrome or Edge (no new dependency)
//
// Every emblem reuses the Pioneer's frame (assets/ui/icons/daily/daily-pioneer-emblem.svg):
// the same shield paths, dark outline and stroke weights. The rim colour is the price tier
// (common grey, uncommon green, rare blue, epic purple); gold and the sparkles stay the
// Pioneer's. The field colour and the symbol are the class.
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const root = process.cwd();
const outDir = path.join(root, 'assets/ui/icons/classes');
const pngDir = path.join(outDir, 'png');
const pioneerSvg = path.join(root, 'assets/ui/icons/daily/daily-pioneer-emblem.svg');

const INK = '#040435';
const OUTER = 'M128 10C158 26 192 32 232 32V112C232 176 188 216 128 246C68 216 24 176 24 112V32C64 32 98 26 128 10Z';
const OUTER_SHADE = 'M24 120C28 180 72 216 128 246C184 216 228 180 232 120C220 172 184 204 128 228C72 204 36 172 24 120Z';
const RIM_SHINE = 'M36 100V42C70 40 100 34 124 22';
const FIELD = 'M128 42C150 54 176 60 204 60V114C204 162 172 194 128 216C84 194 52 162 52 114V60C80 60 106 54 128 42Z';
const FIELD_SHADE = 'M52 118C56 164 88 194 128 216C168 194 200 164 204 118C194 158 166 186 128 202C90 186 62 158 52 118Z';
// The Pioneer's moon ground, for the Scout's horizon.
const GROUND =
  'M66.08 164.3C84 150 108 146 132 150C156 154 176 152 189.92 164.3C176.48 186 154.4 202.8 128 216C101.6 202.8 79.52 186 66.08 164.3Z';
const GROUND_EDGE = 'M66.08 164.3C84 150 108 146 132 150C156 154 176 152 189.92 164.3';

// Rim: base, lower shade, shine line, inner glow ring.
const TIERS = {
  common: { base: '#C3CCD8', shade: '#8E99A8', shine: '#F4F7FA', glow: '#E6EBF1' },
  uncommon: { base: '#5EDB4A', shade: '#2FA33A', shine: '#DBFFCC', glow: '#B9F5A9' },
  rare: { base: '#3FA9FF', shade: '#1F6FE0', shine: '#D6EFFF', glow: '#AADCFF' },
  epic: { base: '#B466FF', shade: '#7B35D6', shine: '#F1DEFF', glow: '#DABAFF' },
};

function star(cx, cy, outer, inner) {
  const points = [];
  for (let i = 0; i < 10; i += 1) {
    const radius = i % 2 === 0 ? outer : inner;
    const angle = -Math.PI / 2 + (i * Math.PI) / 5;
    points.push(`${(cx + radius * Math.cos(angle)).toFixed(1)} ${(cy + radius * Math.sin(angle)).toFixed(1)}`);
  }
  return `M${points.join('L')}Z`;
}

// The Pioneer's helmet (centre 106,144, radius 38), drawn at `transform`.
function helmet(transform) {
  return `<g transform="${transform}">
  <path d="M116 172H96C91.58 172 88 175.58 88 180C88 184.42 91.58 188 96 188H116C120.42 188 124 184.42 124 180C124 175.58 120.42 172 116 172Z" fill="#A9B4C6" stroke="${INK}" stroke-width="8"/>
  <circle cx="106" cy="144" r="38" fill="#EEF2F8"/>
  <path d="M144 144C144 154.08 140 163.74 132.87 170.87C125.74 178 116.08 182 106 182C95.92 182 86.26 178 79.13 170.87C72 163.74 68 154.08 68 144C68 150.9 72 157.51 79.13 162.39C86.26 167.26 95.92 170 106 170C116.08 170 125.74 167.26 132.87 162.39C140 157.51 144 150.9 144 144Z" fill="#C9D2E0"/>
  <circle cx="106" cy="144" r="38" stroke="${INK}" stroke-width="10"/>
  <path d="M116 126H96C86.06 126 78 134.06 78 144C78 153.94 86.06 162 96 162H116C125.94 162 134 153.94 134 144C134 134.06 125.94 126 116 126Z" fill="#3FA9FF" stroke="${INK}" stroke-width="8"/>
  <ellipse cx="92" cy="137" rx="7.2" ry="4.8" fill="#CFEFFF"/>
</g>`;
}

const SYMBOLS = {
  // A plain astronaut helmet, bigger than the Pioneer's.
  recruit: () => helmet('translate(128 124) scale(1.3) translate(-106 -144)'),

  // A pickaxe over an ore chunk.
  salvager: () => `
  <path d="M74 180L88 140L126 122L172 134L188 172L158 196L102 196Z" fill="#8C7E72" stroke="${INK}" stroke-width="8" stroke-linejoin="round"/>
  <path d="M88 140L126 122L172 134L154 148L110 152Z" fill="#A99C90"/>
  <path d="M98 166L112 148L128 166L112 182Z" fill="#FFB547" stroke="${INK}" stroke-width="6" stroke-linejoin="round"/>
  <path d="M140 170L154 154L168 172L152 186Z" fill="#FF8A3D" stroke="${INK}" stroke-width="6" stroke-linejoin="round"/>
  <path d="M106 156L112 148L117 154" stroke="#FFE7B0" stroke-width="3" stroke-linecap="round"/>
  <path d="M86 184L160 92" stroke="${INK}" stroke-width="24" stroke-linecap="round"/>
  <path d="M86 184L160 92" stroke="#C98A4B" stroke-width="12" stroke-linecap="round"/>
  <path d="M92 175L152 101" stroke="#E5B27A" stroke-width="3" stroke-linecap="round"/>
  <path d="M120 66Q176 64 194 122" stroke="${INK}" stroke-width="32" stroke-linecap="round"/>
  <path d="M120 66Q176 64 194 122" stroke="#DCE3EC" stroke-width="18" stroke-linecap="round"/>
  <path d="M130 66Q170 66 186 104" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>`,

  // A white cross with a heartbeat line.
  medic: () => `
  <rect x="106" y="70" width="44" height="116" rx="8" stroke="${INK}" stroke-width="16"/>
  <rect x="70" y="106" width="116" height="44" rx="8" stroke="${INK}" stroke-width="16"/>
  <rect x="106" y="70" width="44" height="116" rx="8" fill="#FFFFFF"/>
  <rect x="70" y="106" width="116" height="44" rx="8" fill="#FFFFFF"/>
  <path d="M78 130H102L112 110L124 152L136 118L144 130H178" stroke="#E5394B" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>`,

  // Binoculars over a moon horizon.
  scout: () => `
  <path d="${GROUND}" fill="#C9D2E0"/>
  <path d="${GROUND_EDGE}" stroke="${INK}" stroke-width="8" stroke-linecap="round"/>
  <ellipse cx="170" cy="180" rx="8" ry="4.5" fill="#A9B4C6"/>
  <ellipse cx="102" cy="190" rx="7" ry="4" fill="#A9B4C6"/>
  <path d="${star(84, 80, 9, 4)}" fill="#FFFFFF" stroke="${INK}" stroke-width="4" stroke-linejoin="round"/>
  <rect x="116" y="92" width="24" height="22" rx="5" fill="#2E3346" stroke="${INK}" stroke-width="7"/>
  <rect x="112" y="110" width="32" height="26" rx="6" fill="#2E3346" stroke="${INK}" stroke-width="8"/>
  <circle cx="96" cy="130" r="28" fill="#2E3346" stroke="${INK}" stroke-width="9"/>
  <circle cx="160" cy="130" r="28" fill="#2E3346" stroke="${INK}" stroke-width="9"/>
  <circle cx="96" cy="130" r="16" fill="#3FA9FF" stroke="${INK}" stroke-width="6"/>
  <circle cx="160" cy="130" r="16" fill="#3FA9FF" stroke="${INK}" stroke-width="6"/>
  <ellipse cx="90" cy="124" rx="5.5" ry="3.8" fill="#CFEFFF"/>
  <ellipse cx="154" cy="124" rx="5.5" ry="3.8" fill="#CFEFFF"/>`,

  // A wrench crossed with a glowing fuel cell.
  engineer: () => `
  <circle cx="128" cy="128" r="62" fill="#59F0A8" opacity="0.16"/>
  <g transform="rotate(-45 128 128)">
    <rect x="115" y="98" width="26" height="104" rx="11" fill="#DCE3EC" stroke="${INK}" stroke-width="8"/>
    <circle cx="128" cy="186" r="5" fill="#8E99A8"/>
    <path d="M117 56V80H139V56A29 29 0 1 1 117 56Z" fill="#DCE3EC" stroke="${INK}" stroke-width="8" stroke-linejoin="round"/>
    <path d="M108 70A20 20 0 0 0 112 98" stroke="#FFFFFF" stroke-width="4" stroke-linecap="round"/>
  </g>
  <g transform="rotate(45 128 128)">
    <rect x="110" y="66" width="36" height="124" rx="14" fill="#59F0A8" stroke="${INK}" stroke-width="8"/>
    <rect x="120" y="84" width="7" height="88" rx="3.5" fill="#D5FFE9"/>
    <rect x="106" y="62" width="44" height="22" rx="6" fill="#C9D2E0" stroke="${INK}" stroke-width="8"/>
    <rect x="106" y="172" width="44" height="22" rx="6" fill="#C9D2E0" stroke="${INK}" stroke-width="8"/>
    <path d="M131 106L118 132H130L124 152L140 122H128L134 106Z" fill="#FFFFFF" stroke="${INK}" stroke-width="4" stroke-linejoin="round"/>
  </g>`,

  // A visored helmet with a star badge.
  security: () => `
  <rect x="96" y="168" width="64" height="18" rx="7" fill="#A9B4C6" stroke="${INK}" stroke-width="8"/>
  <path d="M74 148C74 104 98 76 128 76C158 76 182 104 182 148V158C182 166 176 172 168 172H88C80 172 74 166 74 158Z" fill="#4A63C9" stroke="${INK}" stroke-width="9" stroke-linejoin="round"/>
  <path d="M90 104C98 90 112 84 126 84" stroke="#8FA4F0" stroke-width="6" stroke-linecap="round"/>
  <path d="M82 130C98 120 158 120 174 130L172 152C156 162 100 162 84 152Z" fill="#1B1F2E" stroke="${INK}" stroke-width="8" stroke-linejoin="round"/>
  <path d="M96 136C108 131 124 130 138 131" stroke="#6FD3FF" stroke-width="5" stroke-linecap="round"/>
  <path d="${star(128, 102, 15, 6.5)}" fill="#FFD31F" stroke="${INK}" stroke-width="5" stroke-linejoin="round"/>`,
};

// Display order, price tier, field colours and the ClassConfig id each emblem belongs to.
const EMBLEMS = [
  { file: 'recruit', classId: 'Astronaut', name: 'Recruit', tier: 'common', field: '#4A5F8C', fieldShade: '#3A4B70' },
  { file: 'salvager', classId: 'Prospector', name: 'Salvager', tier: 'uncommon', field: '#7A4E2D', fieldShade: '#5F3C22' },
  { file: 'medic', classId: 'Medic', name: 'Medic', tier: 'rare', field: '#E5394B', fieldShade: '#C02838' },
  { file: 'scout', classId: 'Scout', name: 'Scout', tier: 'rare', field: '#168C8C', fieldShade: '#0F6D6D' },
  { file: 'engineer', classId: 'Engineer', name: 'Engineer', tier: 'epic', field: '#1E2A5A', fieldShade: '#151E45' },
  { file: 'security', classId: 'Security', name: 'Security', tier: 'epic', field: '#2B3140', fieldShade: '#1F2430' },
];

function emblemSvg(emblem) {
  const rim = TIERS[emblem.tier];
  return `<svg width="256" height="256" viewBox="0 0 256 256" fill="none" xmlns="http://www.w3.org/2000/svg">
<!-- ${emblem.name} class emblem (ClassConfig ${emblem.classId}), ${emblem.tier} tier. Generated by tools/ui/class_emblems.mjs. -->
<path d="${OUTER}" fill="${rim.base}"/>
<path d="${OUTER_SHADE}" fill="${rim.shade}"/>
<path d="${RIM_SHINE}" stroke="${rim.shine}" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>
<path d="${FIELD}" stroke="${rim.glow}" stroke-width="20" stroke-linejoin="round"/>
<path d="${FIELD}" fill="${emblem.field}"/>
<path d="${FIELD_SHADE}" fill="${emblem.fieldShade}"/>
${SYMBOLS[emblem.file]().trim()}
<path d="${FIELD}" stroke="${INK}" stroke-width="10" stroke-linejoin="round"/>
<path d="${OUTER}" stroke="${INK}" stroke-width="16" stroke-linejoin="round"/>
</svg>
`;
}

function findBrowser() {
  const candidates = [
    'C:/Program Files/Google/Chrome/Application/chrome.exe',
    'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
    'C:/Program Files/Microsoft/Edge/Application/msedge.exe',
  ];
  const found = candidates.find((candidate) => fs.existsSync(candidate));
  if (!found) throw new Error('--png needs Chrome or Edge installed');
  return found;
}

function screenshot(browser, url, file, width, height) {
  const result = spawnSync(
    browser,
    [
      '--headless=new',
      '--disable-gpu',
      '--hide-scrollbars',
      '--default-background-color=00000000',
      `--window-size=${width},${height}`,
      `--screenshot=${file}`,
      url,
    ],
    { encoding: 'utf8' },
  );
  if (!fs.existsSync(file)) throw new Error(`Render failed for ${url}: ${result.stderr}`);
}

function fileUrl(file) {
  return `file:///${file.replace(/\\/g, '/')}`;
}

fs.mkdirSync(outDir, { recursive: true });
for (const emblem of EMBLEMS) {
  fs.writeFileSync(path.join(outDir, `${emblem.file}.svg`), emblemSvg(emblem));
}
console.log(`Wrote ${EMBLEMS.length} SVGs to ${path.relative(root, outDir)}`);

if (process.argv.includes('--png')) {
  const browser = findBrowser();
  fs.mkdirSync(pngDir, { recursive: true });
  for (const emblem of EMBLEMS) {
    const file = path.join(pngDir, `${emblem.file}.png`);
    fs.rmSync(file, { force: true });
    screenshot(browser, fileUrl(path.join(outDir, `${emblem.file}.svg`)), file, 256, 256);
  }
  // Contact sheet: every emblem and the Pioneer at 256, 48 and 32 px, on light and dark.
  const all = [...EMBLEMS.map((e) => ({ name: e.name, src: `${e.file}.svg` })), { name: 'Pioneer', src: path.relative(outDir, pioneerSvg).replace(/\\/g, '/') }];
  const cell = (item) =>
    `<div class="cell"><img src="${item.src}" width="128" height="128"><div class="sizes"><img src="${item.src}" width="48" height="48"><img src="${item.src}" width="32" height="32"></div><div class="name">${item.name}</div></div>`;
  const html = `<!doctype html><html><head><meta charset="utf-8"><style>
body{margin:0;font:600 15px system-ui,sans-serif}
.row{display:flex;gap:12px;padding:16px 20px}
.light{background:#f2f4f7;color:#222}.dark{background:#1b1f2e;color:#eee}
.cell{display:flex;flex-direction:column;align-items:center;width:150px}
.sizes{display:flex;gap:10px;align-items:center;margin-top:6px;height:52px}
.name{margin-top:4px}
</style></head><body>
<div class="row light">${all.map(cell).join('')}</div>
<div class="row dark">${all.map(cell).join('')}</div>
</body></html>`;
  const sheetHtml = path.join(outDir, 'contact-sheet.html');
  fs.writeFileSync(sheetHtml, html);
  const sheetPng = path.join(outDir, 'contact-sheet.png');
  fs.rmSync(sheetPng, { force: true });
  screenshot(browser, fileUrl(sheetHtml), sheetPng, 7 * 162 + 40, 2 * 246);
  fs.rmSync(sheetHtml);
  console.log(`Rendered PNGs to ${path.relative(root, pngDir)} and ${path.relative(root, sheetPng)}`);
}
