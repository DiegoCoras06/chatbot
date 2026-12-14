import { randomBytes } from 'node:crypto';
import { createAuthServer, NEON_AUTH_SESSION_COOKIE_NAME } from '@neon/auth/server';
import { ApiError } from './store.mjs';

const lifetime = 8 * 60 * 60 * 1000;
const bearer = /^Bearer ([A-Za-z0-9_-]{43})$/i;
const expired = () => new ApiError(401, 'Tu sesión venció. Inicia sesión otra vez.');

function credentials(input, signup) {
  const email = typeof input?.email === 'string' ? input.email.trim().toLowerCase() : '';
  const password = input?.password;
  const name = typeof input?.name === 'string' ? input.name.trim() : '';
  if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
      typeof password !== 'string' || password.length < (signup ? 8 : 1) || password.length > 128 ||
      (signup && (!name || name.length > 80))) {
    throw new ApiError(400, signup ? 'Revisa el nombre, el correo y la contraseña (mínimo 8 caracteres).' : 'Revisa el correo y la contraseña.');
  }
  return { name, email, password };
}

function authError(error, signup) {
  if (error.status === 429) return new ApiError(429, 'Demasiados intentos. Vuelve a probar en un momento.');
  if (error.code === 'EMAIL_NOT_VERIFIED') return new ApiError(403, 'Confirma tu correo antes de ingresar.');
  if (error.code === 'INVALID_ORIGIN') return new ApiError(503, 'Autoriza el origen de la app en Neon Auth.');
  if ([400, 401, 403, 409, 422].includes(error.status)) {
    return signup ? new ApiError(400, 'No pudimos crear la cuenta. Revisa los datos o inicia sesión si ya tienes una.')
      : new ApiError(401, 'No pudimos iniciar sesión. Revisa tus datos.');
  }
  return new ApiError(503, 'Neon Auth no responde. Reintenta en unos segundos.');
}

export function neonSessions(authUrl, origin) {
  const base = new URL(authUrl);
  const caller = new URL(origin);
  if (base.protocol !== 'https:' || base.username || base.password || base.search || base.hash ||
      caller.origin !== origin || !['https:', 'http:'].includes(caller.protocol)) {
    throw new Error('Configura la URL HTTPS de Neon Auth y el origen exacto de Flutter.');
  }
  const sessions = new Map();
  const cookieSecret = randomBytes(32).toString('base64url');

  function requestAuth(initialCookie = '') {
    let cookie = initialCookie;
    const sdk = createAuthServer({
      baseUrl: base.href,
      cookieSecret,
      log: { debug() {}, info() {}, warn() {}, error() {} },
      context: () => ({
        getCookies: () => cookie,
        setCookie(name, value, options) {
          if (name === NEON_AUTH_SESSION_COOKIE_NAME) {
            cookie = value && options.maxAge !== 0 ? name + '=' + value : '';
          }
        },
        getHeader: name => name.toLowerCase() === 'origin' ? origin : null,
        getOrigin: () => origin,
        getFramework: () => 'node',
      }),
    });
    return { sdk, cookie: () => cookie };
  }

  function reserveSession() {
    const now = Date.now();
    for (const [token, entry] of sessions) if (entry.expires <= now) sessions.delete(token);
    if (sessions.size >= 1000) throw new ApiError(503, 'Hay demasiadas sesiones activas.');
    const token = randomBytes(32).toString('base64url');
    sessions.set(token, { cookie: '', expires: now + lifetime });
    return token;
  }

  async function authenticate(input, signup) {
    const { name, email, password } = credentials(input, signup);
    const token = reserveSession();
    const auth = requestAuth();
    try {
      const { data, error } = signup
        ? await auth.sdk.signUp.email({ name, email, password, callbackURL: origin })
        : await auth.sdk.signIn.email({ email, password, rememberMe: false });
      if (error) throw authError(error, signup);
      if (signup && data?.user && !data.token && !auth.cookie()) {
        sessions.delete(token);
        return { verificationRequired: true };
      }
      if (!auth.cookie()) throw new ApiError(503, 'Neon Auth no devolvió una sesión válida.');
      sessions.get(token).cookie = auth.cookie();
      return { token };
    } catch (error) {
      sessions.delete(token);
      if (error instanceof ApiError) throw error;
      throw new ApiError(503, 'No se pudo contactar con Neon Auth.');
    }
  }

  return {
    login: input => authenticate(input, false),
    signup: input => authenticate(input, true),

    async identity(header) {
      const token = typeof header === 'string' && bearer.exec(header)?.[1];
      const entry = token && sessions.get(token);
      if (!entry?.cookie || entry.expires <= Date.now()) {
        if (token) sessions.delete(token);
        throw expired();
      }
      const auth = requestAuth(entry.cookie);
      const { data, error } = await auth.sdk.getSession({ query: { disableCookieCache: 'true' } });
      if (error && ![401, 403].includes(error.status)) {
        throw new ApiError(503, 'No se pudo comprobar tu sesión.');
      }
      const id = data?.user?.id;
      if (!data?.session || typeof id !== 'string' || !id || id.length > 128 || !sessions.has(token)) {
        sessions.delete(token);
        throw expired();
      }
      entry.cookie = auth.cookie();
      return id;
    },

    async logout(header) {
      const token = typeof header === 'string' && bearer.exec(header)?.[1];
      const entry = token && sessions.get(token);
      if (!entry) return;
      sessions.delete(token);
      await requestAuth(entry.cookie).sdk.signOut().catch(() => {});
    },
  };
}
