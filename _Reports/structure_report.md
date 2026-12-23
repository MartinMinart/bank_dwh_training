# Структура папки: bank_dwh_training

**Полный путь:** ``C:\Users\MI\Desktop\На Git\bank_dwh_training``

**Дата отчёта:** 2026-12-23 16:59:16

**Исключённые паттерны:** ``\.venv|\.git\\|\.git$|__pycache__|\.pytest_cache|\.ruff_cache|\.github\\modernize|\.pyc$``

---

## Общая сводка

| Показатель | Значение |
|---|---|
| Всего файлов | 85 |
| Общий размер | 1,40 MB |
| Папок верхнего уровня | 7 |
| Файлов в корне | 7 |

---

## Разбивка по форматам

| Формат | Файлов | Размер | % от объёма |
|---|---:|---:|---:|
| `.md` | 55 | 1 008,23 KB | 70,3% |
| `.png` | 2 | 280,99 KB | 19,6% |
| `.sql` | 7 | 75,40 KB | 5,3% |
| `.yml` | 6 | 28,66 KB | 2,0% |
| `.py` | 4 | 13,84 KB | 1,0% |
| `.yaml` | 2 | 9,23 KB | 0,6% |
| `.ps1` | 1 | 8,43 KB | 0,6% |
| `.mmd` | 4 | 7,39 KB | 0,5% |
| `.gitignore` | 2 | 1,56 KB | 0,1% |
| `.superset` | 2 | 304 B | 0,0% |

---

## Топ-10 крупнейших файлов

| # | Размер | Файл |
|---:|---:|---|
| 1 | 141,03 KB | `.\examples\docs_examples\assets\dashboard-dark.png` |
| 2 | 139,96 KB | `.\examples\docs_examples\assets\dashboard-light.png` |
| 3 | 57,46 KB | `.\examples\docs_examples\internal\PROGRESS.md` |
| 4 | 51,93 KB | `.\docs\DATA_QUALITY.md` |
| 5 | 45,59 KB | `.\examples\docker\Памятка_ai-stack.md` |
| 6 | 44,41 KB | `.\docs\GLOSSARY.md` |
| 7 | 40,96 KB | `.\examples\docs_examples\DECISIONS.md` |
| 8 | 40,00 KB | `.\examples\docs_examples\internal\AUDIT_2026-12-20.md` |
| 9 | 37,85 KB | `.\docs\DATA_GOVERNANCE.md` |
| 10 | 37,59 KB | `.\examples\docs_examples\GLOSSARY.md` |

---

## Разбивка по папкам верхнего уровня

| Папка | Файлов | Размер |
|---|---:|---:|
| `.github` | 0 | 0 B |
| `.kilo` | 10 | 81,01 KB |
| `Bases` | 7 | 67,59 KB |
| `docs` | 4 | 151,35 KB |
| `examples` | 53 | 1,04 MB |
| `openmetadata` | 3 | 20,48 KB |
| `Superset` | 1 | 152 B |
| `(файлы в корне)` | 7 | 47,64 KB |

---

## Дерево файлов

