# BANK DWH TRAINING

Демонстрационный PostgreSQL стенд для подготовки к техническому собеседованию DWH/SQL.

## 1. О проекте

База имитирует банковское хранилище данных со слоями:

- `src` — исходные системы: CRM, ABS, кредитная система, взыскание и главная книга;
- `dds` — детальный согласованный слой с SCD2-измерениями;
- `dm` — витрина для аналитики.

В данных специально оставлены демонстрационные дефекты для практики SQL и DQ:

- orphan records (FK в БД не объявлены намеренно);
- пропущенные и дублированные строки в витрине;
- расхождения ABS, GL и mart;
- просроченные обещания платежа;
- несколько версий договоров и SCD2.

Скрипты инициализации и задачи находятся в `Bases/`.

## 2. Быстрый старт

### Запуск

```bash
docker compose -f docker-compose.training.yml up -d --build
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

Откройте <http://localhost:8088> и войдите: `admin` / `admin`.

Добавьте базу через **Settings → Database Connections → + Database**, выберите PostgreSQL и укажите SQLAlchemy URI:

```text
postgresql+psycopg2://trainee:trainee@postgres:5432/bank_dwh_training
```

Внутри Docker Compose используется хост `postgres` и порт `5432`. Не используйте `localhost:55432` в Superset: это адрес только для подключения с хоста.

Данные Superset (дашборды, подключения, настройки) хранятся в `Superset/superset_data/superset.db`. Бэкап — копия этого файла при остановленном контейнере.

## 3. OpenMetadata

Каталог метаданных, ingestion из PostgreSQL, DQ-тесты и lineage живут в отдельном стеке `docker-compose.openmetadata.yml` и не меняют демонстрационную базу.

Подробная инструкция — [openmetadata/README.md](openmetadata/README.md). Коротко:

```bash
# 1. Основной стек должен быть уже запущен (нужен контейнер postgres)
docker compose -f docker-compose.training.yml up -d

# 2. Поднять OpenMetadata
docker compose -f docker-compose.openmetadata.yml up -d

# 3. Залить комментарии к таблицам и колонкам (для Description в каталоге)
docker exec -i bank-dwh-training psql -U trainee -d bank_dwh_training < Bases/04_metadata.sql

# 4. Запустить ingestion метаданных (OM_JWT_TOKEN — см. openmetadata/README.md, шаг 3)
docker compose -f docker-compose.openmetadata.yml exec openmetadata-ingestion \
  metadata ingest -c /ingestion/postgres_metadata.yaml

# 5. Запустить DQ-тесты
docker compose -f docker-compose.openmetadata.yml exec openmetadata-ingestion \
  metadata test -c /tests/loan_daily_tests.yaml
```

UI: <http://localhost:8585> (`admin@open-metadata.org` / `admin`).
Путь в интерфейсе: **Databases → bank_dwh_training → dm.loan_daily → Data Quality**.

> Проверено запуском 24.12.2026: PostgreSQL, OpenMetadata, Elasticsearch,
> ingestion и Airflow подняты. PostgreSQL ingestion выполнен; Ограничения и открытые вопросы — в `openmetadata/README.md`.

## 4. Схема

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

```text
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
```

В `Bases/02_tasks.md` — 36 задач пяти уровней сложности, решения — в `Bases/03_answers.sql`. Не открывайте файл с ответами, пока не решите задачу самостоятельно.

## 5. Проверка данных

```bash
# 1. Статус контейнеров
docker compose -f docker-compose.training.yml ps

# 2. Таблицы и ключевые объёмы в PostgreSQL
docker exec bank-dwh-training psql -U trainee -d bank_dwh_training -c "\dt src.*"
docker exec bank-dwh-training psql -U trainee -d bank_dwh_training -c "\dt dds.*"
docker exec bank-dwh-training psql -U trainee -d bank_dwh_training -c "SELECT 'src.contracts' AS table_name, COUNT(*) FROM src.contracts UNION ALL SELECT 'src.daily_balances', COUNT(*) FROM src.daily_balances UNION ALL SELECT 'src.collections', COUNT(*) FROM src.collections UNION ALL SELECT 'dm.loan_daily', COUNT(*) FROM dm.loan_daily;"

# 3. Superset: health, логи и файл данных
curl http://localhost:8088/health
docker logs bank-dwh-superset --tail 10
ls -lh Superset/superset_data/superset.db
```

## 6. Полезные команды

```bash
# Логи PostgreSQL / Superset
docker logs -f bank-dwh-training
docker logs -f bank-dwh-superset

# Перезапуск контейнеров
docker compose -f docker-compose.training.yml restart

# Остановка контейнеров (данные сохраняются)
docker compose -f docker-compose.training.yml down

