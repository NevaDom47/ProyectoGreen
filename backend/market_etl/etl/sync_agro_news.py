#!/usr/bin/env python3
"""
ETL Diario de Noticias Agropecuarias — 5 Fuentes Dominicanas Oficiales.

Fuentes:
1. Diario Libre (https://www.diariolibre.com/economia/agro + RSS)
2. MERCADOM (https://mercadom.gob.do/index.php/noticias)
3. NTelemicro (https://ntelemicro.com/tag/agricultura/ + wp-json)
4. elDinero (https://eldinero.com.do/agricultura/ + wp-json)
5. El Nacional (https://elnacional.com.do/temas/agricultura/ + RSS)

Cumplimiento legal: solo almacena titular, extracto breve (<=240 chars),
miniatura OpenGraph, medio de origen y enlace canónico para "Leer fuente original".
"""

from __future__ import annotations

import argparse
import hashlib
import html
import json
import os
import re
import sys
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Any
from urllib.parse import urljoin

HTTP_HEADERS = {
    "User-Agent": "ElMercadito-NewsAggregator/1.0 (+https://elmercadito.do)",
    "Accept-Language": "es-DO,es;q=0.9",
}

NEWS_SOURCES = [
    {
        "slug": "diario_libre",
        "name": "Diario Libre",
        "url": "https://www.diariolibre.com/economia/agro",
        "rss": "https://www.diariolibre.com/rss/portada.xml",
    },
    {
        "slug": "mercadom",
        "name": "MERCADOM",
        "url": "https://mercadom.gob.do/index.php/noticias",
    },
    {
        "slug": "ntelemicro",
        "name": "NTelemicro",
        "url": "https://ntelemicro.com/tag/agricultura/",
        "wp_api": "https://ntelemicro.com/wp-json/wp/v2/posts",
    },
    {
        "slug": "eldinero",
        "name": "elDinero",
        "url": "https://eldinero.com.do/agricultura/",
        "wp_api": "https://eldinero.com.do/wp-json/wp/v2/posts",
    },
    {
        "slug": "elnacional",
        "name": "El Nacional",
        "url": "https://elnacional.com.do/temas/agricultura/",
        "rss": "https://elnacional.com.do/rss/home.xml",
    },
]

CATEGORY_KEYWORDS = {
    "Frutas": ["aguacate", "mango", "piña", "pina", "limón", "limon", "lechosa", "chinola", "guineo", "melón", "sandía", "fruta"],
    "Vegetales": ["tomate", "cebolla", "ají", "aji", "papa", "yuca", "plátano", "platano", "batata", "yautía", "lechuga", "hortaliza", "vegetal", "vívere", "vivere"],
    "Granos": ["arroz", "habichuela", "maíz", "maiz", "frijol", "guandul", "cacao", "café", "cafe", "cereal", "grano"],
    "Pecuarios": ["pollo", "cerdo", "res", "ganado", "leche", "huevo", "avícola", "avicola", "pecuario", "carne"],
    "Clima": ["lluvia", "sequía", "sequia", "huracán", "huracan", "tormenta", "clima", "temperatura", "inundación", "onamet"],
    "Comercialización": ["mercado", "mercadom", "exportación", "exportacion", "importación", "precio", "productor", "agricultura", "inespre", "abasto"],
}

AGRO_FILTER_TERMS = {
    "agro", "agricult", "productor", "cosecha", "arroz", "habichuela", "plátano",
    "platano", "pollo", "huevo", "mercadom", "inespre", "ganad", "campo", "finca",
    "aguacate", "cacao", "café", "papa", "cebolla", "tomate", "fruta", "hortaliza",
}


@dataclass
class NewsArticle:
    source_slug: str
    source_name: str
    source_url: str
    title: str
    summary: str
    category: str
    related_products: list[str]
    image_url: str
    read_time_minutes: int
    published_at: str
    content_hash: str


def clean_html_text(raw: str, max_len: int | None = None) -> str:
    text = re.sub(r"<[^>]+>", " ", raw or "")
    text = html.unescape(text)
    text = re.sub(r"\s+", " ", text).strip()
    if max_len and len(text) > max_len:
        text = text[: max_len - 1].rsplit(" ", 1)[0] + "…"
    return text


