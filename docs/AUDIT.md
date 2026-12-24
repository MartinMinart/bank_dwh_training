# Аудит проекта bank_dwh_training

**Дата:** 2026-12-23 · **Ревьюер:** оркестратор (агент)
**Способ:** статический разбор файлов репозитория и истории git.
**Важно:** ничего не запускалось (по правилам проекта запрещены `docker`, `psql`, `python`, `airflow`, `dbt`). Все числа и выводы — из чтения кода и конфигураций; то, что требует прогона, помечено как «требует проверки запуском».

---

## 1. Сводка

| ID | Важность | Находка | Где | Что сделать |
|---|---|---|---|---|
| A1 | 🔴 P0 | Неразрешённые маркеры merge-конфликта в YAML (файл не парсится) | `examples/docker/docker-compose.docker-analytics.yml` строки 7, 14, 20, 37, 46, 54 | Удалить блоки `<<<<<<< / ======= / >>>>>>>`, выбрать нужную версию; либо вынести `examples/` из репозитория |
| A2 | 🔴 P0 | `README.md` структурно сломан: дубли разделов, битые блоки кода, дублирующиеся команды | `README.md` (стр. 68–81, 83–306, 310–344, 465–532) | Переписать README компактно: один раздел «Работа с Git», один блок проверок, корректные тройные бэктики |
| A3 | 🔴 P0 | Рабочая копия почти не закоммичена: `AGENTS.md`, `SPEC.md`, `Bases/04_metadata.sql`, `docker-compose.openmetadata.yml`, `openmetadata/`, `docs/`, `examples/` — untracked | `git status` | Решить, что входит в репозиторий, и закоммитить; последний коммит — «Изменение диограмм и readme» |
| A4 | 🟠 P1 | В репозитории нет ни одного файла с готовыми DQ-проверками (правила описаны в документации, но не как исполняемый скрипт) | `Bases/` | Добавить новый файл `Bases/05_dq_checks.sql`: набор `SELECT`-проверок «check_name, violations» (не меняя `01_init`) |
| A5 | 🟠 P1 | У части таблиц нет PK и нигде нет NOT NULL/UNIQUE/CHECK/FK: `dm.loan_daily` (CTAS), `src.daily_balances`, `src.abs_balances`, `src.gl_balances`, `src.contract_versions`, `src.collections` | `Bases/01_init_bank_dwh.sql` строки 55–104, 372–394 | Осознанно (учебные дефекты), но зафиксировать в документации (сделано в `docs/DATA_QUALITY.md`) и добавить отдельный файл `Bases/05_constraints.sql` как «упражнение на исправление» |
| A6 | 🟠 P1 | Отчётная дата `2026-08-31` захардкожена в генерации, в витрине и в кастомном SQL-тесте OpenMetadata | `Bases/01_init_bank_dwh.sql` стр. 385; `openmetadata/tests/loan_daily_tests.yaml` | В SQL-тесте брать дату из данных (`(SELECT MAX(balance_date) FROM src.abs_balances)`), либо зафиксировать дату в одном месте и ссылаться |
| A7 | 🟠 P1 | Витрина `dm.loan_daily` покрывает только `2026-08-31`, тогда как `src.daily_balances` содержит и `2026-08-30` | `01_init_bank_dwh.sql` стр. 385 | Либо задокументировать (сделано), либо новым файлом собрать витрину за обе даты — вырастет ценность задач 33, 35 (тренды, скользящее среднее) |
| A8 | 🟠 P1 | Нет CI и автопроверок: YAML, compose, SQL-синтаксис, ссылки в Markdown не валидируются | репозиторий | Добавить GitHub Actions: `yaml.safe_load` для всех YAML, `docker compose config` (на CI можно), `sqlfluff` для `Bases/*.sql`, проверка ссылок |
| A9 | 🟠 P1 | Противоречие в правилах: `AGENTS.md` запрещает запускать `python`, но в разделе «Что можно» разрешает проверять YAML через `python -c` | `AGENTS.md` | Уточнить: «запрещены `pip`/запуск кода проекта; для валидации YAML допустим `py -3 -c "import yaml"`». В этой среде команда `python` — заглушка Windows Store, рабочий раннер — `py -3` |
| A10 | 🟠 P1 | Пароли и ключи захардкожены в compose: `trainee/trainee`, `admin/admin`, `openmetadata_password`, `FERNET_KEY`, `JWT_KEY_ID`, `SUPERSET_SECRET_KEY` | `docker-compose.training.yml`, `docker-compose.openmetadata.yml` | Для тренинга допустимо, но лучше `.env` + `.env.example`; в документации явно писать «только локально» |
| A11 | 🟠 P1 | Связка стеков через external-сеть по имени `bank_dwh_training_default` — зависит от имени папки проекта | `docker-compose.openmetadata.yml` раздел `networks` | Объявить именованную сеть `bank-dwh-net` в `docker-compose.training.yml` (нужно снять запрет на правку этого файла) — тогда связь станет явной |
| A12 | 🟡 P2 | У сервиса `superset` нет `healthcheck`; в `command` стоит `|| true` (ошибка создания админа будет скрыта) | `docker-compose.training.yml` стр. 23–46 | Добавить healthcheck на `/health`; логировать ошибку `create-admin` явно |
| A13 | 🟡 P2 | Контейнер `openmetadata-ingestion` держится на `sleep infinity`: планировщик ingestion из UI не работает | `docker-compose.openmetadata.yml` | Либо задокументировать ограничение (сделано), либо поднять Airflow-профиль (отдельная задача) |
| A14 | 🟡 P2 | В `examples/` лежат 53 файла (≈1,09 МБ) из чужих проектов: Airflow-DAG, dbt, Superset, docker-compose, PNG; один YAML с конфликтом (A1) | `examples/` | Перенести в отдельный репозиторий/ветку или в `docs/examples/` без бинарников; как минимум — починить A1 |
| A15 | 🟡 P2 | `.github/modernize/.runtime/agent-hooks/` — хуки с телеметрией (`sendTelemetry.ps1`, `sendTelemetry.sh`, `telemetrySender.path`) | `.github/` | Проверить, нужно ли это в учебном репозитории; если нет — удалить или добавить в `.gitignore` |
| A16 | 🟡 P2 | Файл `Bases/flowchart TD.mmd` содержит пробел в имени | `Bases/` | Переименовать в `flowchart_td.mmd` (проверить, что на файл никто не ссылается) |
| A17 | 🟡 P2 | Нет `docs/DATA_DICTIONARY.md` (в примерах он есть) — словарь полей фактически размазан по `ER_DIAGRAM.md` и `04_metadata.sql` | `docs/` | Сгенерировать словарь из `information_schema.columns` + комментариев (можно вручную, опираясь на `04_metadata.sql`) |
| A18 | 🟡 P2 | Нет `LICENSE` и нет ссылок на `docs/` из корневого README | корень | Добавить лицензию (или явно «учебный проект, без лицензии»); ссылки на `docs/` добавлены в README |
| A19 | ⚪ P3 | `report.ps1` и `_Reports/` — служебные артефакты в корне (генерируют отчёт о структуре) | корень | Либо в `.gitignore` (сейчас они untracked), либо перенести в `tools/` |
| A20 | ⚪ P3 | `Bases/03_answers.sql` лежит рядом с задачами | `Bases/` | By design (README предупреждает); можно оставить |