```text
├── [.github]
├── [.kilo]
│   └── [worktrees]
│       └── [cake-stage]
│           ├── [Bases]
│           │   ├── 01_init_bank_dwh.sql  —  13,51 KB  [.sql]
│           │   ├── 02_tasks.md  —  9,41 KB  [.md]
│           │   ├── 03_answers.sql  —  16,10 KB  [.sql]
│           │   ├── ER_DIAGRAM.md  —  15,68 KB  [.md]
│           │   ├── flowchart TD.mmd  —  1,03 KB  [.mmd]
│           │   └── schema.mmd  —  2,67 KB  [.mmd]
│           ├── [Superset]
│           │   └── Dockerfile.superset  —  152 B  [.superset]
│           ├── .gitignore  —  801 B  [.gitignore]
│           ├── docker-compose.training.yml  —  1,51 KB  [.yml]
│           └── README.md  —  20,18 KB  [.md]
├── [Bases]
│   ├── 01_init_bank_dwh.sql  —  13,51 KB  [.sql]
│   ├── 02_tasks.md  —  9,41 KB  [.md]
│   ├── 03_answers.sql  —  16,10 KB  [.sql]
│   ├── 04_metadata.sql  —  9,20 KB  [.sql]
│   ├── ER_DIAGRAM.md  —  15,68 KB  [.md]
│   ├── flowchart TD.mmd  —  1,03 KB  [.mmd]
│   └── schema.mmd  —  2,67 KB  [.mmd]
├── [docs]
│   ├── AUDIT.md  —  17,16 KB  [.md]
│   ├── DATA_GOVERNANCE.md  —  37,85 KB  [.md]
│   ├── DATA_QUALITY.md  —  51,93 KB  [.md]
│   └── GLOSSARY.md  —  44,41 KB  [.md]
├── [examples]
│   ├── [airflow]
│   │   ├── credit_risk_dag.py  —  2,90 KB  [.py]
│   │   ├── ecommerce_dag.py  —  8,54 KB  [.py]
│   │   ├── README_ecommerce_dag.md  —  3,24 KB  [.md]
│   │   └── test_dag.py  —  707 B  [.py]
│   ├── [dbt]
│   │   └── dbt_project.yml  —  1,28 KB  [.yml]
│   ├── [docker]
│   │   ├── docker-compose.ai-stack.yml  —  12,47 KB  [.yml]
│   │   ├── docker-compose.docker-analytics.yml  —  2,28 KB  [.yml]
│   │   ├── README_docker-analytics.md  —  8,41 KB  [.md]
│   │   └── Памятка_ai-stack.md  —  45,59 KB  [.md]
│   ├── [docs_examples]
│   │   ├── [assets]
│   │   │   ├── dashboard-dark.png  —  141,03 KB  [.png]
│   │   │   └── dashboard-light.png  —  139,96 KB  [.png]
│   │   ├── [equipment]
│   │   │   ├── 01_bu_uralmash_3000_euk1m_equipment_list.md  —  13,12 KB  [.md]
│   │   │   ├── 02_bu_uralmash_5000eu1_passport.md  —  8,08 KB  [.md]
│   │   │   ├── 03_tz_modernization_uralmash_3000.md  —  11,22 KB  [.md]
│   │   │   ├── 04_safety_instruction_pumps.md  —  23,18 KB  [.md]
│   │   │   ├── 05_pump_unbt_1180l1_passport.md  —  5,95 KB  [.md]
│   │   │   ├── 06_pump_unbt_1180l1_re.md  —  9,55 KB  [.md]
│   │   │   ├── 07_pump_unbt_950l_re.md  —  10,57 KB  [.md]
│   │   │   ├── 08_pump_unbt_950_spec.md  —  8,85 KB  [.md]
│   │   │   ├── 09_pump_derrick_premium_250_re.md  —  15,98 KB  [.md]
│   │   │   └── 10_pumps_misc_tables.md  —  8,87 KB  [.md]
│   │   ├── [internal]
│   │   │   ├── AUDIT_2026-12-20.md  —  40,00 KB  [.md]
│   │   │   ├── CHEATSHEET_THEORY.md  —  9,26 KB  [.md]
│   │   │   ├── CHECKLIST.md  —  31,30 KB  [.md]
│   │   │   ├── CHECKLIST_STATUS.md  —  23,07 KB  [.md]
│   │   │   └── PROGRESS.md  —  57,46 KB  [.md]
│   │   ├── API.md  —  14,81 KB  [.md]
│   │   ├── AS_IS_TO_BE.md  —  15,86 KB  [.md]
│   │   ├── BRD.md  —  16,22 KB  [.md]
│   │   ├── CODE_TOUR.md  —  8,08 KB  [.md]
│   │   ├── CONTEXT.md  —  4,47 KB  [.md]
│   │   ├── DATA_DICTIONARY.md  —  34,29 KB  [.md]
│   │   ├── DATA_GOVERNANCE.md  —  33,92 KB  [.md]
│   │   ├── DATA_QUALITY.md  —  35,02 KB  [.md]
│   │   ├── DECISIONS.md  —  40,96 KB  [.md]
│   │   ├── DIAGRAMS.md  —  11,65 KB  [.md]
│   │   ├── GLOSSARY.md  —  37,59 KB  [.md]
│   │   ├── INITIATIVE_CARD.md  —  12,95 KB  [.md]
│   │   ├── INTERVIEW_PROTOCOL.md  —  10,93 KB  [.md]
│   │   ├── PLAN.md  —  8,92 KB  [.md]
│   │   ├── PROCESS_MINING_SPEC.md  —  23,35 KB  [.md]
│   │   ├── PROJECT_PASSPORT.md  —  13,10 KB  [.md]
│   │   ├── RACI.md  —  10,65 KB  [.md]
│   │   ├── README.md  —  3,14 KB  [.md]
│   │   ├── ROI_MODEL.md  —  11,26 KB  [.md]
│   │   ├── SOURCES.md  —  5,46 KB  [.md]
│   │   ├── SPEC.md  —  34,62 KB  [.md]
│   │   ├── TEST_SCENARIOS.md  —  16,29 KB  [.md]
│   │   ├── USE_CASES.md  —  4,12 KB  [.md]
│   │   └── USER_STORIES.md  —  6,62 KB  [.md]
│   ├── [sql]
│   │   ├── 01_fraud_detection.sql  —  1,01 KB  [.sql]
│   │   └── 04_risk_metrics.sql  —  5,96 KB  [.sql]
│   └── [tests]
│       └── test_fraud_detection.py  —  1,71 KB  [.py]
├── [openmetadata]
│   ├── [ingestion]
│   │   └── postgres_metadata.yaml  —  3,42 KB  [.yaml]
│   ├── [tests]
│   │   └── loan_daily_tests.yaml  —  5,81 KB  [.yaml]
│   └── README.md  —  11,25 KB  [.md]
├── [Superset]
│   └── Dockerfile.superset  —  152 B  [.superset]
├── .gitignore  —  801 B  [.gitignore]
├── AGENTS.md  —  1,24 KB  [.md]
├── docker-compose.openmetadata.yml  —  9,62 KB  [.yml]
├── docker-compose.training.yml  —  1,51 KB  [.yml]
├── README.md  —  23,29 KB  [.md]
├── report.ps1  —  8,43 KB  [.ps1]
└── SPEC.md  —  2,77 KB  [.md]
```

