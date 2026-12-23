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
    dbt_run = BashOperator(
        task_id="dbt_run",
        bash_command="cd /opt/airflow/dbt && dbt run --profiles-dir /opt/airflow/dbt",
    )

    dbt_test = BashOperator(
        task_id="dbt_test",
        bash_command="cd /opt/airflow/dbt && dbt test --profiles-dir /opt/airflow/dbt",
    )

    # TODO: образ Airflow не содержит OpenMetadata ingestion CLI.
    # Перед запуском om_ingest нужно установить metadata или добавить
    # отдельный контейнер/образ с этим CLI и примонтированным config.
    om_ingest = BashOperator(
        task_id="om_ingest",
        bash_command="metadata ingest -c /ingestion/postgres_metadata.yaml",
    )

    dbt_run >> dbt_test >> om_ingest