Обозначения: 🔴 P0 — ломает/вводит в заблуждение; 🟠 P1 — заметно снижает качество; 🟡 P2 — улучшение; ⚪ P3 — мелочь.

---

## 2. Детали ключевых находок

### A1. Merge-конфликт в примере compose-файла

`examples/docker/docker-compose.docker-analytics.yml` содержит два конфликтных блока:

```text
строка  7: <<<<<<< HEAD
строка 14: =======
строка 20: >>>>>>> 35753ad (feat: complete portfolio improvements)
строка 37: <<<<<<< HEAD
строка 46: =======
строка 54: >>>>>>> 35753ad (feat: complete portfolio improvements)
```

Такой файл невалиден как YAML и не может быть запущен. Это образец «из других проектов»,
но он лежит в репозитории как рабочий пример — читатель может скопировать его как есть.

### A2. README.md — структурные дефекты

| Строки | Проблема |
|---|---|
| 62–81 | Блок ```bash открыт на 68, внутри него текст «Восстановление из бэкапа:» и второй `bash` — команды и проза склеены в один код-блок |
| 83–101 и 106–306 | Два раздела «Работа с Git» с одинаковым содержимым; между ними — фраза «Вот обновлённый раздел для README.md…» (102), оставшаяся от черновика |
| 310–344 | Трижды повторяются одни и те же команды проверки (`\dt src.*`, `SELECT COUNT(*) FROM src.contracts`) |
| 465–532 | Заголовки `###❌ …` без пробела, вложенные ``` внутри ``` (блок 520–532), «# 🔑 Решение проблем» внутри списка |
| 542–556 | «📦 Бэкап всей системы» — команды `tar` для Windows-проекта без пояснения |

