# BANK DWH TRAINING

Тренировочная PostgreSQL-база для подготовки к техническому собеседованию DWH/SQL.

## О проекте

База имитирует банковское хранилище данных с несколькими источниками:

- `src` — исходные системы: CRM, ABS, кредитная система, взыскание и главная книга;
- `dds` — детальный согласованный слой с SCD2-измерениями;
- `dm` — витрина для аналитики.

В данных специально оставлены сценарии для практики SQL и DQ:

- orphan records;
- пропущенные и дублированные строки в витрине;
- расхождения ABS, GL и mart;
- просроченные обещания платежа;
- несколько версий договоров и SCD2.

## Быстрый старт

### Запуск

```bash
docker compose -f docker-compose.training.yml up -d --build
```

Проверка состояния:

```bash
docker compose -f docker-compose.training.yml ps
```

Оба контейнера должны быть запущены, а PostgreSQL — в состоянии `healthy`.

### Подключение к PostgreSQL

Для DBeaver и другого SQL-клиента с хоста:

- Host: `localhost`
- Port: `55432`
- Database: `bank_dwh_training`
- User: `trainee`
- Password: `trainee`

### Подключение Superset

Откройте <http://localhost:8088> и войдите с параметрами:

- Login: `admin`
- Password: `admin`

Добавьте базу через **Settings → Database Connections → + Database**, выберите PostgreSQL и укажите SQLAlchemy URI:

```text
postgresql+psycopg2://trainee:trainee@postgres:5432/bank_dwh_training
```

Внутри Docker Compose используется хост `postgres` и порт `5432`. Не используйте `localhost:55432` в Superset: это адрес для подключения с хоста.

### 💾 Сохранение данных Superset

Все дашборды, подключения и настройки Superset сохраняются в:
Superset/superset_data/superset.db

**Бэкап:**
```bash
cp Superset/superset_data/superset.db Superset/superset_data/superset.db.backup
Восстановление из бэкапа:

bash
# Остановите Superset
docker compose -f docker-compose.training.yml down

# Восстановите файл
cp Superset/superset_data/superset.db.backup Superset/superset_data/superset.db

# Запустите заново
docker compose -f docker-compose.training.yml up -d
```

# 🔄 Работа с Git
## 📋 Стандартный цикл коммита (отправка изменений на GitHub)

```bash
# 1. Проверьте статус изменений
git status

# 2. Добавьте все изменения (кроме superset_data/)
git add .

# 3. Проверьте, что добавлено
git status

# 4. Создайте коммит с сообщением
git commit -m "Описание изменений"

# 5. Отправьте в GitHub
git push
```
Вот обновлённый раздел для README.md с полными инструкциями по работе с Git:

---

## 🔄 Работа с Git

### 📋 Стандартный цикл коммита (отправка изменений на GitHub)

```bash
# 1. Проверьте статус изменений
git status

# 2. Добавьте все изменения (кроме superset_data/)
git add .

# 3. Проверьте, что добавлено
git status

# 4. Создайте коммит с сообщением
git commit -m "Описание изменений"

# 5. Отправьте в GitHub
git push
```

---

### 📥 Забрать изменения с GitHub на ПК (pull)

```bash
# 1. Перейдите в папку проекта
cd C:\Users\MI\Documents\GitHub\bank_dwh_training

# 2. Скачайте изменения с GitHub
git pull origin main

# 3. Проверьте статус (должно быть "up to date")
git status

# 4. Проверьте, что новые файлы появились
dir
# Или для Linux/Mac:
ls -la
```

**Если при pull возникла ошибка (конфликт):**

```bash
# 1. Посмотрите, какие файлы конфликтуют
git status

# 2. Если нужно перезаписать локальные файлы версией из GitHub:
git reset --hard origin/main

# 3. Или разрешите конфликт вручную:
# - Откройте конфликтные файлы в редакторе
# - Найдите и удалите маркеры: <<<<<<<, =======, >>>>>>>
# - Оставьте нужную версию
# - Сохраните файл

# 4. После разрешения конфликтов:
git add .
git commit -m "Разрешены конфликты"
git push
```

---

### 📤 Отправить изменения с ПК на GitHub (push)

```bash
# 1. Проверьте, что все изменения добавлены
git status

# 2. Добавьте изменения
git add .

# 3. Сделайте коммит
git commit -m "Описание изменений"

# 4. Отправьте на GitHub
git push

# 5. Если пишет "rejected" (отклонено), сделайте pull сначала:
git pull origin main
git push
```

---

### 🔄 Полный цикл синхронизации

