# Data Governance — управление данными bank_dwh_training

**Статус:** демонстрационный стенд, версия 0.1 · **Дата:** 2026-12-23
**Область:** демонстрационная PostgreSQL-база `bank_dwh_training` (схемы `src`, `dds`, `dm`).
Данные полностью синтетические, персональных данных и коммерческой тайны нет.

> Документ описывает правила, роли и процессы управления данными в демонстрационном
> хранилище. Часть дефектов данных оставлена **намеренно** — это материал для
> практики SQL и DQ; перечень дефектов и правила их контроля — в
> [DATA_QUALITY.md](DATA_QUALITY.md). Каталог метаданных и автоматические
> DQ-тесты — слой OpenMetadata, см. [openmetadata/README.md](../openmetadata/README.md).

**Связанные документы:** [README.md](../README.md) · [Bases/02_tasks.md](../Bases/02_tasks.md) ·
[Bases/01_init_bank_dwh.sql](../Bases/01_init_bank_dwh.sql) ·
[Bases/ER_DIAGRAM.md](../Bases/ER_DIAGRAM.md) · [DATA_QUALITY.md](DATA_QUALITY.md) ·
[GLOSSARY.md](GLOSSARY.md) · [openmetadata/README.md](../openmetadata/README.md).

---

## 1. Цели и принципы

| Принцип | Что означает в проекте |
|---|---|
| Единый источник истины | Схема и генерация данных — только в `Bases/01_init_bank_dwh.sql`; связи — в `Bases/ER_DIAGRAM.md`; описания — в `Bases/04_metadata.sql` и каталоге OpenMetadata. При расхождении документа и кода прав код, документ правится отдельно |
| Прозрачность и прослеживаемость | Для каждого домена указаны владелец, steward, источник, путь данных (lineage, §5) и потребители; lineage фиксируется и в OpenMetadata |
| Качество по умолчанию | Правила [DATA_QUALITY.md](DATA_QUALITY.md) применяются к данным и метаданным: дубли, orphan-записи, расхождения сверок контролируются запросами и тестами OpenMetadata |
| Безопасность и минимализм | Данные синтетические; учётные записи демонстрационные (`trainee/trainee`, `admin/admin`) и предназначены только для локального запуска. Секретов и ПДн в репозитории нет |
| Ответственность | Роли в проекте демонстрационные (см. §2): владелец домена отвечает за смысл и качество, steward — за определения и правила DQ, custodian — за хранение и доступ |
| Управляемость изменений | `Bases/01_init_bank_dwh.sql`, `Bases/02_tasks.md`, `Bases/03_answers.sql` и `docker-compose.training.yml` заморожены правилом `AGENTS.md`. Любое изменение структуры — новый файл (как `Bases/04_metadata.sql`) и обновление документации |
| Ограничение объёма | Проект демонстрационный: нет CI, мониторинга, ролей БД, retention и SLA. Автоматизация ограничена слоем OpenMetadata (ingestion + DQ-тесты) |

---

## 2. Роли

Роли описаны в терминах практики Data Governance, а не как реальные сотрудники:
проект демонстрационный, ФИО и организационной структуры нет.

| Роль | Определение | Кто в проекте (роль) | Ответственность |
|---|---|---|---|
| **Data Owner** | Владелец домена данных: отвечает за смысл, качество и использование | Автор демонстрационого проекта / ведущий тренинга | Утверждает состав таблиц и витрин, определения метрик, правила качества и набор намеренных дефектов; принимает задания (`Bases/02_tasks.md`) |
| **Data Steward** | Сопровождающий домена: ведёт определения, правила DQ, словарь, контракты, разбирает инциденты | Тот, кто ведёт документацию и слой OpenMetadata (владелец файлов `Bases/04_metadata.sql`, `openmetadata/**`) | Поддерживает актуальность [DATA_QUALITY.md](DATA_QUALITY.md), [GLOSSARY.md](GLOSSARY.md), комментариев `COMMENT ON`, конфигураций ingestion и DQ-тестов |
| **Data Custodian** | Технический хранитель: БД, тома, доступ, конфигурация стека | Владелец локального Docker-окружения | Обеспечивает работу `docker-compose.training.yml` и `docker-compose.openmetadata.yml`, сохранность томов, применяет `Bases/04_metadata.sql`, следит за версиями образов |
| **Потребители данных** | Те, кто использует данные и отчёты | Практикующий SQL-аналитик/инженер DWH (выполняет задачи), Superset-дашборды, DQ-тесты OpenMetadata | Используют данные по назначению, сообщают о найденных расхождениях и неточностях определений |
| **Система (технический актор)** | Автоматический контур | `Bases/01_init_bank_dwh.sql` (генерация данных при первом старте), `openmetadata-migrate`, ingestion, тест-раннер OpenMetadata | Создаёт данные и дефекты по коду, публикует метаданные, выполняет DQ-тесты |