Рекомендация: один проход редактуры — оставить: «О проекте», «Быстрый старт»
(PostgreSQL, Superset), «OpenMetadata» (уже добавлен), «Схема», «Проверка данных»,
«Полезные команды», «Диагностика», «Работа с Git» (один раздел), «Документация»
(ссылки на `docs/*`). Всё остальное — удалить или свести к одной строке.

### A3. Состояние git

```text
$ git log --oneline -6
4805a64 Изменение диограмм и readme
4f5ce14 Добавлены схемы базы данных
78b67a8 Refactor: reorganize project structure
0c05a30 Update .gitignore: add Superset data, logs, and system files
76edd38 Fix DWH training database setup
b73cd79 Initial commit: bank_dwh_training project
```

В рабочей копии untracked: `AGENTS.md`, `SPEC.md`, `Bases/04_metadata.sql`,
`docker-compose.openmetadata.yml`, `openmetadata/`, `docs/`, `examples/`.
Практический риск: слой OpenMetadata и документация существуют только локально.

### A5. Ограничения в БД

- Объявлены только PK: `src.clients`, `src.products`, `src.branches`,
  `src.contracts`, `src.payments`, `dds.dim_client`, `dds.dim_contract`.
- Нет PK: `src.contract_versions`, `src.daily_balances`, `src.abs_balances`,
  `src.collections`, `src.gl_balances`.
- `dm.loan_daily` создана через `CREATE TABLE ... AS SELECT` — без PK,
  `NOT NULL` и `UNIQUE`; типы колонок унаследованы от источников.
- `FOREIGN KEY` нет ни в одной таблице — намеренно (чтобы существовали
  orphan-записи), это описано в `Bases/ER_DIAGRAM.md`.
- `CHECK` нет: коды статусов (`active/closed/defaulted`,
  `processed/pending/reversed`, `soft/hard/legal`) контролируются только
  правилами DQ.

Вывод: это корректно для тренировки, но **обязательно** должен существовать
исполняемый набор DQ-проверок (A4) и его описание (`docs/DATA_QUALITY.md`).

### A7. Одна отчётная дата в витрине

`src.daily_balances` генерируется за `2026-08-30` и `2026-08-31`
(`01_init_bank_dwh.sql` стр. 245), а `dm.loan_daily` — только за `2026-08-31`
(стр. 385). Задачи 33 и 35 (скользящее среднее, тренд) на витрине не
выполнимы, только на `src.daily_balances`.

---

## 3. Что в проекте уже хорошо

- **Ясное разделение слоёв** `src → dds → dm` и осмысленные имена.
- **Детерминированная генерация** (`generate_series`, `% N`) — дефекты
  воспроизводимы и объяснимы, а не случайны.
- **Дефекты учебные и задокументированные**: orphan-договор, дубли и пропуски в
  витрине, расхождения ABS/GL — под каждым есть задача в `Bases/02_tasks.md`.
- **ER-диаграмма с осознанным отсутствием FK** (`Bases/ER_DIAGRAM.md`) — редкость
  для учебных проектов, показывает понимание различий констрейнтов и логических связей.