```bash
# 1. Сначала заберите изменения с GitHub
git pull origin main

# 2. Сделайте свои изменения, добавьте файлы
git add .

# 3. Сделайте коммит
git commit -m "Описание изменений"

# 4. Снова заберите изменения (если кто-то успел запушить)
git pull origin main

# 5. Отправьте на GitHub
git push
```

---

### ⚠️ Если конфликт не удаётся разрешить

```bash
# 1. Отмените текущее слияние
git merge --abort

# 2. Скачайте чистую версию с GitHub (перезапишет локальные файлы!)
git fetch origin
git reset --hard origin/main

# 3. Проверьте
git status
```

---

### 📦 Что коммитить, а что игнорировать

**✅ Коммитить в Git:**
- `Bases/*.sql` и `*.md` — скрипты и задачи
- `docker-compose.training.yml` — конфигурация
- `README.md` — документация
- `Dockerfile.superset` — сборка Superset
- `.gitignore` — список игнорируемых файлов

**❌ НЕ коммитить (игнорировать):**
- `Superset/superset_data/` — данные Superset (дашборды, подключения)
- `Superset/superset_logs/` — логи
- `*.db` — любые базы данных

---

### 📝 Проверка .gitignore

```bash
# Посмотреть содержимое .gitignore
cat .gitignore

# Должно быть:
# superset_data/
# superset_logs/
# *.db

# Проверить, игнорируется ли файл
git check-ignore -v Superset/superset_data/superset.db
# Должно показать: .gitignore:1:superset_data/
```
---

### 🧹 Очистка локальных изменений (сброс к версии GitHub)

```bash
# 1. Отменить все локальные изменения (ОСТОРОЖНО!)
git reset --hard origin/main

# 2. Удалить все неотслеживаемые файлы
git clean -fd

# 3. Проверить статус
git status
# Должно быть: "Your branch is up to date with 'origin/main'"
```

---

## 📊 Быстрая памятка

| Действие | Команда |
|----------|---------|
| Забрать изменения с GitHub | `git pull origin main` |
| Отправить изменения на GitHub | `git push` |
| Проверить статус | `git status` |
| Посмотреть историю | `git log --oneline -10` |
| Отменить слияние | `git merge --abort` |
| Сбросить к версии GitHub | `git reset --hard origin/main` |
| Показать игнорируемые файлы | `git status --ignored` |

---

## 💡 Совет перед началом работы

Всегда начинайте работу с команды `git pull origin main`, чтобы забрать последние изменения. Это поможет избежать конфликтов!

```bash
# Перед началом работы
git pull origin main

# ... делаете изменения ...

# В конце работы
git add .
git commit -m "Описание"
git push
```

### Проверка данных

```bash

# 1. Статус контейнеров
docker compose -f docker-compose.training.yml ps

# 2. Проверка PostgreSQL (таблицы и данные)
docker exec bank-dwh-training psql -U trainee -d bank_dwh_training -c "\dt src.*"
docker exec bank-dwh-training psql -U trainee -d bank_dwh_training -c "SELECT COUNT(*) FROM src.contracts;"

# 3. Проверка Superset
curl http://localhost:8088/health
docker logs bank-dwh-superset --tail 10

# 4. Проверка данных Superset
ls -lh Superset/superset_data/superset.db

# 5. Проверка Git
git status

# Проверка таблиц всех
docker exec bank-dwh-training psql -U trainee -d bank_dwh_training -c "\dt"

# Проверка данных
docker exec bank-dwh-training psql -U trainee -d bank_dwh_training -c "SELECT COUNT(*) FROM src.contracts;"


# Список таблиц
docker exec bank-dwh-training psql -U trainee -d bank_dwh_training -c "\dt src.*"

# Количество договоров
docker exec bank-dwh-training psql -U trainee -d bank_dwh_training -c "SELECT COUNT(*) FROM src.contracts;"

# Проверка ключевых таблиц и учебных сценариев
docker exec bank-dwh-training psql -U trainee -d bank_dwh_training -c "SELECT 'daily_balances' AS table_name, COUNT(*) FROM src.daily_balances UNION ALL SELECT 'collections', COUNT(*) FROM src.collections UNION ALL SELECT 'loan_daily', COUNT(*) FROM dm.loan_daily;"
```
## Полезные команды

```bash
# Логи PostgreSQL
docker logs -f bank-dwh-training

# Логи Superset
docker logs -f bank-dwh-superset

# Перезапуск контейнеров
docker compose -f docker-compose.training.yml restart

# Остановка контейнеров
docker compose -f docker-compose.training.yml down

# Полный сброс данных и повторная инициализация
docker compose -f docker-compose.training.yml down -v
docker compose -f docker-compose.training.yml up -d --build
```

