# 🐳 Docker Analytics Stack

Полнофункциональный стек для аналитики кредитных рисков с интеграцией Airflow, Metabase и PostgreSQL в Docker Codespace.

---

## 📊 Архитектура стека

```
┌─────────────────────────────────────────────────────────────┐
│                    Уровень визуализации                     │
├──────────────────────┬─────────────────────────────────────┤
│  Metabase (3030)     │  Grafana (3000)  │  n8n (5678)      │
│  pgAdmin (5050)      │  Node-RED (1880) │  Qdrant (6333)   │
└──────────────────────┴─────────────────────────────────────┘
                           │
                    ┌──────▼──────┐
                    │  Airflow    │
                    │ (8080, DAG) │
                    └──────┬──────┘
                           │
            ┌──────────────▼──────────────┐
            │    PostgreSQL (5432, 5433) │
            ├──────────────────────────────┤
            │ • credit_risk_db (основная) │
            │ • sales_db (данные)         │
            │ • customer_analytics_db     │
            │ • sql_practice_db           │
            └──────────────────────────────┘
```

### 🔗 Взаимосвязь компонентов

| Компонент | Порт | Назначение |
|-----------|------|-----------|
| **Airflow** | 8080 | Планирование и запуск DAG-ов |
| **PostgreSQL** | 5432/5433 | База данных кредитных рисков и продаж |
| **Metabase** | 3030 | SQL-запросы и дашборды |
| **pgAdmin** | 5050 | Веб-интерфейс для PostgreSQL |
| **Grafana** | 3000 | Метрики и алерты |
| **n8n** | 5678 | Workflows и интеграции |
| **Node-RED** | 1880 | IoT и обработка событий |
| **Qdrant** | 6333 | Векторные данные |

---

## 🚀 Быстрый старт

### 1️⃣ Запуск стека

```bash
# Перейти в рабочую папку
cd /workspaces/docker-experiments/ai-stack

# Запустить все контейнеры
docker compose up -d

# Проверить статус
docker compose ps
```

### 2️⃣ Открыть интерфейсы

| Сервис | URL |
|--------|-----|
| Airflow | http://localhost:8080 (admin / admin) |
| Metabase | http://localhost:3030 |
| pgAdmin | http://localhost:5050 (admin@admin.com / admin) |
| Grafana | http://localhost:3000 (admin / admin) |

### 3️⃣ Остановить стек

```bash
docker compose down      # Остановить контейнеры
docker compose down -v   # + удалить тома (внимание! удаляет данные)
```

---

## 🗄️ PostgreSQL: базы данных и управление

### 📋 Текущие базы данных

| БД | Назначение | Таблицы |
|---|-----------|---------|
| **credit_risk_db** | Аналитика кредитных рисков | borrowers, loans, payments, risk_events |
| **sales_db** | Данные о продажах | products, sales |
| **customer_analytics_db** | Клиентская аналитика | (пусто) |
| **sql_practice_db** | Практика SQL | (пусто) |

### 🔍 Проверка статуса БД

```bash
# Список всех баз
docker exec postgres psql -U postgres -c "\l"

# Размер каждой базы
docker exec postgres psql -U postgres -c "
SELECT datname, pg_size_pretty(pg_database_size(datname)) 
FROM pg_database ORDER BY pg_database_size(datname) DESC;"

# Таблицы в credit_risk_db
docker exec postgres psql -U postgres -d credit_risk_db -c "\dt"

# Количество записей
docker exec postgres psql -U postgres -d credit_risk_db -c "
SELECT 'borrowers', COUNT(*) FROM borrowers
UNION ALL SELECT 'loans', COUNT(*) FROM loans
UNION ALL SELECT 'payments', COUNT(*) FROM payments
UNION ALL SELECT 'risk_events', COUNT(*) FROM risk_events;"
```

### ➕ Создание и управление БД

```bash
# Подключиться интерактивно
docker exec -it postgres psql -U postgres -d credit_risk_db

# Создать новую базу
docker exec postgres psql -U postgres -c "CREATE DATABASE новая_база;"

# Удалить базу (осторожно!)
docker exec postgres psql -U postgres -c "DROP DATABASE новая_база;"
```

### 🐘 Импорт Chinook SQLite в PostgreSQL
Если `chinook.db` загружен в корень репозитория, то импорт можно выполнить из Codespace host через `pgloader`.

1. Убедитесь, что контейнер PostgreSQL запущен:
```bash
cd /workspaces/docker-experiments/ai-stack
docker compose up -d postgres
```

2. Создайте базу данных `chinook_db`:
```bash
docker exec postgres psql -U postgres -c "CREATE DATABASE IF NOT EXISTS chinook_db;"
```

3. Запустите импорт:
```bash
cd /workspaces/docker-experiments
pgloader chinook.load
```

> Или выполните готовый скрипт импорта:
> ```bash
> cd /workspaces/docker-experiments/ai-stack
> ./import-chinook.sh
> ```

4. Проверьте, что таблицы импортировались:
```bash
docker exec postgres psql -U postgres -d chinook_db -c "\dt"
```

> В `chinook.load` целевой URL использует `localhost:5433` потому что сервис `postgres` проброшен на порт `5433` хоста.