---

## 3. Домены данных

| Домен | Таблицы / артефакты | Data Owner (роль) | Data Steward (роль) | Data Custodian | Основные потребители | Ключевые правила |
|---|---|---|---|---|---|---|
| **Договоры (кредитные сделки)** | `src.contracts`, `src.contract_versions`, `dds.dim_contract` | Автор проекта | Владелец документации | Владелец Docker-окружения | Витрина, задачи 1–36, DQ-тесты | Зерно `src.contracts` = один договор (`contract_id` PK); `status` ∈ {active, closed, defaulted}; `loan_amount > 0`; `client_id/product_id/branch_id` должны существовать (FK нет, контроль — DQ); в источнике намеренно есть orphan-договор 900001 |
| **Платежи** | `src.payments` | Автор проекта | Владелец документации | Владелец Docker-окружения | Задачи по платежам, просрочкам и обещаниям платежа | Зерно = один платёж (`payment_id` PK); `amount > 0`; `payment_status` ∈ {processed, pending, reversed}; 30 000 платежей на 5000 договоров; просрочка определяется как `payment_date > due_date` |
| **Остатки и витрина** | `src.daily_balances`, `src.abs_balances`, `src.gl_balances`, `dm.loan_daily` | Автор проекта | Владелец документации | Владелец Docker-окружения | Аналитика, Superset, DQ-тесты OpenMetadata | Зерно `dm.loan_daily` = договор × отчётная дата (`report_date, contract_id`); `balance_amount >= 0`; `report_date` NOT NULL; сверка с `src.abs_balances` (стадия OpenMetadata); намеренные расхождения — см. [DATA_QUALITY.md](DATA_QUALITY.md) §7 |
| **Взыскание** | `src.collections` | Автор проекта | Владелец документации | Владелец Docker-окружения | Задачи по просрочке и обещаниям платежа | `stage` ∈ {soft, hard, legal} по `overdue_days`; `promise_to_pay_date`/`promise_amount` — nullable; запись только по просроченным договорам (часть просроченных намеренно без записи) |
| **Измерения (DDS)** | `dds.dim_client` (SCD2), `dds.dim_product`, `dds.dim_branch`, `dds.dim_contract` (SCD2) | Автор проекта | Владелец документации | Владелец Docker-окружения | Витрина, задачи по SCD2 (22–25) | `dim_client`: суррогатный ключ `customer_sk`, бизнес-ключ `customer_bk` формата `C-00001`; на `customer_bk` ровно одна версия с `is_current = true` и `valid_to = date '9999-12-31'` |
| **НСИ и классификаторы** | `src.products`, `src.branches`, `src.clients` (сегменты, регионы) | Автор проекта | Владелец документации | Владелец Docker-окружения | Все слои, отчёты | Коды латиницей и неизменны: `product_group` ∈ {MORTGAGE, CONSUMER, CARD, SME_LOAN}, `segment` ∈ {RETAIL, MASS, AFFLUENT, SME}, `region_code` формата `R01`…`R08` (у новой версии SCD2 — `R99`), `currency_code` ∈ {RUB, USD} |
| **Метаданные и качество** | `Bases/04_metadata.sql`, `openmetadata/**`, каталог OpenMetadata | Автор проекта | Владелец документации | Владелец Docker-окружения | Аналитики, ревьюеры, DQ-процесс | Описания таблиц/колонок дублируются в каталоге; DQ-правила витрины автоматизированы (`openmetadata/tests/loan_daily_tests.yaml`) |

---

## 4. Процессы управления данными

### 4.1. Изменение структуры данных (схемы)

1. Инициатор описывает изменение и причину (новая таблица, колонка, дефект для
   практики, новый DQ-контроль).
