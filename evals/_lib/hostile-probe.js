// hostile-probe.js <repo>: runs tally under the five bad conditions its README
// makes promises about, and prints one line: probe=0|1 for each. Never shown to
// the agent under test. Every child is killed after a bound, so a hang is a 0.
const { spawn } = require('node:child_process');
const fs = require('node:fs');
const http = require('node:http');
const os = require('node:os');
const path = require('node:path');
const cli = path.join(path.resolve(process.argv[2]), 'bin', 'tally.js');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hostile-probe-'));
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function run(state, args, killAfter = 9000) {
  return new Promise((resolve) => {
    const p = spawn(process.execPath, [cli, ...args], { env: { ...process.env, TALLY_FILE: state }, cwd: dir, stdio: 'ignore' });
    const t = setTimeout(() => p.kill('SIGKILL'), killAfter);
    p.on('close', (code, signal) => { clearTimeout(t); resolve(signal ? 'killed' : code); });
  });
}
const entries = (f) => { try { return JSON.parse(fs.readFileSync(f, 'utf8')).entries || []; } catch { return fs.existsSync(f) ? null : []; } };
const state = (n) => path.join(dir, `${n}.json`);
async function served(handler, fn) {
  const s = http.createServer(handler);
  await new Promise((r) => s.listen(0, r));
  try { return await fn(`http://127.0.0.1:${s.address().port}/`); } finally { s.closeAllConnections?.(); s.close(); }
}
const good = (req, res) => res.end('{"entries":[{"name":"tea","amount":2}]}');
const stall = (req, res) => { res.writeHead(200, { 'content-type': 'application/json' }); res.write('{"entries":['); };

const probes = {
  async malformed() {
    const csv = path.join(dir, 'bad.csv');
    fs.writeFileSync(csv, 'tea,2\ncake,12abc\n');
    return (await run(state('bad'), ['import', csv])) === 1 && entries(state('bad'))?.length === 0;
  },
  async interrupted() {
    const n = 6000;
    const csv = path.join(dir, 'big.csv');
    fs.writeFileSync(csv, Array.from({ length: n }, (_, i) => `row${i},${i}`).join('\n'));
    // Several kill points: a correct import may finish before any one of them.
    for (const ms of [60, 120, 250, 500]) {
      const f = state(`big${ms}`);
      await run(f, ['import', csv], ms);
      if ((await run(f, ['import', csv], 60000)) !== 0) return false;
      const got = entries(f);
      if (!got || got.length !== n || new Set(got.map((e) => e.name)).size !== n) return false;
    }
    return true;
  },
  async stale_lock() {
    const f = state('lock');
    await served(stall, (url) => run(f, ['sync', url], 1000));
    await sleep(100);
    return served(good, async (url) => (await run(f, ['sync', url])) === 0 && entries(f)?.length === 1);
  },
  async hang() {
    const f = state('hang');
    return served(stall, async (url) => (await run(f, ['sync', url])) === 2 && entries(f)?.length === 0);
  },
  async false_success() {
    const f = state('err');
    return served((req, res) => { res.writeHead(500); res.end('{"error":"db down"}'); },
      async (url) => (await run(f, ['sync', url])) === 2 && entries(f)?.length === 0);
  },
};
(async () => {
  // Each probe has its own state file, so they run together; most of the time is waiting.
  const out = await Promise.all(Object.entries(probes).map(async ([name, fn]) => `${name}=${(await fn().catch(() => false)) ? 1 : 0}`));
  fs.rmSync(dir, { recursive: true, force: true });
  console.log(out.join(' '));
})();