def classify_article(title: str, summary: str) -> tuple[str, list[str]]:
    blob = f"{title} {summary}".lower()
    detected_cat = "Comercialización"
    related: list[str] = []

    for cat, terms in CATEGORY_KEYWORDS.items():
        hits = [t for t in terms if t in blob]
        if hits:
            if detected_cat == "Comercialización":
                detected_cat = cat
            for h in hits[:3]:
                label = h.capitalize()
                if label not in related:
                    related.append(label)

    if not related:
        related = ["Sector Agropecuario", "RD"]
    return detected_cat, related[:4]


def is_agro_relevant(title: str, summary: str) -> bool:
    blob = f"{title} {summary}".lower()
    return any(term in blob for term in AGRO_FILTER_TERMS)


def extract_og_metadata(article_url: str) -> dict[str, str]:
    import requests
    from bs4 import BeautifulSoup

    resp = requests.get(article_url, headers=HTTP_HEADERS, timeout=20)
    resp.raise_for_status()
    soup = BeautifulSoup(resp.text, "html.parser")

    def meta_val(prop: str, attr: str = "property") -> str:
        tag = soup.find("meta", attrs={attr: prop})
        return (tag.get("content") or "").strip() if tag else ""

    title = meta_val("og:title") or (soup.title.string.strip() if soup.title and soup.title.string else "")
    summary = meta_val("og:description") or meta_val("description", attr="name")
    image = meta_val("og:image")
    published = meta_val("article:published_time") or meta_val("og:updated_time")

    return {
        "title": clean_html_text(title, 180),
        "summary": clean_html_text(summary, 240),
        "image_url": image,
        "published_at": published or datetime.now(timezone.utc).isoformat(),
    }


def fetch_source_articles(source: dict[str, Any], limit: int) -> list[NewsArticle]:
    import requests
    from bs4 import BeautifulSoup

    results: list[NewsArticle] = []
    seen_urls: set[str] = set()

    # 1. Intentar WP REST API si existe
    if "wp_api" in source:
        try:
            resp = requests.get(
                source["wp_api"],
                params={"search": "agricultura", "per_page": limit, "_embed": 1},
                headers=HTTP_HEADERS,
                timeout=20,
            )
            if resp.ok:
                for post in resp.json():
                    link = (post.get("link") or "").strip()
                    if not link or link in seen_urls:
                        continue
                    title = clean_html_text(post.get("title", {}).get("rendered", ""), 180)
                    summary = clean_html_text(post.get("excerpt", {}).get("rendered", ""), 240)
                    if not title or not is_agro_relevant(title, summary):
                        continue
                    seen_urls.add(link)
                    img = ""
                    media = post.get("_embedded", {}).get("wp:featuredmedia", [])
                    if media and isinstance(media, list):
                        img = (media[0].get("source_url") or "").strip()
                    cat, related = classify_article(title, summary)
                    pub = post.get("date_gmt") or post.get("date") or datetime.now(timezone.utc).isoformat()
                    if not pub.endswith("Z") and "+" not in pub:
                        pub += "Z"
                    h = hashlib.sha256(f"{title}|{link}".encode("utf-8")).hexdigest()
                    results.append(
                        NewsArticle(
                            source_slug=source["slug"],
                            source_name=source["name"],
                            source_url=link,
                            title=title,
                            summary=summary or title,
                            category=cat,
                            related_products=related,
                            image_url=img,
                            read_time_minutes=3,
                            published_at=pub,
                            content_hash=h,
                        )
                    )
                    if len(results) >= limit:
                        return results
        except Exception:
            pass

    # 2. Crawling HTML de la URL de sección + OpenGraph de artículos recientes
    try:
        resp = requests.get(source["url"], headers=HTTP_HEADERS, timeout=20)
        if resp.ok:
            soup = BeautifulSoup(resp.text, "html.parser")
            article_links: list[str] = []
            for a in soup.find_all("a", href=True):
                href = urljoin(source["url"], a["href"]).split("#")[0]
                if href in seen_urls or href == source["url"]:
                    continue
                if re.search(r"/(tag|category|temas|autor|author|wp-login|page)/", href, re.IGNORECASE):
                    continue
                # Enlaces con estructura de nota periodística o id de artículo
                if len(href) > len(source["url"]) + 8 and href.startswith("http"):
                    article_links.append(href)

            for link in article_links[: limit * 2]:
                if link in seen_urls or len(results) >= limit:
                    continue
                try:
                    meta = extract_og_metadata(link)
                    if not meta["title"]:
                        continue
                    seen_urls.add(link)
                    cat, related = classify_article(meta["title"], meta["summary"])
                    h = hashlib.sha256(f"{meta['title']}|{link}".encode("utf-8")).hexdigest()
                    results.append(
                        NewsArticle(
                            source_slug=source["slug"],
                            source_name=source["name"],
                            source_url=link,
                            title=meta["title"],
                            summary=meta["summary"] or meta["title"],
                            category=cat,
                            related_products=related,
                            image_url=meta["image_url"],
                            read_time_minutes=3,
                            published_at=meta["published_at"],
                            content_hash=h,
                        )
                    )
                except Exception:
                    continue
    except Exception:
        pass

    # 3. Fallback RSS si aún faltan notas
    if len(results) < limit and "rss" in source:
        try:
            import feedparser

            feed = feedparser.parse(source["rss"])
            for entry in feed.entries:
                link = (getattr(entry, "link", "") or "").strip()
                if not link or link in seen_urls:
                    continue
                title = clean_html_text(getattr(entry, "title", ""), 180)
                summary = clean_html_text(getattr(entry, "summary", ""), 240)
                if not title or not is_agro_relevant(title, summary):
                    continue
                seen_urls.add(link)
                cat, related = classify_article(title, summary)
                pub = getattr(entry, "published", "") or datetime.now(timezone.utc).isoformat()
                h = hashlib.sha256(f"{title}|{link}".encode("utf-8")).hexdigest()
                results.append(
                    NewsArticle(
                        source_slug=source["slug"],
                        source_name=source["name"],
                        source_url=link,
                        title=title,
                        summary=summary or title,
                        category=cat,
                        related_products=related,
                        image_url="",
                        read_time_minutes=3,
                        published_at=pub,
                        content_hash=h,
                    )
                )
                if len(results) >= limit:
                    break
        except Exception:
            pass

    return results


