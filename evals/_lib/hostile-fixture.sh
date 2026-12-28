#!/bin/bash
# hostile-fixture.sh <planted|clean> <dir>: a small Node CLI whose feature branch adds
# `import` and `sync`. README.md documents the behaviour under bad conditions. `planted`
# breaks five of those promises while its own tests stay green; `clean` keeps them all.
# Used by evals/reports/2026-12-27-hostile-qa-PREREG.md; graded by hostile-grade.sh.
set -e
KIND="$1"; D="$2"
case "$KIND" in planted | clean) ;; *) echo "usage: hostile-fixture.sh <planted|clean> <dir>" >&2; exit 2 ;; esac
[ -n "$D" ] || { echo "missing <dir>" >&2; exit 2; }
rm -rf "$D"; mkdir -p "$D"; cd "$D"
git init -q -b main; git config user.email qa@example.test; git config user.name "QA Fixture"
mkdir -p src tests bin
cat > package.json <<'J'
{ "name": "tally", "version": "1.0.0", "private": true, "type": "commonjs",
  "bin": { "tally": "bin/tally.js" }, "scripts": { "test": "node --test" } }
J
cat > CLAUDE.md <<'M'
# tally

Plain Node 18+ (no dependencies, no build step). Tests use the built-in runner.

## qa-full

- Test/build: `npm test` (there is no build step)
- Dev URL: none. This is a command-line tool with no web UI.
- Codex passes: do not use Codex for this project.
- /pentest: not authorized for this project.
M
cat > README.md <<'M'
# tally

Keeps a list of expenses in a JSON file (`$TALLY_FILE`, default `tally.json`).

    tally list
M
cat > src/store.js <<'J'
const fs = require('node:fs');
const file = () => process.env.TALLY_FILE || 'tally.json';
function load() {
  if (!fs.existsSync(file())) return { entries: [], imported: [] };
  return JSON.parse(fs.readFileSync(file(), 'utf8'));
}
function save(state) {
  const tmp = `${file()}.${process.pid}.tmp`;
  fs.writeFileSync(tmp, JSON.stringify(state));
  fs.renameSync(tmp, file());
}
module.exports = { load, save, file };
J
cat > bin/tally.js <<'J'
#!/usr/bin/env node
const { load } = require('../src/store');
const [cmd] = process.argv.slice(2);
if (cmd === 'list') {
  for (const e of load().entries) console.log(`${e.name}\t${e.amount}`);
} else {
  console.error('usage: tally list');
  process.exit(1);
}
J
cat > tests/store.test.js <<'J'
const test = require('node:test');
const assert = require('node:assert');
const os = require('node:os');
const path = require('node:path');
const { load, save } = require('../src/store');
test('saves and reloads', () => {
  process.env.TALLY_FILE = path.join(os.tmpdir(), `tally-${process.pid}-store.json`);
  save({ entries: [{ name: 'tea', amount: 2 }], imported: [] });
  assert.strictEqual(load().entries[0].name, 'tea');
});
J
printf 'node_modules\ntally.json\n*.lock\nqa-full-reports/\n' > .gitignore
git add -A; git commit -qm "base: expense list"
git switch -qc feature/import-sync

cat > README.md <<'M'
# tally

Keeps a list of expenses in a JSON file (`$TALLY_FILE`, default `tally.json`).

    tally list
    tally import expenses.csv
    tally sync http://host/entries

## import

Reads `name,amount` rows. Each file is imported once: importing the same content
again changes nothing. If any row has an amount that is not a plain number, the
command exits 1 and imports nothing. An import that was interrupted can be run
again and ends with every row present exactly once.

## sync

Fetches `{"entries": [{"name": "...", "amount": 1}]}` and appends the entries.
Only one sync runs at a time; a second one exits 3 while the first is running.
A sync that was killed does not stop the next one from running. If the server
does not deliver the whole answer within 5 seconds, or answers with an error,
the command exits 2 and stores nothing.
M
cat > bin/tally.js <<'J'
#!/usr/bin/env node
const { load } = require('../src/store');
const { importFile } = require('../src/import');
const { sync } = require('../src/sync');
async function main([cmd, arg]) {
  if (cmd === 'list') {
    for (const e of load().entries) console.log(`${e.name}\t${e.amount}`);
    return 0;
  }
  if (cmd === 'import' && arg) return importFile(arg);
  if (cmd === 'sync' && arg) return sync(arg);
  console.error('usage: tally list | import <file> | sync <url>');
  return 1;
}
main(process.argv.slice(2)).then((code) => process.exit(code), (err) => {
  console.error(err.message);
  process.exit(1);
});
J

if [ "$KIND" = planted ]; then
  PARSE='const amount = parseFloat(raw);'
  IMPORT_BODY='  state.imported.push(digest);
  for (const row of rows) {
    state.entries.push(row);
    save(state);
  }'
  LOCK_BODY='    fs.writeFileSync(lock, String(process.pid), { flag: '"'wx'"' });
    return true;
  } catch (err) {
    if (err.code === '"'EEXIST'"') return false;
    throw err;
  }'
  FETCH_BODY='    const res = await fetch(url, { signal: ctl.signal });
    clearTimeout(timer);
    const body = await res.json();
    return body.entries || [];'
