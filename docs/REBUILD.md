# Пересоздание стенда bank_dwh_training

## Назначение

Документ описывает безопасное восстановление локального стенда. Не удаляйте
Docker volumes: существующие данные PostgreSQL, OpenMetadata и Superset должны
сохраниться.

Полное ручное восстановление выполняется в следующем порядке:

1. очистить Docker build cache;
2. подготовить папки Superset;
3. запустить PostgreSQL банка;
4. запустить OpenMetadata;
5. применить `Bases/04_metadata.sql`;
6. получить admin/bot-токен;
7. проверить или пересоздать database service PostgreSQL;
8. запустить PostgreSQL ingestion;
9. сгенерировать dbt artifacts;
10. запустить dbt ingestion;
11. выполнить DQ-тесты;
12. выполнить enrichment;
13. проверить Superset отдельно и восстановить manual UI/API настройки.

## Проверка дискового места и осторожная очистка

Перед запуском проверьте ресурсы:

```bash
df -h /
docker system df
docker builder prune -f
docker system df
```

Не используйте `docker system prune -a --volumes` и не удаляйте named volumes:
эта команда может удалить данные, которые должны сохраниться.

Для освобождения места безопасно сначала остановить тяжёлые контейнеры:

```bash
docker compose -f docker-compose.openmetadata.yml stop
docker compose -f docker-compose.training.yml stop superset
docker builder prune -f
docker image prune -f
```

`docker image prune -f` удаляет только dangling/неиспользуемые слои и не удаляет
помеченные образа. Явно удалять временные неиспользуемые теги можно только после
проверки `docker images`:

```bash
docker images
# Пример для образа, который был создан только для проверки:
docker rmi apache/superset:5.0.0
docker rmi apache/superset:6.0.0
```

Не удаляйте обязательные образы до нового pull/build:

- `postgres:15`;
- `postgres:16-alpine`;
- `elasticsearch:8.11.4`;
- `openmetadata/server:1.10.0`;
- кастомный `bank-dwh-training-openmetadata-ingestion:1.10.0`;
- `apache/superset:4.1.1` или собранный Superset image.

Основные потребители диска обычно:

- Docker images;
- Docker build cache;
- Docker OpenMetadata/Elasticsearch volumes;
- кэш пользователя `/home/codespace/.cache`;
- кэш pip/npm и временные файлы.

Замороженные файлы менять не требуется:

- `Bases/01_init_bank_dwh.sql`
- `Bases/02_tasks.md`
- `Bases/03_answers.sql`
- `docker-compose.training.yml`

## 1. Очистка Docker build cache

```bash
docker builder prune -f
```

Образы и volumes удалять не нужно.

## 2. Подготовить папки Superset

```bash
mkdir -p Superset/superset_data Superset/superset_logs
sudo chown -R 1000:1000 Superset/superset_data Superset/superset_logs
sudo chmod -R u+rwX,g+rwX,o+rwX Superset/superset_data Superset/superset_logs
```

Если команда `chown` недоступна или запрещена, используйте:

```bash
chmod -R 777 Superset/superset_data Superset/superset_logs
```

## 3. Запустить основной стек

```bash
docker compose -f docker-compose.training.yml up -d --build
docker compose -f docker-compose.training.yml ps
```

Ожидается:

- `bank-dwh-training` в состоянии `healthy`;
- `bank-dwh-superset` в состоянии `healthy`.

Для минимального потребления памяти запускайте слои поэтапно:

1. сначала только PostgreSQL банка;
2. затем OpenMetadata server, PostgreSQL метаданных и Elasticsearch;
3. Superset запускать отдельно и только если свободной RAM достаточно;
4. Airflow не запускать до того, как основной стенд стабилен.

Пример запуска PostgreSQL без пересборки остальных сервисов:

```bash
docker compose -f docker-compose.training.yml up -d postgres
docker compose -f docker-compose.openmetadata.yml up -d
docker compose -f docker-compose.training.yml up -d superset
```

## 4. Применить комментарии метаданных

```bash
docker exec -i bank-dwh-training \
  psql -U trainee -d bank_dwh_training \
  < Bases/04_metadata.sql
```

Для проверки PostgreSQL:

```bash
docker exec bank-dwh-training \
  psql -U trainee -d bank_dwh_training \
  -c "select 1;"
```

## 5. Запустить OpenMetadata

```bash
docker compose -f docker-compose.openmetadata.yml up -d
docker compose -f docker-compose.openmetadata.yml ps
```

Ожидаются `healthy` для OpenMetadata server и Elasticsearch.

Проверка API:

```bash
curl http://localhost:8585/api/v1/system/version
```

## 6. Получить admin-токен

Токен берётся через переменную окружения. Пароли не сохранять в Git.

```bash
export OM_JWT_TOKEN=$(curl -fsS -X POST \
  http://localhost:8585/api/v1/users/login \
  -H "Content-Type: application/json" \
  -d '{"email":"admin@open-metadata.org","password":"<ADMIN_PASSWORD_BASE64>"}' \
  | sed -E 's/.*"accessToken":"([^"]+)".*/\1/')
```

