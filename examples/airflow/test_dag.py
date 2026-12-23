from datetime import datetime, timedelta
from airflow import DAG
from airflow.providers.postgres.operators.postgres import PostgresOperator

default_args = {
    'owner': 'artur',
    'depends_on_past': False,
    'start_date': datetime(2024, 1, 1),
    'retries': 1,
    'retry_delay': timedelta(minutes=5),
}

dag = DAG(
    'credit_risk_check',
    default_args=default_args,
    description='Проверка данных кредитного риска',
    schedule_interval='@daily',
    catchup=False,
)

check_data = PostgresOperator(
    task_id='check_borrowers_count',
    postgres_conn_id='postgres_default',
    sql='SELECT COUNT(*) FROM borrowers;',
    dag=dag,
)
