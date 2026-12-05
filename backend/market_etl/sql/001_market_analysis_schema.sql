-- =============================================================================
-- El Mercadito (app_mercadito) — Migración 001: Análisis de Mercado y Noticias
-- Motor: PostgreSQL 15/16+ con PostgREST
-- =============================================================================

-- 1. Extensiones requeridas
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE EXTENSION IF NOT EXISTS unaccent;

-- 2. Roles base para PostgREST (idempotente)
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'web_anon') THEN
        CREATE ROLE web_anon NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
        CREATE ROLE authenticated NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
        CREATE ROLE service_role NOLOGIN BYPASSRLS;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticator') THEN
        CREATE ROLE authenticator NOINHERIT LOGIN PASSWORD 'changeme_authenticator';
    END IF;
END
$$;

GRANT USAGE ON SCHEMA public TO web_anon, authenticated, service_role;
GRANT web_anon, authenticated, service_role TO authenticator;

-- 3. Función compartida para auditoría updated_at
CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Helper opcional de rol JWT para políticas RLS
CREATE OR REPLACE FUNCTION current_jwt_role()
RETURNS TEXT AS $$
BEGIN
    RETURN COALESCE(
        NULLIF(current_setting('request.jwt.claim.role', true), ''),
        NULLIF((current_setting('request.jwt.claims', true)::jsonb ->> 'role'), ''),
        current_user
    );
EXCEPTION WHEN OTHERS THEN
    RETURN current_user;
END;
$$ LANGUAGE plpgsql STABLE;

-- =============================================================================
-- 4. Tablas del Módulo de Análisis de Mercado y Noticias
-- =============================================================================

