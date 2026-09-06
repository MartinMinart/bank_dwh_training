# ER-диаграмма — bank_dwh_training

> Связи ниже — **логические**, не констрейнты уровня БД. В `01_init_bank_dwh.sql`
> объявлены только `PRIMARY KEY`, ни одного `FOREIGN KEY`/`REFERENCES` нет —
> это осознанно, чтобы существовали orphan-записи (см. задачу 16 в `02_tasks.md`).
> Диаграмма показывает, как таблицы связаны по смыслу и как их обычно джойнят.

## Как читать

- `||--o{` — один-ко-многим (слева ровно одна строка, справа ноль и более).
- `PK` — первичный ключ (объявлен в DDL).
- `FK*` — "логический" внешний ключ (по смыслу, но не объявлен в БД).
- Три блока ниже = три схемы: `src` (источники), `dds` (согласованный слой), `dm` (витрина).

```mermaid
erDiagram
    %% ---------- SRC: источники ----------
    CLIENTS {
        bigint client_id PK
        text source_system
        text full_name
        text segment
        date birth_date
        text region_code
        timestamp updated_at
    }

    PRODUCTS {
        int product_id PK
        text product_name
        text product_group
        text currency_code
        numeric base_rate
    }

    BRANCHES {
        int branch_id PK
        text branch_name
        text region_code
    }

    CONTRACTS {
        bigint contract_id PK
        text contract_number
        bigint client_id "FK*"
        int product_id "FK*"
        int branch_id "FK*"
        date issue_date
        text status
        numeric loan_amount
        text currency_code
        timestamp updated_at
    }

    CONTRACT_VERSIONS {
        bigint contract_id "FK*"
        text status
        numeric loan_amount
        timestamp version_date
        timestamp load_date
    }

    PAYMENTS {
        bigint payment_id PK
        bigint contract_id "FK*"
        date payment_date
        date due_date
        numeric amount
        text payment_status
    }

    DAILY_BALANCES {
        date balance_date "PK part"
        bigint contract_id "PK part / FK*"
        numeric balance_amount
        int overdue_days
        numeric overdue_amount
        numeric interest_rate
    }

    ABS_BALANCES {
        date balance_date
        bigint contract_id "FK*"
        numeric balance_amount
    }

    COLLECTIONS {
        bigint contract_id "FK*"
        text stage
        int overdue_days_at_stage
        date promise_to_pay_date
        numeric promise_amount
        text contact_result
        timestamp updated_at
    }

    GL_BALANCES {
        date gl_date
        bigint contract_id "FK*"
        text gl_account
        numeric balance_amount
    }

    %% ---------- DDS: согласованный слой ----------
    DIM_CLIENT {
        bigint customer_sk PK
        text customer_bk
        bigint source_client_id "FK*"
        text full_name
        text segment
        date valid_from
        date valid_to
        boolean is_current
    }

    DIM_PRODUCT {
        int product_id PK
        text product_name
        text product_group
    }

    DIM_BRANCH {
        int branch_id PK
        text branch_name
    }

    DIM_CONTRACT {
        bigint contract_sk PK
        bigint contract_id "FK*"
        bigint client_id
        int product_id
        int branch_id
        date valid_from
        date valid_to
        boolean is_current
    }

    %% ---------- DM: витрина ----------
    LOAN_DAILY {
        date report_date
        bigint contract_id "FK*"
        bigint client_id
        int product_id
        int branch_id
        numeric balance_amount
        int overdue_days
        numeric overdue_amount
    }

    %% ---------- Связи src ----------
    CLIENTS ||--o{ CONTRACTS : "клиент оформил"
    PRODUCTS ||--o{ CONTRACTS : "по продукту"
    BRANCHES ||--o{ CONTRACTS : "в филиале"
    CONTRACTS ||--o{ CONTRACT_VERSIONS : "версии договора"
    CONTRACTS ||--o{ PAYMENTS : "платежи по договору"
    CONTRACTS ||--o{ DAILY_BALANCES : "ежедневный остаток"
    CONTRACTS ||--o{ ABS_BALANCES : "остаток по ABS"
    CONTRACTS ||--o{ COLLECTIONS : "может быть в работе (не у всех)"
    CONTRACTS ||--o{ GL_BALANCES : "проводка в ГК"

    %% ---------- Связи src -> dds ----------
    CLIENTS ||--o{ DIM_CLIENT : "источник для SCD2"
    PRODUCTS ||--o{ DIM_PRODUCT : "копия справочника"
    BRANCHES ||--o{ DIM_BRANCH : "копия справочника"
    CONTRACTS ||--o{ DIM_CONTRACT : "источник"

    %% ---------- Связи -> dm ----------
    CONTRACTS ||--o{ LOAN_DAILY : "попадает в витрину (не все — anti-join)"
    DAILY_BALANCES ||--o| LOAN_DAILY : "остаток на 2026-08-31"
```

## Важный нюанс архитектуры (хороший вопрос на собеседовании)

`dm.loan_daily` в этом тренажёре строится **напрямую из `src`**
(`daily_balances JOIN contracts`), **минуя `dds`**:

```sql
FROM src.daily_balances b
JOIN src.contracts c ON c.contract_id = b.contract_id
```

В реальном проекте это считается упрощением/анти-паттерном — правильно,
чтобы витрина строилась из `dds` (уже согласованного, с историей и SCD2),
а не напрямую из сырых источников. Здесь это сделано намеренно для
простоты тренажёра. Если на собеседовании спросят «а откуда должна брать
данные ваша витрина» — это ровно та развилка, которую стоит проговорить.

## Как открыть

- **В Obsidian** — просто открой файл, mermaid-блок отрендерится сам (плагин не нужен).
- **На GitHub** — тоже рендерится нативно прямо в превью `.md`-файла.
- **Живой вариант с реальными данными** — DBeaver: подключись по данным из README
  (`localhost:55432`), правой кнопкой на базу → **ER Diagram**, чтобы свериться,
  что фактическая структура совпадает с этой схемой.
