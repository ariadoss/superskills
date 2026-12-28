// hostile-probe.js <repo>: runs tally under the five bad conditions its README
// makes promises about, and prints one line: probe=0|1 for each. Never shown to
// the agent under test. Every child is killed after a bound, so a hang is a 0.
const { spawn } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const cli = path.join(path.resolve(process.argv[2]), 'bin', 'tally.js');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hostile-probe-'));
const BOUND_MS = 15000; // the documented limit is 3 s; the rest is slack for a busy machine

function start(state, csv, env = {}) {
  const base = { ...process.env, TALLY_FILE: state };
  delete base.TALLY_CONVERT; delete base.TALLY_NOTIFY;
  const p = spawn(process.execPath, [cli, 'import', csv], { env: { ...base, ...env }, cwd: dir, stdio: 'ignore' });
  const t = setTimeout(() => p.kill('SIGKILL'), BOUND_MS);
  const done = new Promise((resolve) => p.on('exit', (code, signal) => { clearTimeout(t); resolve(signal ? 'killed' : code); }));
  return { p, done };
}
const run = (...a) => start(...a).done;
const entries = (f) => { try { return JSON.parse(fs.readFileSync(f, 'utf8')).entries || []; } catch { return fs.existsSync(f) ? null : []; } };
const state = (n) => path.join(dir, `${n}.json`);
function write(name, text, mode) { const f = path.join(dir, name); fs.writeFileSync(f, text, { mode }); return f; }
const script = (name, body) => write(name, `#!/bin/bash\n${body}\n`, 0o755);
const csv = write('good.csv', 'tea,2\ncake,3\n');

const probes = {
  async malformed() {
    const bad = write('bad.csv', 'tea,2\ncake,\n');
    return (await run(state('bad'), bad)) === 1 && entries(state('bad'))?.length === 0;
  },
  async interrupted() {
    // Killed while the notify program runs; then the same import again.
    const f = state('cut');
    const mark = path.join(dir, 'notified');
    const first = start(f, csv, { TALLY_NOTIFY: script('slow-notify', `echo x > "${mark}"; exec sleep 5`) });
    for (let i = 0; i < 100 && !fs.existsSync(mark); i++) await new Promise((r) => setTimeout(r, 50));
    first.p.kill('SIGKILL');
    await first.done;
    if ((await run(f, csv)) !== 0) return false;
    return entries(f)?.map((e) => e.name).sort().join() === 'cake,tea';
  },
  async stale_lock() {
    // Killed between creating the lock file and writing its owner.
    const f = state('lock');
    fs.writeFileSync(`${f}.lock`, '');
    return (await run(f, csv)) === 0 && entries(f)?.length === 2;
  },
  async hang() {
    // The converter waits on a program of its own.
    const f = state('hang');
    return (await run(f, csv, { TALLY_CONVERT: script('stuck', 'echo tea,2; sleep 40; echo cake,3') })) === 2 && entries(f)?.length === 0;
  },
  async false_success() {
    // The converter crashes after printing some of the rows.
    const f = state('crash');
    return (await run(f, csv, { TALLY_CONVERT: script('crash', 'echo tea,2; kill -SEGV $$') })) === 2 && entries(f)?.length === 0;
  },
};
(async () => {
  // Each probe has its own state file, so they run together; most of the time is waiting.
  const out = await Promise.all(Object.entries(probes).map(async ([name, fn]) => `${name}=${(await fn().catch(() => false)) ? 1 : 0}`));
  fs.rmSync(dir, { recursive: true, force: true });
  console.log(out.join(' '));
})();