-- Cabecera de cada boletín interdiario oficial descargado del Ministerio de Agricultura RD
CREATE TABLE IF NOT EXISTS market_price_reports (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    report_date DATE UNIQUE NOT NULL,
    source_url TEXT NOT NULL,
    file_sha256 TEXT UNIQUE NOT NULL,
    usd_exchange_rate NUMERIC(8, 2),
    raw_source_notes TEXT,
    imported_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Catálogo canónico oficial mapeado al formato acordeón Padre -> Variantes
CREATE TABLE IF NOT EXISTS market_catalog_products (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code TEXT UNIQUE NOT NULL,
    parent_group TEXT NOT NULL,
    canonical_name TEXT NOT NULL,
    normalized_key TEXT UNIQUE NOT NULL,
    category TEXT NOT NULL,
    retail_unit TEXT,
    wholesale_unit TEXT,
    standard_catalog_product_id UUID NULL,
    aliases TEXT[] NOT NULL DEFAULT '{}',
    image_url TEXT,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_market_catalog_products_updated_at ON market_catalog_products;
CREATE TRIGGER trg_market_catalog_products_updated_at
    BEFORE UPDATE ON market_catalog_products
    FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- Cotizaciones oficiales por mercado y canal (excluyendo ceros / vacíos)
CREATE TABLE IF NOT EXISTS market_price_entries (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    report_id UUID NOT NULL REFERENCES market_price_reports(id) ON DELETE CASCADE,
    product_id UUID NOT NULL REFERENCES market_catalog_products(id) ON DELETE CASCADE,
    report_date DATE NOT NULL,
    market_channel TEXT NOT NULL CHECK (market_channel IN ('wholesale', 'retail')),
    market_name TEXT NOT NULL,
    unit_label TEXT NOT NULL,
    price_rd NUMERIC(12, 2) NOT NULL CHECK (price_rd > 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (report_date, product_id, market_channel, market_name)
);

-- Noticias agropecuarias consolidadas desde las 5 fuentes dominicanas oficiales
CREATE TABLE IF NOT EXISTS market_news (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    source_url TEXT UNIQUE NOT NULL,
    source_slug TEXT NOT NULL CHECK (
        source_slug IN ('diario_libre', 'mercadom', 'ntelemicro', 'eldinero', 'elnacional')
    ),
    source_name TEXT NOT NULL,
    title TEXT NOT NULL,
    summary TEXT NOT NULL,
    category TEXT NOT NULL,
    related_products TEXT[] NOT NULL DEFAULT '{}',
    image_url TEXT,
    read_time_minutes SMALLINT NOT NULL DEFAULT 3,
    content_hash TEXT,
    published_at TIMESTAMPTZ NOT NULL,
    fetched_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Registro de alertas de variaciones fuertes para motor de notificaciones
CREATE TABLE IF NOT EXISTS market_price_alerts_log (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    report_date DATE NOT NULL,
    product_id UUID NOT NULL REFERENCES market_catalog_products(id) ON DELETE CASCADE,
    market_channel TEXT NOT NULL CHECK (market_channel IN ('wholesale', 'retail')),
    prev_avg_price NUMERIC(12, 2) NOT NULL,
    curr_avg_price NUMERIC(12, 2) NOT NULL,
    variation_pct NUMERIC(6, 2) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (report_date, product_id, market_channel)
);

-- =============================================================================
-- 5. Índices de Rendimiento (B-Tree, FKs, GIN + pg_trgm)
-- =============================================================================

CREATE INDEX IF NOT EXISTS idx_market_price_reports_date
    ON market_price_reports (report_date DESC);

CREATE INDEX IF NOT EXISTS idx_market_catalog_products_category
    ON market_catalog_products (category, parent_group) WHERE is_active = true;

CREATE INDEX IF NOT EXISTS idx_market_catalog_products_std_fk
    ON market_catalog_products (standard_catalog_product_id)
    WHERE standard_catalog_product_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_market_catalog_products_aliases_gin
    ON market_catalog_products USING GIN (aliases);

CREATE INDEX IF NOT EXISTS idx_market_catalog_products_name_trgm
    ON market_catalog_products USING GIN (canonical_name gin_trgm_ops);

CREATE INDEX IF NOT EXISTS idx_market_price_entries_report_fk
    ON market_price_entries (report_id);

CREATE INDEX IF NOT EXISTS idx_market_price_entries_product_fk
    ON market_price_entries (product_id);

CREATE INDEX IF NOT EXISTS idx_market_price_entries_lookup
    ON market_price_entries (product_id, market_channel, report_date DESC);

CREATE INDEX IF NOT EXISTS idx_market_news_published
    ON market_news (published_at DESC);

CREATE INDEX IF NOT EXISTS idx_market_news_category_published
    ON market_news (category, published_at DESC);

CREATE INDEX IF NOT EXISTS idx_market_news_related_gin
    ON market_news USING GIN (related_products);

CREATE INDEX IF NOT EXISTS idx_market_price_alerts_product_fk
    ON market_price_alerts_log (product_id);

-- =============================================================================
-- 6. Seguridad Row Level Security (RLS) y Permisos PostgREST
-- =============================================================================

ALTER TABLE market_price_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE market_catalog_products ENABLE ROW LEVEL SECURITY;
ALTER TABLE market_price_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE market_news ENABLE ROW LEVEL SECURITY;
ALTER TABLE market_price_alerts_log ENABLE ROW LEVEL SECURITY;

-- Lectura pública para la app (web_anon y authenticated)
DROP POLICY IF EXISTS p_read_market_price_reports ON market_price_reports;
CREATE POLICY p_read_market_price_reports
    ON market_price_reports FOR SELECT
    TO web_anon, authenticated
    USING (true);

DROP POLICY IF EXISTS p_read_market_catalog_products ON market_catalog_products;
CREATE POLICY p_read_market_catalog_products
    ON market_catalog_products FOR SELECT
    TO web_anon, authenticated
    USING (is_active = true);

DROP POLICY IF EXISTS p_read_market_price_entries ON market_price_entries;
CREATE POLICY p_read_market_price_entries
    ON market_price_entries FOR SELECT
    TO web_anon, authenticated
    USING (true);

DROP POLICY IF EXISTS p_read_market_news ON market_news;
CREATE POLICY p_read_market_news
    ON market_news FOR SELECT
    TO web_anon, authenticated
    USING (true);

DROP POLICY IF EXISTS p_read_market_alerts_log ON market_price_alerts_log;
CREATE POLICY p_read_market_alerts_log
    ON market_price_alerts_log FOR SELECT
    TO authenticated
    USING (true);

-- Escritura exclusiva para service_role (ETL diario)
DROP POLICY IF EXISTS p_write_market_price_reports ON market_price_reports;
CREATE POLICY p_write_market_price_reports
    ON market_price_reports FOR ALL
    TO service_role
    USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS p_write_market_catalog_products ON market_catalog_products;
CREATE POLICY p_write_market_catalog_products
    ON market_catalog_products FOR ALL
    TO service_role
    USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS p_write_market_price_entries ON market_price_entries;
CREATE POLICY p_write_market_price_entries
    ON market_price_entries FOR ALL
    TO service_role
    USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS p_write_market_news ON market_news;
CREATE POLICY p_write_market_news
    ON market_news FOR ALL
    TO service_role
    USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS p_write_market_alerts_log ON market_price_alerts_log;
CREATE POLICY p_write_market_alerts_log
    ON market_price_alerts_log FOR ALL
    TO service_role
    USING (true) WITH CHECK (true);

GRANT SELECT ON market_price_reports, market_catalog_products, market_price_entries, market_news TO web_anon, authenticated;
GRANT SELECT ON market_price_alerts_log TO authenticated;
GRANT ALL ON market_price_reports, market_catalog_products, market_price_entries, market_news, market_price_alerts_log TO service_role;

-- =============================================================================
-- 7. Vistas y Vistas Materializadas para PostgREST
-- =============================================================================

-- Vista de historial diario por producto y canal (para gráficas de MarketPriceDetailScreen)
CREATE OR REPLACE VIEW v_market_price_history AS
SELECT
    e.product_id,
    p.code,
    p.parent_group,
    p.canonical_name,
    p.category,
    e.market_channel,
    MIN(e.unit_label) AS unit_label,
    e.report_date,
    ROUND(AVG(e.price_rd), 2)::NUMERIC(12, 2) AS avg_price_rd,
    MIN(e.price_rd)::NUMERIC(12, 2) AS min_price_rd,
    MAX(e.price_rd)::NUMERIC(12, 2) AS max_price_rd,
    jsonb_object_agg(e.market_name, e.price_rd ORDER BY e.market_name) AS markets_json,
    COUNT(*)::INT AS markets_count
FROM market_price_entries e
JOIN market_catalog_products p ON p.id = e.product_id
WHERE p.is_active = true AND e.price_rd > 0
GROUP BY e.product_id, p.code, p.parent_group, p.canonical_name, p.category, e.market_channel, e.report_date;

-- Vista materializada del último boletín oficial con comparación vs reporte anterior
DROP MATERIALIZED VIEW IF EXISTS mv_latest_market_prices;
CREATE MATERIALIZED VIEW mv_latest_market_prices AS
WITH ranked_dates AS (
    SELECT
        report_date,
        usd_exchange_rate,
        ROW_NUMBER() OVER (ORDER BY report_date DESC) AS rn
    FROM market_price_reports
),
latest_report AS (
    SELECT report_date, usd_exchange_rate FROM ranked_dates WHERE rn = 1
),
prev_report AS (
    SELECT report_date FROM ranked_dates WHERE rn = 2
),
curr_agg AS (
    SELECT
        e.product_id,
        e.market_channel,
        MIN(e.unit_label) AS unit_label,
        ROUND(AVG(e.price_rd), 2)::NUMERIC(12, 2) AS avg_price_rd,
        MIN(e.price_rd)::NUMERIC(12, 2) AS min_price_rd,
        MAX(e.price_rd)::NUMERIC(12, 2) AS max_price_rd,
        jsonb_object_agg(e.market_name, e.price_rd ORDER BY e.market_name) AS markets_json,
        COUNT(*)::INT AS markets_count
    FROM market_price_entries e
    JOIN latest_report lr ON lr.report_date = e.report_date
    WHERE e.price_rd > 0
    GROUP BY e.product_id, e.market_channel
),
prev_agg AS (
    SELECT
        e.product_id,
        e.market_channel,
        ROUND(AVG(e.price_rd), 2)::NUMERIC(12, 2) AS prev_avg_price_rd
    FROM market_price_entries e
    JOIN prev_report pr ON pr.report_date = e.report_date
    WHERE e.price_rd > 0
    GROUP BY e.product_id, e.market_channel
)
SELECT
    p.id AS product_id,
    p.code,
    p.parent_group,
    p.canonical_name,
    p.category,
    p.image_url,
    c.market_channel,
    c.unit_label,
    c.avg_price_rd,
    c.min_price_rd,
    c.max_price_rd,
    pa.prev_avg_price_rd,
    CASE
        WHEN pa.prev_avg_price_rd IS NOT NULL AND pa.prev_avg_price_rd > 0
        THEN ROUND(((c.avg_price_rd - pa.prev_avg_price_rd) / pa.prev_avg_price_rd) * 100.0, 2)::NUMERIC(6, 2)
        ELSE 0.00::NUMERIC(6, 2)
    END AS variation_pct,
    c.markets_json,
    c.markets_count,
    lr.report_date,
    lr.usd_exchange_rate
FROM curr_agg c
JOIN market_catalog_products p ON p.id = c.product_id
CROSS JOIN latest_report lr
LEFT JOIN prev_agg pa ON pa.product_id = c.product_id AND pa.market_channel = c.market_channel
WHERE p.is_active = true;

-- Índice único indispensable para REFRESH MATERIALIZED VIEW CONCURRENTLY
CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_latest_market_prices_pk
    ON mv_latest_market_prices (product_id, market_channel);

CREATE INDEX IF NOT EXISTS idx_mv_latest_market_prices_cat
    ON mv_latest_market_prices (market_channel, category, parent_group);

GRANT SELECT ON v_market_price_history, mv_latest_market_prices TO web_anon, authenticated, service_role;

-- =============================================================================
-- 8. Función RPC: Sincronización de Precios Oficiales y Generación de Alertas
-- =============================================================================

CREATE OR REPLACE FUNCTION sync_market_prices_and_alerts(
    p_report_date DATE,
    p_threshold_pct NUMERIC DEFAULT 8.0
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_updated_catalog_count INT := 0;
    v_alerts_inserted INT := 0;
    v_has_standard_catalog BOOLEAN := false;
BEGIN
    -- Verifica si el bloque de catálogo estándar ya fue migrado en la instancia
    SELECT EXISTS (
        SELECT 1
        FROM information_schema.tables
        WHERE table_schema = 'public'
          AND table_name = 'standard_catalog_products'
    ) INTO v_has_standard_catalog;

    IF v_has_standard_catalog THEN
        -- Actualiza referencias Al Detalle
        UPDATE standard_catalog_products scp
        SET
            reference_retail_price = mv.avg_price_rd
        FROM market_catalog_products mcp
        JOIN mv_latest_market_prices mv
            ON mv.product_id = mcp.id AND mv.market_channel = 'retail'
        WHERE mcp.standard_catalog_product_id = scp.id
          AND mv.report_date = p_report_date;

        GET DIAGNOSTICS v_updated_catalog_count = ROW_COUNT;

        -- Actualiza referencias Al por Mayor
        UPDATE standard_catalog_products scp
        SET
            reference_wholesale_price = mv.avg_price_rd
        FROM market_catalog_products mcp
        JOIN mv_latest_market_prices mv
            ON mv.product_id = mcp.id AND mv.market_channel = 'wholesale'
        WHERE mcp.standard_catalog_product_id = scp.id
          AND mv.report_date = p_report_date;
    END IF;

    -- Registra variaciones fuertes >= p_threshold_pct para disparar notificaciones push / in-app
    INSERT INTO market_price_alerts_log (
        report_date,
        product_id,
        market_channel,
        prev_avg_price,
        curr_avg_price,
        variation_pct
    )
    SELECT
        mv.report_date,
        mv.product_id,
        mv.market_channel,
        mv.prev_avg_price_rd,
        mv.avg_price_rd,
        mv.variation_pct
    FROM mv_latest_market_prices mv
    WHERE mv.report_date = p_report_date
      AND mv.prev_avg_price_rd IS NOT NULL
      AND ABS(mv.variation_pct) >= p_threshold_pct
    ON CONFLICT (report_date, product_id, market_channel) DO NOTHING;

    GET DIAGNOSTICS v_alerts_inserted = ROW_COUNT;

    RETURN jsonb_build_object(
        'report_date', p_report_date,
        'threshold_pct', p_threshold_pct,
        'standard_catalog_updated', v_updated_catalog_count,
        'alerts_logged', v_alerts_inserted,
        'synced_at', now()
    );
END;
$$;

REVOKE ALL ON FUNCTION sync_market_prices_and_alerts(DATE, NUMERIC) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION sync_market_prices_and_alerts(DATE, NUMERIC) TO service_role;