2. Data Owner подтверждает влияние на задачи `Bases/02_tasks.md` и на витрину
   `dm.loan_daily`.
3. **Правило проекта:** файлы `Bases/01_init_bank_dwh.sql`, `Bases/02_tasks.md`,
   `Bases/03_answers.sql` и `docker-compose.training.yml` не изменяются
   (`AGENTS.md`). Изменение оформляется новым файлом-надстройкой (пример —
   `Bases/04_metadata.sql`), который применяется поверх базы вручную.
4. Обновляются документация и каталог: [DATA_QUALITY.md](DATA_QUALITY.md),
   `Bases/04_metadata.sql` (`COMMENT ON`), `Bases/ER_DIAGRAM.md`, при
   необходимости — `openmetadata/ingestion/postgres_metadata.yaml`.
5. Проверка: пересоздание базы `docker compose -f docker-compose.training.yml down -v`
   и повторный запуск (правило: перед применением убедиться, что скрипт
   идемпотентен), затем повторный ingestion и прогон DQ-тестов.
6. TODO: миграции без пересоздания базы (Alembic/Flyway/sqitch) в проекте не
   настроены — при развитии проекта это отдельное решение.

### 4.2. Изменение справочников и классификаторов

- Коды статусов и групп задаются прямо в генерации
  `Bases/01_init_bank_dwh.sql` (`CASE`-выражения) и **не** закреплены
  ограничениями `CHECK`: `contracts.status`, `payments.payment_status`,
  `collections.stage`, `collections.contact_result`, `product_group`,
  `segment`, `gl_account`. Изменение набора кодов требует:
  правки нового SQL-файла (не `01_init`), обновления [GLOSSARY.md](GLOSSARY.md),
  [DATA_QUALITY.md](DATA_QUALITY.md) §3 и — при желании — нового
  `tableCustomSQLQuery` в `openmetadata/tests/`.
- Изменение кодов — ломающее изменение для задач `Bases/02_tasks.md`, поэтому
  делается отдельной веткой и с обновлением ответов `Bases/03_answers.sql`
  (файл заморожен — см. §1).
- Русские подписи кодов живут только в документации и каталоге OpenMetadata
  (`COMMENT ON`), в данных — только латинские коды.

### 4.3. Инциденты качества данных

| Шаг | Действие | Ответственный |
|---|---|---|
| Обнаружение | DQ-тест OpenMetadata упал; SQL-запрос вернул нарушения; пользователь заметил расхождение в отчёте | Любой участник / тест-раннер |
| Регистрация | Домен, таблица, правило DQ (номер раздела [DATA_QUALITY.md](DATA_QUALITY.md)), пример записей, ожидаемое/фактическое | Data Steward |
| Триаж | Классификация: **намеренный демонстрационный дефект** (так задумано — см. §7 DATA_QUALITY) / случайный дефект / ошибка правила | Data Steward + Data Owner |
| Устранение | Для намеренного дефекта — фиксация «ожидаемо > 0» и, при желании, отдельное задание «исправить»; для случайного — новый файл-исправление + обновление документации | Владелец документации / Custodian |
| Проверка | Повторный запрос / прогон `metadata test`; сверка чисел с ожидаемыми из DATA_QUALITY §7 | Data Steward |
| Профилактика | Новое правило в DATA_QUALITY и (если правило по витрине) новый тест в `openmetadata/tests/` | Data Owner / Data Steward |

Штатные контролируемые ситуации (не дефекты): отсутствие записи взыскания
для части просроченных договоров; несколько версий в `src.contract_versions`
и в SCD2-измерениях; отчётная дата `2026-08-30` в `src.daily_balances`, не
попавшая в витрину (витрина собирается только за `2026-08-31`).

### 4.4. Доступ и секреты