Вместо `<ADMIN_PASSWORD_BASE64>` используется base64-пароль admin.
Для демонстрационного стенда значение не фиксируется в документе.

Bot-токен можно выпустить через UI:

```text
Settings → Bots → ingestion-bot → Generate Token
```

Затем присвоить полученный токен переменной:

```bash
export OM_JWT_TOKEN="<BOT_OR_ADMIN_TOKEN>"
```

## 7. Проверить database service

Через API с admin-токеном:

```bash
curl -sS -H "Authorization: Bearer $OM_JWT_TOKEN" \
  http://localhost:8585/api/v1/services/databaseServices/name/bank_dwh_training
```

Корректные параметры:

- `hostPort`: `postgres:5432`;
- `database`: `bank_dwh_training`;
- `username`: `trainee`;
- пароль PostgreSQL банка используется только локально.

## 8. Запустить PostgreSQL ingestion

```bash
docker compose -f docker-compose.openmetadata.yml exec \
  -e OM_JWT_TOKEN="$OM_JWT_TOKEN" \
  openmetadata-ingestion \
  metadata ingest -c /ingestion/postgres_metadata.yaml
```

## 9. Сгенерировать dbt artifacts

В кастомном ingestion-контейнере:

```bash
docker compose -f docker-compose.openmetadata.yml exec openmetadata-ingestion \
  bash -lc "cd /dbt_project &&
  /home/airflow/.local/bin/dbt run --profiles-dir . &&
  /home/airflow/.local/bin/dbt test --profiles-dir . &&
  /home/airflow/.local/bin/dbt docs generate --profiles-dir ."
```

Проверить артефакты:

```bash
ls -lh dbt_project/target/{manifest.json,catalog.json,run_results.json}
```

Если артефакты уже существуют, шаг генерации можно пропустить.

## 10. Запустить dbt ingestion

```bash
docker compose -f docker-compose.openmetadata.yml exec \
  -e OM_JWT_TOKEN="$OM_JWT_TOKEN" \
  openmetadata-ingestion \
  metadata ingest -c /ingestion/dbt_metadata.yaml
```

## 10A. Проверить dbt lineage

Сначала получить admin-токен и определить table ID или использовать FQN:

```bash
curl -sS -H "Authorization: Bearer $OM_JWT_TOKEN" \
  "http://localhost:8585/api/v1/tables/name/bank_dwh_training.bank_dwh_training.dbt.dm_loan_daily" \
  -o /tmp/dbt_dm_loan_daily.json
```

Получить lineage через API:

```bash
TABLE_ID="<TABLE_ID>"
curl -sS -H "Authorization: Bearer $OM_JWT_TOKEN" \
  "http://localhost:8585/api/v1/lineage/table/$TABLE_ID?upstreamDepth=3&downstreamDepth=3"
```

Допустимый вариант API для таблицы по FQN:

```bash
curl -sS -H "Authorization: Bearer $OM_JWT_TOKEN" \
  "http://localhost:8585/api/v1/lineage/table/name/bank_dwh_training.bank_dwh_training.dbt.dm_loan_daily?upstreamDepth=3&downstreamDepth=3"
```

Текущая подтверждённая связь:

```text
dm.loan_daily → dbt.dm_loan_daily
```

Желаемая extended-chain:

```text
src.contracts  → dbt.stg_contracts  →
                                             dbt.dm_loan_daily → dm.loan_daily
src.payments   → dbt.stg_payments   →
```

Если рёбра от `src` отсутствуют, проверить binding rules в
`openmetadata/ingestion/dbt_metadata.yaml` и manifest:

```bash
ls -lh dbt_project/target/manifest.json dbt_project/target/catalog.json
ruby -rjson -e 'j=JSON.parse(File.read("dbt_project/target/manifest.json")); j["sources"].values.each{|n| puts [n["unique_id"],n["database"],n["schema"],n["identifier"]].join("|")}'
```

В dbt metadata workflow source nodes должны ссылаться на реальные FQN:

```text
bank_dwh_training.bank_dwh_training.src.contracts
bank_dwh_training.bank_dwh_training.src.payments
bank_dwh_training.bank_dwh_training.dm.loan_daily
```

## 11. Запустить DQ-тесты

```bash
docker compose -f docker-compose.openmetadata.yml exec \
  -e OM_JWT_TOKEN="$OM_JWT_TOKEN" \
  openmetadata-ingestion \
  metadata test -c /tests/loan_daily_tests.yaml
```

Демонстрационные дефекты витрины могут давать ожидаемый FAIL:

- `loan_daily_vs_abs_reconciliation`;
- простые row-count/null/non-negative тесты должны быть PASS;
- если возникает `No executable test suite`, тесты нужно привязать повторно
  через API или UI.

## 12. Применить enrichment

Dry-run:

```bash
export OM_JWT_TOKEN="<BOT_OR_ADMIN_TOKEN>"
export OM_API_URL=http://localhost:8585/api
python scripts/enrich_metadata.py --dry-run
```

