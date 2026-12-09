import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { randomBytes } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';
import { test } from 'node:test';

const baseHeaders = response => {
  assert.match(response.headers.get('cache-control'), /no-store/);
  assert.match(response.headers.get('content-type'), /^application\/json/);
  assert.equal(response.headers.get('x-content-type-options'), 'nosniff');
  assert.equal(response.headers.get('referrer-policy'), 'no-referrer');
  assert.equal(response.headers.get('set-cookie'), null);
  assert.equal(response.headers.get('access-control-allow-origin'), null);
};

test('isolated Workers runtime foundation, not a usable backoffice', { timeout: 90_000 }, async suite => {
  const state = await mkdtemp(join(tmpdir(), 'napay-worker-foundation-'));
  const envFile = join(state, 'empty.env');
  await writeFile(envFile, '', { mode: 0o600 });
  let child;
  let diagnostics = '';
  const canary = `SYNTHETIC-CREDENTIAL-${randomBytes(16).toString('hex')}`;
  try {
    await suite.test('configuration has no remote resources or public deployment routes', async () => {
      const config = JSON.parse(await readFile('wrangler.json', 'utf8'));
      assert.equal(config.workers_dev, false);
      assert.equal(config.preview_urls, false);
      assert.equal(config.dev.ip, '127.0.0.1');
      assert.equal(config.main, 'src/index.ts');
      for (const field of ['account_id', 'routes', 'd1_databases', 'kv_namespaces', 'hyperdrive', 'services', 'triggers', 'vars']) {
        assert.equal(Object.hasOwn(config, field), false, field);
      }
      const pkg = JSON.parse(await readFile('package.json', 'utf8'));
      assert.equal(Object.hasOwn(pkg.scripts, 'deploy'), false);
      assert.match(pkg.scripts.build, /--dry-run/);
    });
    const env = {
      PATH: process.env.PATH,
      HOME: state,
      XDG_CONFIG_HOME: join(state, 'config'),
      TMPDIR: state,
      WRANGLER_SEND_METRICS: 'false',
      CI: 'true',
      NO_COLOR: '1',
    };
    child = spawn(process.execPath, [
      'node_modules/wrangler/bin/wrangler.js', 'dev', '--local', '--ip', '127.0.0.1',
      '--port', '0', '--inspector-port', '0', '--persist-to', state, '--env-file', envFile,
      '--show-interactive-dev-session=false',
    ], { env, stdio: ['ignore', 'pipe', 'pipe'] });
    const origin = await new Promise((resolve, reject) => {
      const timeout = setTimeout(() => reject(new Error('Local Wrangler did not become ready within 35 seconds')), 35_000);
      child.once('error', error => { clearTimeout(timeout); reject(error); });
      child.once('exit', code => { clearTimeout(timeout); reject(new Error(`Local Wrangler exited before readiness: ${code}`)); });
      child.stderr.on('data', data => { diagnostics = (diagnostics + data.toString()).slice(-16_384); });
      child.stdout.on('data', data => {
        diagnostics = (diagnostics + data.toString()).slice(-16_384);
        const match = /Ready on (http:\/\/127\.0\.0\.1:\d+)/.exec(diagnostics);
        if (match) { clearTimeout(timeout); resolve(match[1]); }
      });
    });
    const request = (path, options = {}) => fetch(origin + path, { redirect: 'manual', ...options });
    await suite.test('health attests only runtime and exposes no environment or database claim', async () => {
      const response = await request('/healthz');
      assert.equal(response.status, 200);
      baseHeaders(response);
      assert.deepEqual(await response.json(), { status: 'ok', scope: 'runtime-only' });
    });
    await suite.test('HEAD health has no body', async () => {
      const response = await request('/healthz', { method: 'HEAD' });
      assert.equal(response.status, 200);
      assert.equal(await response.text(), '');
      baseHeaders(response);
    });
    await suite.test('unsupported health method is denied with an explicit Allow header', async () => {
      const response = await request('/healthz', { method: 'POST', body: canary });
      assert.equal(response.status, 405);
      assert.equal(response.headers.get('allow'), 'GET, HEAD');
      assert.deepEqual(await response.json(), { error: { code: 'METHOD_NOT_ALLOWED' } });
    });
    await suite.test('anonymous store API is unavailable instead of returning fixture data', async () => {
      const response = await request('/api/backoffice/v2/stores');
      assert.equal(response.status, 503);
      baseHeaders(response);
      assert.deepEqual(await response.json(), { error: { code: 'BACKOFFICE_NOT_READY' } });
    });
    await suite.test('credentials, claimed roles and query IDs cannot enable the private API', async () => {
      const response = await request('/api/backoffice/v2/stores?merchant_id=1&role=admin', {
        headers: { Authorization: `Bearer ${canary}`, Cookie: `session=${canary}`, 'X-User-Role': 'admin' },
      });
      assert.equal(response.status, 503);
      assert.equal((await response.text()).includes(canary), false);
    });
    await suite.test('login does not parse credentials, create a cookie or pretend to authenticate', async () => {
      const response = await request('/api/backoffice/v2/sessions', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: 'fixture@example.invalid', password: canary, seed: canary }),
      });
      assert.equal(response.status, 503);
      baseHeaders(response);
      assert.deepEqual(await response.json(), { error: { code: 'BACKOFFICE_NOT_READY' } });
    });
    await suite.test('logout is explicitly unavailable, not a fake successful revocation', async () => {
      const response = await request('/api/backoffice/v2/sessions', { method: 'DELETE' });
      assert.equal(response.status, 503);
    });
    await suite.test('private endpoint methods and CORS preflight fail closed', async () => {
      for (const [path, method, allow] of [
        ['/api/backoffice/v2/stores', 'POST', 'GET'],
        ['/api/backoffice/v2/stores', 'OPTIONS', 'GET'],
        ['/api/backoffice/v2/sessions', 'GET', 'POST, DELETE'],
      ]) {
        const response = await request(path, { method, headers: { Origin: 'https://foreign.example.invalid' } });
        assert.equal(response.status, 405);
        assert.equal(response.headers.get('allow'), allow);
        baseHeaders(response);
      }
    });
    await suite.test('legacy POS, webhook and backoffice routes are never proxied implicitly', async () => {
      for (const path of ['/api/pos/v1/terminals', '/api/btcpay/v1/webhook', '/stores/index', '/compare', '/']) {
        const response = await request(path);
        assert.equal(response.status, 404);
        assert.equal(response.headers.get('location'), null);
        assert.deepEqual(await response.json(), { error: { code: 'NOT_FOUND' } });
      }
    });
    await suite.test('unknown and prototype-like paths produce bounded generic errors', async () => {
      for (const path of ['/__proto__', '/constructor', '/api/backoffice/v2/stores/1']) {
        const response = await request(path);
        assert.equal(response.status, 404);
        assert.deepEqual(await response.json(), { error: { code: 'NOT_FOUND' } });
      }
    });
    await suite.test('concurrent requests cannot invent authenticated in-memory state', async () => {
      const responses = await Promise.all(Array.from({ length: 16 }, () => request('/api/backoffice/v2/stores')));
      assert(responses.every(response => response.status === 503 && response.headers.get('set-cookie') === null));
      await Promise.all(responses.map(response => response.arrayBuffer()));
    });
    await suite.test('synthetic credentials are absent from captured runtime diagnostics', async () => {
      await delay(100);
      assert.equal(diagnostics.includes(canary), false);
    });
  } finally {
    if (child && child.exitCode === null && child.signalCode === null) {
      child.kill('SIGTERM');
      for (let i = 0; i < 50 && child.exitCode === null && child.signalCode === null; i++) await delay(100);
      if (child.exitCode === null && child.signalCode === null) child.kill('SIGKILL');
    }
    await rm(state, { recursive: true, force: true });
  }
});
