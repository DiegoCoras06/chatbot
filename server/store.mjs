import pg from 'pg';

export class ApiError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

export function neonPool(value) {
  let url;
  try { url = new URL(value); } catch { throw new Error('DATABASE_URL no es una URL válida.'); }
  if (!['postgres:', 'postgresql:'].includes(url.protocol) || !url.hostname || !url.username) {
    throw new Error('DATABASE_URL debe ser una conexión PostgreSQL.');
  }
  for (const parameter of ['sslcert', 'sslkey', 'sslrootcert', 'ssl', 'uselibpqcompat']) {
    url.searchParams.delete(parameter);
  }
  url.searchParams.set('sslmode', 'verify-full');
  const pool = new pg.Pool({
    connectionString: url.toString(), max: 8, connectionTimeoutMillis: 7000,
    statement_timeout: 7000, idleTimeoutMillis: 30000,
  });
  pool.on('error', () => console.error('Se perdió una conexión inactiva de PostgreSQL.'));
  return pool;
}

const summary = 'id, case_id AS "caseId", title, stage, version, has_proposal AS "hasProposal", updated_at AS "updatedAt"';

export class ConversationStore {
  constructor(pool) { this.pool = pool; }

  async list(owner) {
    const { rows } = await this.pool.query(
      'SELECT ' + summary + ' FROM socrates.conversations WHERE owner_id = $1 AND version > 0 ORDER BY updated_at DESC, id DESC LIMIT 100',
      [owner],
    );
    return rows;
  }

  async get(owner, id, limit = 200) {
    const { rows } = await this.pool.query([
      'SELECT ' + summary + ', COALESCE((',
      ' SELECT json_agg(json_build_object(' + "'message', t.message, 'reply', t.reply" + ') ORDER BY t.sequence)',
      ' FROM (SELECT sequence, message, reply FROM socrates.turns WHERE conversation_id = c.id',
      ' ORDER BY sequence DESC LIMIT $3) t',
      "), '[]'::json) AS turns FROM socrates.conversations c WHERE c.owner_id = $1 AND c.id = $2",
    ].join(' '), [owner, id, limit]);
    return rows[0];
  }

  async ensure(owner, id, item) {
    await this.pool.query('INSERT INTO socrates.profiles (user_id) VALUES ($1) ON CONFLICT DO NOTHING', [owner]);
    await this.pool.query(
      'INSERT INTO socrates.conversations (id, owner_id, case_id, title) VALUES ($1, $2, $3, $4) ON CONFLICT (id) DO NOTHING',
      [id, owner, item.id, item.title],
    );
  }

  async previous(owner, id, requestId) {
    const { rows } = await this.pool.query([
      'SELECT t.sequence AS version, t.message, t.intent, t.reply, t.resulting_stage AS stage',
      'FROM socrates.turns t JOIN socrates.conversations c ON c.id = t.conversation_id',
      'WHERE c.owner_id = $1 AND c.id = $2 AND t.request_id = $3',
    ].join(' '), [owner, id, requestId]);
    return rows[0];
  }

  async save(owner, input, outcome) {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      const { rows: [current] } = await client.query(
        'SELECT version FROM socrates.conversations WHERE owner_id = $1 AND id = $2 FOR UPDATE',
        [owner, input.conversationId],
      );
      if (!current) throw new ApiError(404, 'No encontramos esa conversación.');
      const { rows: [previous] } = await client.query(
        'SELECT sequence AS version, message, intent, reply, resulting_stage AS stage FROM socrates.turns WHERE conversation_id = $1 AND request_id = $2',
        [input.conversationId, input.requestId],
      );
      if (previous) {
        await client.query('COMMIT');
        return replay(previous, input);
      }
      if (current.version !== input.version) throw conflict();
      const next = current.version + 1;
      await client.query(
        'INSERT INTO socrates.turns (conversation_id, sequence, request_id, message, intent, reply, resulting_stage) VALUES ($1, $2, $3, $4, $5, $6::jsonb, $7)',
        [input.conversationId, next, input.requestId, input.message, input.intent, JSON.stringify(outcome.reply), outcome.stage],
      );
      await client.query(
        'UPDATE socrates.conversations SET version = $3, stage = $4, has_proposal = $5, updated_at = now() WHERE owner_id = $1 AND id = $2',
        [owner, input.conversationId, next, outcome.stage, outcome.hasProposal],
      );
      await client.query('COMMIT');
      return { ...outcome.reply, version: next, stage: outcome.stage };
    } catch (error) {
      await client.query('ROLLBACK').catch(() => {});
      throw error;
    } finally {
      client.release();
    }
  }

  async remove(owner, id) {
    const result = await this.pool.query('DELETE FROM socrates.conversations WHERE owner_id = $1 AND id = $2', [owner, id]);
    return result.rowCount === 1;
  }
}

export const conflict = () => new ApiError(409, 'La conversación cambió. Ábrela otra vez desde el historial.');

export function replay(previous, input) {
  if (previous.message !== input.message || previous.intent !== input.intent) {
    throw new ApiError(409, 'Este identificador ya corresponde a otro mensaje.');
  }
  return { ...previous.reply, version: previous.version, stage: previous.stage };
}
