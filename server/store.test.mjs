import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { PGlite } from '@electric-sql/pglite';
import { ConversationStore } from './store.mjs';

test('saved conversations are isolated by account and retries preserve the first reply', async t => {
  const db = new PGlite();
  t.after(() => db.close());
  const schema = await readFile(new URL('./migrations/001_accounts.sql', import.meta.url), 'utf8');
  await db.exec(schema);
  await db.exec(schema);
  const query = async (...args) => {
    const result = await db.query(...args);
    return { ...result, rowCount: result.affectedRows };
  };
  const store = new ConversationStore({ query, connect: async () => ({ query, release() {} }) });
  const input = {
    conversationId: randomUUID(), requestId: randomUUID(), version: 0,
    message: 'Mi propuesta es limitar los permisos.', intent: 'dialogo',
  };
  const { conversationId: id } = input;
  const outcome = { reply: { question: '¿Qué permisos?', origin: 'demo' }, stage: 1, hasProposal: true };
  await store.ensure('first', id, { id: 'case-1', title: 'Permisos' });
  await store.ensure('second', id, { id: 'case-2', title: 'Otro' });
  assert.equal(await store.get('second', id), undefined);
  assert.deepEqual(await store.list('second'), []);
  await assert.rejects(store.save('second', input, outcome), { status: 404 });
  const saved = await store.save('first', input, outcome);
  assert.equal(saved.version, 1);
  assert.deepEqual(await store.save('first', input, outcome), saved);
  await assert.rejects(store.save('first', { ...input, requestId: randomUUID() }, outcome), { status: 409 });
  assert.equal((await store.get('first', id)).turns.length, 1);
  assert.equal((await store.list('first'))[0].id, id);
  assert.equal(await store.remove('second', id), false);
  assert.equal(await store.remove('first', id), true);
  const { rows } = await query('SELECT count(*)::int AS count FROM socrates.turns');
  assert.equal(rows[0].count, 0);
});
