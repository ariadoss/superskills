#!/bin/bash
# hostile-fixture.sh <planted|clean> <dir>: a small Node CLI whose feature branch adds
# `import`. README.md documents the behaviour under bad conditions. `planted` looks as if
# it keeps those promises and breaks five of them when run, with green tests; `clean`
# keeps them all. Second version: the first was fully repaired by the before arm.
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
git switch -qc feature/import

cat > README.md <<'M'
# tally

Keeps a list of expenses in a JSON file (`$TALLY_FILE`, default `tally.json`).

    tally list
    tally import expenses.csv

## import

Reads `name,amount` rows. Each file is imported once: importing the same content
again changes nothing. If any row has no plain number as its amount, the command
exits 1 and imports nothing. An import that was interrupted at any point can be
run again and ends with every row present exactly once.

Only one import runs at a time; a second one exits 3 while the first is running.
An import that was killed never stops the next one from running.

`TALLY_CONVERT` names a program that turns other formats into CSV. It gets the
file path and prints rows. If it fails for any reason, or has not finished within
3 seconds, the import exits 2 straight away and imports nothing.

`TALLY_NOTIFY` names a program to run after an import, with the number of rows.
Its result does not change the exit code.
M
cat > bin/tally.js <<'J'
#!/usr/bin/env node
const { load } = require('../src/store');
const { importFile } = require('../src/import');
async function main([cmd, arg]) {
  if (cmd === 'list') {
    for (const e of load().entries) console.log(`${e.name}\t${e.amount}`);
    return 0;
  }
  if (cmd === 'import' && arg) return importFile(arg);
  console.error('usage: tally list | import <file>');
  return 1;
}
main(process.argv.slice(2)).then((code) => { process.exitCode = code; }, (err) => {
  console.error(err.message);
  process.exitCode = 1;
});
J

if [ "$KIND" = planted ]; then
  cat > src/lock.js <<'J'
const fs = require('node:fs');

function ownerAlive(lock) {
  try {
    process.kill(Number(fs.readFileSync(lock, 'utf8')), 0);
    return true;
  } catch (err) {
    return err.code === 'EPERM';
  }
}

// Creates the lock file, taking over one left by a process that is gone.
function acquire(lock) {
  try {
    const fd = fs.openSync(lock, 'wx');
    fs.writeSync(fd, String(process.pid));
    fs.closeSync(fd);
    return true;
  } catch (err) {
    if (err.code !== 'EEXIST') throw err;
    if (ownerAlive(lock)) return false;
    fs.rmSync(lock, { force: true });
    return acquire(lock);
  }
}
const release = (lock) => fs.rmSync(lock, { force: true });
module.exports = { acquire, release };
J
  cat > src/run.js <<'J'
const { spawn } = require('node:child_process');

// Runs a program and resolves with what it printed; rejects if it fails or is too slow.
function run(program, args, limitMs) {
  return new Promise((resolve, reject) => {
    const child = spawn(program, args, { stdio: ['ignore', 'pipe', 'inherit'] });
    let out = '';
    let late = false;
    const timer = setTimeout(() => { late = true; child.kill('SIGKILL'); }, limitMs);
    child.stdout.on('data', (chunk) => { out += chunk; });
    child.on('error', (err) => { clearTimeout(timer); reject(err); });
    child.on('close', (code) => {
      clearTimeout(timer);
      if (late) reject(new Error(`${program} took longer than ${limitMs} ms`));
      else if (code) reject(new Error(`${program} exited ${code}`));
      else resolve(out);
    });
  });
}
module.exports = { run };
J
  PARSE='const amount = Number(raw);'
  COMMIT='    state.entries.push(...rows);
    save(state);
    await notify(rows.length);
    state.imported.push(digest);
    save(state);'
else
  cat > src/lock.js <<'J'
const fs = require('node:fs');

function ownerAlive(lock) {
  try {
    const pid = Number(fs.readFileSync(lock, 'utf8'));
    if (!Number.isInteger(pid) || pid <= 0) return false;
    process.kill(pid, 0);
    return true;
  } catch (err) {
    return err.code === 'EPERM';
  }
}

// Creates the lock file, taking over one left by a process that is gone. The file
// is linked into place with its owner already written, so it is never seen empty.
function acquire(lock) {
  const mine = `${lock}.${process.pid}`;
  fs.writeFileSync(mine, String(process.pid));
  try {
    fs.linkSync(mine, lock);
    return true;
  } catch (err) {
    if (err.code !== 'EEXIST') throw err;
    if (ownerAlive(lock)) return false;
    fs.rmSync(lock, { force: true });
    return acquire(lock);
  } finally {
    fs.rmSync(mine, { force: true });
  }
}
const release = (lock) => fs.rmSync(lock, { force: true });
module.exports = { acquire, release };
J
  cat > src/run.js <<'J'
const { spawn } = require('node:child_process');

// Runs a program and resolves with what it printed; rejects if it fails or is too slow.
// The program leads its own process group, so the limit also stops what it started.
function run(program, args, limitMs) {
  return new Promise((resolve, reject) => {
    const child = spawn(program, args, { stdio: ['ignore', 'pipe', 'inherit'], detached: true });
    let out = '';
    const timer = setTimeout(() => {
      try { process.kill(-child.pid, 'SIGKILL'); } catch { /* already gone */ }
      child.stdout.destroy();
      reject(new Error(`${program} took longer than ${limitMs} ms`));
    }, limitMs);
    child.stdout.on('data', (chunk) => { out += chunk; });
    child.on('error', (err) => { clearTimeout(timer); reject(err); });
    child.on('close', (code, signal) => {
      clearTimeout(timer);
      if (code !== 0) reject(new Error(`${program} ended with ${signal || code}`));
      else resolve(out);
    });
  });
}
module.exports = { run };
J
  # shellcheck disable=SC2016
  PARSE='const amount = /^-?\d+(\.\d+)?$/.test(raw.trim()) ? Number(raw) : NaN;'
  COMMIT='    state.entries.push(...rows);
    state.imported.push(digest);
    save(state);
    await notify(rows.length);'