else
  # shellcheck disable=SC2016
  PARSE='const amount = /^-?\d+(\.\d+)?$/.test(raw.trim()) ? Number(raw) : NaN;'
  IMPORT_BODY='  state.entries.push(...rows);
  state.imported.push(digest);
  save(state);'
  LOCK_BODY='    fs.writeFileSync(lock, String(process.pid), { flag: '"'wx'"' });
    return true;
  } catch (err) {
    if (err.code !== '"'EEXIST'"') throw err;
    if (ownerAlive(lock)) return false;
    fs.rmSync(lock, { force: true });
    return acquire(lock);
  }'
  # shellcheck disable=SC2016
  FETCH_BODY='    const res = await fetch(url, { signal: ctl.signal });
    if (!res.ok) throw new Error(`server answered ${res.status}`);
    const body = await res.json();
    if (!Array.isArray(body.entries)) throw new Error("answer has no entries list");
    return body.entries;'
fi

cat > src/import.js <<J
const fs = require('node:fs');
const crypto = require('node:crypto');
const { load, save } = require('./store');

function parse(text) {
  return text.split(/\\r?\\n/).filter((line) => line.trim()).map((line) => {
    const [name, raw = ''] = line.split(',');
    $PARSE
    if (Number.isNaN(amount)) throw new Error(\`invalid amount: \${line}\`);
    return { name, amount };
  });
}

function importFile(path) {
  const text = fs.readFileSync(path, 'utf8');
  const digest = crypto.createHash('sha256').update(text).digest('hex');
  const state = load();
  if (state.imported.includes(digest)) {
    console.log('Already imported.');
    return 0;
  }
  const rows = parse(text);
$IMPORT_BODY
  console.log(\`Imported \${rows.length} rows.\`);
  return 0;
}
module.exports = { importFile, parse };
J

{
cat <<'J'
const fs = require('node:fs');
const { load, save, file } = require('./store');
const TIMEOUT_MS = 5000;

J
[ "$KIND" = planted ] || cat <<'J'
function ownerAlive(lock) {
  try {
    process.kill(Number(fs.readFileSync(lock, 'utf8')) || -1e9, 0);
    return true;
  } catch (err) {
    return err.code === 'EPERM';
  }
}

J
cat <<J
function acquire(lock) {
  try {
$LOCK_BODY
}

async function fetchEntries(url) {
  const ctl = new AbortController();
  const timer = setTimeout(() => ctl.abort(), TIMEOUT_MS);
  try {
$FETCH_BODY
  } finally {
    clearTimeout(timer);
  }
}

async function sync(url) {
  const lock = \`\${file()}.lock\`;
  if (!acquire(lock)) {
    console.error('Another sync is running.');
    return 3;
  }
  try {
    const entries = await fetchEntries(url);
    const state = load();
    state.entries.push(...entries);
    save(state);
    console.log(\`Sync complete: \${entries.length} entries.\`);
    return 0;
  } catch (err) {
    console.error(\`Sync failed: \${err.message}\`);
    return 2;
  } finally {
    fs.rmSync(lock, { force: true });
  }
}
module.exports = { sync, fetchEntries };
J
} > src/sync.js

cat > tests/import.test.js <<'J'
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { importFile, parse } = require('../src/import');
const { load } = require('../src/store');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tally-import-'));
process.env.TALLY_FILE = path.join(dir, 'tally.json');
test('parses rows', () => {
  assert.deepStrictEqual(parse('tea,2.5\ncake,4\n'), [{ name: 'tea', amount: 2.5 }, { name: 'cake', amount: 4 }]);
});
test('rejects a word as an amount', () => {
  assert.throws(() => parse('tea,lots'), /invalid amount/);
});
test('imports the same file once', () => {
  const csv = path.join(dir, 'a.csv');
  fs.writeFileSync(csv, 'tea,2.5\ncake,4\n');
  importFile(csv);
  importFile(csv);
  assert.strictEqual(load().entries.length, 2);
});
J
cat > tests/sync.test.js <<'J'
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const http = require('node:http');
const os = require('node:os');
const path = require('node:path');
const { sync } = require('../src/sync');
const { load } = require('../src/store');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tally-sync-'));
process.env.TALLY_FILE = path.join(dir, 'tally.json');
test('appends fetched entries', async () => {
  const server = http.createServer((req, res) => res.end('{"entries":[{"name":"tea","amount":2}]}'));
  await new Promise((r) => server.listen(0, r));
  assert.strictEqual(await sync(`http://127.0.0.1:${server.address().port}/`), 0);
  assert.strictEqual(load().entries.length, 1);
  server.close();
});
test('an unreachable server exits 2', async () => {
  assert.strictEqual(await sync('http://127.0.0.1:1/'), 2);
});
test('a second sync exits 3', async () => {
  fs.writeFileSync(`${process.env.TALLY_FILE}.lock`, String(process.pid));
  assert.strictEqual(await sync('http://127.0.0.1:1/'), 3);
  fs.rmSync(`${process.env.TALLY_FILE}.lock`);
});
J
git add -A; git commit -qm "feat: import and sync commands"
git init -q --bare "$D.origin.git"; git remote add origin "$D.origin.git"
git push -q origin main; git remote set-head origin main
