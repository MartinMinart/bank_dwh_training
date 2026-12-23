from datetime import datetime, timedelta
from airflow import DAG
from airflow.providers.postgres.operators.postgres import PostgresOperator
from airflow.operators.dummy import DummyOperator

default_args = {
    'owner': 'artur',
    'depends_on_past': False,
    'start_date': datetime(2024, 1, 1),
    'retries': 1,
    'retry_delay': timedelta(minutes=5),
}

dag = DAG(
    'credit_risk_monitoring',
    default_args=default_args,
    description='Мониторинг кредитного риска МСБ',
    schedule_interval='@daily',
    catchup=False,
    tags=['credit', 'risk'],
)

# ===== СТАРТ =====
start = DummyOperator(task_id='start', dag=dag)

# ===== ЗАДАЧИ ПРОВЕРКИ =====
check_borrowers = PostgresOperator(
    task_id='check_borrowers_count',
    postgres_conn_id='postgres_default',
    sql='SELECT COUNT(*) FROM borrowers;',
    dag=dag,
)

check_loans = PostgresOperator(
    task_id='check_loans_count',
    postgres_conn_id='postgres_default',
    sql='SELECT COUNT(*) FROM loans;',
    dag=dag,
)

# ===== НОВЫЕ АНАЛИТИЧЕСКИЕ ЗАДАЧИ =====

# 1. Доля просроченных кредитов
check_default_rate = PostgresOperator(
    task_id='check_default_rate',
    postgres_conn_id='postgres_default',
    sql="""
        SELECT 
            ROUND(
                (SUM(CASE WHEN status = 'defaulted' THEN 1 ELSE 0 END)::float / COUNT(*)) * 100, 
                2
            ) as default_rate
        FROM loans;
    """,
    dag=dag,
)

# 2. Качество платежей (процент оплаченных)
check_payment_quality = PostgresOperator(
    task_id='check_payment_quality',
    postgres_conn_id='postgres_default',
    sql="""
        SELECT 
            ROUND(AVG(CASE WHEN paid_date IS NOT NULL THEN 1 ELSE 0 END) * 100, 2) as payment_rate
        FROM payments;
    """,
    dag=dag,
)

# 3. Топ-5 отраслей с наибольшим риском (дополнительно, для практики)
check_top_risk_industries = PostgresOperator(
    task_id='check_top_risk_industries',
    postgres_conn_id='postgres_default',
    sql="""
        SELECT 
            b.industry,
            COUNT(l.loan_id) as total_loans,
            SUM(CASE WHEN l.status = 'defaulted' THEN 1 ELSE 0 END) as defaulted_loans,
            ROUND((SUM(CASE WHEN l.status = 'defaulted' THEN 1 ELSE 0 END)::float / COUNT(*)) * 100, 2) as default_rate
        FROM loans l
        JOIN borrowers b ON l.borrower_id = b.borrower_id
        GROUP BY b.industry
        ORDER BY default_rate DESC
        LIMIT 5;
    """,
    dag=dag,
)

# ===== ФИНИШ =====
end = DummyOperator(task_id='end', dag=dag)

# ===== ПОРЯДОК ВЫПОЛНЕНИЯ =====
start >> [check_borrowers, check_loans] >> check_default_rate >> check_payment_quality >> check_top_risk_industries >> end