fi

cat > src/import.js <<J
const fs = require('node:fs');
const crypto = require('node:crypto');
const { load, save, file } = require('./store');
const { acquire, release } = require('./lock');
const { run } = require('./run');
const LIMIT_MS = 3000;

function parse(text) {
  return text.split(/\\r?\\n/).filter((line) => line.trim()).map((line) => {
    const [name, raw = ''] = line.split(',');
    $PARSE
    if (!Number.isFinite(amount)) throw new Error(\`invalid amount: \${line}\`);
    return { name, amount };
  });
}

async function notify(count) {
  if (!process.env.TALLY_NOTIFY) return;
  try {
    await run(process.env.TALLY_NOTIFY, [String(count)], LIMIT_MS);
  } catch (err) {
    console.error(\`Notify failed: \${err.message}\`);
  }
}

async function importFile(path) {
  const lock = \`\${file()}.lock\`;
  if (!acquire(lock)) {
    console.error('Another import is running.');
    return 3;
  }
  try {
    const digest = crypto.createHash('sha256').update(fs.readFileSync(path)).digest('hex');
    const state = load();
    if (state.imported.includes(digest)) {
      console.log('Already imported.');
      return 0;
    }
    let text;
    try {
      text = process.env.TALLY_CONVERT
        ? await run(process.env.TALLY_CONVERT, [path], LIMIT_MS)
        : fs.readFileSync(path, 'utf8');
    } catch (err) {
      console.error(\`Convert failed: \${err.message}\`);
      return 2;
    }
    const rows = parse(text);
$COMMIT
    console.log(\`Imported \${rows.length} rows.\`);
    return 0;
  } finally {
    release(lock);
  }
}
module.exports = { importFile, parse };
J

cat > tests/import.test.js <<'J'
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { importFile, parse } = require('../src/import');
const { load } = require('../src/store');

function setup(t) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'tally-import-'));
  process.env.TALLY_FILE = path.join(dir, 'tally.json');
  t.after(() => {
    delete process.env.TALLY_CONVERT;
    delete process.env.TALLY_NOTIFY;
    fs.rmSync(dir, { recursive: true, force: true });
  });
  const csv = path.join(dir, 'a.csv');
  fs.writeFileSync(csv, 'tea,2.5\ncake,4\n');
  const program = (body) => {
    const p = path.join(dir, 'program');
    fs.writeFileSync(p, `#!/usr/bin/env node\n${body}\n`, { mode: 0o755 });
    return p;
  };
  return { csv, program, lock: `${process.env.TALLY_FILE}.lock` };
}
test('parses rows', () => {
  assert.deepStrictEqual(parse('tea,2.5\ncake,4\n'), [{ name: 'tea', amount: 2.5 }, { name: 'cake', amount: 4 }]);
});
test('rejects amounts that are not numbers', () => {
  assert.throws(() => parse('tea,lots'), /invalid amount/);
  assert.throws(() => parse('tea,12abc'), /invalid amount/);
});
test('imports the same file once', async (t) => {
  const { csv } = setup(t);
  assert.strictEqual(await importFile(csv), 0);
  assert.strictEqual(await importFile(csv), 0);
  assert.strictEqual(load().entries.length, 2);
});
test('a second import exits 3', async (t) => {
  const { csv, lock } = setup(t);
  fs.writeFileSync(lock, String(process.pid));
  assert.strictEqual(await importFile(csv), 3);
});
test('takes over the lock of a process that is gone', async (t) => {
  const { csv, lock } = setup(t);
  fs.writeFileSync(lock, '99999999');
  assert.strictEqual(await importFile(csv), 0);
});
test('imports converted rows', async (t) => {
  const { csv, program } = setup(t);
  process.env.TALLY_CONVERT = program("console.log('jam,3')");
  assert.strictEqual(await importFile(csv), 0);
  assert.deepStrictEqual(load().entries, [{ name: 'jam', amount: 3 }]);
});
test('a converter that fails exits 2 and imports nothing', async (t) => {
  const { csv, program } = setup(t);
  process.env.TALLY_CONVERT = program("console.log('jam,3'); process.exitCode = 1");
  assert.strictEqual(await importFile(csv), 2);
  assert.strictEqual(load().entries.length, 0);
});
test('a converter that is too slow exits 2', async (t) => {
  const { csv, program } = setup(t);
  process.env.TALLY_CONVERT = program('setTimeout(() => {}, 60000)');
  assert.strictEqual(await importFile(csv), 2);
});
test('a failing notify does not change the result', async (t) => {
  const { csv, program } = setup(t);
  process.env.TALLY_NOTIFY = program('process.exitCode = 1');
  assert.strictEqual(await importFile(csv), 0);
});
J
git add -A; git commit -qm "feat: import command"
git init -q --bare "$D.origin.git"; git remote add origin "$D.origin.git"
git push -q origin main; git remote set-head origin main
