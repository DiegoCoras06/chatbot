import assert from 'node:assert/strict';
import { test } from 'node:test';
import { buildServer } from './gateway.mjs';
import { neonSessions } from './neon-auth.mjs';

test('signup opens a session scoped to the current user', async t => {
  const originalFetch = globalThis.fetch;
  const users = new Map();
  t.mock.method(globalThis, 'fetch', async (url, options) => {
    const path = new URL(url).pathname;
    const headers = new Headers(options.headers);
    const cookie = headers.get('cookie');
    if (path.endsWith('/sign-up/email')) {
      const { email, name, password } = JSON.parse(options.body);
      assert.equal(headers.get('origin'), 'http://localhost:8091');
      assert.equal(password.length >= 8, true);
      const user = { id: name, email };
      const token = name + '-session';
      if (name === 'Verification') return Response.json({ user, token: null });
      users.set(token, user);
      return Response.json({ user, token }, {
        headers: { 'Set-Cookie': '__Secure-neon-auth.session_token=' + token + '; Path=/; HttpOnly; Secure' },
      });
    }
    const token = cookie?.split('=')[1];
    if (path.endsWith('/get-session')) {
      const user = users.get(token);
      return Response.json(user ? { user, session: { id: token } } : null);
    }
    if (path.endsWith('/sign-out')) {
      users.delete(token);
      return Response.json({ success: true });
    }
    throw new Error('Unexpected SDK route: ' + path);
  });

  const server = buildServer({
    sessions: neonSessions('https://test.neonauth.example.test/project/auth', 'http://localhost:8091'),
    store: {},
    webOrigin: 'http://localhost:8091',
  });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  t.after(() => new Promise(resolve => server.close(resolve)));
  const base = 'http://127.0.0.1:' + server.address().port;
  const signup = name => originalFetch(base + '/v1/signup', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ name, email: name + '@example.test', password: 'test-password' }),
  });
  const [first, second] = await Promise.all([signup('First'), signup('Second')]);
  assert.equal(first.status, 201);
  assert.equal(second.status, 201);
  const firstToken = (await first.json()).token;
  const secondToken = (await second.json()).token;
  assert.ok(firstToken && secondToken && firstToken !== secondToken);
  const current = (token, method = 'GET') => originalFetch(base + '/v1/session', {
    method, headers: { Authorization: 'Bearer ' + token },
  });
  const [one, two] = await Promise.all([current(firstToken), current(secondToken)]);
  assert.deepEqual(await one.json(), { user: { id: 'First' } });
  assert.deepEqual(await two.json(), { user: { id: 'Second' } });
  assert.equal((await current(firstToken, 'DELETE')).status, 200);
  assert.equal((await current(firstToken)).status, 401);
  assert.equal((await current(secondToken)).status, 200);
  assert.equal((await originalFetch(base + '/v1/session')).status, 401);
  const verification = await signup('Verification');
  assert.equal(verification.status, 201);
  assert.deepEqual(await verification.json(), { verificationRequired: true });
});
