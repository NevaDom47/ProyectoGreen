-- =============================================================================
-- El Mercadito (app_mercadito) — Migración 010: Análisis de Mercado Oficial RD
-- y Noticias Agropecuarias (Portado nativamente a Supabase PostgreSQL 17)
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.market_price_reports (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    report_date DATE UNIQUE NOT NULL,
    source_name TEXT NOT NULL DEFAULT 'Ministerio de Agricultura RD',
    source_url TEXT NOT NULL,
    file_url TEXT NULL,
    file_sha256 TEXT UNIQUE NOT NULL,
    usd_exchange_rate NUMERIC(8, 2) NULL,
    published_label TEXT NULL,
    raw_source_notes TEXT NULL,
    imported_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_market_price_reports_date
    ON public.market_price_reports (report_date DESC);

CREATE TABLE IF NOT EXISTS public.market_catalog_products (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code TEXT UNIQUE NOT NULL,
    parent_group TEXT NOT NULL,
    canonical_name TEXT NOT NULL,
    normalized_key TEXT UNIQUE NOT NULL,
    category TEXT NOT NULL,
    icon_key TEXT NOT NULL DEFAULT 'eco',
    retail_unit TEXT NULL,
    wholesale_unit TEXT NULL,
    standard_catalog_product_id UUID NULL REFERENCES public.standard_catalog_products(id) ON DELETE SET NULL,
    aliases TEXT[] NOT NULL DEFAULT '{}'::TEXT[],
    image_url TEXT NULL,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_market_catalog_products_category
    ON public.market_catalog_products (category, parent_group)
    WHERE is_active = true;

CREATE INDEX IF NOT EXISTS idx_market_catalog_products_std_fk
    ON public.market_catalog_products (standard_catalog_product_id)
    WHERE standard_catalog_product_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_market_catalog_products_aliases_gin
    ON public.market_catalog_products USING GIN (aliases);

CREATE INDEX IF NOT EXISTS idx_market_catalog_products_name_trgm
    ON public.market_catalog_products USING GIN (canonical_name extensions.gin_trgm_ops);

DROP TRIGGER IF EXISTS trg_market_catalog_products_updated_at ON public.market_catalog_products;
CREATE TRIGGER trg_market_catalog_products_updated_at
    BEFORE UPDATE ON public.market_catalog_products
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

CREATE TABLE IF NOT EXISTS public.market_price_entries (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    report_id UUID NOT NULL REFERENCES public.market_price_reports(id) ON DELETE CASCADE,
    product_id UUID NOT NULL REFERENCES public.market_catalog_products(id) ON DELETE CASCADE,
    report_date DATE NOT NULL,
    market_channel TEXT NOT NULL CHECK (market_channel IN ('wholesale', 'retail')),
    market_name TEXT NOT NULL,
    unit_label TEXT NOT NULL,
    price_rd NUMERIC(12, 2) NOT NULL CHECK (price_rd > 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (report_date, product_id, market_channel, market_name)
);

CREATE INDEX IF NOT EXISTS idx_market_price_entries_report_fk ON public.market_price_entries (report_id);
CREATE INDEX IF NOT EXISTS idx_market_price_entries_product_fk ON public.market_price_entries (product_id);
CREATE INDEX IF NOT EXISTS idx_market_price_entries_lookup
    ON public.market_price_entries (product_id, market_channel, report_date DESC);
CREATE INDEX IF NOT EXISTS idx_market_price_entries_date_channel
    ON public.market_price_entries (report_date DESC, market_channel);

CREATE TABLE IF NOT EXISTS public.market_news (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    source_url TEXT UNIQUE NOT NULL,
    source_slug TEXT NOT NULL CHECK (
        source_slug IN ('diario_libre', 'mercadom', 'ntelemicro', 'eldinero', 'elnacional')
    ),
    source_name TEXT NOT NULL,
    title TEXT NOT NULL,
    summary TEXT NOT NULL,
    category TEXT NOT NULL,
    related_products TEXT[] NOT NULL DEFAULT '{}'::TEXT[],
    image_url TEXT NULL,
    read_time_minutes SMALLINT NOT NULL DEFAULT 3 CHECK (read_time_minutes >= 1),
    content_hash TEXT NULL,
    published_at TIMESTAMPTZ NOT NULL,
    fetched_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_market_news_published ON public.market_news (published_at DESC);
CREATE INDEX IF NOT EXISTS idx_market_news_category_published ON public.market_news (category, published_at DESC);
CREATE INDEX IF NOT EXISTS idx_market_news_related_gin ON public.market_news USING GIN (related_products);

CREATE TABLE IF NOT EXISTS public.market_price_alerts_log (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    report_date DATE NOT NULL,
    product_id UUID NOT NULL REFERENCES public.market_catalog_products(id) ON DELETE CASCADE,
    market_channel TEXT NOT NULL CHECK (market_channel IN ('wholesale', 'retail')),
    prev_avg_price NUMERIC(12, 2) NOT NULL,
    curr_avg_price NUMERIC(12, 2) NOT NULL,
    variation_pct NUMERIC(6, 2) NOT NULL,
    alert_type TEXT NOT NULL DEFAULT 'deviation' CHECK (alert_type IN ('deviation', 'new_bulletin')),
    message TEXT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (report_date, product_id, market_channel)
);

CREATE INDEX IF NOT EXISTS idx_market_price_alerts_product_fk ON public.market_price_alerts_log (product_id);
CREATE INDEX IF NOT EXISTS idx_market_price_alerts_date ON public.market_price_alerts_log (report_date DESC);

-- RLS & Permisos Supabase (anon + authenticated lectura; service_role ETL)
ALTER TABLE public.market_price_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.market_catalog_products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.market_price_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.market_news ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.market_price_alerts_log ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.market_price_reports, public.market_catalog_products, public.market_price_entries, public.market_news, public.market_price_alerts_log FROM PUBLIC;
GRANT SELECT ON public.market_price_reports, public.market_catalog_products, public.market_price_entries, public.market_news TO anon, authenticated;
GRANT SELECT ON public.market_price_alerts_log TO authenticated;
GRANT ALL ON public.market_price_reports, public.market_catalog_products, public.market_price_entries, public.market_news, public.market_price_alerts_log TO service_role;

CREATE POLICY market_price_reports_select_public ON public.market_price_reports FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY market_catalog_products_select_public ON public.market_catalog_products FOR SELECT TO anon, authenticated USING (is_active = true);
CREATE POLICY market_price_entries_select_public ON public.market_price_entries FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY market_news_select_public ON public.market_news FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY market_price_alerts_log_select_auth ON public.market_price_alerts_log FOR SELECT TO authenticated USING (true);

-- Vistas con security_invoker = true (0 warnings Supabase Security Advisor y 100% compatibles con PostgrestMarketDataRepository)
CREATE OR REPLACE VIEW public.v_market_price_history
WITH (security_invoker = true) AS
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
FROM public.market_price_entries e
JOIN public.market_catalog_products p ON p.id = e.product_id
WHERE p.is_active = true AND e.price_rd > 0
GROUP BY e.product_id, p.code, p.parent_group, p.canonical_name, p.category, e.market_channel, e.report_date;

CREATE OR REPLACE VIEW public.mv_latest_market_prices
WITH (security_invoker = true) AS
WITH ranked_dates AS (
    SELECT
        report_date,
        usd_exchange_rate,
        ROW_NUMBER() OVER (ORDER BY report_date DESC) AS rn
    FROM public.market_price_reports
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
    FROM public.market_price_entries e
    JOIN latest_report lr ON lr.report_date = e.report_date
    WHERE e.price_rd > 0
    GROUP BY e.product_id, e.market_channel
),
prev_agg AS (
    SELECT
        e.product_id,
        e.market_channel,
        ROUND(AVG(e.price_rd), 2)::NUMERIC(12, 2) AS prev_avg_price_rd
    FROM public.market_price_entries e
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
JOIN public.market_catalog_products p ON p.id = c.product_id
CROSS JOIN latest_report lr
LEFT JOIN prev_agg pa ON pa.product_id = c.product_id AND pa.market_channel = c.market_channel
WHERE p.is_active = true;

GRANT SELECT ON public.v_market_price_history, public.mv_latest_market_prices TO anon, authenticated, service_role;

-- RPC ETL service_role-only: sincroniza precios de referencia en standard_catalog_products y registra alertas
CREATE OR REPLACE FUNCTION public.sync_market_prices_and_alerts(
    p_report_date DATE,
    p_threshold_pct NUMERIC DEFAULT 8.0
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_updated_catalog_count INT := 0;
    v_alerts_inserted INT := 0;
BEGIN
    UPDATE public.standard_catalog_products scp
    SET
        reference_retail_price = mv.avg_price_rd,
        updated_at = now()
    FROM public.market_catalog_products mcp
    JOIN public.mv_latest_market_prices mv
        ON mv.product_id = mcp.id AND mv.market_channel = 'retail'
    WHERE mcp.standard_catalog_product_id = scp.id
      AND mv.report_date = p_report_date;

    GET DIAGNOSTICS v_updated_catalog_count = ROW_COUNT;

    UPDATE public.standard_catalog_products scp
    SET
        reference_wholesale_price = mv.avg_price_rd,
        updated_at = now()
    FROM public.market_catalog_products mcp
    JOIN public.mv_latest_market_prices mv
        ON mv.product_id = mcp.id AND mv.market_channel = 'wholesale'
    WHERE mcp.standard_catalog_product_id = scp.id
      AND mv.report_date = p_report_date;

    INSERT INTO public.market_price_alerts_log (
        report_date, product_id, market_channel,
        prev_avg_price, curr_avg_price, variation_pct, alert_type, message
    )
    SELECT
        mv.report_date,
        mv.product_id,
        mv.market_channel,
        mv.prev_avg_price_rd,
        mv.avg_price_rd,
        mv.variation_pct,
        'deviation',
        format('%s (%s): variación de %s%% (RD$%s → RD$%s)',
            mv.canonical_name, mv.market_channel, mv.variation_pct, mv.prev_avg_price_rd, mv.avg_price_rd)
    FROM public.mv_latest_market_prices mv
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

REVOKE ALL ON FUNCTION public.sync_market_prices_and_alerts(DATE, NUMERIC) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sync_market_prices_and_alerts(DATE, NUMERIC) TO service_role;