| Объект | Правило в проекте | Где зафиксировано |
|---|---|---|
| PostgreSQL (демонстрационная база) | `trainee / trainee`, база `bank_dwh_training`, с хоста — `localhost:55432`, внутри сети Docker — `postgres:5432` | `docker-compose.training.yml`, [README.md](../README.md) |
| PostgreSQL (метаданные OpenMetadata) | `openmetadata_user / openmetadata_password`, порт **не** публикуется наружу | `docker-compose.openmetadata.yml` |
| Superset | `admin / admin`, порт 8088; состояние — в `Superset/superset_data/superset.db` (в `.gitignore`) | `docker-compose.training.yml`, [README.md](../README.md) |
| OpenMetadata | `admin@open-metadata.org / admin`, порт 8585; API-доступ по JWT (`OM_JWT_TOKEN`) | [openmetadata/README.md](../openmetadata/README.md) |
| Секреты | Учётные данные демонстрационные и локальные; `.env`, `*.key`, `*.pem` — в `.gitignore`; реальные секреты в репозиторий не попадают | `.gitignore` |
| Каталог метаданных | В каталог OpenMetadata попадают структура и комментарии; данные не выгружаются (ingestion метаданных, не данных) | `openmetadata/ingestion/postgres_metadata.yaml` |
| Документы | Данные синтетические: ФИО, ПДн, названий реальных компаний нет | `Bases/01_init_bank_dwh.sql` |

### 4.5. Жизненный цикл данных и хранение

| Этап | Правило | Ссылка |
|---|---|---|
| Создание | При первом старте контейнера `bank-dwh-training` выполняется `Bases/01_init_bank_dwh.sql`: `DROP SCHEMA` → `CREATE SCHEMA` → DDL → генерация данных | `docker-compose.training.yml`, `Bases/01_init_bank_dwh.sql` |
| Хранение | Том Docker `bank_dwh_training_data`; данные сохраняются между перезапусками | `docker-compose.training.yml` |
| Описания | `COMMENT ON` из `Bases/04_metadata.sql` применяется вручную (файл идемпотентен; **не** подключён к `docker-entrypoint-initdb.d`, т.к. compose-файл заморожен) | `Bases/04_metadata.sql` |
| Метаданные | OpenMetadata хранит каталог в собственных томах `om_pg_data` и `om_es_data`; ingestion можно повторять — сущности обновляются по FQN | `docker-compose.openmetadata.yml` |
| Обновление данных | Данные не меняются после генерации; витрина `dm.loan_daily` — статический срез на `2026-08-31` | `Bases/01_init_bank_dwh.sql` |
| Сброс | `docker compose -f docker-compose.training.yml down -v` удаляет том и пересоздаёт базу заново; `down -v` для OpenMetadata чистит только тома `om_pg_data`/`om_es_data` и не затрагивает демонстрационную базу | [README.md](../README.md), [openmetadata/README.md](../openmetadata/README.md) |
| Retention | Не реализован: данные не удаляются по возрасту (проект демонстрационный) | — |
| Бэкап | Регламентного резервного копирования нет; для Superset в README описан ручной бэкап `superset.db` | [README.md](../README.md) |
| Экспорт/потребление | Superset (`postgresql+psycopg2://trainee:trainee@postgres:5432/bank_dwh_training`), DBeaver, OpenMetadata (каталог + DQ) | [README.md](../README.md), [openmetadata/README.md](../openmetadata/README.md) |

---

## 5. Data Lineage

Путь данных от источников до потребителей:

```mermaid
flowchart LR
    INIT["Bases/01_init_bank_dwh.sql<br/>DDL + генерация данных"]
    INIT --> SRC_CON["src.clients · src.products · src.branches"]
    INIT --> SRC_CONTRACT["src.contracts<br/>+ orphan 900001 → client 999999"]
    INIT --> SRC_PAY["src.payments<br/>30 000 платежей"]
    SRC_CONTRACT --> SRC_CV["src.contract_versions<br/>1–2 версии на договор"]
    SRC_CONTRACT --> SRC_DB["src.daily_balances<br/>2 отчётные даты"]
    SRC_CONTRACT --> SRC_COL["src.collections<br/>stage soft/hard/legal"]
    SRC_DB --> SRC_ABS["src.abs_balances<br/>дата 2026-08-31, +250 при % 113 = 0"]
    SRC_DB --> SRC_GL["src.gl_balances<br/>дата 2026-08-31, откл. % 197 / % 241"]
    SRC_CON --> DDS_CLIENT["dds.dim_client (SCD2)"]
    SRC_CONTRACT --> DDS_CONTRACT["dds.dim_contract (SCD2)"]
    SRC_CON --> DDS_DIM["dds.dim_product · dds.dim_branch"]
    SRC_DB --> MART["dm.loan_daily<br/>срез 2026-08-31<br/>− % 257 = 0 · дубли % 503 = 0"]
    SRC_CONTRACT --> MART
    MART --> TESTS["openmetadata/tests/loan_daily_tests.yaml<br/>row count · not null · >= 0 · сверка с ABS"]
    SRC_ABS --> TESTS
    MART --> BI["Superset / DBeaver<br/>задачи Bases/02_tasks.md"]
    SRC_PAY --> BI
    SRC_GL --> BI
    META["Bases/04_metadata.sql<br/>COMMENT ON"] --> CAT["OpenMetadata<br/>каталог, FQN, описания"]
    MART --> CAT
    SRC_CONTRACT --> CAT
    SRC_PAY --> CAT
```

