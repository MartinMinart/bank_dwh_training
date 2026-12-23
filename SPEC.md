# SPEC.md — спецификация доработки

## Цель
Добавить в bank_dwh_training слой OpenMetadata:
каталог метаданных, ingestion из PostgreSQL, DQ-тесты, lineage.

## Файлы, которые нужно создать

### 1. docker-compose.openmetadata.yml
Сервисы:
- openmetadata-postgres: postgres:16-alpine, volume om_pg_data
- openmetadata-elasticsearch: elasticsearch:8.11.4,
  ES_JAVA_OPTS="-Xms512m -Xmx512m", volume om_es_data
- openmetadata-server: openmetadata/server:1.10.0, порт 8585:8585,
  OPENMETADATA_HEAP_OPTS="-Xmx1G -Xms1G"
- openmetadata-migrate: openmetadata/server:1.10.0, command migrate
- openmetadata-ingestion: openmetadata/ingestion:1.10.0
Сеть: bank-dwh-net (общая с существующим postgres).
Не публиковать порты внутренних БД наружу.

### 2. Bases/04_metadata.sql
COMMENT ON TABLE/COLUMN для:
- src.contracts (contract_id, amount)
- src.payments (payment_id, amount, payment_date)
- src.abs_balances (report_date, total_amount)
- dm.loan_daily (report_date, total_amount)
Плюс комментарии к схемам src, dds, dm.

### 3. openmetadata/ingestion/postgres_metadata.yaml
source: postgres, serviceName: bank_dwh_training,
hostPort: postgres:5432, database: bank_dwh_training,
schemaFilterPattern.includes: [src, dds, dm],
sink: metadata-rest,
workflowConfig.openMetadataServerConfig.hostPort:
  http://openmetadata-server:8585/api

### 4. openmetadata/tests/loan_daily_tests.yaml
TestSuite для postgres.bank_dwh_training.dm.loan_daily:
- tableRowCountToBeBetween (min=1)
- columnValuesToBeNotNull (report_date)
- columnValuesToBeBetween (total_amount, min=0)
- кастомный SQL-тест: сверка dm.loan_daily с src.abs_balances
  (запрос должен выбирать нарушения; 0 строк = pass)

### 5. openmetadata/README.md
- Как поднять: docker compose -f docker-compose.openmetadata.yml up -d
- Как запустить ingestion:
  docker compose ... exec openmetadata-ingestion metadata ingest -c /ingestion/postgres_metadata.yaml
- Как запустить tests:
  docker compose ... exec openmetadata-ingestion metadata test -c /tests/loan_daily_tests.yaml
- UI: http://localhost:8585 (admin@open-metadata.org / admin)
- Где смотреть: Databases → bank_dwh_training → dm.loan_daily → Data Quality

### 6. README.md (корневой)
Добавить раздел «OpenMetadata» со ссылкой на openmetadata/README.md.

## Ограничения
- Не менять существующие файлы, кроме README.md.
- Не запускать Docker.
- Версии образов закрепить, не latest.