// node --test test_connection.cjs — synthetic credentials, no network requests.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const publicKey = 'sb_publishable_regression-test';
const projectUrl = 'https://example.supabase.co';
const jwt = role => `header.${Buffer.from(JSON.stringify({ role })).toString('base64url')}.signature`;

function dashboard() {
  const storage = new Map();
  const elements = new Map();
  const context = vm.createContext({
    URL, atob, console,
    window: { RunesCharts: {} },
    location: { hash: '', hostname: 'localhost' },
    localStorage: { getItem: key => storage.get(key) ?? null, setItem: (key, value) => storage.set(key, value) },
    document: {
      getElementById: id => {
        if (!elements.has(id)) elements.set(id, { value: '', hidden: true, textContent: '', style: {} });
        return elements.get(id);
      },
      querySelectorAll: () => [],
    },
    fetch: async () => { throw new Error('Unexpected request'); },
  });
  const source = fs.readFileSync(process.env.DASHBOARD_APP || path.join(__dirname, 'app.js'), 'utf8');
  vm.runInContext(source.replace(/\bboot\(\);\s*$/, ''), context);
  vm.runInContext('initFilters = () => {}; render = () => {}; globalThis.dashboardState = state;', context);
  return { context, storage, elements };
}

function configure(storage, key = publicKey) {
  storage.set('runes_dash_url', projectUrl);
  storage.set('runes_dash_key', key);
}
const ok = rows => ({ ok: true, json: async () => rows });

test('publishable reads paginated data without a Bearer token', async () => {
  const { context, storage } = dashboard();
  configure(storage);
  let calls = 0;
  context.fetch = async (url, { headers }) => {
    assert.equal(url, `${projectUrl}/rest/v1/runs?select=*&order=run_id`);
    assert.equal(headers.apikey, publicKey);
    assert.equal(headers.Authorization, undefined);
    assert.equal(headers.Range, calls === 0 ? '0-999' : '1000-1999');
    return ok(calls++ === 0 ? Array.from({ length: 1000 }, (_, id) => ({ id })) : [{ id: 1000 }]);
  };
  assert.equal((await context.fetchAll('runs', 'run_id')).length, 1001);
  assert.equal(calls, 2);
});

test('legacy anon JWT retains its Bearer header', async () => {
  const { context, storage } = dashboard();
  const key = jwt('anon');
  configure(storage, key);
  context.fetch = async (_, { headers }) => {
    assert.equal(headers.Authorization, `Bearer ${key}`);
    assert.equal(headers.apikey, key);
    return ok([]);
  };
  await context.fetchAll('runs', 'run_id');
});

test('missing configuration makes no request and preserves existing data', async () => {
  const { context, elements, storage } = dashboard();
  const previous = [{ run_id: 'cached' }];
  context.dashboardState.runs = previous;
  storage.set('runes_dash_cache', 'unchanged');
  let calls = 0;
  context.fetch = async () => { calls++; return ok([]); };
  await context.refresh();
  assert.equal(calls, 0);
  assert.equal(context.dashboardState.runs, previous);
  assert.equal(storage.get('runes_dash_cache'), 'unchanged');
  assert.equal(elements.get('settings').hidden, false);
  assert.match(elements.get('status').textContent, /Preencha/);
});

test('invalid keys and URLs are rejected before any request', () => {
  const { context } = dashboard();
  for (const key of ['sb_secret_test', jwt('service_role'), jwt('authenticated'), 'bad', 'sb_publishable_']) {
    assert.throws(() => context.connectionConfig(projectUrl, key), /Use a|Use uma/);
  }
  for (const url of ['', 'invalid', 'file:///tmp', `${projectUrl}/rest/v1`, `${projectUrl}?key=test`]) {
    assert.throws(() => context.connectionConfig(url, publicKey), /Preencha|URL|Use a URL/);
  }
});

test('invalid settings do not overwrite a previously valid connection', async () => {
  const { context, storage, elements } = dashboard();
  configure(storage);
  context.fetch = async () => ({ ok: false, status: 404 });
  await context.boot();
  elements.get('cfg-key').value = 'sb_secret_test';
  elements.get('settings').hidden = false;
  elements.get('cfg-save').onclick();
  assert.equal(storage.get('runes_dash_key'), publicKey);
  assert.equal(elements.get('settings').hidden, false);
  assert.match(elements.get('status').textContent, /chave anon ou publishable/);
});

test('local configuration replaces stale settings and loads both tables', async () => {
  const { context, storage, elements } = dashboard();
  configure(storage, 'sb_secret_stale');
  const requests = [];
  context.fetch = async (url, options) => {
    requests.push(url);
    if (url === 'local-config.json') return ok({ url: projectUrl, key: publicKey });
    assert.equal(options.headers.apikey, publicKey);
    assert.equal(options.headers.Authorization, undefined);
    return ok(url.includes('/run_items?') ? [{ id: 1 }] : [{ run_id: 'real' }]);
  };
  await context.boot();
  assert.equal(requests.length, 3);
  assert.equal(context.dashboardState.runs.length, 1);
  assert.equal(context.dashboardState.items.length, 1);
  assert.equal(storage.get('runes_dash_key'), publicKey);
  assert.equal(elements.get('settings').hidden, true);
});

test('static serving still allows manual configuration', async () => {
  const { context, elements } = dashboard();
  context.fetch = async () => ({ ok: false, status: 404 });
  await context.boot();
  assert.equal(elements.get('settings').hidden, false);
  assert.equal(typeof elements.get('cfg-save').onclick, 'function');
});

test('failed refresh preserves cache and does not display an echoed key', async () => {
  const { context, storage, elements } = dashboard();
  configure(storage);
  const previous = [{ run_id: 'cached' }];
  context.dashboardState.runs = previous;
  storage.set('runes_dash_cache', 'unchanged');
  context.fetch = async () => ({ ok: false, status: 401, text: async () => `Invalid key ${publicKey}` });
  await context.refresh();
  assert.equal(context.dashboardState.runs, previous);
  assert.equal(storage.get('runes_dash_cache'), 'unchanged');
  assert.match(elements.get('status').textContent, /HTTP 401/);
  assert.equal(elements.get('status').textContent.includes(publicKey), false);
});
