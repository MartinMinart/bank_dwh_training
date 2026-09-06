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

```mermaid
erDiagram
    %% ---------- SRC: источники ----------
    КЛИЕНТЫ {
        bigint id_клиента PK
        text система_источник
        text полное_имя
        text сегмент
        date дата_рождения
        text код_региона
        timestamp дата_обновления
    }

    ПРОДУКТЫ {
        int id_продукта PK
        text название_продукта
        text группа_продуктов
        text код_валюты
        numeric базовая_ставка
    }

    ФИЛИАЛЫ {
        int id_филиала PK
        text название_филиала
        text код_региона
    }

    ДОГОВОРЫ {
        bigint id_договора PK
        text номер_договора
        bigint id_клиента "FK*"
        int id_продукта "FK*"
        int id_филиала "FK*"
        date дата_выдачи
        text статус
        numeric сумма_кредита
        text код_валюты
        timestamp дата_обновления
    }

    ВЕРСИИ_ДОГОВОРОВ {
        bigint id_договора "FK*"
        text статус
        numeric сумма_кредита
        timestamp дата_версии
        timestamp дата_загрузки
    }

    ПЛАТЕЖИ {
        bigint id_платежа PK
        bigint id_договора "FK*"
        date дата_платежа
        date плановая_дата
        numeric сумма
        text статус_платежа
    }

    ЕЖЕДНЕВНЫЕ_ОСТАТКИ {
        date дата_остатка
        bigint id_договора "FK*"
        numeric сумма_остатка
        int дни_просрочки
        numeric сумма_просрочки
        numeric процентная_ставка
    }

    ОСТАТКИ_ПО_АБС {
        date дата_остатка
        bigint id_договора "FK*"
        numeric сумма_остатка
    }

    ВЗЫСКАНИЕ {
        bigint id_договора "FK*"
        text этап
        int дни_просрочки_на_этапе
        date обещанная_дата_платежа
        numeric обещанная_сумма
        text результат_контакта
        timestamp дата_обновления
    }

    ГЛАВНАЯ_КНИГА {
        date дата_проводки
        bigint id_договора "FK*"
        text счет_гк
        numeric сумма_остатка
    }

    %% ---------- DDS: согласованный слой ----------
    ИЗМ_КЛИЕНТ {
        bigint суррогатный_ключ PK
        text бизнес_ключ
        bigint id_клиента_из_источника "FK*"
        text полное_имя
        text сегмент
        date действует_с
        date действует_по
        boolean текущая_версия
    }

    ИЗМ_ПРОДУКТ {
        int id_продукта PK
        text название_продукта
        text группа_продуктов
    }

    ИЗМ_ФИЛИАЛ {
        int id_филиала PK
        text название_филиала
    }

    ИЗМ_ДОГОВОР {
        bigint суррогатный_ключ PK
        bigint id_договора "FK*"
        bigint id_клиента
        int id_продукта
        int id_филиала
        date действует_с
        date действует_по
        boolean текущая_версия
    }

    %% ---------- DM: витрина ----------
    ВИТРИНА_КРЕДИТОВ {
        date дата_отчета
        bigint id_договора "FK*"
        bigint id_клиента
        int id_продукта
        int id_филиала
        numeric сумма_остатка
        int дни_просрочки
        numeric сумма_просрочки
    }

    %% ---------- Связи ----------
    КЛИЕНТЫ ||--o{ ДОГОВОРЫ : "клиент оформил"
    ПРОДУКТЫ ||--o{ ДОГОВОРЫ : "по продукту"
    ФИЛИАЛЫ ||--o{ ДОГОВОРЫ : "в филиале"
    ДОГОВОРЫ ||--o{ ВЕРСИИ_ДОГОВОРОВ : "версии договора"
    ДОГОВОРЫ ||--o{ ПЛАТЕЖИ : "платежи по договору"
    ДОГОВОРЫ ||--o{ ЕЖЕДНЕВНЫЕ_ОСТАТКИ : "ежедневный остаток"
    ДОГОВОРЫ ||--o{ ОСТАТКИ_ПО_АБС : "остаток по АБС"
    ДОГОВОРЫ ||--o{ ВЗЫСКАНИЕ : "может быть в работе"
    ДОГОВОРЫ ||--o{ ГЛАВНАЯ_КНИГА : "проводка в ГК"

    КЛИЕНТЫ ||--o{ ИЗМ_КЛИЕНТ : "источник для SCD2"
    ПРОДУКТЫ ||--o{ ИЗМ_ПРОДУКТ : "копия справочника"
    ФИЛИАЛЫ ||--o{ ИЗМ_ФИЛИАЛ : "копия справочника"
    ДОГОВОРЫ ||--o{ ИЗМ_ДОГОВОР : "источник"

    ДОГОВОРЫ ||--o{ ВИТРИНА_КРЕДИТОВ : "попадает в витрину"
    ЕЖЕДНЕВНЫЕ_ОСТАТКИ ||--o| ВИТРИНА_КРЕДИТОВ : "остаток на 2026-08-31"
```
---