Последняя команда `down -v` удаляет volumes этой тренировочной базы.

## Документация

| Документ | Содержание |
|---|---|
| [docs/DATA_GOVERNANCE.md](docs/DATA_GOVERNANCE.md) | Управление данными: принципы, роли, домены, процессы, data lineage, data contract для `src.contracts`, `src.payments`, `dm.loan_daily` |
| [docs/DATA_QUALITY.md](docs/DATA_QUALITY.md) | Правила качества данных: измерения, обязательные поля, коды и диапазоны, намеренные дефекты, SQL-проверки |
| [docs/GLOSSARY.md](docs/GLOSSARY.md) | Словарь терминов: таблицы, поля, DWH, SQL, DQ, OpenMetadata, банковская предметная область |
| [docs/AUDIT.md](docs/AUDIT.md) | Аудит проекта и план улучшений |
| [openmetadata/README.md](openmetadata/README.md) | Стек OpenMetadata: запуск, ingestion, DQ-тесты, UI |
| [Bases/ER_DIAGRAM.md](Bases/ER_DIAGRAM.md) | ER-диаграмма и логические связи (FK в БД не объявлены намеренно) |

## OpenMetadata

Каталог метаданных, ingestion из PostgreSQL, DQ-тесты и lineage для этого проекта
живут в отдельном стеке Docker Compose и не меняют тренировочную базу.

- Подробная инструкция: [openmetadata/README.md](openmetadata/README.md)
- Конфигурация стека: `docker-compose.openmetadata.yml`
- Настройка ingestion: `openmetadata/ingestion/postgres_metadata.yaml`
- DQ-тесты витрины: `openmetadata/tests/loan_daily_tests.yaml`
- Комментарии к таблицам и колонкам: `Bases/04_metadata.sql`

Коротко:

```bash
# 1. Основной стек должен быть уже запущен (нужен контейнер postgres)
docker compose -f docker-compose.training.yml up -d

# 2. Поднять OpenMetadata
docker compose -f docker-compose.openmetadata.yml up -d

# 3. Залить комментарии к таблицам и колонкам (для Description в каталоге)
docker exec -i bank-dwh-training psql -U trainee -d bank_dwh_training < Bases/04_metadata.sql

# 4. Запустить ingestion метаданных
docker compose -f docker-compose.openmetadata.yml exec openmetadata-ingestion \
  metadata ingest -c /ingestion/postgres_metadata.yaml

# 5. Запустить DQ-тесты
docker compose -f docker-compose.openmetadata.yml exec openmetadata-ingestion \
  metadata test -c /tests/loan_daily_tests.yaml
```

UI: <http://localhost:8585> (`admin@open-metadata.org` / `admin`).
Путь в интерфейсе: **Databases → bank_dwh_training → dm.loan_daily → Data Quality**.

> TODO: команды выше не проверялись запуском (по правилам задачи Docker не запускается).
> Если образы OpenMetadata 1.10.0 не подтягиваются с Docker Hub — см. примечание в `openmetadata/README.md`.

## Схема

- `src.clients` — клиенты;
- `src.products` — продукты;
- `src.branches` — филиалы;
- `src.contracts` — договоры;
- `src.contract_versions` — версии договоров;
- `src.payments` — платежи;
- `src.daily_balances` — ежедневные остатки;
- `src.abs_balances` — остатки из ABS;
- `src.collections` — взыскание и обещания платежа;
- `src.gl_balances` — бухгалтерские остатки для сверки;
- `dds.dim_client` — клиенты с SCD2;
- `dds.dim_product`, `dds.dim_branch`, `dds.dim_contract` — согласованные измерения;
- `dm.loan_daily` — аналитическая витрина ежедневных остатков.


┌─────────────────────────────────────────────────────────────┐
│                        src (источники)                      │
├───────────────┬───────────────┬───────────────┬────────────┤
│ clients       │ products      │ branches      │ contracts  │
│ payments      │ daily_balances│ abs_balances  │ collections│
│ gl_balances   │ contract_versions                           │
└───────────────┴───────────────┴───────────────┴────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                        dds (детальный слой)                 │
├───────────────┬───────────────┬───────────────┬────────────┤
│ dim_client    │ dim_product   │ dim_branch    │ dim_contract│
│ (SCD2)        │               │               │ (SCD2)      │
└───────────────┴───────────────┴───────────────┴────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                        dm (витрина)                         │
├─────────────────────────────────────────────────────────────┤
│ loan_daily                                                  │
└─────────────────────────────────────────────────────────────┘

