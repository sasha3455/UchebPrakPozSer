// Local REST API for the film catalog. Run with: node api/server.js
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { createAuth } = require('./auth');

function cliValue(name) {
  const index = process.argv.indexOf(name);
  return index < 0 ? null : process.argv[index + 1];
}
const port = Number(process.env.PORT || cliValue('--port') || 8080);
const allowedOrigin = process.env.API_ORIGIN || cliValue('--origin') || 'http://localhost:5555';
const storageDir = process.env.API_DATA_DIR || __dirname;
const dataFile = path.join(storageDir, 'movies.json');
const seedFile = path.join(__dirname, 'seed_movies.json');
let movies = JSON.parse(fs.readFileSync(fs.existsSync(dataFile) ? dataFile : seedFile, 'utf8'));
const referenceFile = path.join(storageDir, 'references.json');
const referenceSeed = path.join(__dirname, 'seed_references.json');
let references = JSON.parse(fs.readFileSync(
  fs.existsSync(referenceFile) ? referenceFile : referenceSeed, 'utf8',
));

function send(res, status, data) {
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': allowedOrigin,
    'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
  });
  res.end(JSON.stringify(data));
}

function save() {
  fs.writeFileSync(dataFile, JSON.stringify(movies, null, 2));
}

function saveReferences() {
  fs.writeFileSync(referenceFile, JSON.stringify(references, null, 2));
}

function relationConflict(type, item) {
  if (type === 'studios') return movies.some((movie) =>
    !movie.deletedAt && (movie.studioId === item.id || movie.studio === item.name));
  if (type === 'directors') return movies.some((movie) =>
    !movie.deletedAt && movie.directorIds.includes(item.id));
  if (type === 'genres') return movies.some((movie) =>
    !movie.deletedAt && (movie.genreIds.includes(item.id) || movie.genre === item.name));
  return false;
}

function referenceErrors(type, value) {
  const errors = {};
  if (!String(value.name || '').trim()) errors.name = 'Укажите имя или название.';
  if (type === 'directors' && (!Number.isInteger(value.birthYear) || value.birthYear < 1880)) {
    errors.birthYear = 'Укажите корректный год рождения.';
  }
  if (type === 'viewers') {
    if (!String(value.email || '').includes('@')) errors.email = 'Укажите корректный email.';
    if (!value.card || !String(value.card.number || '').trim()) errors.card = 'Укажите номер билета.';
  }
  return errors;
}

async function handleReference(req, res, url, type, parts) {
  const rows = references[type];
  if (parts.length === 2 && req.method === 'GET') {
    let result = rows.filter((item) => url.searchParams.get('includeDeleted') === 'true' || !item.deletedAt);
    if (type === 'directors') {
      const search = (url.searchParams.get('search') || '').toLowerCase();
      if (search) result = result.filter((item) => [item.name, item.country, item.bio]
        .some((value) => String(value).toLowerCase().includes(search)));
      const country = url.searchParams.get('country');
      if (country) result = result.filter((item) => item.country === country);
      const [field, direction] = (url.searchParams.get('sort') || 'name,asc').split(',');
      result.sort((a, b) => {
        const left = a[field] ?? a.name;
        const right = b[field] ?? b.name;
        const compare = typeof left === 'string' ? left.localeCompare(right, 'ru') : left - right;
        return direction === 'desc' ? -compare : compare;
      });
      const page = Math.max(1, Number(url.searchParams.get('page')) || 1);
      const size = Math.max(1, Math.min(50, Number(url.searchParams.get('size')) || 10));
      return send(res, 200, {
        items: result.slice((page - 1) * size, page * size), page, size, total: result.length,
      });
    }
    return send(res, 200, result);
  }
  if (parts[2] === 'bulk-delete' && req.method === 'POST') {
    const payload = await body(req);
    if (!Array.isArray(payload.ids)) return send(res, 422, { message: 'Ошибка валидации', errors: { ids: 'Укажите идентификаторы.' } });
    const selected = rows.filter((item) => payload.ids.includes(item.id) && !item.deletedAt);
    if (selected.some((item) => relationConflict(type, item))) {
      return send(res, 409, { message: 'Нельзя удалить запись: с ней связаны фильмы.' });
    }
    for (const item of selected) item.deletedAt = new Date().toISOString();
    saveReferences();
    return send(res, 200, { deleted: selected.length });
  }
  if (parts.length === 2 && req.method === 'POST') {
    const payload = await body(req);
    const errors = referenceErrors(type, payload);
    if (Object.keys(errors).length) return send(res, 422, { message: 'Ошибка валидации', errors });
    if (type === 'viewers' && rows.some((item) => item.email.toLowerCase() === payload.email.toLowerCase())) {
      return send(res, 422, { message: 'Ошибка валидации', errors: { email: 'Зритель с таким email уже существует.' } });
    }
    const record = { ...payload, id: Math.max(0, ...rows.map((item) => item.id)) + 1, deletedAt: null };
    rows.push(record);
    saveReferences();
    return send(res, 201, record);
  }
  const id = Number(parts[2]);
  const index = rows.findIndex((item) => item.id === id);
  if (!Number.isInteger(id) || index < 0) return send(res, 404, { message: 'Запись не найдена.' });
  if (req.method === 'GET' && rows[index].deletedAt && auth.current(req)?.user.role !== 'admin') {
    return send(res, 404, { message: 'Запись не найдена.' });
  }
  if (parts[3] === 'restore' && req.method === 'POST') {
    rows[index].deletedAt = null;
    saveReferences();
    return send(res, 200, rows[index]);
  }
  if (parts.length === 3 && req.method === 'GET') return send(res, 200, rows[index]);
  if (parts.length === 3 && req.method === 'PUT') {
    const payload = await body(req);
    const errors = referenceErrors(type, payload);
    if (Object.keys(errors).length) return send(res, 422, { message: 'Ошибка валидации', errors });
    if (type === 'viewers' && rows.some((item) => item.id !== id && item.email.toLowerCase() === payload.email.toLowerCase())) {
      return send(res, 422, { message: 'Ошибка валидации', errors: { email: 'Зритель с таким email уже существует.' } });
    }
    rows[index] = { ...payload, id, deletedAt: rows[index].deletedAt };
    saveReferences();
    return send(res, 200, rows[index]);
  }
  if (parts.length === 3 && req.method === 'DELETE') {
    if (relationConflict(type, rows[index])) {
      return send(res, 409, { message: 'Нельзя удалить запись: с ней связаны фильмы.' });
    }
    if (url.searchParams.get('hard') === 'true') rows.splice(index, 1);
    else rows[index].deletedAt = new Date().toISOString();
    saveReferences();
    return send(res, 200, { deleted: 1 });
  }
  return send(res, 405, { message: 'Метод не поддерживается.' });
}

