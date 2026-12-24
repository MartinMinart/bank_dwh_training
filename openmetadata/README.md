# OpenMetadata в проекте bank_dwh_training

Слой метаданных для тренировочной базы: каталог таблиц и колонок, ingestion из
PostgreSQL, DQ-тесты витрины `dm.loan_daily` и lineage между слоями.

Стек живёт в отдельном файле `docker-compose.openmetadata.yml` и **не меняет**
`docker-compose.training.yml` и SQL-скрипты инициализации.

DQ-требования («требование → правило → тест → инцидент») —
[docs/DQ_REGISTRY.md](../docs/DQ_REGISTRY.md), действия при FAIL —
[docs/INCIDENT_PLAYBOOK.md](../docs/INCIDENT_PLAYBOOK.md), формальный контракт
витрины — [contracts/dm_loan_daily.yaml](../contracts/dm_loan_daily.yaml).

## Состав

| Файл | Назначение |
|------|------------|
| `docker-compose.openmetadata.yml` | OpenMetadata 1.10.0: postgres метаданных, Elasticsearch, сервер, one-shot миграция, контейнер ingestion |
| `openmetadata/ingestion/postgres_metadata.yaml` | Workflow ingestion метаданных из `bank_dwh_training` (схемы `src`, `dds`, `dm`) |
| `openmetadata/tests/loan_daily_tests.yaml` | TestSuite для `dm.loan_daily`: row count, not null, границы суммы, кастомная сверка с `src.abs_balances` |
| `Bases/04_metadata.sql` | `COMMENT ON` для схем, таблиц и колонок — попадают в каталог как Description |

## Требования

- Docker Desktop с Docker Compose v2.
- Свободный порт `8585` на хосте (UI/API OpenMetadata).
- Поднятый основной стек: контейнер `bank-dwh-training` (postgres) и его сеть
  `bank_dwh_training_default`.

> Сеть: в `docker-compose.training.yml` сеть явно не объявлена, поэтому проект
> использует свою default-сеть `bank_dwh_training_default`. В
> `docker-compose.openmetadata.yml` ключ `bank-dwh-net` ссылается на неё как на
> external-сеть. Если проект переименован (другая папка), поправьте `name:` в
> разделе `networks`.

## 1. Поднять стек

```bash
# 1.1. Основной стек (нужен контейнер postgres и его сеть)
docker compose -f docker-compose.training.yml up -d

# 1.2. OpenMetadata
docker compose -f docker-compose.openmetadata.yml up -d

# 1.3. Проверить состояние
docker compose -f docker-compose.openmetadata.yml ps
```

Ожидаемое состояние: `openmetadata-postgres` и `openmetadata-elasticsearch` —
`healthy`, `openmetadata-migrate` — `exited (0)`,
`openmetadata-server` — `healthy`, `openmetadata-ingestion` — `running`.

Первый запуск занимает несколько минут: скачиваются образы, Elasticsearch
стартует ~30–60 секунд, затем выполняется миграция схемы.

## 2. Залить комментарии к таблицам и колонкам

`Bases/04_metadata.sql` содержит только `COMMENT ON` (данные не меняются) и
идемпотентен — его можно запускать повторно. Комментарии попадают в каталог
OpenMetadata как Description при ingestion.

```bash
docker exec -i bank-dwh-training psql -U trainee -d bank_dwh_training < Bases/04_metadata.sql
```

> TODO: скрипт не подключён к `/docker-entrypoint-initdb.d`, потому что
> `docker-compose.training.yml` менять нельзя. Запускайте его вручную (или
> добавьте в свою автоматизацию).

## 3. Получить JWT-токен

Ingestion и DQ-тесты ходят в API OpenMetadata по JWT. Токен передаётся в YAML
через переменную окружения `OM_JWT_TOKEN`.

Способ 1 — через API (пароль в теле запроса передаётся в base64:
`admin` → `YWRtaW4=`):

```bash
curl -s -X POST http://localhost:8585/api/v1/users/login \
  -H "Content-Type: application/json" \
  -d '{"email":"admin@open-metadata.org","password":"YWRtaW4="}'
```

Из ответа взять поле `accessToken`:

```bash
export OM_JWT_TOKEN=$(curl -s -X POST http://localhost:8585/api/v1/users/login \
  -H "Content-Type: application/json" \
  -d '{"email":"admin@open-metadata.org","password":"YWRtaW4="}' \
  | sed -E 's/.*"accessToken":"([^"]+)".*/\1/')
```

Способ 2 — через UI: **Settings → Bots → ingestion-bot → Generate Token**.

> TODO: в PowerShell аналог `export` — `$env:OM_JWT_TOKEN = "..."`.
> Токен живёт ограниченное время; при ошибке 401 получите новый.

## 4. Запустить ingestion метаданных

```bash
docker compose -f docker-compose.openmetadata.yml exec \
  -e OM_JWT_TOKEN="$OM_JWT_TOKEN" \
  openmetadata-ingestion metadata ingest -c /ingestion/postgres_metadata.yaml
```

Что произойдёт: в каталоге появится сервис **bank_dwh_training** с базой
`bank_dwh_training` и схемами `src`, `dds`, `dm` (таблицы, колонки, типы,
комментарии из `Bases/04_metadata.sql`).

Проверка в UI: **Databases → bank_dwh_training → bank_dwh_training → dm → loan_daily**.