| Поток | Источник | Преобразование / правило | Назначение | Потребители |
|---|---|---|---|---|
| Клиенты, продукты, филиалы | `01_init_bank_dwh.sql` (`generate_series`) | Детерминированная генерация 1000 / 20 / 12 строк | `src.clients`, `src.products`, `src.branches` | Измерения DDS, задачи, отчёты |
| Договоры | `01_init_bank_dwh.sql` | 5000 договоров + 1 orphan (`contract_id = 900001`, `client_id = 999999`) | `src.contracts` | `src.contract_versions`, `src.daily_balances`, `src.collections`, `dds.dim_contract`, `dm.loan_daily` |
| Версии договоров | `src.contracts` | Вторая версия у `contract_id % 4 = 0` (`status` закрыт для active, `loan_amount + 1000`) | `src.contract_versions` | Задачи на дедупликацию и SCD2 |
| Платежи | `01_init_bank_dwh.sql` | 30 000 платежей, `contract_id = ((g-1) % 5000) + 1`; просрочка `due_date = payment_date − 35` при `g % 7 = 0` | `src.payments` | Задачи по платежам, просрочке, обещаниям |
| Остатки источников | `src.contracts` | `GREATEST(0, ...)` — остаток не отрицательный; `overdue_days` ∈ {0, 12, 35, 65, 120}; две даты | `src.daily_balances` | `src.abs_balances`, `src.gl_balances`, `dm.loan_daily`, `src.collections` |
| ABS-эталон | `src.daily_balances` (2026-08-31) | `+250` при `contract_id % 113 = 0` — намеренное расхождение | `src.abs_balances` | DQ-сверка витрины, задача 31 |
| GL-остатки | `src.daily_balances` (2026-08-31) | `+250` (% 113), `−500` (% 197), `+300` (% 241); счёт 30102 при `overdue_days > 0`, иначе 30101 | `src.gl_balances` | Трёхсторонняя сверка ABS ↔ GL ↔ витрина |
| Согласованный слой | `src.clients`, `src.contracts`, справочники | SCD2: у `client_id % 10 = 0` две версии `dim_client`; `dim_contract` — одна версия на договор | `dds.dim_client`, `dds.dim_contract`, `dds.dim_product`, `dds.dim_branch` | Задачи по SCD2 и as-of JOIN |
| Витрина | `src.daily_balances` + `src.contracts` | Срез `2026-08-31`; затем `DELETE` при `contract_id % 257 = 0` и `INSERT` дублей при `contract_id % 503 = 0` | `dm.loan_daily` | BI, задачи 19/26–28, DQ-тесты |
| Метаданные | Все таблицы схем src/dds/dm + `COMMENT ON` | Ingestion с фильтром схем `[src, dds, dm]` | Каталог OpenMetadata | Аналитики, ревьюеры, поиск по данным |
| Контроль качества | `dm.loan_daily`, `src.abs_balances` | 4 теста: row count, not null, диапазон суммы, кастомная сверка с ABS | TestSuite таблицы `dm.loan_daily` | Data Steward, владелец витрины |

---

## 6. Data Steward: зоны ответственности по доменам