# Полный сброс данных и повторная инициализация
docker compose -f docker-compose.training.yml down -v
docker compose -f docker-compose.training.yml up -d --build
```

`down -v` удаляет volumes демонстрационной базы.

## 7. Диагностика

### Superset не подключается к PostgreSQL

Проверьте, что используется URI `postgresql+psycopg2://trainee:trainee@postgres:5432/bank_dwh_training` (хост `postgres`, порт `5432`, не `localhost:55432`). Если база создана до исправлений, пересоздайте volumes:

```bash
docker compose -f docker-compose.training.yml down -v
docker compose -f docker-compose.training.yml up -d --build
```

### В базе нет таблиц

Посмотрите логи инициализации:

```bash
docker logs bank-dwh-training | grep -i -E "error|fatal"
```

Чаще всего причина — ошибка в SQL инициализации; после исправления нужна полная переинициализация (`down -v`).

### Не работают admin/admin в Superset

Пересоздайте администратора внутри контейнера:

```bash
docker exec -it bank-dwh-superset bash
```

Внутри контейнера выполните:

```bash
superset fab create-admin --username admin --firstname Admin --lastname User --email admin@example.com --password admin
superset init
exit
```

Затем перезапустите Superset:

```bash
docker restart bank-dwh-superset
```

## 8. Airflow + dbt

Airflow запускает dbt-модели и может запускать ingestion метаданных OpenMetadata.
Стеки поднимаются по порядку (сначала демонстрационная база — она создаёт сеть
`bank_dwh_training_default`, затем OpenMetadata и Airflow):

```bash
# 1. Основной стек (PostgreSQL + Superset)
docker compose -f docker-compose.training.yml up -d

# 2. OpenMetadata (см. openmetadata/README.md)
docker compose -f docker-compose.openmetadata.yml up -d

# 3. Airflow
docker compose -f docker-compose.airflow.yml up -d
```

UI Airflow: <http://localhost:8080> (`admin` / `admin`, см. `.env.example`).

Запустить DAG:

```bash
docker compose -f docker-compose.airflow.yml exec airflow-webserver \
  airflow dags trigger bank_dwh_pipeline
```

Проверить lineage в OpenMetadata: откройте **UI → Explore → Lineage**.
Lineage строится из dbt-артефактов (`manifest.json`, `catalog.json`) коннектором
`openmetadata/ingestion/dbt_metadata.yaml` (модели используют `{{ source(...) }}`):

```bash
# 1. Сгенерировать артефакты dbt (в окружении с dbt; в контейнере — /opt/airflow/dbt)
dbt docs generate --project-dir /opt/airflow/dbt --profiles-dir /opt/airflow/dbt

# 2. Загрузить метаданные dbt и построить lineage
docker compose -f docker-compose.openmetadata.yml exec \
  -e OM_JWT_TOKEN="$OM_JWT_TOKEN" \
  openmetadata-ingestion metadata ingest -c /ingestion/dbt_metadata.yaml

# 3. Обогатить каталог: Domain, Owner, Tier, тег PII
py -3 scripts/enrich_metadata.py --dry-run   # проверка без изменений
py -3 scripts/enrich_metadata.py            # применение (OM_JWT_TOKEN в env)
```

> Если `dbt` и `metadata` доступны в одном окружении, шаги 1–2 — одна команда:
> `dbt docs generate && metadata ingest -c dbt_metadata.yaml`.
> Кастомный образ ingestion собран из
> `openmetadata/Dockerfile.ingestion` с `dbt-core==1.10.8` и
> `dbt-postgres==1.9.0`.
> Стандартный образ `apache/airflow:2.10.0` всё ещё не содержит dbt и
> `metadata`; задачи dbt/DQ из его DAG требуют отдельного кастомного образа.

Краткая инструкция по локальному запуску dbt: [dbt_project/README.md](dbt_project/README.md).

### Актуальный план выполнения E2E

| Шаг | Статус |
|---|---|
| Credentials PostgreSQL для OpenMetadata DQ | Выполнено: database service пересоздан и auth error устранён |
| Кастомный ingestion-образ с dbt-postgres | Выполнено: dbt-core 1.10.8 и dbt-postgres 1.9.0 |
| dbt run/test/docs generate | Выполнено: 3 модели, 14 тестов, manifest/catalog/run_results |
| dbt lineage ingestion | Выполнено: workflow Success 100%; схема `dbt` добавлена в PostgreSQL filter |
| enrichment dry-run | Выполнено: domains, owners, Tier и PII запланированы |
| DQ кастомной сверки | Выполнено: OpenMetadata TestCase имеет статус Failed как демонстрационный дефект |
| scripts и pytest | Выполнено: reconcile, enrich dry-run, failed-test report; 9 pytest-тестов |
| Airflow DAG | Частично заблокирован: стандартный Airflow образ не содержит dbt/metadata |