**В интерактивном режиме psql:**
```sql
\l              -- список баз
\dt             -- список таблиц
\d имя_таблицы -- структура таблицы
SELECT * FROM имя;  -- данные
\q             -- выход
```

### 📊 Работа с данными sales_db

```bash
# Создание таблиц и вставка данных
docker exec postgres psql -U postgres -d sales_db << 'EOF'
CREATE TABLE IF NOT EXISTS products (
    product_id SERIAL PRIMARY KEY,
    name VARCHAR(100),
    category VARCHAR(50),
    price NUMERIC(10,2)
);

CREATE TABLE IF NOT EXISTS sales (
    sale_id SERIAL PRIMARY KEY,
    product_id INTEGER REFERENCES products(product_id),
    sale_date DATE,
    quantity INTEGER,
    amount NUMERIC(10,2)
);

INSERT INTO products (name, category, price) VALUES
    ('Ноутбук', 'Электроника', 75000),
    ('Мышь', 'Электроника', 1500),
    ('Книга', 'Книги', 800),
    ('Монитор', 'Электроника', 25000),
    ('Стол', 'Мебель', 12000)
ON CONFLICT DO NOTHING;

INSERT INTO sales (product_id, sale_date, quantity, amount) VALUES
    (1, '2026-01-15', 5, 375000),
    (2, '2026-01-15', 20, 30000),
    (1, '2026-02-10', 3, 225000),
    (3, '2026-02-10', 50, 40000),
    (4, '2026-03-05', 2, 50000),
    (5, '2026-03-15', 4, 48000)
ON CONFLICT DO NOTHING;
EOF

# Проверка данных
docker exec postgres psql -U postgres -d sales_db -c "
SELECT 'Продукты:' as info, COUNT(*) as count FROM products
UNION ALL SELECT 'Продажи:', COUNT(*) FROM sales;"
```

---

## 🌬️ Airflow: оркестрация и автоматизация

### 📌 Управление DAG-ами

```bash
# Список всех DAG-ов
docker compose exec airflow-webserver airflow dags list

# Проверить, видит ли Airflow DAG-файлы
docker compose exec airflow-webserver ls -la /opt/airflow/dags/

# Активировать DAG (снять паузу)
docker compose exec airflow-webserver airflow dags unpause credit_risk_check

# Запустить DAG вручную
docker compose exec airflow-webserver airflow dags trigger credit_risk_check

# Просмотреть логи
docker compose logs airflow-scheduler --tail=50
```

### 🔌 Подключения к базам данных

```bash
# Список всех подключений
docker compose exec airflow-webserver airflow connections list

# Добавить подключение к credit_risk_db
docker compose exec airflow-webserver airflow connections add 'postgres_default' \
    --conn-type 'postgres' \
    --conn-host 'postgres' \
    --conn-login 'postgres' \
    --conn-password 'postgres123' \
    --conn-port '5432' \
    --conn-schema 'credit_risk_db'

# Добавить подключение к sales_db
docker compose exec airflow-webserver airflow connections add 'postgres_sales' \
    --conn-type 'postgres' \
    --conn-host 'postgres' \
    --conn-login 'postgres' \
    --conn-password 'postgres123' \
    --conn-port '5432' \
    --conn-schema 'sales_db'

# Проверить подключение
docker compose exec airflow-webserver airflow connections list | grep postgres
```

### 🔄 После изменений конфигурации

```bash
docker compose restart airflow-webserver airflow-scheduler
sleep 60  # ждать инициализации
```

---

## 📊 Metabase: аналитика и визуализация

### 🎯 Создание SQL-запроса

1. Откройте **http://localhost:3030**
2. **+ Новый** → **Вопрос** → **Пользовательский запрос**
3. Выберите базу данных (например, `credit_risk_db`)
4. Напишите SQL (см. примеры ниже)
5. **Ctrl + Enter** — выполнить

### 📈 Типы визуализаций

| Тип | Назначение |
|-----|-----------|
| **Столбчатая** | Сравнение категорий |
| **Линейная** | Тренды по времени |
| **Круговая** | Доли от целого (%) |
| **Таблица** | Детальные данные |
| **Карточка** | Одно значение (KPI) |

### 🔧 Подключение новой базы к Metabase

1. Откройте http://localhost:3030/admin/settings/databases
2. **Добавить базу данных**
3. Заполните:
   - **Имя:** Sales Analytics
   - **Тип:** PostgreSQL
   - **Хост:** `postgres` (имя контейнера)
   - **Порт:** `5432` (внутренний)
   - **БД:** `sales_db`
   - **Пользователь:** `postgres`
   - **Пароль:** `postgres123`

---

## 📝 SQL-запросы для аналитики

### Анализ кредитных рисков