- **Слой OpenMetadata доведён до рабочего вида**: pinned-версии образов,
  one-shot миграция, отдельный контейнер ingestion, TestSuite с кастомным SQL
  (нет `latest`, внутренние порты не публикуются).
- **Комментарии к объектам** вынесены отдельным файлом (`Bases/04_metadata.sql`) —
  не нарушает заморозку `01_init`.
- **Ограничения проекта зафиксированы правилами** (`AGENTS.md`) — агент не
  «улучшает» замороженные файлы.

---

## 4. Предлагаемый план улучшений

| Шаг | Что сделать | Файлы | Оценка |
|---|---|---|---|
| 1 | Починить merge-конфликт в примере compose (A1) | `examples/docker/docker-compose.docker-analytics.yml` | 5 мин |
| 2 | Переписать `README.md` в компактную структуру (A2, A18) | `README.md` | 30–40 мин |
| 3 | Закоммитить новые файлы, определиться с `examples/`, `_Reports/`, `report.ps1`, `.github/modernize` (A3, A14, A15, A19) | git, `.gitignore` | 15 мин |
| 4 | Добавить `Bases/05_dq_checks.sql` — единый DQ-отчёт по `docs/DATA_QUALITY.md` §9 | новый файл | 30 мин |
| 5 | Убрать хардкод даты в SQL-тесте OpenMetadata (A6) | `openmetadata/tests/loan_daily_tests.yaml` | 10 мин |
| 6 | Добавить CI: валидация YAML/compose/SQL/Markdown-ссылок (A8) | `.github/workflows/ci.yml` | 30 мин |
| 7 | Уточнить правило про python в `AGENTS.md` (A9) | `AGENTS.md` | 5 мин |
| 8 | Вынести пароли в `.env` + `.env.example` (A10) | оба compose-файла | 30 мин |
| 9 | Витрина за две даты или явная документация ограничения (A7) | новый `Bases/05_*.sql` + `docs/` | 30 мин |
| 10 | Словарь данных `docs/DATA_DICTIONARY.md` (A17) | новый файл | 40 мин |
| 11 | Healthcheck Superset, явная сеть, переименование `flowchart TD.mmd` (A11, A12, A16) | `docker-compose.training.yml`, `Bases/` | требует снятия заморозки |

Порядок: сначала 1–3 (чистота репозитория), затем 4–6 (проверяемость),
после — 7–11 (удобство и инфраструктура).

---

## 5. Ограничения этого аудита

- **Ничего не запускалось.** Числа объёмов (5001 договор, 4990 строк в витрине,
  44 договора с `+250` в ABS и т. п.) выведены из кода генерации и помечены в
  `docs/DATA_QUALITY.md` как «расчёт по коду генерации» — их нужно подтвердить
  запросами при первом запуске.
- Стек OpenMetadata и DQ-тесты **не проверялись на живом Docker** — см. список
  TODO в `openmetadata/README.md`.
- Оценки времени — ориентировочные.

---

## 6. Статус закрытия (2026-12-24)

Закрыто без запуска Docker (статически):

| ID | Статус | Чем закрыто |
|---|---|---|
| A4 | закрыто | `Bases/05_dq_checks.sql` — единый SELECT-отчёт `check_category, check_name, violations, expected, status` |
| A8 | закрыто | `.github/workflows/ci.yml` — проверка YAML, синтаксиса DAG, `docker compose config`, `sqlfluff parse`, локальных ссылок Markdown |
| A10 | закрыто частично | `.env.example` (тренировочные значения, только локально); `docker-compose.openmetadata.yml` и `docker-compose.airflow.yml` читают значения из переменных с дефолтами. Пароли в `docker-compose.training.yml` остаются захардкожены — файл заморожен правилами |
| A17 | закрыто | `docs/DATA_DICTIONARY.md` — словарь по всем таблицам/колонкам |
| A18 | закрыто | `LICENSE` (MIT); ссылки на `docs/*` и `Bases/05_dq_checks.sql` есть в корневом README |

Также ранее закрыты: A1 (примеры выведены из Git), A2 (README переписан),
A6 (дата в SQL-тесте берётся из `MAX(balance_date)` в `src.abs_balances`),
A9 (правило про `py -3` в `AGENTS.md`), A14 (`examples/` выведены из Git).

