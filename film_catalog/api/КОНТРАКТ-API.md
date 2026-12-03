# Контракт API каталога фильмов

Базовый адрес: `http://localhost:8080/api`. Сервер запускается командой `node api/server.js --port 8080 --origin http://localhost:5555`.

`GET /__health` возвращает `{"status":"ok"}`.

## Фильмы

- `GET /movies` возвращает `{items, page, size, total}`. Параметры: `search`, `genre`, `studio`, `yearFrom`, `yearTo`, `sort=поле,asc|desc`, `page`, `size`, `includeDeleted=true`. Поиск и отбор выполняет сервер.
- `GET /movies/:id` возвращает фильм.
- `POST /movies` создаёт фильм, `PUT /movies/:id` изменяет его. Поля: `title`, `year`, `durationMinutes`, `genre`, `studio`, `studioId`, `genreIds`, `directorIds`, `rating`, `description`.
- `DELETE /movies/:id` проставляет `deletedAt`; `DELETE /movies/:id?hard=true` удаляет запись физически.
- `POST /movies/:id/restore` восстанавливает запись; `POST /movies/bulk-delete` принимает `{ids: [1, 2]}` и возвращает `{deleted: 2}`.
- `GET /movies/unique?title=...&exceptId=...` возвращает `{unique: true|false}`.

## Режиссёры и справочники

`/directors` поддерживает тот же набор CRUD-маршрутов, восстановление и `bulk-delete`. Его список постраничный; параметры: `search`, `country`, `sort`, `page`, `size`, `includeDeleted`.

`/genres`, `/studios`, `/viewers` поддерживают список, `GET /:id`, `POST`, `PUT /:id`, оба вида `DELETE`, `POST /:id/restore` и `POST /bulk-delete`. Список возвращает массив; `includeDeleted=true` добавляет логически удалённые записи.

Студия и режиссёр, связанные с фильмом, не удаляются: сервер возвращает 409. У фильма с повторяющимся названием сервер возвращает 422 с ошибкой поля `title`.

## Ошибки и тестовые параметры

Ошибки возвращаются в JSON: `{message: "..."}`. Код 422 дополнительно содержит `errors` — объект, где ключ совпадает с именем поля. Используются коды 400, 404, 405, 409, 422, 500.

Для демонстрации списка `GET /movies?__delay=1500` задерживает ответ на 1,5 секунды, `GET /movies?__fail=500` возвращает ошибку 500. В адресе приложения им соответствуют `/movies?delay=1500` и `/movies?error=true`.

Предварительный запрос `OPTIONS` разрешён. В ответе указан origin, переданный при запуске сервера; по умолчанию это `http://localhost:5555`.