async function body(req) {
  let raw = '';
  for await (const chunk of req) {
    raw += chunk;
    if (raw.length > 1000000) throw new Error('Request body too large');
  }
  return raw ? JSON.parse(raw) : {};
}

const auth = createAuth(storageDir, send, body);

function validate(movie) {
  const errors = {};
  if (!String(movie.title || '').trim()) errors.title = 'Введите название фильма.';
  if (!Number.isInteger(movie.year) || movie.year < 1888 || movie.year > 2100) {
    errors.year = 'Укажите корректный год.';
  }
  if (!Number.isInteger(movie.durationMinutes) || movie.durationMinutes <= 0) {
    errors.durationMinutes = 'Укажите положительную длительность.';
  }
  if (!String(movie.genre || '').trim()) errors.genre = 'Укажите жанр.';
  if (!String(movie.studio || '').trim()) errors.studio = 'Укажите студию.';
  if (!Array.isArray(movie.directorIds) || movie.directorIds.length === 0) {
    errors.directorIds = 'Выберите режиссёра.';
  }
  if (typeof movie.rating !== 'number' || movie.rating < 0 || movie.rating > 10) {
    errors.rating = 'Рейтинг должен быть от 0 до 10.';
  }
  return errors;
}

function duplicate(title, exceptId) {
  return movies.some((item) => item.id !== exceptId && !item.deletedAt &&
    item.title.trim().toLowerCase() === title.trim().toLowerCase());
}

