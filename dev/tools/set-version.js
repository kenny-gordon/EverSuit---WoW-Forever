// Sets the EverSuit release version everywhere it is declared: the ## Version line of
// every tracked suite .toc (EverFishing's client-specific tocs included) and the
// version badges in the root and EverFishing READMEs. EverCore's toc is the source the tests and
// the packager read, so after this they agree on the new version.
// Usage: node dev\tools\set-version.js 0.4.0
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const root = path.resolve(__dirname, '..', '..');
const version = process.argv[2];
if (!/^\d+\.\d+\.\d+$/.test(version || '')) {
  console.error('Usage: node dev/tools/set-version.js <major.minor.patch>');
  process.exit(1);
}

const tracked = execFileSync('git', ['ls-files', '-z', '--', '*.toc'], { cwd: root, encoding: 'utf8' })
  .split('\0').filter(file => /^Ever[A-Za-z]+\/[^/]+\.toc$/.test(file));
let changed = 0;
function update(file, pattern, replacement) {
  const full = path.join(root, file);
  const text = fs.readFileSync(full, 'utf8');
  if (!pattern.test(text)) throw new Error(`${file}: nothing to update`);
  const next = text.replace(pattern, replacement);
  if (next !== text) { fs.writeFileSync(full, next); changed++; }
}

for (const file of tracked) update(file, /^## Version:[^\r\n]*/m, `## Version: ${version}`);
update('EverFishing/README.md', /badge\/version-[0-9.]+-blue/, `badge/version-${version}-blue`);
update('README.md', /^Version \*\*[0-9.]+\*\*/m, `Version **${version}**`);
console.log(`EverSuit ${version}: ${changed} file(s) updated, ${tracked.length} tocs checked.`);
