#!/usr/bin/env python3
"""
Orquestador diario unificado para ejecutar desde cron en Hostinger VPS.
Ejecuta primero la sincronización de precios oficiales (Ministerio de Agricultura RD)
y luego la agregación de noticias agropecuarias (5 fuentes dominicanas).
"""

from __future__ import annotations

import os
import sys
from datetime import datetime

import sync_agricultura_prices
import sync_agro_news


def main() -> int:
    print(f"=== Inicio Sync Diario El Mercadito: {datetime.now().isoformat()} ===")
    exit_code = 0

    # 1. Precios Oficiales
    orig_argv = sys.argv[:]
    try:
        sys.argv = ["sync_agricultura_prices.py"]
        rc_prices = sync_agricultura_prices.main()
        if rc_prices != 0:
            print(f"[WARN] sync_agricultura_prices finalizó con código {rc_prices}", file=sys.stderr)
            exit_code = rc_prices
    except Exception as exc:
        print(f"[ERROR] Excepción en sync_agricultura_prices: {exc}", file=sys.stderr)
        exit_code = 1
    finally:
        sys.argv = orig_argv

    # 2. Noticias Agropecuarias
    try:
        sys.argv = ["sync_agro_news.py"]
        rc_news = sync_agro_news.main()
        if rc_news != 0:
            print(f"[WARN] sync_agro_news finalizó con código {rc_news}", file=sys.stderr)
            exit_code = exit_code or rc_news
    except Exception as exc:
        print(f"[ERROR] Excepción en sync_agro_news: {exc}", file=sys.stderr)
        exit_code = 1
    finally:
        sys.argv = orig_argv

    print(f"=== Fin Sync Diario El Mercadito (rc={exit_code}) ===")
    return exit_code


if __name__ == "__main__":
    raise SystemExit(main())