const server = http.createServer(async (req, res) => {
  if (req.method === 'OPTIONS') return send(res, 204, null);
  const url = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
  const parts = url.pathname.split('/').filter(Boolean);
  if (url.pathname === '/api/__health') return send(res, 200, { status: 'ok' });
  if (parts[0] === 'api' && parts[1] === 'auth') {
    try { return await auth.handle(req, res, url); }
    catch (error) { return send(res, 500, { message: error.message }); }
  }
  if (parts[0] === 'api') {
    try {
      if (await auth.handleProtected(req, res, url, movies, references)) return;
    } catch (error) { return send(res, 500, { message: error.message }); }
  }
  if (parts[0] === 'api' && Object.hasOwn(references, parts[1])) {
    try { return await handleReference(req, res, url, parts[1], parts); }
    catch (error) { return send(res, error instanceof SyntaxError ? 400 : 500, { message: error.message }); }
  }
  if (parts[0] !== 'api' || parts[1] !== 'movies') {
    return send(res, 404, { message: 'Маршрут не найден.' });
  }
  const pause = Math.min(10000, Math.max(0, Number(url.searchParams.get('__delay')) || 0));
  if (pause) await new Promise((resolve) => setTimeout(resolve, pause));
  if (url.searchParams.has('__fail')) {
    return send(res, 500, { message: 'Демонстрационная ошибка сервера.' });
  }
  try {
    if (parts.length === 2 && req.method === 'GET') {
      let rows = movies.filter((item) => url.searchParams.get('includeDeleted') === 'true' || !item.deletedAt);
      const search = (url.searchParams.get('search') || '').trim().toLowerCase();
      if (search) rows = rows.filter((item) => [item.title, item.studio, item.description]
        .some((value) => String(value || '').toLowerCase().includes(search)));
      for (const field of ['genre', 'studio']) {
        const value = url.searchParams.get(field);
        if (value) rows = rows.filter((item) => item[field] === value);
      }
      const from = Number(url.searchParams.get('yearFrom'));
      const to = Number(url.searchParams.get('yearTo'));
      if (url.searchParams.has('yearFrom')) rows = rows.filter((item) => item.year >= from);
      if (url.searchParams.has('yearTo')) rows = rows.filter((item) => item.year <= to);
      const [field, direction] = (url.searchParams.get('sort') || 'title,asc').split(',');
      const sortField = { duration: 'durationMinutes' }[field] || field;
      rows.sort((a, b) => {
        const left = a[sortField] ?? a.title;
        const right = b[sortField] ?? b.title;
        const order = typeof left === 'string'
          ? left.localeCompare(right, 'ru', { sensitivity: 'base' })
          : left - right;
        return direction === 'desc' ? -order : order;
      });
      const page = Math.max(1, Number(url.searchParams.get('page')) || 1);
      const size = Math.max(1, Math.min(50, Number(url.searchParams.get('size')) || 10));
      return send(res, 200, {
        items: rows.slice((page - 1) * size, page * size), page, size, total: rows.length,
      });
    }
    if (parts[2] === 'unique' && req.method === 'GET') {
      return send(res, 200, { unique: !duplicate(url.searchParams.get('title') || '', Number(url.searchParams.get('exceptId'))) });
    }
    if (parts[2] === 'bulk-delete' && req.method === 'POST') {
      const payload = await body(req);
      if (!Array.isArray(payload.ids)) return send(res, 422, { message: 'Ошибка валидации', errors: { ids: 'Укажите идентификаторы.' } });
      let deleted = 0;
      movies = movies.map((item) => {
        if (!item.deletedAt && payload.ids.includes(item.id)) {
          deleted++;
          return { ...item, deletedAt: new Date().toISOString() };
        }
        return item;
      });
      save();
      return send(res, 200, { deleted });
    }
    if (parts.length === 2 && req.method === 'POST') {
      const payload = await body(req);
      const errors = validate(payload);
      if (Object.keys(errors).length) return send(res, 422, { message: 'Ошибка валидации', errors });
      if (duplicate(payload.title)) return send(res, 422, { message: 'Ошибка валидации', errors: { title: 'Фильм с таким названием уже существует.' } });
      const movie = { ...payload, id: Math.max(0, ...movies.map((item) => item.id)) + 1, deletedAt: null };
      movies.push(movie);
      save();
      return send(res, 201, movie);
    }
    const id = Number(parts[2]);
    const index = movies.findIndex((item) => item.id === id);
    if (!Number.isInteger(id) || index < 0) return send(res, 404, { message: 'Фильм не найден.' });
    if (req.method === 'GET' && movies[index].deletedAt && auth.current(req)?.user.role !== 'admin') {
      return send(res, 404, { message: 'Фильм не найден.' });
    }
    if (parts[3] === 'restore' && req.method === 'POST') {
      movies[index] = { ...movies[index], deletedAt: null };
      save();
      return send(res, 200, movies[index]);
    }
    if (parts.length === 3 && req.method === 'GET') return send(res, 200, movies[index]);
    if (parts.length === 3 && req.method === 'PUT') {
      const payload = await body(req);
      const errors = validate(payload);
      if (Object.keys(errors).length) return send(res, 422, { message: 'Ошибка валидации', errors });
      if (duplicate(payload.title, id)) return send(res, 422, { message: 'Ошибка валидации', errors: { title: 'Фильм с таким названием уже существует.' } });
      movies[index] = { ...payload, id, deletedAt: movies[index].deletedAt };
      save();
      return send(res, 200, movies[index]);
    }
    if (parts.length === 3 && req.method === 'DELETE') {
      if (url.searchParams.get('hard') === 'true') movies.splice(index, 1);
      else movies[index] = { ...movies[index], deletedAt: new Date().toISOString() };
      save();
      return send(res, 200, { deleted: 1 });
    }
    return send(res, 405, { message: 'Метод не поддерживается.' });
  } catch (error) {
    return send(res, error instanceof SyntaxError ? 400 : 500, { message: error.message });
  }
});

server.listen(port, () => console.log(`Film API: http://localhost:${port}/api/movies`));
