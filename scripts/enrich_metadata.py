#!/usr/bin/env python3
# ============================================================
# scripts/enrich_metadata.py
# ============================================================
# Назначение: обогащение каталога OpenMetadata 1.10.0 через REST API
# (после ingestion таблиц из postgres_metadata.yaml):
#   - Domain:  src → «Источники», dds → «Ядро DWH», dm → «Витрины»;
#   - Owner:   src/dds → команда data-engineering, dm → команда analytics;
#   - Tier:    dm.loan_daily → Tier1 (классификация Tier);
#   - PII:     таблица src.clients → тег PersonalData.PII.
#
# Токен берётся ТОЛЬКО из переменной окружения OM_JWT_TOKEN
# (см. openmetadata/README.md, раздел «Получить JWT-токен»).
# В коде и файлах токен не хранится.
#
# Запуск (из корня репозитория, после ingestion):
#   PowerShell:
#     $env:OM_JWT_TOKEN = "<токен>"
#     py -3 scripts/enrich_metadata.py
#   bash:
#     export OM_JWT_TOKEN="<токен>"
#     python3 scripts/enrich_metadata.py
#   Пробный прогон без изменений:
#     py -3 scripts/enrich_metadata.py --dry-run
#
# Переменные окружения:
#   OM_JWT_TOKEN  — обязательна, JWT администратора/бота OpenMetadata;
#   OM_API_URL    — адрес API, по умолчанию http://localhost:8585/api.
#
# Зависимости: только стандартная библиотека Python 3.9+.
#
# TODO: скрипт НЕ проверялся на живом OpenMetadata (Docker не запускался).
#   Пути и тела запросов — по REST API OpenMetadata 1.10 (PUT создаёт или
#   обновляет сущность по name; PATCH — JSON Patch по id таблицы).
#   При первом запуске проверить ответы API (в т.ч. что имена доменов с
#   кириллицей/пробелом «Ядро DWH» принимаются валидацией OpenMetadata;
#   при отказе — заменить name на латиницу в DOMAINS ниже).
# ============================================================

from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

# Имена сервиса и базы из openmetadata/ingestion/postgres_metadata.yaml
SERVICE_NAME = "bank_dwh_training"
DATABASE_NAME = "bank_dwh_training"
FQN_PREFIX = f"{SERVICE_NAME}.{DATABASE_NAME}."

# --- Целевые домены (schema → домен) ---------------------------------
DOMAINS = {
    "src": {
        "name": "Источники",
        "description": "Источники (staging): сырые данные CRM, ABS, кредитной системы, взыскания и главной книги.",
    },
    "dds": {
        "name": "Ядро DWH",
        "description": "Детальный согласованный слой (DDS): измерения, включая SCD2.",
    },
    "dm": {
        "name": "Витрины",
        "description": "Витрины данных (Data Marts) для аналитики и отчётности.",
    },
}

# --- Команды-владельцы (Owner) ---------------------------------------
TEAMS = {
    "data-engineering": {
        "name": "data-engineering",
        "displayName": "Data Engineering",
        "description": "Команда инженерии данных: источники и ядро DWH.",
        "teamType": "Group",
    },
    "analytics": {
        "name": "analytics",
        "displayName": "Analytics",
        "description": "Аналитическая команда — владелец витрин.",
        "teamType": "Group",
    },
}

# Схема → (ключ домена, ключ команды-владельца)
SCHEMA_RULES = {
    "src": ("src", "data-engineering"),
    "dds": ("dds", "data-engineering"),
    "dm": ("dm", "analytics"),
}

# --- Классификации и теги ---------------------------------------------
TIER_CLASSIFICATION = "Tier"
TIER_TAGS = {
    "Tier1": "Критичная витрина/таблица (Tier 1).",
    "Tier2": "Важная таблица (Tier 2).",
    "Tier3": "Вспомогательная таблица (Tier 3).",
}
PII_CLASSIFICATION = "PersonalData"
PII_TAG_NAME = "PII"
PII_TAG_DESC = "Персональные данные (в тренажёре — синтетические)."

# FQN таблицы → список FQN тегов
TABLE_TAG_RULES = {
    FQN_PREFIX + "dm.loan_daily": [f"{TIER_CLASSIFICATION}.Tier1"],
    FQN_PREFIX + "src.clients": [f"{PII_CLASSIFICATION}.{PII_TAG_NAME}"],
}