Остаются открытыми (требуют запуска Docker или снятия заморозки):
A5/A7 (генерация и витрина), A11/A12 (замороженный
`docker-compose.training.yml`), A13/A15/A16/A19 — учебные и инфраструктурные
улучшения. Проверка команд OpenMetadata/Airflow запуском по-прежнему не
выполнялась.

---

## 7. Статус после 3b180c4 (2026-12-24)

Повторный статический проход по находкам P1/P2/P3 (Docker/psql/dbt/pip не запускались):

| Пункт | Статус | Чем закрыто |
|---|---|---|
| P1.1 `report_date` в dbt | закрыто | `dbt_project/models/marts/dm_loan_daily.sql` — возвращён `report_date`; `models/marts/schema.yml` — колонка `report_date` + `not_null`, `contract.enforced: true` сохранён |
| P1.2 CI | закрыто | `.github/workflows/ci.yml`: YAML-глоб `contracts/**/*.yaml`, Markdown-ссылки (`DQ_REGISTRY.md`, `INCIDENT_PLAYBOOK.md`, `contracts/dm_loan_daily.yaml`), `py_compile` для `scripts/*.py`, `sqlfluff parse` для dbt-моделей и тестов, job `test-scripts` (pytest) |
| P1.2b тесты | закрыто | `tests/test_reconcile_loan_daily.py` — 8 тестов на in-memory DataFrame (совпадение, пропуск, лишнее, сумма, дубли, `load()`/дата/период) |
| P1.3 reconcile дубли/даты | закрыто | `scripts/reconcile_loan_daily.py`: `rows_cnt` в `load()`, reason `дубли в DWH` / `дубли в источнике`, строгая валидация дат `YYYY-MM-DD`; docstring и TODO обновлены |
| P1.4 перекрёстные ссылки | закрыто | ссылки в `docs/DATA_QUALITY.md` §7–11, `docs/DATA_GOVERNANCE.md` §7/§8, `docs/GLOSSARY.md` (строки 94/190/192 — «реализовано … не проверено на Docker»), `openmetadata/README.md` |
| P2.6 точные expected | закрыто | `Bases/05_dq_checks.sql`: точные числа (19, 44, 9, 1×2, 45, 89, 72 = 19+9+44), `status` = `OK` / `KNOWN_DEFECT` / `UNEXPECTED` по `violations = expected` |
| P2.7 защита от пустого ABS | закрыто | `openmetadata/tests/loan_daily_tests.yaml`: ветка `UNION ALL 'ABS пуст'`; `Bases/05_dq_checks.sql`: `abs_balances.not_empty`, `daily_balances.not_empty`, `dm.loan_daily.not_empty` |
| P2.9 requirements-dev | закрыто | `requirements-dev.txt` (закреплённые версии), упомянут в `README.md` §11 |
| P2.10 README/AUDIT/шапка | закрыто | описание `05_dq_checks.sql` в README, шапка `05_dq_checks.sql` (колонка `status`), этот раздел |
| P3.11 гигиена | закрыто | `Bases/flowchart TD.mmd` → `Bases/flowchart_td.mmd` (ссылок на файл нет); удалён `.github/modernize/.runtime/agent-hooks/` |

Осталось (TODO, требует запуска Docker):

- Первый запуск стека и сверка фактических `violations` с `expected` в `Bases/05_dq_checks.sql` (в т.ч. 72 = 19+9+44 и все точные числа — расчёт по коду генерации).
- Прогон `pytest tests` в CI на закреплённых версиях `requirements-dev.txt`, `sqlfluff` для dbt-моделей, YAML-валидация `contracts/`.
- Проверка запуском команд OpenMetadata (ingestion `postgres_metadata.yaml` / `dbt_metadata.yaml`, `metadata test`), Airflow DAG и dbt; проверка ветки `ABS пуст` в SQL-тесте.
- A5/A7/A11/A12/A13/A16/A19 из §6 — по-прежнему учебные/инфраструктурные улучшения.
