from datetime import datetime

from airflow import DAG
from airflow.operators.bash import BashOperator


with DAG(
    dag_id="bank_dwh_pipeline",
    description="Запуск dbt-моделей и ingestion метаданных",
    schedule_interval="@daily",
    start_date=datetime(2026, 1, 1),
    catchup=False,
    tags=["bank-dwh", "dbt", "openmetadata"],
) as dag:
    # profiles.yml лежит в dbt_project/ (в контейнере — /opt/airflow/dbt),
    # поэтому --profiles-dir указывает на корень dbt-проекта.
    dbt_run = BashOperator(
        task_id="dbt_run",
        bash_command=(
            "dbt run --project-dir /opt/airflow/dbt "
            "--profiles-dir /opt/airflow/dbt"
        ),
    )

    dbt_test = BashOperator(
        task_id="dbt_test",
        bash_command=(
            "dbt test --project-dir /opt/airflow/dbt "
            "--profiles-dir /opt/airflow/dbt"
        ),
    )

    # TODO: образ apache/airflow:2.10.0 НЕ содержит CLI `metadata`
    # (пакет openmetadata-ingestion) и dbt-postgres, а docker.sock в
    # контейнер не смонтирован — поэтому выполнить `docker exec` из
    # задачи нельзя. Пока задача проверяет наличие CLI и завершается
    # с понятным сообщением вместо `command not found`.
    # Варианты решения:
    #   1) собрать кастомный образ Airflow с dbt-postgres и
    #      openmetadata-ingestion (тогда эта задача заработает как есть);
    #   2) смонтировать /var/run/docker.sock и docker CLI и заменить команду
    #      на `docker exec openmetadata-ingestion metadata ingest ...`;
    #   3) запускать ingestion вручную командами из openmetadata/README.md.
    om_ingest = BashOperator(
        task_id="om_ingest",
        bash_command=(
            "if ! command -v metadata >/dev/null 2>&1; then "
            "echo 'TODO: metadata CLI отсутствует в образе Airflow — "
            "см. airflow/dags/bank_dwh_pipeline.py и openmetadata/README.md'; "
            "exit 1; "
            "fi; "
            "metadata ingest -c /ingestion/postgres_metadata.yaml"
        ),
    )

    # Порядок задач: если dbt_test завершился FAIL, downstream-задачи
    # (включая om_ingest) не запускаются — публикация метаданных останавливается,
    # инцидент разбирается по docs/INCIDENT_PLAYBOOK.md.
    # TODO: при необходимости добавить алерт/уведомление владельца при FAIL
    # dbt_test (требует проверки в Docker).
    dbt_run >> dbt_test >> om_ingest
