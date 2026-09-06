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

### Проверка данных

```bash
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

В файле `02_tasks.md` находятся 36 задач пяти уровней сложности, а решения — в `03_answers.sql`.

Не открывайте файл с ответами, пока не решите задачу самостоятельно.

## Правило тренировки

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
