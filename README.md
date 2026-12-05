# ДЗ 4. Нотатки в Docker

Вебзастосунок для створення нотаток. Через нього можна перевірити, як HTTP-запит проходить від браузера до бази даних і назад.

```text
Браузер → localhost:80 → nginx → web:8000 → db:5432
```

- `Dockerfile` збирає образ застосунку з Python 3.12 і залежностями з `requirements.txt`. Під час запуску контейнер застосовує міграції та стартує Gunicorn, який обслуговує Django.
- `docker-compose.yml` запускає `web`, `db` і `nginx` в одній мережі. Compose чекає, доки PostgreSQL і Django пройдуть свої перевірки готовності.
- `nginx/nginx.conf` приймає HTTP-запити і передає їх на `django:8000`. `django` — мережевий псевдонім сервісу `web`.
- PostgreSQL зберігає нотатки в томі `postgres_data`. Том зберігається після `docker compose down` і наступного `up`.

## Запуск

З кореня гілки `lesson-4`, коли Docker Desktop працює в режимі Linux-контейнерів:

```powershell
docker-compose up -d --build
docker-compose ps
```

Відкрий [localhost](http://localhost/), створи нотатку й онови сторінку. Потім виконай `docker compose down` і `docker compose up -d`. Нотатка має залишитися.

Перевірити запис безпосередньо в PostgreSQL можна з типовими локальними налаштуваннями:

```powershell
docker compose exec -T db psql -U notes -d notes -c 'SELECT id, text FROM notes_note;'
```

Типові пароль і ключ Django призначені для локальної вправи. Для своїх значень можна задати `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD` і `DJANGO_SECRET_KEY` через файл `.env`, який ігнорується Git. Задай параметри PostgreSQL перед першим запуском, коли том бази ще порожній.