class OpenMetadataClient:
    """Минимальный клиент REST API OpenMetadata (stdlib, urllib)."""

    def __init__(self, api_url: str, token: str, dry_run: bool = False) -> None:
        self.api_url = api_url.rstrip("/")
        self.token = token
        self.dry_run = dry_run

    def request(self, method: str, path: str, payload=None, content_type="application/json"):
        url = self.api_url + path
        headers = {
            "Authorization": f"Bearer {self.token}",
            "Accept": "application/json",
        }
        data = None
        if payload is not None:
            data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
            headers["Content-Type"] = content_type
        req = urllib.request.Request(url, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                raw = resp.read().decode("utf-8")
                return resp.status, (json.loads(raw) if raw else None)
        except urllib.error.HTTPError as exc:
            raw = exc.read().decode("utf-8", errors="replace")
            try:
                body = json.loads(raw)
            except ValueError:
                body = raw
            return exc.code, body
        except urllib.error.URLError as exc:
            sys.exit(f"Ошибка подключения к OpenMetadata ({url}): {exc.reason}")

    def get(self, path: str):
        return self.request("GET", path)

    def put(self, path: str, payload):
        return self.request("PUT", path, payload, "application/json")

    def patch(self, path: str, ops):
        return self.request("PATCH", path, ops, "application/json-patch+json")


def ensure_domain(client: OpenMetadataClient, name: str, description: str):
    """Найти домен по имени или создать его. Возвращает объект домена."""
    quoted = urllib.parse.quote(name, safe="")
    status, body = client.get(f"/v1/domains/name/{quoted}")
    if status == 200:
        print(f"  домен уже есть: {name} ({body.get('id')})")
        return body
    if client.dry_run:
        print(f"  [dry-run] создать домен: {name}")
        return {"id": "<new-domain-id>", "name": name}
    status, body = client.put("/v1/domains", {"name": name, "description": description})
    if status not in (200, 201):
        raise RuntimeError(f"Не удалось создать домен {name}: HTTP {status}: {body}")
    print(f"  домен создан: {name} ({body.get('id')})")
    return body


def ensure_team(client: OpenMetadataClient, team: dict):
    """Найти команду по имени или создать её. Возвращает объект команды."""
    quoted = urllib.parse.quote(team["name"], safe="")
    status, body = client.get(f"/v1/teams/name/{quoted}")
    if status == 200:
        print(f"  команда уже есть: {team['name']} ({body.get('id')})")
        return body
    if client.dry_run:
        print(f"  [dry-run] создать команду: {team['name']}")
        return {"id": "<new-team-id>", "name": team["name"]}
    status, body = client.put("/v1/teams", team)
    if status not in (200, 201):
        raise RuntimeError(f"Не удалось создать команду {team['name']}: HTTP {status}: {body}")
    print(f"  команда создана: {team['name']} ({body.get('id')})")
    return body


def ensure_classification(client: OpenMetadataClient, name: str, description: str):
    """Найти классификацию или создать её."""
    quoted = urllib.parse.quote(name, safe="")
    status, body = client.get(f"/v1/classifications/name/{quoted}")
    if status == 200:
        return body
    if client.dry_run:
        print(f"  [dry-run] создать классификацию: {name}")
        return {"name": name}
    status, body = client.put("/v1/classifications", {"name": name, "description": description})
    if status not in (200, 201):
        raise RuntimeError(f"Не удалось создать классификацию {name}: HTTP {status}: {body}")
    print(f"  классификация создана: {name}")
    return body


def ensure_tag(client: OpenMetadataClient, classification: str, name: str, description: str):
    """Найти тег или создать его в классификации."""
    fqn = f"{classification}.{name}"
    quoted = urllib.parse.quote(fqn, safe="")
    status, body = client.get(f"/v1/tags/name/{quoted}")
    if status == 200:
        return body
    if client.dry_run:
        print(f"  [dry-run] создать тег: {fqn}")
        return {"name": name, "fullyQualifiedName": fqn}
    status, body = client.put(
        "/v1/tags",
        {"name": name, "classification": classification, "description": description},
    )
    if status not in (200, 201):
        raise RuntimeError(f"Не удалось создать тег {fqn}: HTTP {status}: {body}")
    print(f"  тег создан: {fqn}")
    return body


def list_tables(client: OpenMetadataClient):
    """Получить все таблицы каталога (с пагинацией)."""
    tables = []
    after = None
    while True:
        path = "/v1/tables?limit=1000"
        if after:
            path += "&after=" + urllib.parse.quote(after, safe="")
        status, body = client.get(path)
        if status != 200:
            raise RuntimeError(f"Не удалось получить список таблиц: HTTP {status}: {body}")
        data = body.get("data", []) if isinstance(body, dict) else []
        tables.extend(data)
        after = body.get("paging", {}).get("after") if isinstance(body, dict) else None
        if not after or not data:
            break
    return tables


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Обогащение каталога OpenMetadata: Domain, Owner, Tier, PII."
    )
    parser.add_argument(
        "--api-url",
        default=os.environ.get("OM_API_URL", "http://localhost:8585/api"),
        help="Адрес REST API OpenMetadata (по умолчанию OM_API_URL или http://localhost:8585/api)",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Только показать планируемые изменения, ничего не изменять.",
    )
    args = parser.parse_args()

    token = os.environ.get("OM_JWT_TOKEN", "").strip()
    if not token:
        print(
            "ОШИБКА: не задана переменная окружения OM_JWT_TOKEN.\n"
            "Получите токен по инструкции openmetadata/README.md, раздел 3, "
            "и повторите запуск.",
            file=sys.stderr,
        )
        return 2

    client = OpenMetadataClient(args.api_url, token, dry_run=args.dry_run)
    errors = 0

    try:
        print("1. Домены данных")
        domain_objs = {
            key: ensure_domain(client, spec["name"], spec["description"])
            for key, spec in DOMAINS.items()
        }

        print("2. Команды-владельцы (Owner)")
        team_objs = {
            key: ensure_team(client, spec) for key, spec in TEAMS.items()
        }

        print("3. Классификации и теги")
        ensure_classification(client, TIER_CLASSIFICATION, "Уровень критичности данных (Tier).")
        tag_fqns = {}
        for tag_name, desc in TIER_TAGS.items():
            tag_obj = ensure_tag(client, TIER_CLASSIFICATION, tag_name, desc)
            tag_fqns[f"{TIER_CLASSIFICATION}.{tag_name}"] = tag_obj
        ensure_classification(client, PII_CLASSIFICATION, "Классификация персональных данных.")
        pii_obj = ensure_tag(client, PII_CLASSIFICATION, PII_TAG_NAME, PII_TAG_DESC)
        tag_fqns[f"{PII_CLASSIFICATION}.{PII_TAG_NAME}"] = pii_obj

        print("4. Таблицы: Domain, Owner, Tier/PII")
        tables = list_tables(client)
        target_tables = [t for t in tables if str(t.get("fullyQualifiedName", "")).startswith(FQN_PREFIX)]
        if not target_tables:
            print(
                f"В каталоге нет таблиц с префиксом {FQN_PREFIX}. "
                "Сначала выполните ingestion postgres_metadata.yaml.",
                file=sys.stderr,
            )
            return 1

        for table in target_tables:
            fqn = table["fullyQualifiedName"]
            rest = fqn[len(FQN_PREFIX):]
            schema_name = rest.split(".", 1)[0]
            if schema_name not in SCHEMA_RULES:
                continue
            domain_key, owner_key = SCHEMA_RULES[schema_name]
            domain_obj = domain_objs[domain_key]
            team_obj = team_objs[owner_key]
            tag_list = TABLE_TAG_RULES.get(fqn, [])

            ops = [
                {
                    "op": "add",
                    "path": "/domain",
                    "value": {"id": domain_obj["id"], "type": "domain"},
                },
                {
                    "op": "add",
                    "path": "/owners",
                    "value": [{"id": team_obj["id"], "type": "team"}],
                },
            ]
            if tag_list:
                ops.append(
                    {
                        "op": "add",
                        "path": "/tags",
                        "value": [
                            {
                                "tagFQN": tag_fqn,
                                "labelType": "Manual",
                                "state": "Confirmed",
                                "source": "Classification",
                            }
                            for tag_fqn in tag_list
                        ],
                    }
                )

            if client.dry_run:
                print(
                    f"  [dry-run] {fqn}: domain={DOMAINS[domain_key]['name']}, "
                    f"owner={TEAMS[owner_key]['name']}, tags={tag_list or '-'}"
                )
                continue

            status, body = client.patch(f"/v1/tables/{table['id']}", ops)
            if status == 200:
                print(f"  OK {fqn}")
            else:
                errors += 1
                print(f"  FAIL {fqn}: HTTP {status}: {body}", file=sys.stderr)
    except RuntimeError as exc:
        print(f"ОШИБКА: {exc}", file=sys.stderr)
        return 1

    if errors:
        print(f"Завершено с ошибками: {errors}", file=sys.stderr)
        return 1
    print("Готово: каталог обогащён" + (" (dry-run, изменений нет)" if args.dry_run else "") + ".")
    return 0


if __name__ == "__main__":
    sys.exit(main())