> TODO: если в каталоге оказались не все три схемы (или лишние), проверьте
> `schemaFilterPattern.includes` в `openmetadata/ingestion/postgres_metadata.yaml`:
> в PostgreSQL-коннекторе имя схемы может быть как `dm`, так и
> `bank_dwh_training.dm`. В файле перечислены оба варианта.

## 5. Запустить DQ-тесты

```bash
docker compose -f docker-compose.openmetadata.yml exec \
  -e OM_JWT_TOKEN="$OM_JWT_TOKEN" \
  openmetadata-ingestion metadata test -c /tests/loan_daily_tests.yaml
```

Тесты в `openmetadata/tests/loan_daily_tests.yaml`:

| Тест | Что проверяет |
|------|---------------|
| `loan_daily_row_count_min_1` | в витрине минимум 1 строка (`tableRowCountToBeBetween`, min = 1) |
| `loan_daily_report_date_not_null` | `report_date` без NULL (`columnValuesToBeNotNull`) |
| `loan_daily_balance_amount_non_negative` | `balance_amount >= 0` (`columnValuesToBeBetween`, min = 0) |
| `loan_daily_vs_abs_reconciliation` | кастомный SQL: сверка `dm.loan_daily` с `src.abs_balances` (дубли, пропуски, расхождение суммы; защита от пустого ABS — строка-нарушение `ABS пуст`) |

> Учебный момент: в витрине намеренно оставлены дефекты (удалены строки
> `contract_id % 257 = 0`, продублированы `contract_id % 503 = 0`, в ABS есть
> расхождение +250 для `contract_id % 113 = 0`). Поэтому тесты row count и
> сверки **должны падать** — это и есть демонстрация DQ. Задача тренировки:
> найти причины падений SQL-запросами и объяснить их.

Кастомный SQL-тест устроен так: запрос возвращает **нарушения**, тест проходит,
если строк не больше порога (`strategy: ROWS`, `operator: "<="`, `threshold: "0"`).

## 6. Где смотреть результат

- UI: <http://localhost:8585>
- Логин: `admin@open-metadata.org` / `admin`
- Каталог: **Databases → bank_dwh_training → bank_dwh_training → dm → loan_daily**
- Результаты тестов: карточка таблицы → вкладка **Data Quality**
- Lineage: карточка таблицы → вкладка **Lineage** (рёбра dbt-моделей
  появляются после `metadata ingest -c /ingestion/dbt_metadata.yaml`,
  см. README.md §8 и TODO ниже)

## Остановка и очистка

```bash
# Остановить стек OpenMetadata (данные метаданных сохраняются в volumes)
docker compose -f docker-compose.openmetadata.yml down

# Полный сброс метаданных OpenMetadata (удаляет volumes om_pg_data, om_es_data)
docker compose -f docker-compose.openmetadata.yml down -v
```

Команда `down -v` **не** затрагивает тренировочную базу: у неё свой volume
`bank_dwh_training_data` в `docker-compose.training.yml`.

## Диагностика

| Симптом | Что проверить |
|---------|---------------|
| `network bank_dwh_training_default not found` | не поднят основной стек: `docker compose -f docker-compose.training.yml up -d` |
| `openmetadata-migrate` завершился с ошибкой | `docker compose -f docker-compose.openmetadata.yml logs openmetadata-migrate`; чаще всего — несовместимость образа postgres (см. TODO в compose) |
| `openmetadata-server` не становится healthy | `docker compose -f docker-compose.openmetadata.yml logs openmetadata-server`; подождать 1–2 минуты после миграции |
| `401 Unauthorized` при ingestion | истёк или не передан `OM_JWT_TOKEN` (шаг 3) |
| `Connection refused` к `postgres:5432` | контейнер `bank-dwh-training` не запущен или сеть не совпадает |
| В каталоге нет таблиц | проверьте фильтр схем и логи ingestion |

## TODO и открытые вопросы

- TODO: команды в этом README **не проверялись запуском** — по правилам задачи
  Docker не запускается. Первый реальный запуск может потребовать правок.
- TODO: образы взяты как `openmetadata/server:1.10.0` и
  `openmetadata/ingestion:1.10.0` (Docker Hub, теги существуют). Официальный
  quickstart 1.10.0 использует `docker.getcollate.io/openmetadata/...` —
  при проблемах с загрузкой заменить на них (правка только compose-файла).
- TODO: официальный quickstart использует образ
  `docker.getcollate.io/openmetadata/postgresql:1.10.0` для метаданных; здесь
  по SPEC взят `postgres:16-alpine` с явными пользователем и БД.
- TODO: контейнер `openmetadata-ingestion` держится «спящим» (`sleep infinity`),
  потому что полноценный Airflow в тренировочный стек не входит. Пайплайны из
  UI (расписание ingestion) в таком режиме не работают — запуск только через
  `docker compose exec`.
- TODO: lineage через dbt-коннектор (`openmetadata/ingestion/dbt_metadata.yaml`)
  и обогащение каталога (`scripts/enrich_metadata.py`) добавлены, но не
  проверялись запуском. Полный lineage `src` → `dds` → `dm` требует
  dbt-моделей для слоя `dds` (сейчас dbt покрывает `stg_contracts`,
  `stg_payments`, `dm_loan_daily`); связи dbt-моделей привязываются к таблицам
  каталога после ingestion.
- TODO: в SPEC.md имена колонок `total_amount` и `report_date` для
  `src.abs_balances` не совпадают с реальной схемой (`balance_amount`,
  `balance_date`). В файлах использованы фактические имена.
