const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');

const roles = ['reader', 'librarian', 'admin'];
function cliValue(name) {
  const index = process.argv.indexOf(name);
  return index < 0 ? null : process.argv[index + 1];
}
const accessSeconds = Number(process.env.ACCESS_TTL || cliValue('--ttl') || 900);
const refreshSeconds = 7 * 24 * 3600;
const sessionSeconds = Number(process.env.SESSION_TTL || cliValue('--session-ttl') || 8 * 3600);

function createAuth(storageDir, send, body) {
  const file = path.join(storageDir, 'auth.json');
  const secretFile = path.join(storageDir, 'auth-secret');
  const secret = fs.existsSync(secretFile)
    ? fs.readFileSync(secretFile)
    : crypto.randomBytes(32);
  if (!fs.existsSync(secretFile)) fs.writeFileSync(secretFile, secret, { mode: 0o600 });
  const passwordHash = (password, salt) => crypto.scryptSync(password, salt, 64).toString('hex');
  function seeded(username, name, role, password, id) {
    const salt = crypto.randomBytes(16).toString('hex');
    return { id, username, name, role, salt, passwordHash: passwordHash(password, salt) };
  }
  const initial = {
    users: [
      seeded('reader', 'Зритель', 'reader', 'Reader123!', 1),
      seeded('librarian', 'Библиотекарь', 'librarian', 'Librarian123!', 2),
      seeded('admin', 'Администратор', 'admin', 'Admin123!', 3),
    ],
    sessions: [],
    loans: [],
  };
  const state = fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, 'utf8')) : initial;
  const save = () => fs.writeFileSync(file, JSON.stringify(state, null, 2));
  if (!fs.existsSync(file)) save();
  const publicUser = (user) => ({ id: user.id, username: user.username, name: user.name, role: user.role });
  const sign = (payload) => {
    const encoded = Buffer.from(JSON.stringify(payload)).toString('base64url');
    const signature = crypto.createHmac('sha256', secret).update(encoded).digest('base64url');
    return `${encoded}.${signature}`;
  };
  const parse = (token, kind) => {
    if (typeof token !== 'string') return null;
    const [encoded, signature] = token.split('.');
    if (!encoded || !signature) return null;
    const expected = crypto.createHmac('sha256', secret).update(encoded).digest('base64url');
    if (signature.length !== expected.length ||
        !crypto.timingSafeEqual(Buffer.from(signature), Buffer.from(expected))) return null;
    try {
      const payload = JSON.parse(Buffer.from(encoded, 'base64url').toString());
      if (payload.kind !== kind || payload.exp <= Date.now()) return null;
      const session = state.sessions.find((item) => item.id === payload.sid && !item.revoked);
      if (!session || session.createdAt + sessionSeconds * 1000 <= Date.now()) return null;
      const user = state.users.find((item) => item.id === payload.uid);
      if (!user) return null;
      return { user, session, payload };
    } catch (_) { return null; }
  };
  function issue(user, session) {
    const accessToken = sign({ kind: 'access', uid: user.id, sid: session.id,
      exp: Date.now() + accessSeconds * 1000 });
    const refreshToken = sign({ kind: 'refresh', uid: user.id, sid: session.id,
      nonce: session.nonce, exp: Date.now() + refreshSeconds * 1000 });
    return { accessToken, refreshToken, user: publicUser(user),
      sessionExpiresAt: new Date(session.createdAt + sessionSeconds * 1000).toISOString() };
  }
  function current(req) {
    const token = (req.headers.authorization || '').replace(/^Bearer /i, '');
    return parse(token, 'access');
  }
  function requireRole(req, res, allowed) {
    const auth = current(req);
    if (!auth) { send(res, 401, { message: 'Войдите в систему.' }); return null; }
    if (!allowed.includes(auth.user.role)) {
      send(res, 403, { message: 'Недостаточно прав для действия.' });
      return null;
    }
    return auth.user;
  }
  async function handle(req, res, url) {
    const parts = url.pathname.split('/').filter(Boolean);
    const route = parts.slice(2).join('/');
    if (route === 'register' && req.method === 'POST') {
      const input = await body(req);
      const errors = {};
      const username = String(input.username || '').trim().toLowerCase();
      if (username.length < 3) errors.username = 'Логин: минимум 3 символа.';
      if (!String(input.name || '').trim()) errors.name = 'Введите имя.';
      if (!/^(?=.*\d)(?=.*[^\w\s]).{8,}$/.test(String(input.password || ''))) {
        errors.password = 'Минимум 8 символов, цифра и специальный символ.';
      }
      if (state.users.some((item) => item.username === username)) errors.username = 'Логин уже занят.';
      if (Object.keys(errors).length) return send(res, 422, { message: 'Проверьте поля.', errors });
      const user = seeded(username, String(input.name).trim(), 'reader', String(input.password),
        Math.max(0, ...state.users.map((item) => item.id)) + 1);
      state.users.push(user); save();
      return send(res, 201, publicUser(user));
    }
    if (route === 'login' && req.method === 'POST') {
      const input = await body(req);
      const user = state.users.find((item) => item.username === String(input.username || '').trim().toLowerCase());
      if (!user || passwordHash(String(input.password || ''), user.salt) !== user.passwordHash) {
        return send(res, 401, { message: 'Неверный логин или пароль.' });
      }
      const session = { id: crypto.randomUUID(), createdAt: Date.now(), nonce: crypto.randomUUID(), revoked: false };
      state.sessions.push(session); save();
      return send(res, 200, issue(user, session));
    }
    if (route === 'refresh' && req.method === 'POST') {
      const input = await body(req);
      const auth = parse(input.refreshToken, 'refresh');
      if (!auth || auth.payload.nonce !== auth.session.nonce) {
        return send(res, 401, { message: 'Сессия истекла. Войдите снова.' });
      }
      auth.session.nonce = crypto.randomUUID(); save();
      return send(res, 200, issue(auth.user, auth.session));
    }
    if (route === 'logout' && req.method === 'POST') {
      const user = requireRole(req, res, roles);
      if (!user) return;
      current(req).session.revoked = true; save();
      return send(res, 200, { ok: true });
    }
    if (route === 'me' && req.method === 'GET') {
      const user = requireRole(req, res, roles);
      return user ? send(res, 200, publicUser(user)) : undefined;
    }
    return send(res, 404, { message: 'Маршрут не найден.' });
  }
  async function handleProtected(req, res, url, movies, references) {
    const user = requireRole(req, res, roles);
    if (!user) return true;
    const parts = url.pathname.split('/').filter(Boolean);
    const name = parts[1];
    if (name === 'users') {
      if (parts.length === 2 && req.method === 'GET') {
        if (!requireRole(req, res, ['librarian', 'admin'])) return true;
        const users = user.role === 'admin' ? state.users : state.users.filter((item) => item.role === 'reader');
        send(res, 200, users.map(publicUser)); return true;
      }
      if (parts.length === 3 && req.method === 'PUT') {
        if (!requireRole(req, res, ['admin'])) return true;
        const input = await body(req);
        const target = state.users.find((item) => item.id === Number(parts[2]));
        if (!target) { send(res, 404, { message: 'Пользователь не найден.' }); return true; }
        if (!roles.includes(input.role)) { send(res, 422, { message: 'Неизвестная роль.', errors: { role: 'Выберите роль.' } }); return true; }
        target.role = input.role; save(); send(res, 200, publicUser(target)); return true;
      }
      send(res, 405, { message: 'Метод не поддерживается.' }); return true;
    }
    if (name === 'stats') {
      if (!requireRole(req, res, ['admin'])) return true;
      send(res, 200, { movies: movies.length, directors: references.directors.length,
        users: state.users.length, activeLoans: state.loans.filter((item) => !item.closedAt).length });
      return true;
    }
    if (name === 'loans') {
      if (req.method === 'GET') {
        const rows = user.role === 'reader' ? state.loans.filter((item) => item.userId === user.id) : state.loans;
        send(res, 200, rows); return true;
      }
      if (parts.length === 2 && req.method === 'POST') {
        if (!requireRole(req, res, ['librarian', 'admin'])) return true;
        const input = await body(req);
        if (!movies.some((item) => item.id === Number(input.movieId)) ||
            !state.users.some((item) => item.id === Number(input.userId))) {
          send(res, 422, { message: 'Фильм или пользователь не найден.', errors: { movieId: 'Выберите фильм и пользователя.' } }); return true;
        }
        if (state.loans.some((item) => !item.closedAt && item.movieId === Number(input.movieId) && item.userId === Number(input.userId))) {
          send(res, 409, { message: 'Этому зрителю фильм уже выдан.' }); return true;
        }
        const loan = { id: Math.max(0, ...state.loans.map((item) => item.id)) + 1,
          movieId: Number(input.movieId), userId: Number(input.userId),
          dueAt: new Date(Date.now() + 14 * 86400000).toISOString(), closedAt: null, renewed: false };
        state.loans.push(loan); save(); send(res, 201, loan); return true;
      }
      const loan = state.loans.find((item) => item.id === Number(parts[2]));
      if (!loan) { send(res, 404, { message: 'Выдача не найдена.' }); return true; }
      if (parts[3] === 'renew' && req.method === 'POST') {
        if (user.role === 'reader' && loan.userId !== user.id) {
          send(res, 403, { message: 'Можно продлить только свою выдачу.' }); return true;
        }
        if (loan.closedAt || loan.renewed) { send(res, 409, { message: 'Эту выдачу нельзя продлить.' }); return true; }
        loan.dueAt = new Date(Date.parse(loan.dueAt) + 7 * 86400000).toISOString();
        loan.renewed = true; save(); send(res, 200, loan); return true;
      }
      if (parts[3] === 'close' && req.method === 'POST') {
        if (!requireRole(req, res, ['librarian', 'admin'])) return true;
        loan.closedAt = new Date().toISOString(); save(); send(res, 200, loan); return true;
      }
      send(res, 405, { message: 'Метод не поддерживается.' }); return true;
    }
    if (name === 'viewers' && user.role === 'reader') {
      send(res, 403, { message: 'Список зрителей доступен библиотекарю.' }); return true;
    }
    if (url.searchParams.get('includeDeleted') === 'true' && user.role !== 'admin') {
      send(res, 403, { message: 'Удалённые записи доступны администратору.' }); return true;
    }
    const isWrite = req.method !== 'GET';
    const hard = url.searchParams.get('hard') === 'true';
    const restore = parts[3] === 'restore';
    if ((hard || restore) && !requireRole(req, res, ['admin'])) return true;
    if (isWrite && !hard && !restore && !requireRole(req, res, ['librarian', 'admin'])) return true;
    return false;
  }
  return { handle, handleProtected, current };
}

module.exports = { createAuth };