В файле `02_tasks.md` находятся 36 задач пяти уровней сложности, а решения — в `03_answers.sql`.

Не открывайте файл с ответами, пока не решите задачу самостоятельно.

## Правило тренировки

### 🔧 Уровни задач
-- База содержит 36 задач, разделённых на 5 уровней сложности:

Уровень	Описание
1.	Разминка (SELECT, JOIN, GROUP BY, HAVING)
2.	Типовые паттерны (CASE, CTE, оконные функции, дедупликация)
3.	DWH / DQ (orphan records, дубли, сверки, SCD2)
4.	Близко к проекту (NPL-витрина, EXPLAIN ANALYZE)
5.	Новые источники (трёхсторонняя сверка, скользящее среднее)
Правило тренировки: перед написанием SQL проговаривай вслух:

«Зерно результата — одна строка = договор. Проверяю, что после JOIN не будет фан-аута.»

Перед написанием SQL проговаривайте зерно результата. Например:

> «Зерно результата — одна строка = договор. Проверяю, что после JOIN не будет фан-аута».

После запроса делайте контроль результата: проверяйте количество строк, уникальность ключа и ожидаемые границы значений.
## Диагностика

### Superset не подключается к PostgreSQL

Проверьте, что используется URI:

```text
postgresql+psycopg2://trainee:trainee@postgres:5432/bank_dwh_training
```

Проверьте наличие драйвера в runtime Superset:

```bash
docker exec bank-dwh-superset /app/.venv/bin/python -c "import psycopg2; print(psycopg2.__version__)"
```

Если база была создана до исправлений, пересоздайте volumes:

```bash
docker compose -f docker-compose.training.yml down -v
docker compose -f docker-compose.training.yml up -d --build
```

### В базе нет таблиц

Посмотрите логи инициализации:

```bash
docker logs bank-dwh-training | grep -i -E "error|fatal"
```

После исправления SQL нужна полная переинициализация командой `docker compose ... down -v`.

# 🔑 Решение проблем
###❌ Не работают admin/admin в Superset
#### Способ 1: Создать админа вручную

```bash
# 1. Зайдите в контейнер Superset
docker exec -it bank-dwh-superset bash

# 2. Создайте нового админа
superset fab create-admin \
  --username admin \
  --firstname Admin \
  --lastname User \
  --email admin@example.com \
  --password admin

# 3. Инициализируйте Superset
superset init

# 4. Выйдите из контейнера
exit

# 5. Перезапустите Superset
docker restart bank-dwh-superset
```

### Способ 2: Полный перезапуск с очисткой

```bash
# 1. Остановите всё и удалите том Superset
docker compose -f docker-compose.training.yml down
docker volume rm bank_dwh_training_superset_home

# 2. Запустите заново
docker compose -f docker-compose.training.yml up -d

# 3. Подождите 30 секунд
sleep 30

# 4. Проверьте логи
docker logs bank-dwh-superset --tail 30
# ❌ Superset не видит PostgreSQL
```

Диагностика:

```bash
# Проверьте, что PostgreSQL доступен из Superset
docker exec bank-dwh-superset getent hosts bank-dwh-training
# Должен вернуть IP-адрес (например, 172.x.x.x)

# Проверьте логи PostgreSQL на наличие ошибок
docker logs bank-dwh-training | grep -i "error\|fatal"
# Решение: убедитесь, что в SQLAlchemy URI используется хост postgres (не localhost и не bank-dwh-training).
```

#### ❌ Нет таблиц в базе данных
#### Если команда \dt не показывает таблицы:

```bash
# Проверьте логи инициализации
docker logs bank-dwh-training | grep -i "init\|error"
## Возможная причина — ошибка в SQL-синтаксисе (например, extract()). Проверьте файл 01_init_bank_dwh.sql на наличие ошибок и перезапустите с очисткой:
```

```bash
docker compose -f docker-compose.training.yml down -v
docker compose -f docker-compose.training.yml up -d
```

❌ Потерял доступ к Superset (полный сброс)
```bash
# Остановите и удалите данные Superset
docker compose -f docker-compose.training.yml down
rm -rf Superset/superset_data/*
docker compose -f docker-compose.training.yml up -d
```

📦 Бэкап всей системы
```bash
# Создайте архив
tar -czf bank_dwh_backup_$(date +%Y%m%d).tar.gz \
  Bases/ \
  Superset/superset_data/ \
  docker-compose.training.yml \
  README.md
```

🔄 Восстановление из архива
```bash
tar -xzf bank_dwh_backup_20260101.tar.gz
docker compose -f docker-compose.training.yml up -d
```