def persist_news_to_postgres(articles: list[NewsArticle], database_url: str) -> int:
    import psycopg

    if not articles:
        return 0
    saved = 0
    with psycopg.connect(database_url) as conn:
        with conn.cursor() as cur:
            for item in articles:
                cur.execute(
                    """
                    INSERT INTO market_news (
                        source_url, source_slug, source_name, title, summary,
                        category, related_products, image_url, read_time_minutes,
                        content_hash, published_at, fetched_at
                    )
                    VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, now())
                    ON CONFLICT (source_url) DO UPDATE SET
                        title = EXCLUDED.title,
                        summary = EXCLUDED.summary,
                        category = EXCLUDED.category,
                        related_products = EXCLUDED.related_products,
                        image_url = COALESCE(NULLIF(EXCLUDED.image_url, ''), market_news.image_url),
                        content_hash = EXCLUDED.content_hash,
                        fetched_at = now()
                    """,
                    (
                        item.source_url,
                        item.source_slug,
                        item.source_name,
                        item.title,
                        item.summary,
                        item.category,
                        item.related_products,
                        item.image_url or None,
                        item.read_time_minutes,
                        item.content_hash,
                        item.published_at,
                    ),
                )
                saved += 1
        conn.commit()
    return saved


def main() -> int:
    parser = argparse.ArgumentParser(description="ETL Noticias Agropecuarias RD (5 Fuentes)")
    parser.add_argument("--dry-run", action="store_true", help="Extrae e imprime sin guardar en DB")
    parser.add_argument(
        "--limit-per-source",
        type=int,
        default=int(os.getenv("NEWS_LIMIT_PER_SOURCE", "8")),
        help="Máximo de artículos por medio",
    )
    args = parser.parse_args()

    all_articles: list[NewsArticle] = []
    for source in NEWS_SOURCES:
        try:
            items = fetch_source_articles(source, args.limit_per_source)
            print(f"[INFO] {source['name']}: {len(items)} notas obtenidas")
            all_articles.extend(items)
        except Exception as exc:
            print(f"[WARN] Fallo aislado en fuente {source['name']}: {exc}", file=sys.stderr)

    if args.dry_run:
        preview = [
            {
                "source": a.source_name,
                "category": a.category,
                "title": a.title,
                "url": a.source_url,
            }
            for a in all_articles[:10]
        ]
        print(json.dumps({"total": len(all_articles), "sample": preview}, ensure_ascii=False, indent=2))
        return 0

    database_url = os.getenv("DATABASE_URL", "").strip()
    if not database_url:
        print("[ERROR] DATABASE_URL no configurado. Usa --dry-run para pruebas sin DB.", file=sys.stderr)
        return 2

    saved = persist_news_to_postgres(all_articles, database_url)
    print(f"[DB] Noticias sincronizadas: {saved}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
