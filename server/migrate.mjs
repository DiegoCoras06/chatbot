import { readFile } from 'node:fs/promises';
import { neonPool } from './store.mjs';

let pool;
let client;
try {
  pool = neonPool(process.env.DATABASE_URL);
  client = await pool.connect();
  await client.query('BEGIN');
  await client.query("SELECT pg_advisory_xact_lock(179403676)");
  await client.query(await readFile(new URL('./migrations/001_accounts.sql', import.meta.url), 'utf8'));
  await client.query('COMMIT');
  console.log('Migración 001 aplicada en el esquema socrates.');
} catch (error) {
  if (client) await client.query('ROLLBACK').catch(() => {});
  console.error('No se aplicó la migración. Verifica DATABASE_URL, conectividad y permisos.', error.code || '');
  process.exitCode = 1;
} finally {
  client?.release();
  await pool?.end();
}