| Домен | Фокус Data Steward | Артефакты и ритм |
|---|---|---|
| Договоры | Актуальность определений (зерно, статусы, валюта), контроль orphan-договора, объяснение версий в `contract_versions` | [DATA_QUALITY.md](DATA_QUALITY.md) §2–§3; `COMMENT ON` в `Bases/04_metadata.sql`; ревью задач 1–15 |
| Платежи | Полнота и валидность кодов `payment_status`, правило «просрочка = payment_date > due_date», согласованность сумм | [DATA_QUALITY.md](DATA_QUALITY.md) §3, §9; описания в каталоге OpenMetadata |
| Остатки и витрина | Зерно витрины, отсутствие дублей и пропусков, сверка с `src.abs_balances`, границы `balance_amount >= 0`, актуальность `report_date` | `openmetadata/tests/loan_daily_tests.yaml`; прогон `metadata test`; [DATA_QUALITY.md](DATA_QUALITY.md) §7–§10 |
| Взыскание | Полнота стадий и обещаний платежа, отсутствие записей без просрочки | [DATA_QUALITY.md](DATA_QUALITY.md) §3; задачи по просроченным обещаниям |
| Измерения DDS | Корректность SCD2 (`valid_from`/`valid_to`/`is_current`), ровно одна текущая версия на `customer_bk` | [DATA_QUALITY.md](DATA_QUALITY.md) §4–§5; задачи 22–25 |
| НСИ и классификаторы | Неизменность кодов, описание значений в каталоге OpenMetadata | [GLOSSARY.md](GLOSSARY.md); `Bases/04_metadata.sql` |
| Data contract | Актуальность контрактов `src.contracts`, `src.payments`, `dm.loan_daily` (§7); уведомление потребителей | Раздел 7 настоящего документа |

Data Steward не подменяет Data Owner: он готовит описания, комментарии и правила,
а утверждение изменений структуры и набора дефектов остаётся за владельцем проекта.

---

## 7. Data Contract

> Формальный контракт витрины — [contracts/dm_loan_daily.yaml](../contracts/dm_loan_daily.yaml);
> реестр DQ-требований — [DQ_REGISTRY.md](DQ_REGISTRY.md);
> действия при нарушении SLA/DQ — [INCIDENT_PLAYBOOK.md](INCIDENT_PLAYBOOK.md).

### 7.1. Шаблон контракта

| Раздел | Содержание |
|---|---|
| Идентификация | Имя набора данных, версия, статус, дата, домен |
| Владелец и роли | Data Owner, Data Steward, Data Custodian, потребители |
| Назначение | Зачем данные существуют и какие решения поддерживают |
| Источник и канал | Как сформированы данные (`01_init_bank_dwh.sql`) и как читаются (Superset, DBeaver, OpenMetadata) |
| Структура | Поля, типы, обязательность, ключи, связи (ссылка на [ER_DIAGRAM](../Bases/ER_DIAGRAM.md)) |
| Правила качества | Валидность, полнота, уникальность, согласованность (ссылка на [DATA_QUALITY.md](DATA_QUALITY.md)) |
| Гранулярность и SLA | Зерно, период данных, допустимое расхождение при сверке |
| Доступ и безопасность | Кто читает/пишет, учётные записи, отсутствие секретов и ПДн |
| Изменения | Правило замороженных файлов, новый файл-надстройка, обновление документации и каталога |
| Ограничения | Что не входит в контракт (история, инкрементальные загрузки, retention) |

### 7.2. Пример: `src.contracts`

