import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';
import { test } from 'node:test';

test('synthetic Yii bcrypt compatibility on real workerd, not a login', { timeout: 120_000 }, async suite => {
  const fixture = JSON.parse(await readFile('/fixtures/fixture.json', 'utf8'));
  assert.equal(fixture.cost, 13);
  assert(fixture.cases.length >= 30);
  const state = await mkdtemp(join(tmpdir(), 'napay-bcrypt-spike-'));
  let child;
  let diagnostics = '';
  const times = [];
  try {
    const config = join(state, 'wrangler.json');
    const envFile = join(state, 'empty.env');
    await writeFile(envFile, '', { mode: 0o600 });
    await writeFile(config, JSON.stringify({
      name: 'napay-password-test-only', main: resolve('test/password-compat/worker.ts'),
      compatibility_date: '2026-12-03', workers_dev: false, preview_urls: false,
      observability: { enabled: false },
    }), { mode: 0o600 });
    child = spawn(process.execPath, [
      'node_modules/wrangler/bin/wrangler.js', 'dev', '--config', config,
      '--local', '--ip', '127.0.0.1', '--port', '0', '--inspector-port', '0',
      '--persist-to', state, '--env-file', envFile, '--show-interactive-dev-session=false',
    ], { env: {
      PATH: process.env.PATH, HOME: state, XDG_CONFIG_HOME: join(state, 'config'), TMPDIR: state,
      WRANGLER_SEND_METRICS: 'false', CI: 'true', NO_COLOR: '1',
    }, stdio: ['ignore', 'pipe', 'pipe'] });
    const origin = await new Promise((resolveReady, reject) => {
      const timeout = setTimeout(() => reject(new Error('Password test runtime did not become ready')), 35_000);
      child.once('error', error => { clearTimeout(timeout); reject(error); });
      child.once('exit', () => { clearTimeout(timeout); reject(new Error('Password test runtime exited before readiness')); });
      const collect = data => {
        diagnostics = (diagnostics + data.toString()).slice(-65_536);
        const match = /Ready on (http:\/\/127\.0\.0\.1:\d+)/.exec(diagnostics);
        if (match) { clearTimeout(timeout); resolveReady(match[1]); }
      };
      child.stdout.on('data', collect);
      child.stderr.on('data', collect);
    });
    const send = body => fetch(origin + '/compare', {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body,
      redirect: 'manual', signal: AbortSignal.timeout(15_000),
    });
    for (const row of fixture.cases) {
      await suite.test(row.id, async () => {
        const start = performance.now();
        const response = await send(JSON.stringify({ password: row.password, hash: row.hash }));
        const result = await response.json();
        if (row.worker === 'match' || row.worker === 'mismatch') {
          times.push(performance.now() - start);
          assert.equal(row.worker, row.php, 'Fixture expectation must match Yii independently');
        }
        assert.equal(response.status, 200);
        assert.equal(response.headers.get('cache-control'), 'no-store');
        assert.equal(response.headers.get('set-cookie'), null);
        // Compare only bounded outcome strings: no fixture secret in assertion output.
        assert.equal(result.result, row.worker);
        assert.deepEqual(Object.keys(result), ['result']);
      });
    }
    await suite.test('PHP verifies actual 2x variants while this spike refuses them', () => {
      const variants = fixture.cases.filter(row => row.id.startsWith('2x-') && row.id.endsWith('-correct'));
      assert.equal(variants.length, 2);
      assert(variants.every(row => row.php === 'match' && row.worker === 'unsupported'));
    });
    await suite.test('Yii rejects 2b even when PHP crypt can generate it', () => {
      assert(fixture.cases.filter(row => row.id.startsWith('2b-')).every(row => row.php === 'rejected'));
    });
    await suite.test('malformed JSON, oversized bodies and unrelated routes cannot invoke comparison', async () => {
      assert.equal((await send('{')).status, 400);
      assert.equal((await send('x'.repeat(4097))).status, 413);
      assert.equal((await fetch(origin + '/compare')).status, 404);
      assert.equal((await fetch(origin + '/api/backoffice/v2/sessions', { method: 'POST' })).status, 404);
    });
    await suite.test('diagnostics contain no synthetic password or full hash', async () => {
      await delay(100);
      for (const row of fixture.cases) {
        if (typeof row.password === 'string' && row.password.length >= 16) assert.equal(diagnostics.includes(row.password), false);
        if (row.hash.length === 60) assert.equal(diagnostics.includes(row.hash), false);
      }
    });
    times.sort((a, b) => a - b);
    suite.diagnostic(JSON.stringify({
      php: fixture.php_version, yii: fixture.yii_version, bcrypt_cost: fixture.cost,
      comparisons: times.length, local_http_ms: {
        min: Math.round(times[0]), median: Math.round(times[Math.floor(times.length / 2)]), max: Math.round(times.at(-1)),
      }, measurement: 'Local HTTP wall time, NOT Cloudflare CPU or production capacity',
    }));
  } finally {
    if (child && child.exitCode === null && child.signalCode === null) {
      child.kill('SIGTERM');
      for (let i = 0; i < 50 && child.exitCode === null && child.signalCode === null; i++) await delay(100);
      if (child.exitCode === null && child.signalCode === null) child.kill('SIGKILL');
    }
    await rm(state, { recursive: true, force: true });
  }
});