```sql
-- Портфель по отраслям
SELECT 
    b.industry,
    COUNT(l.loan_id) as loan_count,
    SUM(l.amount) as total_amount,
    AVG(l.amount) as avg_amount
FROM borrowers b
JOIN loans l ON b.borrower_id = l.borrower_id
GROUP BY b.industry
ORDER BY total_amount DESC;

-- Кредиты с риск-событиями
SELECT 
    l.loan_id,
    b.name as borrower,
    b.industry,
    l.amount,
    COUNT(re.event_id) as risk_event_count,
    STRING_AGG(DISTINCT re.event_type, ', ') as event_types
FROM loans l
JOIN borrowers b ON l.borrower_id = b.borrower_id
LEFT JOIN risk_events re ON l.loan_id = re.loan_id
GROUP BY l.loan_id, b.name, b.industry, l.amount
HAVING COUNT(re.event_id) > 0
ORDER BY risk_event_count DESC;

-- Платежи и задолженность
SELECT 
    l.loan_id,
    b.name as borrower,
    l.amount as loan_amount,
    SUM(p.amount) as total_paid,
    l.amount - SUM(p.amount) as remaining_debt
FROM loans l
JOIN borrowers b ON l.borrower_id = b.borrower_id
LEFT JOIN payments p ON l.loan_id = p.loan_id
GROUP BY l.loan_id, b.name, l.amount
ORDER BY remaining_debt DESC;
```

### Анализ продаж

```sql
-- Продажи по категориям
SELECT 
    p.category,
    COUNT(s.sale_id) as sale_count,
    SUM(s.quantity) as total_qty,
    SUM(s.amount) as total_sales,
    AVG(s.amount) as avg_sale
FROM sales s
JOIN products p ON s.product_id = p.product_id
GROUP BY p.category
ORDER BY total_sales DESC;

-- Топ-5 продуктов по выручке
SELECT 
    p.name,
    p.category,
    p.price,
    SUM(s.quantity) as total_qty,
    SUM(s.amount) as revenue
FROM sales s
JOIN products p ON s.product_id = p.product_id
GROUP BY p.name, p.category, p.price
ORDER BY revenue DESC
LIMIT 5;

-- Тренд продаж по дням
SELECT 
    DATE(s.sale_date) as sale_day,
    SUM(s.amount) as daily_sales,
    COUNT(s.sale_id) as transaction_count,
    SUM(s.quantity) as items_sold
FROM sales s
GROUP BY DATE(s.sale_date)
ORDER BY sale_day DESC;

-- Популярные продукты
SELECT 
    p.name,
    p.category,
    COUNT(s.sale_id) as times_sold,
    SUM(s.quantity) as total_quantity
FROM sales s
JOIN products p ON s.product_id = p.product_id
GROUP BY p.name, p.category
ORDER BY times_sold DESC;
```

---

## 🔧 Диагностика и отладка

### 📋 Полная диагностика

```bash
cd /workspaces/docker-experiments/ai-stack

# Запустить диагностический скрипт
./diagnose.sh или /workspaces/docker-experiments/diagnose.sh

# Сохранить результаты
./diagnose.sh > diagnosis_$(date +%Y%m%d_%H%M%S).txt
```

### ✅ Проверка портов и доступности

```bash
echo "=== ПРОВЕРКА ПОРТОВ ==="
curl -s http://localhost:8080 > /dev/null && echo "✅ 8080 (Airflow)" || echo "❌ 8080 (Airflow)"
curl -s http://localhost:3030 > /dev/null && echo "✅ 3030 (Metabase)" || echo "❌ 3030 (Metabase)"
curl -s http://localhost:5050 > /dev/null && echo "✅ 5050 (pgAdmin)" || echo "❌ 5050 (pgAdmin)"
curl -s http://localhost:3000 > /dev/null && echo "✅ 3000 (Grafana)" || echo "❌ 3000 (Grafana)"
curl -s http://localhost:5678 > /dev/null && echo "✅ 5678 (n8n)" || echo "❌ 5678 (n8n)"
curl -s http://localhost:1880 > /dev/null && echo "✅ 1880 (Node-RED)" || echo "❌ 1880 (Node-RED)"
curl -s http://localhost:6333 > /dev/null && echo "✅ 6333 (Qdrant)" || echo "❌ 6333 (Qdrant)"
```

### 🔍 Просмотр логов

```bash
# Логи Airflow WebServer
docker compose logs airflow-webserver --tail=50

# Логи Airflow Scheduler
docker compose logs airflow-scheduler --tail=50

# Логи PostgreSQL
docker compose logs postgres --tail=20

# Логи Metabase
docker compose logs metabase --tail=20

# Все логи
docker compose logs --tail=50
```

### ⚠️ Решение типичных проблем

| Проблема | Решение |
|----------|---------|
| **pgAdmin белый экран** | `docker compose restart pgadmin` затем откройте http://localhost:5050/login |
| **Airflow DAG не запускается** | Добавить подключение (см. раздел Airflow выше) |
| **Metabase не видит БД** | `docker compose restart metabase && sleep 30` |
| **Нет доступа к портам** | Открыть вкладку **PORTS** в VS Code → **Public** |
| **PostgreSQL не отвечает** | `docker compose logs postgres --tail=20` |
| **Airflow WebUI недоступен** | `curl -I http://localhost:8080` и проверить логи |

---

## 📁 Структура проекта

```
ai-stack/
├── docker-compose.yml              # Конфигурация контейнеров
├── diagnose.sh                     # Диагностика проекта
├── init.sql                        # SQL инициализация
├── 01-create-db.sql               # Создание БД
├── 02-schema-credit-risk.sql       # Схема рисков
│
├── airflow/
│   ├── dags/
│   │   ├── credit_risk_dag.py      # DAG анализа рисков
│   │   ├── credit_risk_check.py    # Мониторинг рисков
│   │   └── simple_test.py          # Тестовый DAG
│   ├── logs/                       # Логи DAG-ов
│   └── plugins/                    # Плагины Airflow
│
└── sql/
    ├── 01-create-db.sql           # Создание БД
    └── 02-schema-credit-risk.sql   # Схема таблиц
```

