# dbt-проект bank_dwh_training

Локальный запуск из каталога репозитория:

```bash
cd dbt_project
dbt run --profiles-dir .
dbt test --profiles-dir .
```

Файл `profiles.yml` подключается к PostgreSQL-сервису `postgres:5432`
с пользователем `trainee` и схемой `dbt`.
