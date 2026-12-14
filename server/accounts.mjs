import { ApiError, conflict, replay } from './store.mjs';

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const intents = new Set(['dialogo', 'pista', 'revision']);

function turnInput(raw) {
  const message = typeof raw?.message === 'string' ? raw.message.trim() : '';
  if (typeof raw?.conversationId !== 'string' || !uuid.test(raw.conversationId) ||
      typeof raw?.requestId !== 'string' || !uuid.test(raw.requestId) ||
      !Number.isInteger(raw.version) || raw.version < 0 || raw.version > 200 ||
      !intents.has(raw.intent) ||
      (raw.channel != null && !['voice', 'text'].includes(raw.channel)) ||
      !message || message.length > 1800) {
    throw new ApiError(400, 'Revisa el mensaje y la conversación.');
  }
  return {
    conversationId: raw.conversationId.toLowerCase(),
    requestId: raw.requestId.toLowerCase(),
    version: raw.version, caseId: raw.caseId, intent: raw.intent, channel: raw.channel, message,
  };
}

export function accountHandler({ store, sessions, cases, lastStage, answer }) {
  const busy = new Set();
  return async ({ request, readBody, json, turn }) => {
    const itemRoute = /^\/v1\/conversations\/([0-9a-f-]+)$/i.exec(request.url);
    const list = request.method === 'GET' && request.url === '/v1/conversations';
    const itemMethod = itemRoute && ['GET', 'DELETE'].includes(request.method);
    if (request.method === 'POST' && request.url === '/v1/signup') {
      return json(201, await sessions.signup(await readBody(request)));
    }
    if (request.url === '/v1/session') {
      if (request.method === 'POST') return json(200, await sessions.login(await readBody(request)));
      if (request.method === 'GET') {
        const id = await sessions.identity(request.headers.authorization);
        return json(200, { user: { id } });
      }
      if (request.method === 'DELETE') {
        await sessions.logout(request.headers.authorization);
        return json(200, { signedOut: true });
      }
    }
    if (!turn && !list && !itemMethod) return json(404, { error: 'Ruta desconocida.' });

    const owner = await sessions.identity(request.headers.authorization);
    if (list) return json(200, { conversations: await store.list(owner) });
    if (itemMethod) {
      const id = itemRoute[1];
      if (!uuid.test(id)) return json(404, { error: 'Conversación inexistente.' });
      if (request.method === 'DELETE') {
        if (!await store.remove(owner, id)) throw new ApiError(404, 'No encontramos esa conversación.');
        return json(200, { deleted: true });
      }
      const snapshot = await store.get(owner, id);
      if (!snapshot) throw new ApiError(404, 'No encontramos esa conversación.');
      return json(200, snapshot);
    }

    const input = turnInput(await readBody(request));
    const item = cases.get(input.caseId);
    if (!item) throw new ApiError(400, 'Revisa el caso elegido.');
    const id = input.conversationId;
    let current = await store.get(owner, id, 6);
    if (!current && input.version === 0) {
      await store.ensure(owner, id, item);
      current = await store.get(owner, id, 6);
    }
    if (!current) throw new ApiError(404, 'No encontramos esa conversación.');
    if (busy.has(id)) throw new ApiError(409, 'Hay un turno en curso. Reintenta en unos segundos.');
    busy.add(id);
    try {
      if (current.caseId !== item.id) throw new ApiError(409, 'El caso no corresponde a esta conversación.');
      const previous = await store.previous(owner, id, input.requestId);
      if (previous) return json(200, replay(previous, input));
      if (current.version !== input.version) throw conflict();
      if (current.version >= 200) throw new ApiError(409, 'Llegaste al límite de esta sesión. Abre una conversación nueva.');
      if (input.intent === 'revision' && !current.hasProposal) throw new ApiError(400, 'Envía primero tu propuesta.');
      const target = input.intent === 'pista' ? current.stage :
        input.intent === 'revision' ? lastStage : Math.min(current.stage + 1, lastStage);
      const history = current.turns.flatMap(t => [
        { role: 'user', content: t.message },
        { role: 'assistant', content: [t.reply.feedback, t.reply.body, t.reply.question].filter(Boolean).join('\n') },
      ]);
      const response = await answer({ ...input, stage: target, currentStage: current.stage, history });
      const advances = response.origin === 'ia' ? input.intent === 'revision' || response.advance === true
        : response.origin !== 'guia';
      const saved = await store.save(owner, input, {
        reply: response,
        stage: advances ? target : current.stage,
        hasProposal: current.hasProposal || (response.origin !== 'guia' && input.intent === 'dialogo'),
      });
      return json(200, saved);
    } finally {
      busy.delete(id);
    }
  };
}