## 📋 Описание таблиц

### Схема `src` — Источники данных

| Таблица | Русское название | Описание |
|---------|------------------|----------|
| `clients` | Клиенты | Информация о клиентах банка из разных источников (CRM, ABS, LOAN) |
| `products` | Продукты | Справочник кредитных продуктов с базовыми ставками |
| `branches` | Филиалы | Справочник филиалов банка с привязкой к регионам |
| `contracts` | Договоры | Основная таблица кредитных договоров со статусами и суммами |
| `contract_versions` | Версии договоров | Исторические версии договоров (SCD2-имитация) |
| `payments` | Платежи | Платежи по договорам с различными статусами |
| `daily_balances` | Ежедневные остатки | Остатки по договорам на отчётные даты с просрочкой |
| `abs_balances` | Остатки по АБС | Остатки из Автоматизированной Банковской Системы |
| `collections` | Взыскание | Данные по работе с просроченными договорами |
| `gl_balances` | Главная книга | Бухгалтерские проводки по кредитам |

---

### Схема `dds` — Детальный слой (измерения)

| Таблица | Русское название | Описание |
|---------|------------------|----------|
| `dim_client` | Измерение "Клиент" | SCD2-измерение клиентов с историей изменений |
| `dim_product` | Измерение "Продукт" | Справочник продуктов (копия из src) |
| `dim_branch` | Измерение "Филиал" | Справочник филиалов (копия из src) |
| `dim_contract` | Измерение "Договор" | SCD2-измерение договоров |

---

### Схема `dm` — Витрина данных

| Таблица | Русское название | Описание |
|---------|------------------|----------|
| `loan_daily` | Витрина кредитов | Ежедневная витрина с данными по остаткам и просрочке |

---

## 📊 Статистика данных

| Таблица | Количество записей | Описание |
|---------|-------------------|----------|
| `src.clients` | 1000 | Клиенты |
| `src.contracts` | 5001 | Договоры (включая один orphan) |
| `src.payments` | 30000 | Платежи |
| `src.daily_balances` | 10000 | Остатки за 2 даты |
| `src.collections` | 1551 | Записи по взысканию |
| `src.gl_balances` | 5000 | Проводки в ГК |
| `dm.loan_daily` | 4990 | Записи в витрине (с удалёнными для anti-join) |

---


## 📝 Задачи для тренировки

Все 36 задач разбиты на 5 уровней сложности в файле `02_tasks.md`:
```sql
1. **Уровень 1** — Разминка (SELECT, JOIN, GROUP BY, HAVING)
2. **Уровень 2** — Типовые паттерны (CASE, CTE, оконные функции, дедупликация)
3. **Уровень 3** — DWH / DQ (orphan records, дубли, сверки, SCD2)
4. **Уровень 4** — Близко к проекту (NPL-витрина, EXPLAIN ANALYZE)
5. **Уровень 5** — Новые источники (трёхсторонняя сверка, скользящее среднее)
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
Вот готовый Markdown-файл с русскими названиями таблиц и описаниями. Вы можете скопировать его целиком и вставить в свой `ER_DIAGRAM.md` (заменив старое содержимое).