---

## 📱 Управление портами в VS Code

1. Откройте вкладку **`PORTS`** (внизу экрана, рядом с ТЕРМИНАЛ)
2. Для каждого нужного порта:
   - Нажмите на иконку "глаз" 👁️
   - Выберите **"Public"** для доступа из интернета
   - **"Private"** для доступа только внутри Codespace

---

## ✅ Чек-лист начало работы

- [ ] Перейти в папку: `cd /workspaces/docker-experiments/ai-stack`
- [ ] Запустить стек: `docker compose up -d`
- [ ] Проверить статус: `docker compose ps`
- [ ] Открыть порты Public во вкладке **PORTS**
- [ ] Проверить БД: `docker exec postgres psql -U postgres -c "\l"`
- [ ] Открыть Airflow: http://localhost:8080
- [ ] Открыть Metabase: http://localhost:3030
- [ ] При проблемах: `./diagnose.sh`

---

## 📚 Дополнительные ресурсы

- [PostgreSQL документация](https://www.postgresql.org/docs/)
- [Airflow документация](https://airflow.apache.org/docs/)
- [Metabase документация](https://www.metabase.com/docs/)
- [Docker Compose справка](https://docs.docker.com/compose/)
- [SQL для аналитики](https://www.postgresql.org/docs/current/sql.html)

---

---

## 🔍 Компоненты: назначение и связи

### 📊 PostgreSQL (Основное хранилище данных)
**Назначение:** Хранит все данные проекта в четырёх независимых базах данных.
- **Порт внешний:** 5433 (для подключения извне контейнеров)
- **Порт внутренний:** 5432 (для подключений между контейнерами)

**Связи:**
```
PostgreSQL (5432) ← ┬─ Airflow (DAG запросы)
                    ├─ Metabase (читает данные для дашбордов)
                    ├─ n8n (workflows)
                    ├─ Grafana (метрики)
                    └─ pgAdmin (управление БД)
```

**Текущие базы:**
| БД | Размер | Назначение |
|----|--------|-----------|
| credit_risk_db | 7.7 MB | Основная БД: заёмщики, кредиты, платежи, риск-события |
| sales_db | 7.7 MB | Данные о продажах: продукты, транзакции |
| customer_analytics_db | 7.4 MB | Резервная (готова к использованию) |
| sql_practice_db | 7.4 MB | Для обучения SQL |

---

### 🌬️ Airflow (Оркестрация и автоматизация)
**Назначение:** Планирует и автоматически запускает DAG-ы (рабочие процессы) в установленное время.
- **Порт:** 8080
- **URL:** http://localhost:8080
- **Логин/пароль:** admin / admin

**Как работает:**
1. DAG-ы (Python файлы) расположены в `/airflow/dags/`
2. Scheduler постоянно проверяет, нужно ли что-то запустить
3. Executor запускает задачи в LocalExecutor (на одной машине)
4. Результаты сохраняются в БД Airflow (в airflow-postgres)

**Связи:**
```
Airflow ← DAG файлы (credit_risk_dag.py, test_dag.py)
    ↓
    ├─ Выполняет SQL запросы → PostgreSQL
    ├─ Логирует результаты → airflow-postgres (БД для Airflow)
    └─ Отправляет уведомления (настраивается)
```

**Текущие DAG-ы:**
| DAG | Файл | Назначение | Статус |
|-----|------|-----------|--------|
| credit_risk_check | test_dag.py | Проверка количества заёмщиков | Активен |
| credit_risk_monitoring | credit_risk_dag.py | Мониторинг рисков (multi-task) | Активен |
| simple_test | simple_test.py | Тестовый DAG | Активен |

---

### 📊 Metabase (Визуализация и аналитика)
**Назначение:** Веб-интерфейс для написания SQL запросов и создания интерактивных дашбордов.
- **Порт:** 3030
- **URL:** http://localhost:3030
- **Логин:** создаётся при первом входе

**Как работает:**
1. Подключается к PostgreSQL (читает данные только)
2. Можно писать SQL прямо в веб-интерфейсе
3. Результаты визуализируются графиками, таблицами, картами
4. Дашборды сохраняются и могут быть поделены

**Связи:**
```
Metabase (3030)
    ├─ Читает → PostgreSQL (credit_risk_db, sales_db)
    ├─ Сохраняет настройки → metabase (БД)
    └─ Выводит → Веб-браузер (дашборды)
```


# 1. Остановить Metabase
docker compose stop metabase

# 2. Создать volume
docker volume create metabase_data

# 3. Запустить с volume
docker compose up -d metabase

# 4. Проверить, что данные сохраняются
docker volume inspect metabase_data

---

### 📈 Grafana (Мониторинг и алерты)
**Назначение:** Для мониторинга метрик и создания алертов в реальном времени.
- **Порт:** 3000
- **URL:** http://localhost:3000
- **Логин/пароль:** admin / admin

**Связи:**
```
Grafana (3000)
    ├─ Читает → PostgreSQL (через data source)
    ├─ Мониторит → Здоровье контейнеров
    └─ Алерты → Email, Slack, Webhook
```

---

### 🔧 n8n (Workflow автоматизация)
**Назначение:** Визуальный конструктор workflows для интеграции сервисов без кода.
- **Порт:** 5678
- **URL:** http://localhost:5678
- **Назначение:** Интеграция Airflow ↔ Metabase ↔ внешние API

**Связи:**
```
n8n (5678)
    ├─ Триггер → PostgreSQL (данные изменились)
    ├─ Действие → HTTP запросы, Email, Slack
    └─ Хранит workflows → n8n (БД в PostgreSQL)
```

---

### 🔴 Node-RED (IoT и потоковые данные)
**Назначение:** Обработка событий в реальном времени, работа с IoT датчиками.
- **Порт:** 1880
- **URL:** http://localhost:1880
- **Связь:** Может отправлять данные в PostgreSQL через API

---

### 🌐 pgAdmin (Управление БД)
**Назначение:** Веб-интерфейс для управления PostgreSQL.
- **Порт:** 5050
- **URL:** http://localhost:5050
- **Логин/пароль:** admin@admin.com / admin

**Используется для:**
- Просмотра таблиц и структуры БД
- Выполнения SQL запросов (для администраторов)
- Резервного копирования БД
- Импорта/экспорта данных

---

### 🔍 Qdrant (Векторная БД)
**Назначение:** Хранилище векторных embeddings для поиска по семантике.
- **Порт:** 6333
- **API:** http://localhost:6333

**Связи:**
```
Qdrant (6333)
    ←─ Получает векторы → из Python кода, n8n
    ←─ Поиск → по семантическому сходству
```

---

## 📋 Статус проекта (2026-06-10)

### ✅ Что работает

**Docker контейнеры (10 активных):**
```
✅ postgres (БД основная)          | 0.0.0.0:5433->5432/tcp | Healthy
✅ airflow-webserver               | 0.0.0.0:8080->8080/tcp | Running
✅ airflow-scheduler               | 8080/tcp (внутренний)   | Running
✅ airflow-postgres (БД для AF)    | 0.0.0.0:5434->5432/tcp | Healthy
✅ metabase                        | 0.0.0.0:3030->3000/tcp | Running (47 мин)
✅ grafana                         | 0.0.0.0:3000->3000/tcp | Running
✅ n8n                             | 0.0.0.0:5678->5678/tcp | Running
✅ node-red                        | 0.0.0.0:1880->1880/tcp | Running (Healthy)
✅ pgadmin                         | 0.0.0.0:5050->80/tcp   | Running
✅ qdrant                          | 0.0.0.0:6333->6333/tcp | Running
```

**PostgreSQL (статус):**
```
✅ Все 4 рабочие БД созданы и инициализированы
✅ credit_risk_db: 4 таблицы (borrowers, loans, payments, risk_events)
✅ sales_db: 2 таблицы (products, sales)
✅ customer_analytics_db: пусто (готова к использованию)
✅ sql_practice_db: пусто (готова к практике)
✅ Размеры оптимальны (7-12 MB каждая)
```

**Airflow DAG-ы (3 активных):**
```
✅ credit_risk_check      | test_dag.py        | Запущен успешно
✅ credit_risk_monitoring | credit_risk_dag.py | Запущен успешно (2 tasks)
✅ simple_test            | simple_test.py     | Запущен успешно
```

**Airflow подключения:**
```
✅ postgres_sales      → sales_db (для Airflow DAG-ов)
✅ postgres_default    → credit_risk_db (для Airflow DAG-ов)
✅ qdrant_default      → Qdrant (вектор БД)
```

**Порты (видимость в Codespace):**
```
✅ 8080 (Airflow)        | Public
✅ 3030 (Metabase)       | Public
✅ 3000 (Grafana)        | Public
✅ 5678 (n8n)            | Public
✅ 1880 (Node-RED)       | Public
✅ 5050 (pgAdmin)        | Public
✅ 6333 (Qdrant)         | Public
❌ 5433 (PostgreSQL)     | Closed (внешний доступ не требуется)
```

---

### 🎯 Использование памяти (CPU & RAM)
```
Компонент           | CPU % | RAM (из 7.75 GB)
─────────────────────────────────────────
airflow-scheduler   | 32%   | 478.6 MB  (самый требовательный)
metabase            | 0.7%  | 1.26 GB   (второй по объёму)
airflow-webserver   | 0.1%  | 726 MB    
pgadmin             | 0%    | 265 MB
n8n                 | 0.1%  | 298 MB
node-red            | 0%    | 60 MB
postgres            | 0%    | 73 MB
qdrant              | 0%    | 54 MB
grafana             | 1%    | 175 MB

Итого: ~3.3 GB из 7.75 GB (43% используется)
```

---

### 📁 Структура файлов и их назначение

```
ai-stack/
├── docker-compose.yml              # 🎛️ Конфигурация всех 10 контейнеров
├── init.sql                        # 🗄️ SQL скрипт инициализации БД при запуске
├── 01-create-db.sql               # 📋 Создание БД и таблиц
├── 02-schema-credit-risk.sql       # 📊 Схема таблиц для credit_risk_db
│
├── airflow/
│   ├── dags/
│   │   ├── credit_risk_dag.py      # 📌 DAG с 2 tasks (check_borrowers, check_loans)
│   │   ├── test_dag.py             # 🧪 Тестовый DAG
│   │   └── simple_test.py          # ✅ Простой тестовый DAG
│   ├── logs/                       # 📝 Логи выполнения DAG-ов (6 дней данных)
│   └── plugins/                    # 🔌 Пользовательские плагины (пусто)
│
└── sql/
    ├── 01-create-db.sql           # Резервные копии SQL
    └── 02-schema-credit-risk.sql
```

---

### 🔗 Поток данных в системе

**Типичный сценарий работы:**

```
1️⃣ ИСТОЧНИК ДАННЫХ
   └─→ PostgreSQL (credit_risk_db)

2️⃣ ОРКЕСТРАЦИЯ
   └─→ Airflow Scheduler проверяет расписание каждую минуту
   └─→ Если пришло время, запускает DAG
   └─→ DAG выполняет SQL запросы

3️⃣ ХРАНЕНИЕ РЕЗУЛЬТАТОВ
   └─→ Результаты сохраняются обратно в PostgreSQL
   └─→ Метаданные логируются в airflow-postgres

4️⃣ ВИЗУАЛИЗАЦИЯ
   └─→ Metabase читает новые данные
   └─→ Пользователь видит обновлённые графики
   └─→ Grafana проверяет пороги алертов

5️⃣ АВТОМАТИЗАЦИЯ
   └─→ n8n отправляет уведомления (Email, Slack)
   └─→ Node-RED обрабатывает события в реальном времени

6️⃣ УПРАВЛЕНИЕ
   └─→ pgAdmin - управление БД
   └─→ Qdrant - поиск по семантике
```

---

### 💡 Как что-то изменить

**Добавить новый DAG:**
1. Создать файл в `/airflow/dags/my_dag.py`
2. Airflow автоматически обнаружит его через 1-2 минуты
3. Появится в WebUI на вкладке DAGs

**Добавить новую БД:**
```bash
docker exec postgres psql -U postgres -c "CREATE DATABASE новая_база;"
# Затем подключить в Metabase
```

**Перезагрузить контейнеры:**
```bash
docker compose restart          # мягкий перезапуск
docker compose down && up -d    # жёсткий перезапуск (потеря данных!)
```

**Посмотреть логи любого компонента:**
```bash
docker compose logs metabase --tail=50   # последние 50 строк
docker compose logs airflow-scheduler -f # следить в реальном времени
```



---

## 📸 Снимок состояния на 2026-06-10

### ✅ Запуск стека - все контейнеры онлайн
```bash
$ docker compose up -d

[+] Running 12/12
 ✔ Container postgres           Healthy                    0.7s
 ✔ Container pgadmin            Running                     0.0s
 ✔ Container grafana            Running                     0.0s
 ✔ Container qdrant             Running                     0.0s
 ✔ Container airflow-postgres   Healthy                    0.7s
 ✔ Container n8n                Running                     0.0s
 ✔ Container airflow-webserver  Running                     0.0s
 ✔ Container node-red           Running                     0.0s
 ✔ Container airflow-scheduler  Running                     0.0s
 ✔ Container metabase           Running                     0.0s

✅ 10 основных контейнеров + 2 инициализирующих запущены
```

### 📊 Airflow: все DAG-ы активны и работают
```bash
$ docker compose exec airflow-webserver airflow dags list

dag_id                 | fileloc                     | is_paused
credit_risk_check      | /opt/airflow/dags/test_dag  | False ✅
credit_risk_monitoring | /opt/airflow/dags/credit... | False ✅
simple_test            | /opt/airflow/dags/simple... | False ✅

✅ Все 3 DAG-а видны Airflow и готовы к выполнению
```

### 📈 Результаты: DAG-ы выполнились успешно
```bash
TaskInstance Finished: 
  dag_id=credit_risk_monitoring, 
  task_id=check_loans_count, 
  state=SUCCESS, 
  run_duration=0.587 sec ✅

DagRun Finished: 
  dag_id=credit_risk_monitoring, 
  state=SUCCESS, 
  run_duration=4.049 sec ✅

✅ Нет ошибок - всё работает идеально!
```

### 🗄️ PostgreSQL: 4 рабочие БД инициализированы
```bash
Database                 | Size     | Таблиц | Статус
--------------------------|----------|--------|-------
credit_risk_db           | 7.7 MB   | 4      | ✅ Основная
sales_db                 | 7.7 MB   | 2      | ✅ Рабочая
customer_analytics_db    | 7.4 MB   | 0      | (готова)
sql_practice_db          | 7.4 MB   | 0      | (готова)

✅ credit_risk_db таблицы:
   - borrowers (заёмщики)
   - loans (кредиты)
   - payments (платежи)
   - risk_events (события рисков)

✅ sales_db таблицы:
   - products (каталог)
   - sales (транзакции)
```

### 🔌 Airflow: подключения к БД протестированы
```bash
postgres_sales    → sales_db        ✅ готово
postgres_default  → credit_risk_db  ✅ готово

✅ Оба подключения работают без ошибок
```

### 💾 Использование ресурсов (оптимально)
```bash
Компонент           | CPU %  | RAM        | Статус
airflow-scheduler   | 32%    | 478 MB     | ⚙️ Работает
metabase            | 0.7%   | 1.26 GB    | 📊 Готов
airflow-webserver   | 0.1%   | 726 MB     | 🌐 WebUI
pgadmin             | 0%     | 265 MB     | 🔧 Управление
postgres            | 0%     | 73 MB      | 💾 Основная БД

ИТОГО: 3.3 GB из 7.75 GB (43% - отлично!)
```

### 🌐 Все портов открыты и доступны
```bash
✅ 8080 (Airflow)    → http://localhost:8080
✅ 3030 (Metabase)   → http://localhost:3030
✅ 3000 (Grafana)    → http://localhost:3000
✅ 5678 (n8n)        → http://localhost:5678
✅ 1880 (Node-RED)   → http://localhost:1880
✅ 5050 (pgAdmin)    → http://localhost:5050
✅ 6333 (Qdrant)     → http://localhost:6333

✅ Все сервисы отвечают и доступны из Codespace
```

---

## 🎯 Выводы и статус системы

| Компонент | Статус | Время работы | Примечание |
|-----------|--------|-------------|-----------|
| **PostgreSQL** | ✅ Healthy | ~2 часа | Все БД инициализированы |
| **Airflow** | ✅ Running | ~2 часа | DAG-ы выполняются успешно |
| **Metabase** | ✅ Running | ~47 мин | Готов к использованию |
| **Grafana** | ✅ Running | ~2 часа | Мониторинг активен |
| **n8n** | ✅ Running | ~2 часа | Workflows готовы |
| **Node-RED** | ✅ Healthy | ~2 часа | IoT готов |
| **pgAdmin** | ✅ Running | ~2 часа | Управление БД работает |
| **Qdrant** | ✅ Running | ~2 часа | Векторная БД работает |

### 🎉 ИТОГ: Система полностью функциональна и готова к использованию!

---

**Последнее обновление:** 2026-08-11 | **Автор:** MartinMinart | **Статус:** ✅ Все компоненты работают



# Смотрим логи
docker compose logs --tail=20

# Смотрим логи
docker compose logs metabase --tail=30


# Проверить статус
cd /workspaces/docker-experiments/ai-stack && docker compose ps

# Проверить порты
for port in 8080 3000 3030 5678 1880 5050 5433 5434 6333; do
    nc -z localhost $port && echo "✅ $port" || echo "❌ $port"
done

# Проверить все порты
```bash
echo "=== ПРОВЕРКА ПОРТОВ ==="
for port in 8080 3000 3030 5678 1880 5050 5433 5434 6333; do
    if nc -z localhost $port 2>/dev/null; then
        echo "✅ Порт $port - ДОСТУПЕН"
    else
        echo "❌ Порт $port - НЕ ДОСТУПЕН"
    fi
done
```

# Проверяем порты в docker-experiments
cd /workspaces/docker-experiments/ai-stack
docker compose ps --format "table {{.Name}}\t{{.Ports}}"

# Проверим оба Docker окружения
echo "=== AI-STACK (docker-experiments) ==="
cd /workspaces/docker-experiments/ai-stack
docker compose ps --format "table {{.Name}}\t{{.Status}}\t{{.Ports}}"


# Перейти в проект
cd /workspaces/docker-experiments

# Анализ проекта
pa

# Docker диагностика
docker-diag

### 🧾 ШПАРГАЛКА ПО GIT И КОММИТАМ

> Подробная шпаргалка по алиасам, .bashrc и быстрому старту: [bashrc_reference.md](bashrc_reference.md)

#### Быстрый цикл работы
```bash
cd /workspaces/docker-experiments
git status
git add .
git commit -m "описание изменений"
git push
```

#### Быстрый вариант для всех изменений
```bash
./commit-all.sh "обновил папки и файлы"
```

#### Полезные алиасы (по аналогии с другими проектами)
```bash
alias st='git status'
alias gst='git status'
alias ga='git add .'
alias gc='git commit -m'
alias gp='git push'
alias gl='git pull'
```

#### Дополнительные алиасы для этого проекта
```bash
# Перейти в корень проекта
alias dp='cd /workspaces/docker-experiments'

# Перейти в Docker стек
alias dpa='cd /workspaces/docker-experiments/ai-stack'

# Показать статус контейнеров
alias dps='docker compose ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"'

# Посмотреть логи контейнеров
alias dpl='cd /workspaces/docker-experiments/ai-stack && docker compose logs --tail=50'

# Запустить стек
alias dpu='cd /workspaces/docker-experiments/ai-stack && docker compose up -d'

# Остановить стек
alias dpd='cd /workspaces/docker-experiments/ai-stack && docker compose down'

# Быстрая диагностика
alias docker-diag='bash /workspaces/docker-experiments/diagnose.sh'
```

#### Применить алиасы
```bash
source ~/.bashrc
# или
source ~/.zshrc
```

#### Полезные команды перед коммитом
```bash
git status
git diff --stat
git log --oneline -5
```

#### Если нужно отменить или откатить
```bash
git restore --staged .
git restore -- path/to/file
git checkout -b feature/my-change
```

#### Проверка перед отправкой
```bash
git status
git remote -v
```

### 🌿 ШПАРГАЛКА ПО РАБОТЕ С ВЕТКАМИ

```bash
# Посмотреть ветки
git branch

# Создать новую ветку
git checkout -b feature/my-change

# Переключиться на main
git checkout main

# Вернуться к предыдущей ветке
git checkout -

# Объединить ветку в текущую
git merge feature/my-change

# Удалить локальную ветку после merge
git branch -d feature/my-change

# Отправить ветку на GitHub
git push -u origin feature/my-change
```

### 🔐 БЕЗОПАСНОСТЬ И ЧТО НЕ КОММИТИТЬ

```bash
# Не коммитить
.env
.env.local
*.log
__pycache__/
```

```bash
# Если нужен шаблон переменных
cp .env.example .env 2>/dev/null || true
```

### ИТОГОВАЯ ШПАРГАЛКА
#### В CODESPACES (любой проект):
bash
help            # Список всех команд
st              # Статус
pa              # Анализ текущего проекта
pa --save       # Сохранить отчёт
docker-diag     # Диагностика Docker

#### Для docker-experiments
```bash
# Быстрый старт по алиасам и bashrc
cat bashrc_reference.md
# или открой в редакторе
code bashrc_reference.md
```

### Для DOCKER-EXPERIMENTS проекта:
cd /workspaces/docker-experiments && docker-diag



#### Быстрый скрипт для восстановления всех сервисов
```bash
cat > ~/bin/fix-ai-stack << 'EOF'
#!/bin/bash
echo "🔧 Восстановление AI-STACK сервисов..."

cd /workspaces/docker-experiments/ai-stack

echo "1️⃣ Останавливаем всё..."
docker compose down

echo "2️⃣ Удаляем проблемные контейнеры..."
docker compose rm -f

echo "3️⃣ Запускаем заново..."
docker compose up -d

echo "4️⃣ Проверяем статус..."
sleep 10
docker compose ps

echo ""
echo "📌 Доступные сервисы:"
echo "   Airflow:  http://localhost:8080"
echo "   Grafana:  http://localhost:3000"
echo "   Metabase: http://localhost:3030"
echo "   n8n:      http://localhost:5678"
echo "   Node-RED: http://localhost:1880"
echo "   PgAdmin:  http://localhost:5050"
echo "   Qdrant:   http://localhost:6333"

echo ""
echo "💡 Если порты не отображаются, добавь их вручную во вкладке ПОРТЫ"
EOF

chmod +x ~/bin/fix-ai-stack
```

### Запускаем:
```bash
fix-ai-stack
```


# Проверяем БД Airflow
docker compose exec airflow-postgres psql -U airflow -c "\l"

# Смотрим логи
docker compose logs airflow-webserver --tail=30
docker compose logs airflow-scheduler --tail=30

Airflow доступен!
Для входа в Airflow:

Логин: admin

Пароль: admin

Если не работает, попробуй создать пользователя:

bash
cd /workspaces/docker-experiments/ai-stack

# Создать пользователя Airflow
docker compose exec airflow-webserver airflow users create \
    --username admin \
    --password admin \
    --firstname Admin \
    --lastname User \
    --role Admin \
    --email admin@example.com


    🎯 ПОЛЕЗНЫЕ КОМАНДЫ ДЛЯ ЛЮБОГО ПРОЕКТА
Основные команды (работают везде)
bash
help                    # Показать все команды
st                      # Статус глобальных команд
pa                      # Анализ текущего проекта
pa --save               # Анализ с сохранением отчёта
docker-diag             # Диагностика Docker (если есть Docker)
analyze-all             # Анализ всех проектов сразу
Навигация
bash
pwd                     # Где я сейчас?
ls                      # Что в текущей папке?
ls -la                  # Детальный список
cd /workspaces          # Перейти в папку со всеми проектами
cd ~/bin                # Перейти в папку с командами
Git команды
bash
git status              # Что изменилось?
git branch              # На какой я ветке?
git log --oneline -5    # Последние 5 коммитов
git add .               # Добавить все изменения
git commit -m "текст"   # Сохранить изменения
git push                # Отправить на GitHub
Поиск файлов
bash
find . -name "*.sql"    # Найти все SQL файлы
find . -name "*.ipynb"  # Найти все Jupyter notebooks
grep -r "STDDEV" --include="*.sql" .  # Искать STDDEV в SQL

## 📊 **Теперь рабочие алиасы**

| Команда | Что делает |
|---------|------------|
| `./commit-all.sh "сообщение"` | Добавляет все изменения, создаёт коммит и отправляет |
| `st` или `git status` | Статус Git |
| `ga` | Добавить все изменения |
| `gc "сообщение"` | Создать коммит |
| `gp` | Отправить в GitHub |
| `gl` | Получить изменения |
| `gco ветка` | Переключить ветку |
| `gb` | Список веток |

# Заархивировать папу для скачивания
```bash
cd /workspaces/docker-experiments
zip -r export_docker-experiments_$(date +%Y%m%d).zip "EXPORT_FILES [DOWNLOAD]"/
```

# Быстрый цикл коммита
```bash
cd /workspaces/docker-experiments
git status
git add .
git commit -m "описание изменений"
git push
```