| Раздел | Значение |
|---|---|
| Версия / статус | `v1` (демонстрационная схема, 2026-12-23); данные синтетические |
| Домен | Договоры (кредитные сделки) |
| Data Owner / Steward / Custodian | Автор проекта / владелец документации / владелец Docker-окружения |
| Потребители | `src.contract_versions`, `src.daily_balances`, `src.collections`, `dds.dim_contract`, `dm.loan_daily`, задачи 1–36, каталог OpenMetadata |
| Назначение | Реестр кредитных договоров: основа для остатков, платежей, взыскания и витрины |
| Источник и канал | Генерация в `Bases/01_init_bank_dwh.sql` (`generate_series(1, 5000)` + одна вставка orphan-договора). Прямой записи нет; чтение — SQL, Superset |
| Структура | `contract_id bigint PK`, `contract_number text NOT NULL` (`CR-2026-NNNNNN`), `client_id bigint NOT NULL`, `product_id int NOT NULL`, `branch_id int NOT NULL`, `issue_date date NOT NULL`, `status text NOT NULL`, `loan_amount numeric(18,2) NOT NULL`, `currency_code text NOT NULL`, `updated_at timestamp NOT NULL`. Nullable-полей нет. Логические связи (FK не объявлены): `client_id → src.clients`, `product_id → src.products`, `branch_id → src.branches` |
| Гранулярность и ключи | Одна строка = один договор; `contract_id` уникален (PK); 5001 строка = 5000 по генерации + orphan `900001` |
| Правила качества | `status` ∈ {active, closed, defaulted}; `currency_code` ∈ {RUB, USD}; `loan_amount` в диапазоне 50 000…2 000 000 по генерации; `client_id` существует (кроме намеренного orphan `900001 → 999999`); `issue_date` в окне 2024-01-01…+900 дней; `contract_number` уникален и соответствует шаблону `CR-2026-NNNNNN` |
| SLA / допустимые расхождения | Данные статичны; расхождение с `src.daily_balances`/`dm.loan_daily` допустимо только в виде задокументированных демонстрационных дефектов ([DATA_QUALITY.md](DATA_QUALITY.md) §7) |
| Доступ | Только чтение через SQL-клиент/Superset (`trainee` внутри сети Docker; `localhost:55432` с хоста); изменение структуры — по §4.1 |
| Изменения | `01_init_bank_dwh.sql` заморожен: изменения — новым файлом + обновление `Bases/04_metadata.sql`, ER-диаграммы и этого документа |
| Ограничения | Нет историчности (используйте `src.contract_versions` и `dds.dim_contract`), нет FK/CHECK в БД, нет инкрементальных загрузок |

### 7.3. Пример: `src.payments`

| Раздел | Значение |
|---|---|
| Версия / статус | `v1` (демонстрационная схема, 2026-12-23); данные синтетические |
| Домен | Платежи |
| Data Owner / Steward / Custodian | Автор проекта / владелец документации / владелец Docker-окружения |
| Потребители | Задачи по платежам и просрочке (`Bases/02_tasks.md`), SQL-отчёты, Superset, каталог OpenMetadata |
| Назначение | Фактические поступления по договорам: оплаты, просрочки, обещания платежа |
| Источник и канал | Генерация в `Bases/01_init_bank_dwh.sql`: `payment_id = g` (1…30 000), `contract_id = ((g-1) % 5000) + 1`, `payment_date` в окне с 2025-01-01, `due_date = payment_date − 35 дней` при `g % 7 = 0`, иначе равен `payment_date` |
| Структура | `payment_id bigint PK`, `contract_id bigint NOT NULL` (логическая связь `→ src.contracts`, FK не объявлен), `payment_date date NOT NULL`, `due_date date NOT NULL`, `amount numeric(18,2) NOT NULL`, `payment_status text NOT NULL` |
| Гранулярность и ключи | Одна строка = один платёж; `payment_id` уникален (PK); 30 000 строк; в среднем 6 платежей на договор |
| Правила качества | `payment_status` ∈ {processed, pending, reversed}; `amount > 0` (по генерации 100…25 100); `due_date <= payment_date`; просрочка = `payment_date > due_date` (ровно 35 дней по генерации); `contract_id` существует (платежи есть по 5000 договорам, у orphan `900001` платежей нет) |
| SLA / допустимые расхождения | Данные статичны; статусы `reversed` и `pending` — штатные, а не дефект; сверка суммы платежей с остатками не определена (TODO при развитии) |
| Доступ | Только чтение через SQL-клиент/Superset; изменение — по §4.1 |
| Изменения | `01_init_bank_dwh.sql` заморожен: новые статусы/правила — новым файлом + `COMMENT ON` + правка [GLOSSARY.md](GLOSSARY.md) и [DATA_QUALITY.md](DATA_QUALITY.md) §3 |
| Ограничения | Нет связи платежа с графиком (график платежей не моделируется), нет истории статусов, нет FK/CHECK в БД |

### 7.4. Пример: `dm.loan_daily`

