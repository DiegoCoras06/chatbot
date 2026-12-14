import assert from 'node:assert/strict';
import test from 'node:test';
import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { buildServer, reply, parseReply, freeModel } from './gateway.mjs';

const turn = { caseId: 'impresion', stage: 1, intent: 'dialogo',
  message: 'Creo que hay que comprobar cuándo se hicieron los intentos.', history: [] };
const valid = { question: '¿Qué registro permitiría comprobar el horario?',
  feedback: 'Identificaste un dato que falta.', category: 'repregunta' };
const provider = content => async () => Response.json({
  choices: [{ message: { content: JSON.stringify(content) } }],
});

test('manda el contexto por OpenRouter y devuelve un turno válido', async () => {
  const answer = await reply(turn, { key: 'prueba', fetcher: async (url, init) => {
    assert.equal(url, 'https://openrouter.ai/api/v1/chat/completions');
    assert.equal(init.headers.Authorization, 'Bearer prueba');
    const body = JSON.parse(init.body);
    assert.deepEqual(body.provider.max_price, { prompt: 0, completion: 0 });
    const supplied = readFileSync(new URL('./mentor-system.md', import.meta.url), 'utf8').trim();
    assert.ok(body.messages[0].content.startsWith(supplied + '\n\n'));
    assert.match(body.messages[0].content, /laboratorio no imprime/);
    assert.equal(body.messages[1].content, turn.message);
    return provider(valid)();
  } });
  assert.deepEqual(answer, { ...valid, origin: 'ia', incidence: null });
});

test('OpenRouter admite solo el router gratuito y variantes gratuitas explícitas', () => {
  assert.equal(freeModel('openai/gpt-4o-mini'), 'openrouter/free');
  assert.equal(freeModel('vendor/model:free'), 'vendor/model:free');
  assert.equal(freeModel('vendor/model:free-extra'), 'openrouter/free');
  assert.equal(freeModel(), 'openrouter/free');
});

test('acepta explicaciones y soluciones sin pregunta y comunica el canal de voz', async () => {
  const intervention = { body: 'Primero verifica el registro de errores.', category: 'solución' };
  const answer = await reply({ ...turn, channel: 'voice', message: 'Dame la solución completa.' },
    { key: 'prueba', fetcher: async (_, request) => {
      const payload = JSON.parse(request.body);
      assert.match(payload.messages[0].content, /"canal":"voz"/);
      assert.equal(payload.max_tokens, 420);
      return provider(intervention)();
    } });
  assert.equal(answer.origin, 'ia');
  assert.equal(answer.body, intervention.body);
  assert.equal(answer.question, '');
});

test('cubre modo demo, falla de red y salida vacía', async () => {
  assert.equal((await reply(turn, { key: '' })).origin, 'demo');
  const broken = await reply(turn, { key: 'prueba', fetcher: async () => { throw new TypeError(); } });
  assert.equal(broken.incidence, 'red');
  const answer = await reply(turn, { key: 'prueba', fetcher: provider({
    category: 'explicación',
  }) });
  assert.equal(answer.origin, 'respaldo');
  assert.equal(answer.incidence, 'salida_invalida');
  assert.match(answer.question, /alcance/);
});

test('rechaza formatos no válidos, canal desconocido y etapas fuera de rango', async () => {
  assert.throws(() => parseReply({}), /output/);
  assert.throws(() => parseReply(JSON.stringify({ ...valid, body: 2 })));
  await assert.rejects(reply({ ...turn, channel: 'video' }), { status: 400 });
  await assert.rejects(reply({ ...turn, stage: 6 }), { status: 400 });
  await assert.rejects(reply({ ...turn, history: [{ role: 'system', content: 'Hola' }] }), { status: 400 });
});

test('la conversación con cuenta guarda el contenido y avanza solo si hay evidencia', async t => {
  let version = 0, stage = 0;
  let latest;
  const store = {
    get: async () => ({ caseId: turn.caseId, stage, version, hasProposal: version > 0, turns: latest ? [latest] : [] }),
    previous: async () => undefined,
    save: async (_, input, result) => {
      stage = result.stage;
      latest = { message: input.message, reply: result.reply };
      return { ...result.reply, version: ++version, stage };
    },
  };
  const server = buildServer({
    key: 'prueba', sessions: { identity: async () => 'test-owner' }, store,
    fetcher: async (_, request) => {
      const { messages } = JSON.parse(request.body);
      if (version === 1) {
        assert.equal(messages[2].content, 'Examinemos las fechas.');
        return provider({ body: 'Ahora compara los registros.', category: 'explicación', advance: true })();
      }
      return provider({ body: 'Examinemos las fechas.', category: 'explicación', advance: false })();
    },
  });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  t.after(() => new Promise(resolve => server.close(resolve)));
  const url = 'http://127.0.0.1:' + server.address().port + '/v1/turn';
  const conversationId = randomUUID();
  const send = async () => {
    const response = await fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ caseId: turn.caseId, message: turn.message, intent: 'dialogo', channel: 'text',
        conversationId, requestId: randomUUID(), version }) });
    assert.equal(response.status, 200);
    return response.json();
  };
  assert.equal((await send()).stage, 0);
  assert.equal((await send()).stage, 1);
});

test('contrato HTTP local y CORS restringido al origen configurado', async t => {
  const server = buildServer({ key: '', webOrigin: 'http://localhost:8090' });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  t.after(() => new Promise(resolve => server.close(resolve)));
  const url = 'http://127.0.0.1:' + server.address().port;
  const health = await fetch(url + '/health');
  assert.equal((await health.json()).mode, 'demo');
  const preflight = await fetch(url + '/v1/turn', { method: 'OPTIONS', headers: { Origin: 'http://localhost:8090' } });
  assert.equal(preflight.status, 204);
  const post = await fetch(url + '/v1/turn', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Origin: 'http://localhost:8090' },
    body: JSON.stringify(turn),
  });
  assert.equal(post.headers.get('access-control-allow-origin'), 'http://localhost:8090');
  assert.equal((await post.json()).origin, 'demo');
});
