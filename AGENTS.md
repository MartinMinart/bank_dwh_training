# AGENTS.md — правила для агента

## Что можно
- Создавать новые файлы в репозитории.
- Дополнять README.md новыми разделами.
- Проверять YAML через `python -c "import yaml; yaml.safe_load(open('...'))"`.

## Что нельзя
- Запускать `docker`, `docker compose`, `psql`, `python`, `pip`, `airflow`, `dbt`.
- Менять `docker-compose.training.yml`, `Bases/01_init_bank_dwh.sql`,
  `Bases/02_tasks.md`, `Bases/03_answers.sql`.
- Удалять существующие файлы.
- Использовать `latest` в образах Docker.

## Стиль
- Комментарии в новых файлах — на русском.
- YAML — с отступами 2 пробела.
- SQL — с `COMMENT ON` для таблиц и колонок.
- Если не уверен — оставь `# TODO: ...` и не угадывай.

## Контекст
- Проект: тренировочная PostgreSQL-база bank_dwh_training.
- Слои: src → dds → dm.
- Цель: добавить OpenMetadata (каталог, ingestion, DQ-тесты, lineage).
- Образцы из других проектов — в `examples/`.