# dbt-проект bank_dwh_training

Локальный запуск из каталога репозитория:

```bash
cd dbt_project
dbt run --profiles-dir .
dbt test --profiles-dir .
```

Файл `profiles.yml` подключается к PostgreSQL-сервису `postgres:5432`
с пользователем `trainee` и схемой `dbt`.

Для OpenMetadata используйте кастомный образ
`openmetadata/Dockerfile.ingestion`:

```bash
docker compose -f docker-compose.openmetadata.yml build openmetadata-ingestion
docker compose -f docker-compose.openmetadata.yml up -d openmetadata-ingestion

docker compose -f docker-compose.openmetadata.yml exec openmetadata-ingestion \
  bash -lc "cd /dbt_project &&
  /home/airflow/.local/bin/dbt run --profiles-dir . &&
  /home/airflow/.local/bin/dbt test --profiles-dir . &&
  /home/airflow/.local/bin/dbt docs generate --profiles-dir ."
```

Проверено 24.12.2026:

- dbt-core 1.10.8;
- dbt-postgres 1.9.0;
- 3 модели успешно созданы;
- 14 dbt-тестов прошли;
- manifest/catalog/run_results сгенерированы.