Применение после проверки dry-run:

```bash
python scripts/enrich_metadata.py
```

Ожидаемые изменения:

- domain для схем `src`, `dds`, `dm`;
- owner `data-engineering` или `analytics`;
- Tier1 для `dm.loan_daily`;
- PII для `src.clients`.

## 13. Проверить Superset

```bash
curl -I http://localhost:8088/health
curl http://localhost:8088/health
```

Проверить подключение PostgreSQL в UI:

```text
postgresql+psycopg2://trainee:trainee@postgres:5432/bank_dwh_training
```

Пароль и токены не коммитить в Git.

## 14. Восстановить ручные настройки, сделанные через UI/API

Если database service был пересоздан через API, сохранить проверяемую конфигурацию:

```bash
curl -sS -H "Authorization: Bearer $OM_JWT_TOKEN" \
  http://localhost:8585/api/v1/services/databaseServices/name/bank_dwh_training
```

Через UI могут дополнительно требоваться:

- создание или привязка owner-аккаунтов `data-engineering` и `analytics`;
- привязка executable TestSuite к четырём TestCase;
- создание/обновление domain и tags;
- проверка/регистрация dbt lineage для `dm_loan_daily`.

Для простых DQ TestCase при наличии ошибки
`No executable test suite` выполнить повторный TestSuite workflow:

```bash
docker compose -f docker-compose.openmetadata.yml exec \
  -e OM_JWT_TOKEN="$OM_JWT_TOKEN" \
  openmetadata-ingestion \
  metadata test -c /tests/loan_daily_tests.yaml
```

## 15. Особенности, которые требуют ручной проверки

### Superset metadata database

Фактическая БД Superset содержит Alembic revision
`4b2a8c9d3e1f`. Резервная копия нужна до смены Superset-кода:

```bash
cp -p Superset/superset_data/superset.db \
  Superset/superset_data/superset.db.backup-$(date +%Y%m%d)
```

Перед изменением image проверьте миграционный head:

```bash
docker exec bank-dwh-superset superset db heads
docker exec bank-dwh-superset superset db current
```

Не используйте `down -v` для Superset и не удаляйте
`Superset/superset_data/superset.db`. Совместимость конкретного Superset
tag проверяется сначала на временной копии БД, а не в рабочем volume.

Если Superset 4.1.1 не содержит старую revision, не применяйте blind
`superset db upgrade` до определения исходной/совместимой версии Superset.
Варианты:

#### Сценарий A: сохранить старую Superset БД

Определить исходную версию по дампу SQLite или резервной копии:

```bash
sqlite3 Superset/superset_data/superset.db \
  "select version_num from alembic_version;"
```

Если revision известна, сопоставить её с migration scripts исходного образа.
Порядок проверки совместимости:

```bash
docker exec bank-dwh-superset superset db heads
docker exec bank-dwh-superset superset db current
docker exec bank-dwh-superset superset db history
```

Только после проверки совместимости можно применить миграцию рабочей БД:

```bash
docker exec bank-dwh-superset superset db upgrade
```

Если 4.1.1 не содержит revision, варианты:

- запустить Superset образ той версии, с которой создана БД;
- сначала мигрировать БД через промежуточную совместимую версию;
- проверить 5.x/6.x только на временной копии БД;
- не удалять существующую БД до получения рабочего результата.

#### Сценарий B: чистый demo-профиль

Создать отдельную SQLite БД для Superset и не менять рабочую БД:

```bash
mkdir -p Superset/superset_demo
cp /dev/null Superset/superset_demo/superset.db.demo
```

Добавить отдельный config-файл только при явной необходимости:

```python
# Superset/superset_config_demo.py
SQLALCHEMY_DATABASE_URI = "sqlite:////app/superset_home_demo/superset.db.demo"
SECRET_KEY = "<DEMO_SUPERSET_SECRET_KEY>"
```

Пример переменных для отдельного контейнера или отдельного compose override:

```bash
SUPERSET_CONFIG_PATH=/app/superset_config_demo.py
SQLALCHEMY_DATABASE_URI=sqlite:////app/superset_home_demo/superset.db.demo
```

Реальные secret key и пароли не помещать в Git.
Рабочая БД `Superset/superset_data/superset.db` при этом остаётся без изменений.

Создание отдельной БД не должно удалять существующую копию.

### OpenMetadata TestSuite

Проверить TestCase и executable suite через UI или API:

```text
Databases → bank_dwh_training → dm.loan_daily → Data Quality
```

Три простых TestCase (`row_count`, `report_date_not_null`,
`balance_amount_non_negative`) привязываются к существующему executable suite.
Если workflow сообщает `No executable test suite`, повторно создайте suite или
переименуйте существующий несуществующий suite по API/UI.

### dbt owners и enrichment

Сущности `trainee` и `analytics` могут отсутствовать в OpenMetadata.
dbt ingestion выдаст owner warnings, но сам lineage workflow может завершиться
Success. Для применения owners сначала создайте team/user через UI/API.
