// One-off generator of assets/emoji/emoji.json from the emojibase-data npm
// package (MIT; text derived from Unicode CLDR, Unicode License). The package
// is NOT a dependency of the app: install it in a temporary folder outside the
// repo and point this script at it:
//
//   mkdir /tmp/emojibase && cd /tmp/emojibase && npm init -y && npm i emojibase-data
//   node tool/emoji/generate_emoji.mjs /tmp/emojibase assets/emoji/emoji.json
//
// Keeps: emoji, label, group, tags, single-tone skin variants. Drops every
// emoji newer than MAX_VERSION so the Android and iOS system fonts draw all
// of them (no tofu boxes).
import { createRequire } from 'node:module';
import { writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';

const MAX_VERSION = 13.0;
const MAX_TAGS = 8;

const [, , folder, out] = process.argv;
if (!folder || !out) {
  console.error('usage: generate_emoji.mjs <folder with node_modules> <out.json>');
  process.exit(1);
}
const require = createRequire(join(resolve(folder), 'package.json'));
const data = require('emojibase-data/en/data.json');
const pkg = require('emojibase-data/package.json');

// emojibase group -> app tab. 0 smileys and people, 1 animals and nature,
// 2 food, 3 activities, 4 travel, 5 objects, 6 symbols, 7 flags.
const TAB = { 0: 0, 1: 0, 3: 1, 4: 2, 6: 3, 5: 4, 7: 5, 8: 6, 9: 7 };

const list = [];
for (const d of data) {
  if (d.group === undefined || !(d.group in TAB)) continue;
  if (d.version > MAX_VERSION) continue;
  const item = { e: d.emoji, l: d.label, g: TAB[d.group], o: d.order ?? 0 };
  const tags = (d.tags ?? []).filter((t) => t !== d.label).slice(0, MAX_TAGS);
  if (tags.length) item.t = tags.join(' ');
  const skins = (d.skins ?? [])
    .filter((s) => typeof s.tone === 'number' && s.version <= MAX_VERSION)
    .sort((a, b) => a.tone - b.tone);
  if (skins.length === 5) item.s = skins.map((s) => s.emoji);
  list.push(item);
}
list.sort((a, b) => a.o - b.o);
for (const i of list) delete i.o;

const json = {
  source: `emojibase-data ${pkg.version} (en)`,
  maxVersion: MAX_VERSION,
  tabs: ['smileys', 'animals', 'food', 'activities', 'travel', 'objects', 'symbols', 'flags'],
  emoji: list,
};
writeFileSync(out, JSON.stringify(json));
console.log(`${list.length} emoji written to ${out}`);