## 9. Работа с Git

```bash
# Забрать изменения
git pull origin main

# Проверить и закоммитить свои изменения
git status
git add .
git commit -m "Описание изменений"
git push
```

Перед началом работы делайте `git pull origin main`. При конфликте откройте файлы, удалите маркеры `<<<<<<<` / `=======` / `>>>>>>>`, оставьте нужную версию, затем снова `git add .`, `git commit`, `git push`. Не коммитьте `examples/`, `_Reports/`, `report.ps1`, `.kilo/`, `.env` и `*.db` — они перечислены в `.gitignore`.

## 10. Документация

| Документ | Содержание |
|---|---|
| [docs/DATA_GOVERNANCE.md](docs/DATA_GOVERNANCE.md) | Управление данными: принципы, роли, домены, процессы, data lineage, data contract |
| [docs/REBUILD.md](docs/REBUILD.md) | Пошаговое безопасное пересоздание Superset, OpenMetadata, dbt и DQ-окружения |
| [docs/DATA_QUALITY.md](docs/DATA_QUALITY.md) | Правила качества данных: измерения, обязательные поля, коды и диапазоны, демонстрационные дефекты, SQL-проверки |
| [docs/GLOSSARY.md](docs/GLOSSARY.md) | Словарь терминов: таблицы, поля, DWH, SQL, DQ, OpenMetadata, банковская предметная область |
| [docs/INCIDENT_PLAYBOOK.md](docs/INCIDENT_PLAYBOOK.md) | Инцидент-плейбук DQ FAIL: триггер, действия, эскалация, RCA |
| [contracts/dm_loan_daily.yaml](contracts/dm_loan_daily.yaml) | Контракт витрины `dm.loan_daily`: владелец, SLA, схема, DQ-ожидания, эскалация |
| [docs/DATA_DICTIONARY.md](docs/DATA_DICTIONARY.md) | Словарь данных: таблицы, колонки, типы, описания, зерно |
| [docs/DQ_REGISTRY.md](docs/DQ_REGISTRY.md) | Реестр DQ-требований ЗОМ для `dm.loan_daily`: требование → правило → тест → инцидент |
| [scripts/reconcile_loan_daily.py](scripts/reconcile_loan_daily.py) | Канонический скрипт сверки двух CSV-выгрузок (витрина vs ABS): Decimal, фильтр периода, outer merge с `indicator` |
| [scripts/om_test_cases.py](scripts/om_test_cases.py) | REST-скрипт OpenMetadata: создание TestCase `tableCustomSQLQuery` и список упавших тестов |
| [openmetadata/README.md](openmetadata/README.md) | Стек OpenMetadata: запуск, ingestion, DQ-тесты, UI |
| [Bases/05_dq_checks.sql](Bases/05_dq_checks.sql) | Готовый набор DQ-проверок: единый отчёт `check_category, check_name, violations, expected, status` (статусы `OK` / `KNOWN_DEFECT` / `UNEXPECTED`; точные expected) |
| [tests/test_reconcile_loan_daily.py](tests/test_reconcile_loan_daily.py) | Pytest-тесты `scripts/reconcile_loan_daily.py` на in-memory DataFrame (совпадение, пропуск, лишнее, сумма, дубли; без БД и Docker) |
| [requirements-dev.txt](requirements-dev.txt) | Закреплённые версии зависимостей для проверок и CI (PyYAML, sqlfluff, pandas, requests, pytest) |

Пароли в `*.yml` и `.env.example` — демонстрационные, только для локального запуска;
не используйте их в реальных окружениях. Лицензия — [LICENSE](LICENSE).

## 11. Разработка и проверка

Зависимости для локальной проверки и CI закреплены в [requirements-dev.txt](requirements-dev.txt)
(PyYAML, sqlfluff, pandas, requests, pytest):

```bash
pip install -r requirements-dev.txt
py -3 -m pytest tests -q
```

Автотесты `tests/test_reconcile_loan_daily.py` проверяют `scripts/reconcile_loan_daily.py`
на in-memory DataFrame (без БД и Docker): совпадение, пропуск в DWH, лишнее в DWH,
расхождение суммы, дубли в DWH, а также `load()` (rows_cnt, период, формат даты).
Валидация YAML/compose/SQL/Markdown-ссылок и запуск pytest — в
[`.github/workflows/ci.yml`](.github/workflows/ci.yml) (jobs `validate` и `test-scripts`).
Правила `AGENTS.md` по-прежнему запрещают запуск Docker/psql/dbt при подготовке правок.
