#!/usr/bin/env bash
# Regenerates the Android launcher icons from the SVG sources in assets/icon/.
#
# Usage: bash tool/generate_app_icon.sh
#
# Needs node + npm. The renderer (@resvg/resvg-js) is installed into a temp
# directory, so nothing is added to the Flutter project's dependencies.
# The adaptive-icon XML in mipmap-anydpi-v26/ is static and not touched here.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ICON_DIR="$ROOT/assets/icon"
RES_DIR="$ROOT/android/app/src/main/res"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

cd "$WORK"
npm init -y >/dev/null
npm i @resvg/resvg-js@2.6.2 --no-audit --no-fund >/dev/null

cat > render.mjs <<'NODE'
import { Resvg } from '@resvg/resvg-js';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const [, , iconDir, resDir] = process.argv;
const full = readFileSync(join(iconDir, 'app_icon.svg'), 'utf8');
const foreground = readFileSync(join(iconDir, 'app_icon_foreground.svg'), 'utf8');
const background = readFileSync(join(iconDir, 'app_icon_background.svg'), 'utf8');

// Round variant for API 24-25 launchers: same artwork on a circular plate.
const square = '<rect width="512" height="512" rx="112" fill="url(#bg)"/>';
const round = full.replace(
  square,
  '<circle cx="256" cy="256" r="256" fill="url(#bg)"/>',
);
if (round === full) {
  throw new Error('app_icon.svg: rounded-square background not found');
}

// Legacy icons are 48dp, adaptive layers are 108dp.
const densities = [
  ['mdpi', 1],
  ['hdpi', 1.5],
  ['xhdpi', 2],
  ['xxhdpi', 3],
  ['xxxhdpi', 4],
];
const targets = [
  ['ic_launcher', full, 48],
  ['ic_launcher_round', round, 48],
  ['ic_launcher_foreground', foreground, 108],
  ['ic_launcher_background', background, 108],
];

for (const [name, svg, baseDp] of targets) {
  for (const [density, scale] of densities) {
    const size = Math.round(baseDp * scale);
    const outDir = join(resDir, `mipmap-${density}`);
    mkdirSync(outDir, { recursive: true });
    const png = new Resvg(svg, { fitTo: { mode: 'width', value: size } }).render();
    writeFileSync(join(outDir, `${name}.png`), png.asPng());
    console.log(`mipmap-${density}/${name}.png ${size}x${size}`);
  }
}
NODE

node render.mjs "$ICON_DIR" "$RES_DIR"
