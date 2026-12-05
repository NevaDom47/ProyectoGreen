#!/usr/bin/env python3
"""
ETL Diario de Precios Interdiarios — Ministerio de Agricultura RD.

Características:
- Descubrimiento dinámico de la publicación más reciente desde la categoría padre
  (sin fijar un mes específico en la URL).
- Parsing completo de ambos bloques: MAYORISTA y MINORISTA.
- Limpieza de datos: ignora ceros (0) y celdas vacías, redondea a 2 decimales,
  normaliza errores tipográficos y fusiona duplicados canónicos.
- Idempotente vía SHA-256 del boletín.
- Refresca `mv_latest_market_prices` e invoca `sync_market_prices_and_alerts`.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import os
import re
import sys
import unicodedata
from dataclasses import dataclass, field
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP
from pathlib import Path
from typing import Any
from urllib.parse import urljoin

PARENT_CATEGORY_URL = (
    "https://agricultura.gob.do/category/estadisticas-agropecuarias/"
    "precios-de-productos-agropecuarios/"
    "2-datos-inter-diarios-de-precios-de-mercados-y-supermercados-de-sto-dgo/"
)
WP_API_BASE = "https://agricultura.gob.do/wp-json/wp/v2"
HTTP_HEADERS = {
    "User-Agent": "ElMercadito-ETL/1.0 (+https://elmercadito.do)",
    "Accept-Language": "es-DO,es;q=0.9",
}

CATEGORY_ALIASES = {
    "CEREALES": "Cereales",
    "LEGUMINOSAS SECAS": "Leguminosas",
    "RAICES Y TUBERCULOS": "Raíces y Tubérculos",
    "MUSACEAS": "Musáceas",
    "OLEAGINOSAS": "Oleaginosas",
    "LEGUMBRES-HORTALIZAS": "Hortalizas",
    "LEGUMBRES HORTALIZAS": "Hortalizas",
    "FRUTAS": "Frutas",
    "PECUARIOS": "Pecuarios",
    "AVICOLAS": "Avícolas y Lácteos",
    "LACTEOS": "Avícolas y Lácteos",
}

MARKET_NAME_MAP = {
    "NUEVO": "Mercado Nuevo",
    "CONAPROPE": "CONAPROPE",
    "LOS MINA": "Los Mina",
    "V. CONSUELO": "Villa Consuelo",
    "CRISTO REY": "Cristo Rey",
    "MERCADOM": "MERCADOM",
    "SUPERMERCADO": "Supermercados",
}

TYPO_REPLACEMENTS = [
    (r"\bmedinao\b", "mediano"),
    (r"\bjonhson\b", "Johnson"),
    (r",\s*", ", "),
    (r"\s+", " "),
]


def strip_accents(value: str) -> str:
    nfkd = unicodedata.normalize("NFKD", value)
    return "".join(ch for ch in nfkd if not unicodedata.combining(ch))


def normalize_for_key(name: str) -> str:
    cleaned = name.strip()
    for pattern, repl in TYPO_REPLACEMENTS:
        cleaned = re.sub(pattern, repl, cleaned, flags=re.IGNORECASE)
    # Unifica variantes con/sin paréntesis: "Plátano Macho x Hembra, grande" == "Plátano (Macho x Hembra), grande"
    no_accents = strip_accents(cleaned).lower()
    no_parens = re.sub(r"[()]", " ", no_accents)
    tokens = re.sub(r"[^a-z0-9]+", " ", no_parens).strip()
    return re.sub(r"\s+", "-", tokens)


def clean_display_name(name: str) -> str:
    cleaned = name.strip()
    cleaned = re.sub(r"\bmedinao\b", "mediano", cleaned, flags=re.IGNORECASE)
    cleaned = re.sub(r",\s*", ", ", cleaned)
    cleaned = re.sub(r"\s+\(", " (", cleaned)
    cleaned = re.sub(r"\s+", " ", cleaned)
    return cleaned.strip(" ,")


def extract_parent_group(canonical_name: str) -> str:
    head = re.split(r"[\(,]", canonical_name, maxsplit=1)[0].strip()
    head = re.sub(r"\b(amarillo|roja|rojo|negra|blanca|gira|verde|maduro|seco|seca|criollo|criolla|persa)\b", "", head, flags=re.IGNORECASE)
    head = re.sub(r"\s+", " ", head).strip()
    if not head:
        head = canonical_name.split()[0]
    # Normalizaciones específicas del boletín RD
    lower = strip_accents(head).lower()
    if "macho x hembra" in strip_accents(canonical_name).lower() or lower.startswith("platano"):
        return "Plátano"
    if lower.startswith("guineo"):
        return "Guineo"
    if lower.startswith("yautia"):
        return "Yautía"
    if lower.startswith("name"):
        return "Ñame"
    if lower.startswith("aji"):
        return "Ají"
    if lower.startswith("pin"):
        return "Piña"
    if lower.startswith("limon"):
        return "Limón"
    if lower.startswith("melon"):
        return "Melón"
    if lower.startswith("sandia"):
        return "Sandía"
    return head[:1].upper() + head[1:]


def normalize_unit(raw_unit: str) -> str:
    u = re.sub(r"\s+", " ", raw_unit.strip())
    if not u:
        return "Und"
    if u.lower() in {"und", "unid", "unidad"}:
        return "Unidad"
    if u.lower() == "lb":
        return "lb"
    return u


def parse_decimal_price(raw_val: Any) -> Decimal | None:
    if raw_val is None:
        return None
    text = str(raw_val).strip()
    if not text or text in {"-", "--", "N/A", "n/a"}:
        return None
    text = text.replace("RD$", "").replace("$", "").replace(",", "").strip()
    try:
        dec = Decimal(text)
    except InvalidOperation:
        return None
    if dec <= 0:
        return None
    return dec.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def build_product_code(normalized_key: str, used_codes: set[str]) -> str:
    parts = [p for p in normalized_key.split("-") if p]
    prefix = "".join(p[:3].upper() for p in parts[:2]) or "PRD"
    idx = 1
    while True:
        candidate = f"MA-{prefix[:6]}-{idx:02d}"
        if candidate not in used_codes:
            used_codes.add(candidate)
            return candidate
        idx += 1


@dataclass
class ParsedProduct:
    code: str
    normalized_key: str
    canonical_name: str
    parent_group: str
    category: str
    retail_unit: str | None = None
    wholesale_unit: str | None = None
    retail_prices: dict[str, Decimal] = field(default_factory=dict)
    wholesale_prices: dict[str, Decimal] = field(default_factory=dict)


@dataclass
class ParsedBulletin:
    report_date: str
    source_url: str
    file_sha256: str
    usd_exchange_rate: Decimal | None
    products: dict[str, ParsedProduct]


def load_rows_from_file(file_path: Path) -> tuple[list[list[str]], bytes]:
    raw_bytes = file_path.read_bytes()
    suffix = file_path.suffix.lower()

    if suffix == ".csv":
        decoded = None
        for enc in ("utf-8-sig", "utf-8", "latin-1"):
            try:
                decoded = raw_bytes.decode(enc)
                break
            except UnicodeDecodeError:
                continue
        if decoded is None:
            raise ValueError(f"No se pudo decodificar CSV: {file_path}")
        reader = csv.reader(decoded.splitlines())
        return [[cell.strip() for cell in row] for row in reader], raw_bytes

    if suffix in {".xlsx", ".xlsm"}:
        import openpyxl  # defer import

        wb = openpyxl.load_workbook(file_path, data_only=True, read_only=True)
        rows: list[list[str]] = []
        for sheet_name in wb.sheetnames:
            ws = wb[sheet_name]
            for row in ws.iter_rows(values_only=True):
                rows.append(["" if v is None else str(v).strip() for v in row])
        return rows, raw_bytes

    if suffix == ".xls":
        import xlrd  # defer import

        wb = xlrd.open_workbook(file_contents=raw_bytes)
        rows = []
        for sheet in wb.sheets():
            for r in range(sheet.nrows):
                rows.append([str(sheet.cell_value(r, c)).strip() for c in range(sheet.ncols)])
        return rows, raw_bytes

    raise ValueError(f"Formato no soportado: {suffix}")


def parse_bulletin_rows(
    rows: list[list[str]],
    source_url: str,
    file_sha256: str,
) -> ParsedBulletin:
    report_date: str | None = None
    usd_rate: Decimal | None = None
    current_channel: str | None = None
    current_category: str = "Otros"
    minorista_markets: list[tuple[int, str]] = []
    products: dict[str, ParsedProduct] = {}
    used_codes: set[str] = set()

    date_re = re.compile(r"\b(20\d{2}-\d{2}-\d{2})\b")
    usd_re = re.compile(r"1\s*US\$\s*=\s*RD\$\s*([0-9]+(?:\.[0-9]+)?)", re.IGNORECASE)

    for row in rows:
        if not any(cell for cell in row):
            continue

        joined = " ".join(c for c in row if c).strip()
        joined_compact = re.sub(r"\s+", " ", joined)
        joined_no_space_letters = re.sub(r"\s+", "", strip_accents(joined_compact).upper())

        # Fecha del reporte
        if report_date is None:
            m_date = date_re.search(joined_compact)
            if m_date:
                report_date = m_date.group(1)

        # Tasa de cambio Banco Central
        if usd_rate is None:
            m_usd = usd_re.search(joined_compact)
            if m_usd:
                usd_rate = parse_decimal_price(m_usd.group(1))

        # Detección de bloque MAYORISTA vs MINORISTA
        if "MAYORISTA" in joined_no_space_letters:
            current_channel = "wholesale"
            continue
        if "MINORISTA" in joined_no_space_letters:
            current_channel = "retail"
            minorista_markets = []
            continue

        # Encabezados de mercados minoristas
        if current_channel == "retail" and not minorista_markets:
            found_markets: list[tuple[int, str]] = []
            for idx, cell in enumerate(row):
                key = re.sub(r"\s+", " ", cell.strip().upper())
                if key in MARKET_NAME_MAP:
                    found_markets.append((idx, MARKET_NAME_MAP[key]))
            if found_markets:
                minorista_markets = found_markets
                continue

        # Saltar filas administrativas / encabezados de columnas
        first_cell = row[0] if len(row) > 0 else ""
        first_upper = re.sub(r"\s+", " ", strip_accents(first_cell).upper()).strip()
        if (
            not first_cell
            or "PRECIOS PROMEDIOS" in first_upper
            or "UNIDAD DE VENTA" in joined_upper(row)
            or first_upper.startswith("P R O D U C T O S")
            or first_upper.startswith("*")
            or first_upper.startswith("FUENTE:")
            or "MINISTERIO DE AGRICULTURA" in first_upper
            or "DIVISION DE CAPTURA" in first_upper
            or "1 US$" in first_upper
        ):
            continue

        # Detección de fila de categoría (ej. CEREALES,,)
        other_non_empty = [c for c in row[1:] if c]
        if first_upper in CATEGORY_ALIASES and not other_non_empty:
            current_category = CATEGORY_ALIASES[first_upper]
            continue

        if current_channel is None:
            continue

        canonical_name = clean_display_name(first_cell)
        norm_key = normalize_for_key(canonical_name)
        if not norm_key:
            continue

        if norm_key not in products:
            parent_group = extract_parent_group(canonical_name)
            code = build_product_code(norm_key, used_codes)
            products[norm_key] = ParsedProduct(
                code=code,
                normalized_key=norm_key,
                canonical_name=canonical_name,
                parent_group=parent_group,
                category=current_category,
            )
        else:
            # Si ya existía sin paréntesis, conservar versión más descriptiva (con paréntesis)
            existing = products[norm_key]
            if "(" in canonical_name and "(" not in existing.canonical_name:
                existing.canonical_name = canonical_name

        prod = products[norm_key]
        unit_label = normalize_unit(row[1] if len(row) > 1 else "")

        if current_channel == "wholesale":
            price_val = parse_decimal_price(row[2] if len(row) > 2 else None)
            if price_val is not None:
                prod.wholesale_unit = unit_label
                # Si aparece fila duplicada en el boletín oficial, conserva el valor vigente (o último reporte válido)
                prod.wholesale_prices["Mercado Nuevo"] = price_val

        elif current_channel == "retail":
            prod.retail_unit = unit_label
            markets_map = minorista_markets or [
                (2, "Mercado Nuevo"),
                (3, "CONAPROPE"),
                (4, "Los Mina"),
                (5, "Villa Consuelo"),
                (6, "Cristo Rey"),
                (7, "MERCADOM"),
                (8, "Supermercados"),
            ]
            for col_idx, market_name in markets_map:
                if col_idx < len(row):
                    price_val = parse_decimal_price(row[col_idx])
                    if price_val is not None:
                        prod.retail_prices[market_name] = price_val

    if not report_date:
        raise ValueError("No se pudo detectar la fecha del boletín (YYYY-MM-DD) en el archivo.")

    return ParsedBulletin(
        report_date=report_date,
        source_url=source_url,
        file_sha256=file_sha256,
        usd_exchange_rate=usd_rate,
        products=products,
    )


def joined_upper(row: list[str]) -> str:
    return " ".join(c.upper() for c in row if c)


def discover_latest_excel_url() -> tuple[str, str]:
    """
    Descubre dinámicamente el enlace al archivo Excel/CSV del mes más reciente
    sin fijar la URL a ningún mes en código.
    """
    import requests
    from bs4 import BeautifulSoup

    # 1. Intentar WP REST API primero (más rápido y estructurado)
    try:
        cat_resp = requests.get(
            f"{WP_API_BASE}/categories",
            params={"search": "precios inter-diarios", "per_page": 20},
            headers=HTTP_HEADERS,
            timeout=20,
        )
        if cat_resp.ok:
            cats = cat_resp.json()
            cat_ids = [str(c["id"]) for c in cats if isinstance(c, dict) and "id" in c]
            if cat_ids:
                posts_resp = requests.get(
                    f"{WP_API_BASE}/posts",
                    params={
                        "categories": ",".join(cat_ids),
                        "per_page": 5,
                        "orderby": "date",
                        "order": "desc",
                    },
                    headers=HTTP_HEADERS,
                    timeout=20,
                )
                if posts_resp.ok:
                    for post in posts_resp.json():
                        html_content = post.get("content", {}).get("rendered", "")
                        soup = BeautifulSoup(html_content, "html.parser")
                        for a in soup.find_all("a", href=True):
                            href = a["href"]
                            if re.search(r"\.(xlsx|xls|csv)(\?.*)?$", href, re.IGNORECASE):
                                return urljoin(PARENT_CATEGORY_URL, href), post.get("link", PARENT_CATEGORY_URL)
    except Exception:
        pass

    # 2. Fallback: crawling HTML desde la categoría padre
    resp = requests.get(PARENT_CATEGORY_URL, headers=HTTP_HEADERS, timeout=25)
    resp.raise_for_status()
    soup = BeautifulSoup(resp.text, "html.parser")

    # Buscar enlace directo a Excel o subcategoría/post del mes más reciente
    candidate_links: list[str] = []
    for a in soup.find_all("a", href=True):
        href = urljoin(PARENT_CATEGORY_URL, a["href"])
        if re.search(r"\.(xlsx|xls|csv)(\?.*)?$", href, re.IGNORECASE):
            return href, PARENT_CATEGORY_URL
        if "precios-inter-diarios" in href.lower() and href != PARENT_CATEGORY_URL:
            candidate_links.append(href)

    for page_url in candidate_links[:6]:
        sub_resp = requests.get(page_url, headers=HTTP_HEADERS, timeout=25)
        if not sub_resp.ok:
            continue
        sub_soup = BeautifulSoup(sub_resp.text, "html.parser")
        for a in sub_soup.find_all("a", href=True):
            href = urljoin(page_url, a["href"])
            if re.search(r"\.(xlsx|xls|csv)(\?.*)?$", href, re.IGNORECASE):
                return href, page_url

    raise RuntimeError(
        f"No se encontró enlace a boletín (.xlsx/.xls/.csv) en {PARENT_CATEGORY_URL}"
    )


def persist_bulletin_to_postgres(bulletin: ParsedBulletin, database_url: str, threshold_pct: float) -> dict[str, Any]:
    import psycopg

    with psycopg.connect(database_url) as conn:
        with conn.cursor() as cur:
            # 1. Verificar idempotencia por file_sha256 o report_date
            cur.execute(
                "SELECT id FROM market_price_reports WHERE file_sha256 = %s OR report_date = %s LIMIT 1",
                (bulletin.file_sha256, bulletin.report_date),
            )
            existing = cur.fetchone()
            if existing:
                cur.execute(
                    "SELECT id FROM market_price_reports WHERE file_sha256 = %s LIMIT 1",
                    (bulletin.file_sha256,),
                )
                if cur.fetchone():
                    return {
                        "status": "skipped_unchanged",
                        "report_date": bulletin.report_date,
                        "file_sha256": bulletin.file_sha256,
                    }

            # 2. Insertar o actualizar cabecera del boletín
            cur.execute(
                """
                INSERT INTO market_price_reports (report_date, source_url, file_sha256, usd_exchange_rate, raw_source_notes)
                VALUES (%s, %s, %s, %s, %s)
                ON CONFLICT (report_date) DO UPDATE SET
                    source_url = EXCLUDED.source_url,
                    file_sha256 = EXCLUDED.file_sha256,
                    usd_exchange_rate = EXCLUDED.usd_exchange_rate,
                    imported_at = now()
                RETURNING id
                """,
                (
                    bulletin.report_date,
                    bulletin.source_url,
                    bulletin.file_sha256,
                    bulletin.usd_exchange_rate,
                    "Ministerio de Agricultura RD - División de Captura y Análisis de Precios Agropecuarios",
                ),
            )
            report_id = cur.fetchone()[0]

            # 3. Upsert catálogo y entradas de precios
            entries_count = 0
            for prod in bulletin.products.values():
                if not prod.retail_prices and not prod.wholesale_prices:
                    continue

                cur.execute(
                    """
                    INSERT INTO market_catalog_products (
                        code, parent_group, canonical_name, normalized_key, category,
                        retail_unit, wholesale_unit, aliases
                    )
                    VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
                    ON CONFLICT (normalized_key) DO UPDATE SET
                        parent_group = EXCLUDED.parent_group,
                        canonical_name = EXCLUDED.canonical_name,
                        category = EXCLUDED.category,
                        retail_unit = COALESCE(EXCLUDED.retail_unit, market_catalog_products.retail_unit),
                        wholesale_unit = COALESCE(EXCLUDED.wholesale_unit, market_catalog_products.wholesale_unit),
                        updated_at = now()
                    RETURNING id
                    """,
                    (
                        prod.code,
                        prod.parent_group,
                        prod.canonical_name,
                        prod.normalized_key,
                        prod.category,
                        prod.retail_unit,
                        prod.wholesale_unit,
                        [prod.parent_group.lower(), prod.normalized_key.replace("-", " ")],
                    ),
                )
                product_id = cur.fetchone()[0]

                for market_name, price_val in prod.retail_prices.items():
                    cur.execute(
                        """
                        INSERT INTO market_price_entries (
                            report_id, product_id, report_date, market_channel, market_name, unit_label, price_rd
                        )
                        VALUES (%s, %s, %s, 'retail', %s, %s, %s)
                        ON CONFLICT (report_date, product_id, market_channel, market_name) DO UPDATE SET
                            report_id = EXCLUDED.report_id,
                            unit_label = EXCLUDED.unit_label,
                            price_rd = EXCLUDED.price_rd
                        """,
                        (report_id, product_id, bulletin.report_date, market_name, prod.retail_unit or "lb", price_val),
                    )
                    entries_count += 1

                for market_name, price_val in prod.wholesale_prices.items():
                    cur.execute(
                        """
                        INSERT INTO market_price_entries (
                            report_id, product_id, report_date, market_channel, market_name, unit_label, price_rd
                        )
                        VALUES (%s, %s, %s, 'wholesale', %s, %s, %s)
                        ON CONFLICT (report_date, product_id, market_channel, market_name) DO UPDATE SET
                            report_id = EXCLUDED.report_id,
                            unit_label = EXCLUDED.unit_label,
                            price_rd = EXCLUDED.price_rd
                        """,
                        (report_id, product_id, bulletin.report_date, market_name, prod.wholesale_unit or "Quintal", price_val),
                    )
                    entries_count += 1

            conn.commit()

            # 4. Refrescar vista materializada
            try:
                cur.execute("REFRESH MATERIALIZED VIEW CONCURRENTLY mv_latest_market_prices")
            except Exception:
                conn.rollback()
                cur.execute("REFRESH MATERIALIZED VIEW mv_latest_market_prices")

            # 5. Ejecutar RPC de sincronización y alertas
            cur.execute("SELECT sync_market_prices_and_alerts(%s, %s)", (bulletin.report_date, threshold_pct))
            rpc_result = cur.fetchone()[0]
            conn.commit()

            return {
                "status": "synced",
                "report_date": bulletin.report_date,
                "products_count": len(bulletin.products),
                "entries_count": entries_count,
                "rpc_result": rpc_result,
            }


def main() -> int:
    parser = argparse.ArgumentParser(description="ETL Precios Interdiarios Ministerio de Agricultura RD")
    parser.add_argument("--local-file", type=str, help="Ruta local a .csv/.xlsx/.xls para probar sin descargar")
    parser.add_argument("--dry-run", action="store_true", help="Procesa y valida sin escribir en PostgreSQL")
    parser.add_argument("--export-json", type=str, help="Exporta el resumen parseado a JSON")
    parser.add_argument(
        "--threshold-pct",
        type=float,
        default=float(os.getenv("PRICE_ALERT_THRESHOLD_PCT", "8.0")),
        help="Umbral de variación porcentual para generar alertas",
    )
    args = parser.parse_args()

    tmp_download: Path | None = None
    try:
        if args.local_file:
            file_path = Path(args.local_file).resolve()
            source_url = f"local://{file_path.name}"
        else:
            import requests
            import tempfile

            excel_url, page_url = discover_latest_excel_url()
            print(f"[INFO] Boletín descubierto: {excel_url} (desde {page_url})")
            r = requests.get(excel_url, headers=HTTP_HEADERS, timeout=30)
            r.raise_for_status()
            suffix = Path(excel_url.split("?")[0]).suffix or ".xlsx"
            fd, tmp_name = tempfile.mkstemp(suffix=suffix)
            os.close(fd)
            tmp_download = Path(tmp_name)
            tmp_download.write_bytes(r.content)
            file_path = tmp_download
            source_url = excel_url

        rows, raw_bytes = load_rows_from_file(file_path)
        sha256 = hashlib.sha256(raw_bytes).hexdigest()
        bulletin = parse_bulletin_rows(rows, source_url=source_url, file_sha256=sha256)

        wholesale_count = sum(1 for p in bulletin.products.values() if p.wholesale_prices)
        retail_count = sum(1 for p in bulletin.products.values() if p.retail_prices)
        retail_entries = sum(len(p.retail_prices) for p in bulletin.products.values())
        categories = sorted({p.category for p in bulletin.products.values()})

        summary = {
            "report_date": bulletin.report_date,
            "usd_exchange_rate": str(bulletin.usd_exchange_rate) if bulletin.usd_exchange_rate else None,
            "file_sha256": bulletin.file_sha256,
            "unique_products": len(bulletin.products),
            "wholesale_products": wholesale_count,
            "retail_products": retail_count,
            "retail_market_entries": retail_entries,
            "categories": categories,
        }
        print(f"[OK] Resumen parseado: {json.dumps(summary, ensure_ascii=False)}")

        if args.export_json:
            export_payload = {
                **summary,
                "products": [
                    {
                        "code": p.code,
                        "parent_group": p.parent_group,
                        "canonical_name": p.canonical_name,
                        "category": p.category,
                        "retail_unit": p.retail_unit,
                        "wholesale_unit": p.wholesale_unit,
                        "retail_prices": {k: float(v) for k, v in p.retail_prices.items()},
                        "wholesale_prices": {k: float(v) for k, v in p.wholesale_prices.items()},
                    }
                    for p in bulletin.products.values()
                ],
            }
            Path(args.export_json).write_text(
                json.dumps(export_payload, ensure_ascii=False, indent=2),
                encoding="utf-8",
            )
            print(f"[OK] JSON exportado a {args.export_json}")

        if args.dry_run:
            return 0

        database_url = os.getenv("DATABASE_URL", "").strip()
        if not database_url:
            print("[ERROR] DATABASE_URL no configurado. Usa --dry-run para pruebas sin DB.", file=sys.stderr)
            return 2

        result = persist_bulletin_to_postgres(bulletin, database_url, args.threshold_pct)
        print(f"[DB] Resultado sincronización: {json.dumps(result, ensure_ascii=False, default=str)}")
        return 0
    finally:
        if tmp_download and tmp_download.exists():
            tmp_download.unlink(missing_ok=True)


if __name__ == "__main__":
    raise SystemExit(main())
