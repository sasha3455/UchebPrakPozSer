const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawn } = require('node:child_process');

test('roles, refresh rotation and server denial', async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'film-auth-'));
  const port = 18100 + Math.floor(Math.random() * 1000);
  const child = spawn(process.execPath, ['api/server.js', '--port', String(port), '--ttl', '5'], {
    cwd: path.join(__dirname, '..'), env: { ...process.env, API_DATA_DIR: dir },
    stdio: 'ignore',
  });
  const base = `http://localhost:${port}/api`;
  async function call(method, route, data, token) {
    const response = await fetch(base + route, {
      method,
      headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
      body: data === undefined ? undefined : JSON.stringify(data),
    });
    return { status: response.status, data: await response.json() };
  }
  try {
    for (let attempt = 0; attempt < 50; attempt++) {
      try { await call('GET', '/__health'); break; }
      catch (_) { await new Promise((resolve) => setTimeout(resolve, 50)); }
    }
    assert.equal((await call('GET', '/movies')).status, 401);
    assert.equal((await call('POST', '/auth/login', { username: 'reader', password: 'bad' })).status, 401);
    const reader = (await call('POST', '/auth/login', { username: 'reader', password: 'Reader123!' })).data;
    const librarian = (await call('POST', '/auth/login', { username: 'librarian', password: 'Librarian123!' })).data;
    const admin = (await call('POST', '/auth/login', { username: 'admin', password: 'Admin123!' })).data;
    assert.equal((await call('GET', '/movies', undefined, reader.accessToken)).status, 200);
    assert.equal((await call('POST', '/movies', {}, reader.accessToken)).status, 403);
    assert.equal((await call('GET', '/users', undefined, reader.accessToken)).status, 403);
    assert.equal((await call('GET', '/stats', undefined, librarian.accessToken)).status, 403);
    assert.equal((await call('GET', '/stats', undefined, admin.accessToken)).status, 200);
    assert.equal((await call('GET', '/users', undefined, librarian.accessToken)).status, 200);
    assert.equal((await call('POST', '/auth/register', {
      username: 'newviewer', name: 'Новый зритель', password: 'weak',
    })).status, 422);
    const registered = await call('POST', '/auth/register', {
      username: 'newviewer', name: 'Новый зритель', password: 'Strong123!',
    });
    assert.equal(registered.status, 201);
    assert.equal(registered.data.role, 'reader');
    const loan = await call('POST', '/loans', { movieId: 1, userId: 1 }, librarian.accessToken);
    assert.equal(loan.status, 201);
    assert.equal((await call('POST', '/loans', { movieId: 1, userId: 1 }, librarian.accessToken)).status, 409);
    assert.equal((await call('GET', '/loans', undefined, reader.accessToken)).data.length, 1);
    assert.equal((await call('POST', `/loans/${loan.data.id}/close`, {}, reader.accessToken)).status, 403);
    assert.equal((await call('POST', `/loans/${loan.data.id}/renew`, {}, reader.accessToken)).status, 200);
    await new Promise((resolve) => setTimeout(resolve, 5100));
    assert.equal((await call('GET', '/movies', undefined, reader.accessToken)).status, 401);
    const renewed = await call('POST', '/auth/refresh', { refreshToken: reader.refreshToken });
    assert.equal(renewed.status, 200);
    assert.equal((await call('POST', '/auth/refresh', { refreshToken: reader.refreshToken })).status, 401);
    assert.equal((await call('GET', '/movies', undefined, renewed.data.accessToken)).status, 200);
    assert.equal((await call('POST', '/auth/logout', {}, renewed.data.accessToken)).status, 200);
    assert.equal((await call('GET', '/movies', undefined, renewed.data.accessToken)).status, 401);
  } finally {
    child.kill();
    fs.rmSync(dir, { recursive: true, force: true });
  }
});