---

## Полный список файлов

| Файл | Формат | Размер | Изменён |
|---|---|---:|---|
| `.\.gitignore` | `.gitignore` | 801 B | 2026-12-23 16:57 |
| `.\.kilo\worktrees\cake-stage\.gitignore` | `.gitignore` | 801 B | 2026-12-23 16:22 |
| `.\.kilo\worktrees\cake-stage\Bases\01_init_bank_dwh.sql` | `.sql` | 13,51 KB | 2026-12-23 16:22 |
| `.\.kilo\worktrees\cake-stage\Bases\02_tasks.md` | `.md` | 9,41 KB | 2026-12-23 16:22 |
| `.\.kilo\worktrees\cake-stage\Bases\03_answers.sql` | `.sql` | 16,10 KB | 2026-12-23 16:22 |
| `.\.kilo\worktrees\cake-stage\Bases\ER_DIAGRAM.md` | `.md` | 15,68 KB | 2026-12-23 16:22 |
| `.\.kilo\worktrees\cake-stage\Bases\flowchart TD.mmd` | `.mmd` | 1,03 KB | 2026-12-23 16:22 |
| `.\.kilo\worktrees\cake-stage\Bases\schema.mmd` | `.mmd` | 2,67 KB | 2026-12-23 16:22 |
| `.\.kilo\worktrees\cake-stage\docker-compose.training.yml` | `.yml` | 1,51 KB | 2026-12-23 16:22 |
| `.\.kilo\worktrees\cake-stage\README.md` | `.md` | 20,18 KB | 2026-12-23 16:22 |
| `.\.kilo\worktrees\cake-stage\Superset\Dockerfile.superset` | `.superset` | 152 B | 2026-12-23 16:22 |
| `.\AGENTS.md` | `.md` | 1,24 KB | 2026-12-23 16:18 |
| `.\Bases\01_init_bank_dwh.sql` | `.sql` | 13,51 KB | 2026-12-23 15:34 |
| `.\Bases\02_tasks.md` | `.md` | 9,41 KB | 2026-12-23 15:34 |
| `.\Bases\03_answers.sql` | `.sql` | 16,10 KB | 2026-12-23 15:34 |
| `.\Bases\04_metadata.sql` | `.sql` | 9,20 KB | 2026-12-23 16:22 |
| `.\Bases\ER_DIAGRAM.md` | `.md` | 15,68 KB | 2026-12-23 15:34 |
| `.\Bases\flowchart TD.mmd` | `.mmd` | 1,03 KB | 2026-12-23 15:34 |
| `.\Bases\schema.mmd` | `.mmd` | 2,67 KB | 2026-12-23 15:34 |
| `.\docker-compose.openmetadata.yml` | `.yml` | 9,62 KB | 2026-12-23 16:31 |
| `.\docker-compose.training.yml` | `.yml` | 1,51 KB | 2026-12-23 15:34 |
| `.\docs\AUDIT.md` | `.md` | 17,16 KB | 2026-12-23 16:50 |
| `.\docs\DATA_GOVERNANCE.md` | `.md` | 37,85 KB | 2026-12-23 16:49 |
| `.\docs\DATA_QUALITY.md` | `.md` | 51,93 KB | 2026-12-23 16:56 |
| `.\docs\GLOSSARY.md` | `.md` | 44,41 KB | 2026-12-23 16:50 |
| `.\examples\airflow\credit_risk_dag.py` | `.py` | 2,90 KB | 2026-12-23 15:50 |
| `.\examples\airflow\ecommerce_dag.py` | `.py` | 8,54 KB | 2026-12-23 15:49 |
| `.\examples\airflow\README_ecommerce_dag.md` | `.md` | 3,24 KB | 2026-12-23 15:49 |
| `.\examples\airflow\test_dag.py` | `.py` | 707 B | 2026-12-23 15:50 |
| `.\examples\dbt\dbt_project.yml` | `.yml` | 1,28 KB | 2026-12-23 15:50 |
| `.\examples\docker\docker-compose.ai-stack.yml` | `.yml` | 12,47 KB | 2026-12-23 15:50 |
| `.\examples\docker\docker-compose.docker-analytics.yml` | `.yml` | 2,28 KB | 2026-12-23 15:49 |
| `.\examples\docker\README_docker-analytics.md` | `.md` | 8,41 KB | 2026-12-23 15:49 |
| `.\examples\docker\Памятка_ai-stack.md` | `.md` | 45,59 KB | 2026-12-23 15:50 |
| `.\examples\docs_examples\API.md` | `.md` | 14,81 KB | 2026-12-22 22:59 |
| `.\examples\docs_examples\AS_IS_TO_BE.md` | `.md` | 15,86 KB | 2026-12-20 14:24 |
| `.\examples\docs_examples\assets\dashboard-dark.png` | `.png` | 141,03 KB | 2026-12-20 15:17 |
| `.\examples\docs_examples\assets\dashboard-light.png` | `.png` | 139,96 KB | 2026-12-20 15:16 |
| `.\examples\docs_examples\BRD.md` | `.md` | 16,22 KB | 2026-12-22 22:48 |
| `.\examples\docs_examples\CODE_TOUR.md` | `.md` | 8,08 KB | 2026-12-23 11:32 |
| `.\examples\docs_examples\CONTEXT.md` | `.md` | 4,47 KB | 2026-12-18 13:34 |
| `.\examples\docs_examples\DATA_DICTIONARY.md` | `.md` | 34,29 KB | 2026-12-22 22:59 |
| `.\examples\docs_examples\DATA_GOVERNANCE.md` | `.md` | 33,92 KB | 2026-12-23 11:32 |
| `.\examples\docs_examples\DATA_QUALITY.md` | `.md` | 35,02 KB | 2026-12-23 11:32 |
| `.\examples\docs_examples\DECISIONS.md` | `.md` | 40,96 KB | 2026-12-22 22:48 |
| `.\examples\docs_examples\DIAGRAMS.md` | `.md` | 11,65 KB | 2026-12-18 14:28 |
| `.\examples\docs_examples\equipment\01_bu_uralmash_3000_euk1m_equipment_list.md` | `.md` | 13,12 KB | 2026-12-18 13:07 |
| `.\examples\docs_examples\equipment\02_bu_uralmash_5000eu1_passport.md` | `.md` | 8,08 KB | 2026-12-18 13:00 |
| `.\examples\docs_examples\equipment\03_tz_modernization_uralmash_3000.md` | `.md` | 11,22 KB | 2026-12-18 13:08 |
| `.\examples\docs_examples\equipment\04_safety_instruction_pumps.md` | `.md` | 23,18 KB | 2026-12-23 11:39 |
| `.\examples\docs_examples\equipment\05_pump_unbt_1180l1_passport.md` | `.md` | 5,95 KB | 2026-12-18 13:16 |
| `.\examples\docs_examples\equipment\06_pump_unbt_1180l1_re.md` | `.md` | 9,55 KB | 2026-12-20 15:38 |
| `.\examples\docs_examples\equipment\07_pump_unbt_950l_re.md` | `.md` | 10,57 KB | 2026-12-20 15:38 |
| `.\examples\docs_examples\equipment\08_pump_unbt_950_spec.md` | `.md` | 8,85 KB | 2026-12-20 15:38 |
| `.\examples\docs_examples\equipment\09_pump_derrick_premium_250_re.md` | `.md` | 15,98 KB | 2026-12-18 13:17 |
| `.\examples\docs_examples\equipment\10_pumps_misc_tables.md` | `.md` | 8,87 KB | 2026-12-18 13:15 |
| `.\examples\docs_examples\GLOSSARY.md` | `.md` | 37,59 KB | 2026-12-18 14:26 |
| `.\examples\docs_examples\INITIATIVE_CARD.md` | `.md` | 12,95 KB | 2026-12-23 11:32 |
| `.\examples\docs_examples\internal\AUDIT_2026-12-20.md` | `.md` | 40,00 KB | 2026-12-23 11:32 |
| `.\examples\docs_examples\internal\CHEATSHEET_THEORY.md` | `.md` | 9,26 KB | 2026-12-14 15:44 |
| `.\examples\docs_examples\internal\CHECKLIST.md` | `.md` | 31,30 KB | 2026-12-23 11:32 |
| `.\examples\docs_examples\internal\CHECKLIST_STATUS.md` | `.md` | 23,07 KB | 2026-12-23 11:32 |
| `.\examples\docs_examples\internal\PROGRESS.md` | `.md` | 57,46 KB | 2026-12-23 11:32 |
| `.\examples\docs_examples\INTERVIEW_PROTOCOL.md` | `.md` | 10,93 KB | 2026-12-18 13:33 |
| `.\examples\docs_examples\PLAN.md` | `.md` | 8,92 KB | 2026-12-23 11:32 |
| `.\examples\docs_examples\PROCESS_MINING_SPEC.md` | `.md` | 23,35 KB | 2026-12-23 11:32 |
| `.\examples\docs_examples\PROJECT_PASSPORT.md` | `.md` | 13,10 KB | 2026-12-23 11:32 |
| `.\examples\docs_examples\RACI.md` | `.md` | 10,65 KB | 2026-12-18 13:48 |
| `.\examples\docs_examples\README.md` | `.md` | 3,14 KB | 2026-12-23 11:32 |
| `.\examples\docs_examples\ROI_MODEL.md` | `.md` | 11,26 KB | 2026-12-18 13:44 |
| `.\examples\docs_examples\SOURCES.md` | `.md` | 5,46 KB | 2026-12-22 22:48 |
| `.\examples\docs_examples\SPEC.md` | `.md` | 34,62 KB | 2026-12-22 22:59 |
| `.\examples\docs_examples\TEST_SCENARIOS.md` | `.md` | 16,29 KB | 2026-12-23 11:32 |
| `.\examples\docs_examples\USE_CASES.md` | `.md` | 4,12 KB | 2026-12-14 14:29 |
| `.\examples\docs_examples\USER_STORIES.md` | `.md` | 6,62 KB | 2026-12-18 14:28 |
| `.\examples\sql\01_fraud_detection.sql` | `.sql` | 1,01 KB | 2026-12-23 15:49 |
| `.\examples\sql\04_risk_metrics.sql` | `.sql` | 5,96 KB | 2026-12-23 15:49 |
| `.\examples\tests\test_fraud_detection.py` | `.py` | 1,71 KB | 2026-12-23 15:49 |
| `.\openmetadata\ingestion\postgres_metadata.yaml` | `.yaml` | 3,42 KB | 2026-12-23 16:31 |
| `.\openmetadata\README.md` | `.md` | 11,25 KB | 2026-12-23 16:31 |
| `.\openmetadata\tests\loan_daily_tests.yaml` | `.yaml` | 5,81 KB | 2026-12-23 16:31 |
| `.\README.md` | `.md` | 23,29 KB | 2026-12-23 16:50 |
| `.\report.ps1` | `.ps1` | 8,43 KB | 2026-12-14 19:01 |
| `.\SPEC.md` | `.md` | 2,77 KB | 2026-12-23 16:18 |
| `.\Superset\Dockerfile.superset` | `.superset` | 152 B | 2026-12-23 15:34 |

---

Отчёт сгенерирован автоматически скриптом PowerShell 5.1.
