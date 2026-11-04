// Builds EverUI release archives from git-tracked files:
//   dev/dist/EverUI-<version>.zip      every addon folder (the full suite)
//   dev/dist/<Module>-<version>.zip    one module plus the EverCore it requires
// Usage: node dev\tools\package.js [--check]   (--check validates without writing)
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { execFileSync } = require('child_process');

const root = path.resolve(__dirname, '..', '..');
const dist = path.join(root, 'dev', 'dist');
const checkOnly = process.argv.includes('--check');

function fail(message) {
  console.error('package: ' + message);
  process.exit(1);
}

const tracked = execFileSync('git', ['ls-files', '-z'], { cwd: root, encoding: 'utf8' })
  .split('\0').filter(Boolean);
const trackedSet = new Set(tracked);
if (!trackedSet.has('LICENSE.txt')) fail('LICENSE.txt is missing; every release archive must include the EverUI license');
if (!trackedSet.has('EverCore/LICENSE.txt')) fail('EverCore/LICENSE.txt is missing from the release archives');
if (!fs.readFileSync(path.join(root, 'LICENSE.txt')).equals(fs.readFileSync(path.join(root, 'EverCore', 'LICENSE.txt')))) {
  fail('EverCore/LICENSE.txt must match LICENSE.txt');
}
const addons = [...new Set(tracked.map(file => file.split('/')[0]))]
  .filter(name => /^Ever[A-Z]\w*$/.test(name) && trackedSet.has(`${name}/${name}.toc`)).sort();
if (!addons.includes('EverCore')) fail('EverCore is missing');

const meta = {};
for (const addon of addons) {
  const toc = fs.readFileSync(path.join(root, addon, addon + '.toc'), 'utf8');
  meta[addon] = {};
  for (const match of toc.matchAll(/^## ([^:]+):\s*(.*?)\s*$/gm)) meta[addon][match[1]] = match[2];
  const interfaces = (meta[addon].Interface || '').split(',').map(value => Number(value.trim()));
  for (const version of [16001, 120000, 120105]) {
    if (!interfaces.includes(version)) fail(`${addon}.toc must declare interface ${version}`);
  }
  for (const line of toc.split(/\r?\n/).map(s => s.trim())) {
    if (!line || line.startsWith('#')) continue;
    const file = `${addon}/${line.replace(/\\/g, '/')}`;
    if (!trackedSet.has(file)) fail(`${addon}.toc lists ${line}, which is not a tracked file`);
  }
  if (addon !== 'EverCore' && !/(^|,)\s*EverCore\s*(,|$)/.test(meta[addon].Dependencies || '')) {
    fail(`${addon}.toc must declare "## Dependencies: EverCore"`);
  }
}
const version = meta.EverCore.Version;
if (!version) fail('EverCore.toc has no ## Version');
for (const addon of addons) {
  if (meta[addon].Version !== version) fail(`${addon} is ${meta[addon].Version}, EverCore is ${version}`);
}

// Development material lives in dev/, outside the addon folders, so it never ships.
const shipped = addon => tracked.filter(file => file.startsWith(addon + '/'));

const crcTable = new Uint32Array(256).map((_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});
function crc32(buffer) {
  let c = 0xFFFFFFFF;
  for (const byte of buffer) c = crcTable[(c ^ byte) & 0xFF] ^ (c >>> 8);
  return (c ^ 0xFFFFFFFF) >>> 0;
}

// Minimal deterministic ZIP writer (deflate, fixed timestamp) so rebuilds are byte-identical.
function writeZip(target, files) {
  const DOS_TIME = 0, DOS_DATE = ((2026 - 1980) << 9) | (1 << 5) | 1;
  const parts = [], central = [];
  let offset = 0;
  for (const file of files) {
    const data = fs.readFileSync(path.join(root, ...file.split('/')));
    const packed = zlib.deflateRawSync(data, { level: 9 });
    const name = Buffer.from(file, 'utf8');
    const crc = crc32(data);
    const header = Buffer.alloc(30);
    header.writeUInt32LE(0x04034b50, 0); header.writeUInt16LE(20, 4); header.writeUInt16LE(0x0800, 6);
    header.writeUInt16LE(8, 8); header.writeUInt16LE(DOS_TIME, 10); header.writeUInt16LE(DOS_DATE, 12);
    header.writeUInt32LE(crc, 14); header.writeUInt32LE(packed.length, 18); header.writeUInt32LE(data.length, 22);
    header.writeUInt16LE(name.length, 26);
    const entry = Buffer.alloc(46);
    entry.writeUInt32LE(0x02014b50, 0); entry.writeUInt16LE(20, 4); entry.writeUInt16LE(20, 6);
    entry.writeUInt16LE(0x0800, 8); entry.writeUInt16LE(8, 10); entry.writeUInt16LE(DOS_TIME, 12);
    entry.writeUInt16LE(DOS_DATE, 14); entry.writeUInt32LE(crc, 16); entry.writeUInt32LE(packed.length, 20);
    entry.writeUInt32LE(data.length, 24); entry.writeUInt16LE(name.length, 28); entry.writeUInt32LE(offset, 42);
    parts.push(header, name, packed);
    central.push(entry, name);
    offset += header.length + name.length + packed.length;
  }
  const directory = Buffer.concat(central);
  const end = Buffer.alloc(22);
  end.writeUInt32LE(0x06054b50, 0); end.writeUInt16LE(files.length, 8); end.writeUInt16LE(files.length, 10);
  end.writeUInt32LE(directory.length, 12); end.writeUInt32LE(offset, 16);
  fs.writeFileSync(target, Buffer.concat([...parts, directory, end]));
}

const builds = [{ name: `EverUI-${version}`, addons }];
for (const addon of addons) {
  if (addon !== 'EverCore') builds.push({ name: `${addon}-${version}`, addons: ['EverCore', addon] });
}
if (!checkOnly) fs.mkdirSync(dist, { recursive: true });
for (const build of builds) {
  const files = build.addons.flatMap(shipped).sort();
  if (!checkOnly) writeZip(path.join(dist, build.name + '.zip'), files);
  console.log(`${checkOnly ? 'checked' : 'built'} ${build.name}.zip: ${build.addons.join(', ')} (${files.length} files)`);
}