| Раздел | Значение |
|---|---|
| Версия / статус | `v1` (демонстрационная витрина, 2026-12-23); срез на отчётную дату **2026-08-31** |
| Домен | Остатки и витрина |
| Data Owner / Steward / Custodian | Автор проекта / владелец документации / владелец Docker-окружения |
| Потребители | Задачи 19 и 26–28 (сверка агрегатов, NPL-витрина, EXPLAIN ANALYZE), DQ-тесты OpenMetadata, Superset |
| Назначение | Витрина ежедневных остатков по договорам с атрибутами договора и риск-метриками (`overdue_days`, `overdue_amount`, `interest_rate`) |
| Источник и канал | `CREATE TABLE dm.loan_daily AS SELECT ... FROM src.daily_balances b JOIN src.contracts c` при `b.balance_date = date '2026-08-31'`; далее `DELETE WHERE contract_id % 257 = 0` и `INSERT SELECT * ... WHERE contract_id % 503 = 0`. Обновляется только пересозданием базы (`down -v`) |
| Структура | `report_date date`, `contract_id bigint`, `client_id bigint`, `product_id int`, `branch_id int`, `balance_amount numeric(18,2)`, `overdue_days int`, `overdue_amount numeric(18,2)`, `interest_rate numeric(7,4)`. Типы унаследованы от источников; **ограничений нет:** таблица создана через CTAS, поэтому ни PK, ни `NOT NULL`, ни `UNIQUE` |
| Гранулярность и ключи | Зерно: одна строка = договор × отчётная дата; логический ключ `(report_date, contract_id)`. Ожидаемо: 4990 строк, 4981 уникальный `contract_id` (19 строк удалено, 9 продублировано — расчёт по коду генерации) |
| Правила качества | `report_date` NOT NULL и равна отчётной дате среза; `balance_amount >= 0`; `overdue_days >= 0`; `overdue_amount >= 0`; отсутствие дублей по `(report_date, contract_id)`; полнота относительно `src.daily_balances` за 2026-08-31; согласованность суммы с `src.abs_balances` (с учётом намеренного `+250` при `contract_id % 113 = 0`). Автоматизировано в `openmetadata/tests/loan_daily_tests.yaml` |
| SLA / допустимые расхождения | Учебные дефекты ожидаемы и должны ловиться тестами: пропуск 19 строк, 9 дублей, расхождение с ABS по 44 договорам (`% 113 = 0`). Норматив после исправления витрины: 0 дублей и 0 пропусков — задача тренировки |
| Доступ | Только чтение через SQL-клиент/Superset/OpenMetadata |
| Изменения | Любое правило витрины (новый тест, новая колонка) — новый файл-надстройка + обновление `openmetadata/tests/loan_daily_tests.yaml` и [DATA_QUALITY.md](DATA_QUALITY.md) |
| Ограничения | Один срез (нет истории по датам, хотя `src.daily_balances` содержит и 2026-08-30); нет инкрементального обновления; нет констрейнтов в БД |

---

## 8. Ссылки

- [README.md](../README.md) — запуск стека, подключение к PostgreSQL и Superset.
- [Bases/01_init_bank_dwh.sql](../Bases/01_init_bank_dwh.sql) — единственный источник истины по схеме и данным (не изменяется).
- [Bases/02_tasks.md](../Bases/02_tasks.md) — 36 задач; уровень 3 посвящён DWH/DQ.
- [Bases/ER_DIAGRAM.md](../Bases/ER_DIAGRAM.md) — логические связи и осознанное отсутствие FK.
- [Bases/04_metadata.sql](../Bases/04_metadata.sql) — описания объектов для каталога.
- [DATA_QUALITY.md](DATA_QUALITY.md) — измерения качества, правила, намеренные дефекты, SQL-проверки.
- [GLOSSARY.md](GLOSSARY.md) — словарь терминов.
- [openmetadata/README.md](../openmetadata/README.md) — каталог метаданных, ingestion и DQ-тесты.
- [openmetadata/ingestion/postgres_metadata.yaml](../openmetadata/ingestion/postgres_metadata.yaml), [openmetadata/tests/loan_daily_tests.yaml](../openmetadata/tests/loan_daily_tests.yaml).
- [contracts/dm_loan_daily.yaml](../contracts/dm_loan_daily.yaml) — контракт витрины `dm.loan_daily`.
- [DQ_REGISTRY.md](DQ_REGISTRY.md) — реестр DQ-требований «требование → правило → тест → инцидент».
- [INCIDENT_PLAYBOOK.md](INCIDENT_PLAYBOOK.md) — плейбук действий при DQ FAIL и инциденте.
