-- =============================================================================
-- El Mercadito (app_mercadito) — Migración 007: Catálogo Estándar (28 productos),
-- Productos, Configuraciones Multi-Unidad, Media Optimizada/EXIF y Ofertas Relámpago
-- Motor: Supabase PostgreSQL 17
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Catálogo Estándar Oficial (public.standard_catalog_products)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.standard_catalog_products (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code TEXT UNIQUE NOT NULL,
    name TEXT NOT NULL,
    category TEXT NOT NULL,
    default_unit TEXT NOT NULL,
    sku_prefix TEXT NOT NULL,
    aliases TEXT[] NOT NULL DEFAULT '{}'::TEXT[],
    reference_retail_price NUMERIC(12, 2) NOT NULL CHECK (reference_retail_price > 0),
    reference_wholesale_price NUMERIC(12, 2) NOT NULL CHECK (reference_wholesale_price > 0),
    sample_image_url TEXT NULL,
    description TEXT NOT NULL DEFAULT '',
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_standard_catalog_category_active
    ON public.standard_catalog_products (category, name)
    WHERE is_active = true;

CREATE INDEX IF NOT EXISTS idx_standard_catalog_aliases_gin
    ON public.standard_catalog_products USING GIN (aliases);

CREATE INDEX IF NOT EXISTS idx_standard_catalog_name_trgm
    ON public.standard_catalog_products USING GIN (name extensions.gin_trgm_ops);

DROP TRIGGER IF EXISTS trg_standard_catalog_products_updated_at ON public.standard_catalog_products;
CREATE TRIGGER trg_standard_catalog_products_updated_at
    BEFORE UPDATE ON public.standard_catalog_products
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.standard_catalog_products ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.standard_catalog_products FROM PUBLIC;
GRANT SELECT ON public.standard_catalog_products TO anon, authenticated;
GRANT ALL ON public.standard_catalog_products TO service_role;

DROP POLICY IF EXISTS standard_catalog_select_public ON public.standard_catalog_products;
CREATE POLICY standard_catalog_select_public
    ON public.standard_catalog_products
    FOR SELECT
    TO anon, authenticated
    USING (is_active = true);

-- Seed oficial de los 28 productos estandarizados de El Mercadito
INSERT INTO public.standard_catalog_products (
    code, name, category, default_unit, sku_prefix, aliases,
    reference_retail_price, reference_wholesale_price, sample_image_url, description
)
VALUES
    ('cat_tomate_saladette', 'Tomate Saladette', 'Hortalizas', 'LB', 'HOR-TOM',
     ARRAY['tomate','saladette','jitomate','tomates','tomate pera'],
     28.50, 22.00, NULL,
     'Tomate alargado tipo pera, ideal para consumo en fresco y salsas.'),
    ('cat_tomate_bola', 'Tomate Bola', 'Hortalizas', 'LB', 'HOR-TBO',
     ARRAY['tomate bola','tomate redondo','tomate ensalada'],
     35.00, 28.00, NULL,
     'Tomate redondo de gran calibre, ideal para ensaladas y rebanadas.'),
    ('cat_limon_colima', 'Limón Colima', 'Cítricos', 'LB', 'CIT-LIM',
     ARRAY['limon','limón','colima','limon con semilla','limon agrio'],
     35.00, 28.00, NULL,
     'Limón mexicano agrio con semilla, alto rendimiento en jugo y aroma.'),
    ('cat_limon_persa', 'Limón Persa', 'Cítricos', 'LB', 'CIT-PER',
     ARRAY['limon persa','limon sin semilla','persa','tahiti'],
     30.00, 24.00, NULL,
     'Limón verde sin semilla, tamaño grande y piel lisa.'),
    ('cat_aguacate_hass', 'Aguacate Hass', 'Frutas', 'KG', 'FRU-AGU',
     ARRAY['aguacate','hass','palta','palta hass','avocado'],
     72.00, 58.00, NULL,
     'Aguacate cremoso de piel rugosa oscura, estándar internacional de exportación.'),
    ('cat_aguacate_criollo', 'Aguacate Criollo', 'Frutas', 'Und', 'FRU-CRI',
     ARRAY['aguacate criollo','aguacate injerto','aguacate nativo'],
     45.00, 35.00, NULL,
     'Aguacate criollo de piel lisa y pulpa suave con sabor tradicional.'),
    ('cat_papa_blanca_alpha', 'Papa Blanca Alpha', 'Tubérculos', 'KG', 'TUB-PAP',
     ARRAY['papa','papa blanca','patata','papa alpha','papas'],
     22.50, 18.00, NULL,
     'Papa de piel clara y consistencia firme, óptima para freír y cocer.'),
    ('cat_papa_criolla', 'Papa Criolla Amarilla', 'Tubérculos', 'KG', 'TUB-AMA',
     ARRAY['papa amarilla','papa criolla','papa chola'],
     28.00, 22.00, NULL,
     'Papa pequeña amarilla de cocción rápida y textura harinosa gourmet.'),
    ('cat_zanahoria_organica', 'Zanahoria Orgánica', 'Raíces', 'KG', 'RAI-ZAN',
     ARRAY['zanahoria','zanahorias','carrot'],
     15.00, 11.00, NULL,
     'Zanahoria fresca de raíz dulce, rica en betacarotenos y color intenso.'),
    ('cat_fresas_campo', 'Fresas de Campo', 'Frutas', 'KG', 'FRU-FRE',
     ARRAY['fresa','fresas','frutilla','strawberry'],
     48.00, 38.00, NULL,
     'Fresas frescas de montaña cosechadas a mano en su punto óptimo de dulzura.'),
    ('cat_cebolla_roja', 'Cebolla Roja', 'Hortalizas', 'LB', 'HOR-CEB',
     ARRAY['cebolla','cebolla morada','cebolla roja','onion'],
     32.00, 25.00, NULL,
     'Cebolla de bulbo morado intenso, aromática y crocante.'),
    ('cat_cebolla_blanca', 'Cebolla Blanca', 'Hortalizas', 'LB', 'HOR-CBL',
     ARRAY['cebolla blanca','cebolla dulce'],
     28.00, 22.00, NULL,
     'Cebolla blanca de sabor suave para todo uso culinario.'),
    ('cat_arroz_campo', 'Arroz Campo Selecto', 'Granos', 'LB', 'GRA-ARR',
     ARRAY['arroz','arroz blanco','arroz selecto','rice'],
     24.00, 19.50, NULL,
     'Arroz de grano largo seleccionado de molienda fresca.'),
    ('cat_frijol_negro', 'Frijol Negro', 'Granos', 'LB', 'GRA-FNE',
     ARRAY['frijol','frijol negro','habichuela negra','beans'],
     40.00, 32.00, NULL,
     'Frijol negro brillante, rico en hierro y rápida cocción.'),
    ('cat_frijol_flor_mayo', 'Frijol Flor de Mayo', 'Granos', 'LB', 'GRA-FFM',
     ARRAY['frijol pinto','flor de mayo','frijol moteado'],
     45.00, 36.00, NULL,
     'Frijol cremoso moteado tradicional para guisos y sopas.'),
    ('cat_maiz_blanco', 'Maíz Blanco', 'Granos', 'LB', 'GRA-MAI',
     ARRAY['maiz','maíz','choclo','corn'],
     18.00, 14.50, NULL,
     'Maíz desgranado seco para molienda, harinas y forraje.'),
    ('cat_platano_verde', 'Plátano Verde', 'Frutas', 'Und', 'FRU-PLV',
     ARRAY['platano','plátano','platano verde','platanos'],
     18.00, 14.00, NULL,
     'Plátano macho verde criollo para tostones, mangú y hervido.'),
    ('cat_platano_maduro', 'Plátano Maduro', 'Frutas', 'Und', 'FRU-PLM',
     ARRAY['platano maduro','maduro'],
     20.00, 15.50, NULL,
     'Plátano maduro dulce y carnoso para fritura y horneado.'),
    ('cat_yuca_mocana', 'Yuca Mocana', 'Raíces', 'LB', 'RAI-YUC',
     ARRAY['yuca','mandioca','yuca mocana','cassava'],
     20.00, 15.00, NULL,
     'Yuca parafina blanca de rápida cocción suave y mantecosa.'),
    ('cat_batata_dulce', 'Batata Dulce', 'Tubérculos', 'LB', 'TUB-BAT',
     ARRAY['batata','camote','boniato','sweet potato'],
     18.00, 14.00, NULL,
     'Batata dulce morada con pulpa blanca azucarada.'),
    ('cat_lechuga_romana', 'Lechuga Romana', 'Hortalizas', 'Und', 'HOR-LEC',
     ARRAY['lechuga','lechuga romana','lettuce'],
     25.00, 18.00, NULL,
     'Lechuga de cogollo erguido, hojas crujientes hidropónicas.'),
    ('cat_pimiento_morron', 'Pimiento Morrón Verde', 'Hortalizas', 'LB', 'HOR-PIM',
     ARRAY['pimiento','morron','aji morron','chile morron','bell pepper'],
     35.00, 27.00, NULL,
     'Ají morrón verde de cuatro lóbulos con paredes gruesas y carnosas.'),
    ('cat_habichuelas_rojas', 'Habichuelas Rojas', 'Legumbres', 'LB', 'LEG-HAB',
     ARRAY['habichuela','habichuelas rojas','frijol rojo','kidney beans'],
     55.00, 45.00, NULL,
     'Habichuela roja dominicana de grano uniforme sin impurezas.'),
    ('cat_guandules_verdes', 'Guandules Verdes', 'Legumbres', 'LB', 'LEG-GUA',
     ARRAY['guandules','gandules','pigeon peas'],
     65.00, 50.00, NULL,
     'Guandul verde fresco desvainado listo para cocinar.'),
    ('cat_mango_banilejo', 'Mango Banilejo', 'Frutas', 'Docena', 'FRU-MAN',
     ARRAY['mango','mango banilejo','manga'],
     40.00, 30.00, NULL,
     'Mango aromático de Baní, pulpa amarilla intensa sin hilachas.'),
    ('cat_pina_cayena', 'Piña Pan de Azúcar / Cayena', 'Frutas', 'Und', 'FRU-PIN',
     ARRAY['pina','piña','pineapple'],
     60.00, 45.00, NULL,
     'Piña dulce de pulpa jugosa con bajo contenido de acidez.'),
    ('cat_queso_criollo', 'Queso Criollo de Finca', 'Lácteos', 'LB', 'LAC-QUE',
     ARRAY['queso','queso criollo','queso blanco','cheese'],
     180.00, 150.00, NULL,
     'Queso artesanal de leche pura entera de vaca, ideal para freír.'),
    ('cat_leche_fresca', 'Leche Fresca Pasteurizada', 'Lácteos', 'Litro', 'LAC-LEC',
     ARRAY['leche','leche fresca','milk'],
     65.00, 52.00, NULL,
     'Leche de vaca grado A 100% natural sin aditivos.')
ON CONFLICT (code) DO NOTHING;

-- -----------------------------------------------------------------------------
-- 2. Tabla public.products (Catálogo de Proveedores)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.products (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    provider_id UUID NOT NULL REFERENCES public.provider_profiles(user_id) ON DELETE CASCADE,
    catalog_product_id UUID NULL REFERENCES public.standard_catalog_products(id) ON DELETE SET NULL,
    sku TEXT NOT NULL,
    name TEXT NOT NULL CHECK (char_length(trim(name)) >= 2),
    category TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    quality_tier TEXT NOT NULL
        CHECK (quality_tier IN ('Primera Calidad', 'Segunda Calidad', 'Tercera Calidad')),
    sales_mode TEXT NOT NULL
        CHECK (sales_mode IN ('retail_only', 'wholesale_only', 'both')),
    retail_price NUMERIC(12, 2) NULL CHECK (retail_price IS NULL OR retail_price > 0),
    old_retail_price NUMERIC(12, 2) NULL CHECK (old_retail_price IS NULL OR old_retail_price > 0),
    retail_unit TEXT NULL,
    wholesale_price NUMERIC(12, 2) NULL CHECK (wholesale_price IS NULL OR wholesale_price > 0),
    old_wholesale_price NUMERIC(12, 2) NULL CHECK (old_wholesale_price IS NULL OR old_wholesale_price > 0),
    wholesale_unit TEXT NULL,
    wholesale_min_qty NUMERIC(12, 3) NULL CHECK (wholesale_min_qty IS NULL OR wholesale_min_qty > 0),
    wholesale_max_qty NUMERIC(12, 3) NULL CHECK (wholesale_max_qty IS NULL OR wholesale_max_qty > 0),
    available_units TEXT[] NOT NULL DEFAULT '{}'::TEXT[],
    tags TEXT[] NOT NULL DEFAULT '{}'::TEXT[],
    stock_qty NUMERIC(12, 3) NOT NULL DEFAULT 100 CHECK (stock_qty >= 0),
    min_stock_alert NUMERIC(12, 3) NOT NULL DEFAULT 15 CHECK (min_stock_alert >= 0),
    availability_status TEXT NOT NULL DEFAULT 'available'
        CHECK (availability_status IN ('available', 'low_stock', 'out_of_stock')),
    origin TEXT NULL,
    harvest_date DATE NULL,
    rating_avg NUMERIC(3, 2) NOT NULL DEFAULT 0.00 CHECK (rating_avg BETWEEN 0.00 AND 5.00),
    reviews_count INT NOT NULL DEFAULT 0 CHECK (reviews_count >= 0),
    views_count INT NOT NULL DEFAULT 0 CHECK (views_count >= 0),
    negotiations_count INT NOT NULL DEFAULT 0 CHECK (negotiations_count >= 0),
    is_featured BOOLEAN NOT NULL DEFAULT false,
    image_url TEXT NULL,
    video_url TEXT NULL,
    exif_verified_live BOOLEAN NOT NULL DEFAULT false,
    exif_confidence_score SMALLINT NOT NULL DEFAULT 0 CHECK (exif_confidence_score BETWEEN -100 AND 100),
    is_active BOOLEAN NOT NULL DEFAULT true,
    deleted_at TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (provider_id, sku),
    CONSTRAINT products_sales_mode_pricing_check CHECK (
        (sales_mode = 'retail_only' AND retail_price IS NOT NULL)
        OR (sales_mode = 'wholesale_only' AND wholesale_price IS NOT NULL)
        OR (sales_mode = 'both' AND (retail_price IS NOT NULL OR wholesale_price IS NOT NULL))
    ),
    CONSTRAINT products_wholesale_qty_range_check CHECK (
        wholesale_max_qty IS NULL OR wholesale_min_qty IS NULL OR wholesale_max_qty >= wholesale_min_qty
    )
);

CREATE INDEX IF NOT EXISTS idx_products_provider_id
    ON public.products (provider_id, created_at DESC)
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_products_catalog_product_id
    ON public.products (catalog_product_id)
    WHERE catalog_product_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_products_active_cat
    ON public.products (category, created_at DESC)
    WHERE is_active = true AND deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_products_active_quality
    ON public.products (quality_tier, rating_avg DESC)
    WHERE is_active = true AND deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_products_active_negotiated
    ON public.products (negotiations_count DESC, rating_avg DESC)
    WHERE is_active = true AND deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_products_active_featured
    ON public.products (created_at DESC)
    WHERE is_active = true AND deleted_at IS NULL AND is_featured = true;

CREATE INDEX IF NOT EXISTS idx_products_tags_gin
    ON public.products USING GIN (tags);

CREATE INDEX IF NOT EXISTS idx_products_name_trgm
    ON public.products USING GIN (name extensions.gin_trgm_ops);

CREATE OR REPLACE FUNCTION private.sync_product_availability_status()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
    NEW.sku := upper(trim(NEW.sku));
    IF NEW.stock_qty <= 0 THEN
        NEW.availability_status := 'out_of_stock';
    ELSIF NEW.stock_qty <= NEW.min_stock_alert THEN
        NEW.availability_status := 'low_stock';
    ELSE
        NEW.availability_status := 'available';
    END IF;
    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.sync_product_availability_status() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_products_sync_availability ON public.products;
CREATE TRIGGER trg_products_sync_availability
    BEFORE INSERT OR UPDATE OF stock_qty, min_stock_alert, sku ON public.products
    FOR EACH ROW EXECUTE FUNCTION private.sync_product_availability_status();

DROP TRIGGER IF EXISTS trg_products_updated_at ON public.products;
CREATE TRIGGER trg_products_updated_at
    BEFORE UPDATE ON public.products
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.products FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.products TO authenticated;
GRANT ALL ON public.products TO service_role;

DROP POLICY IF EXISTS products_select_authenticated ON public.products;
CREATE POLICY products_select_authenticated
    ON public.products
    FOR SELECT
    TO authenticated
    USING (
        (is_active = true AND deleted_at IS NULL)
        OR (select auth.uid()) = provider_id
    );

DROP POLICY IF EXISTS products_insert_own ON public.products;
CREATE POLICY products_insert_own
    ON public.products
    FOR INSERT
    TO authenticated
    WITH CHECK ((select auth.uid()) = provider_id);

DROP POLICY IF EXISTS products_update_own ON public.products;
CREATE POLICY products_update_own
    ON public.products
    FOR UPDATE
    TO authenticated
    USING ((select auth.uid()) = provider_id)
    WITH CHECK ((select auth.uid()) = provider_id);

DROP POLICY IF EXISTS products_delete_own ON public.products;
CREATE POLICY products_delete_own
    ON public.products
    FOR DELETE
    TO authenticated
    USING ((select auth.uid()) = provider_id);

-- -----------------------------------------------------------------------------
-- 3. Tabla public.product_unit_configs (Presentaciones Multi-Unidad: máx. 4 c/u)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.product_unit_configs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
    sale_type TEXT NOT NULL CHECK (sale_type IN ('retail', 'wholesale')),
    unit TEXT NOT NULL CHECK (char_length(trim(unit)) >= 1),
    price NUMERIC(12, 2) NOT NULL CHECK (price > 0),
    min_qty NUMERIC(12, 3) NULL CHECK (min_qty IS NULL OR min_qty > 0),
    max_qty NUMERIC(12, 3) NULL CHECK (max_qty IS NULL OR max_qty > 0),
    is_default BOOLEAN NOT NULL DEFAULT false,
    sort_order SMALLINT NOT NULL DEFAULT 0 CHECK (sort_order BETWEEN 0 AND 10),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (product_id, sale_type, unit),
    CONSTRAINT product_unit_configs_qty_range_check CHECK (
        max_qty IS NULL OR min_qty IS NULL OR max_qty >= min_qty
    )
);

CREATE INDEX IF NOT EXISTS idx_product_unit_configs_product_sale
    ON public.product_unit_configs (product_id, sale_type, sort_order);

CREATE UNIQUE INDEX IF NOT EXISTS idx_product_unit_configs_single_default
    ON public.product_unit_configs (product_id, sale_type)
    WHERE is_default = true;

CREATE OR REPLACE FUNCTION private.enforce_max_product_unit_configs()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
    v_count INT;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM public.product_unit_configs
    WHERE product_id = NEW.product_id
      AND sale_type = NEW.sale_type
      AND (TG_OP = 'INSERT' OR id <> NEW.id);

    IF v_count >= 4 THEN
        RAISE EXCEPTION 'Un producto puede configurar máximo 4 unidades por modalidad (%)' , NEW.sale_type
            USING ERRCODE = '22023';
    END IF;
    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.enforce_max_product_unit_configs() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_product_unit_configs_max_four ON public.product_unit_configs;
CREATE TRIGGER trg_product_unit_configs_max_four
    BEFORE INSERT OR UPDATE ON public.product_unit_configs
    FOR EACH ROW EXECUTE FUNCTION private.enforce_max_product_unit_configs();

DROP TRIGGER IF EXISTS trg_product_unit_configs_updated_at ON public.product_unit_configs;
CREATE TRIGGER trg_product_unit_configs_updated_at
    BEFORE UPDATE ON public.product_unit_configs
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.product_unit_configs ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.product_unit_configs FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.product_unit_configs TO authenticated;
GRANT ALL ON public.product_unit_configs TO service_role;

DROP POLICY IF EXISTS product_unit_configs_select_authenticated ON public.product_unit_configs;
CREATE POLICY product_unit_configs_select_authenticated
    ON public.product_unit_configs
    FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1
            FROM public.products p
            WHERE p.id = product_id
              AND ((p.is_active = true AND p.deleted_at IS NULL) OR p.provider_id = (select auth.uid()))
        )
    );

DROP POLICY IF EXISTS product_unit_configs_insert_own ON public.product_unit_configs;
CREATE POLICY product_unit_configs_insert_own
    ON public.product_unit_configs
    FOR INSERT
    TO authenticated
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.products p
            WHERE p.id = product_id AND p.provider_id = (select auth.uid())
        )
    );

DROP POLICY IF EXISTS product_unit_configs_update_own ON public.product_unit_configs;
CREATE POLICY product_unit_configs_update_own
    ON public.product_unit_configs
    FOR UPDATE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.products p
            WHERE p.id = product_id AND p.provider_id = (select auth.uid())
        )
    )
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.products p
            WHERE p.id = product_id AND p.provider_id = (select auth.uid())
        )
    );

DROP POLICY IF EXISTS product_unit_configs_delete_own ON public.product_unit_configs;
CREATE POLICY product_unit_configs_delete_own
    ON public.product_unit_configs
    FOR DELETE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.products p
            WHERE p.id = product_id AND p.provider_id = (select auth.uid())
        )
    );

-- -----------------------------------------------------------------------------
-- 4. Tabla public.product_media (Máx. 8 fotos <=1.2 MB + 1 video <=15s / <=5 MB)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.product_media (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
    media_type TEXT NOT NULL CHECK (media_type IN ('photo', 'video')),
    storage_url TEXT NOT NULL,
    storage_path TEXT NULL,
    mime_type TEXT NULL,
    sort_order SMALLINT NOT NULL DEFAULT 0 CHECK (sort_order BETWEEN 0 AND 20),
    is_primary BOOLEAN NOT NULL DEFAULT false,
    original_bytes BIGINT NULL CHECK (original_bytes IS NULL OR original_bytes > 0),
    optimized_bytes BIGINT NULL CHECK (optimized_bytes IS NULL OR optimized_bytes > 0),
    width INT NULL CHECK (width IS NULL OR width > 0),
    height INT NULL CHECK (height IS NULL OR height > 0),
    jpeg_quality SMALLINT NULL CHECK (jpeg_quality IS NULL OR jpeg_quality BETWEEN 1 AND 100),
    duration_ms INT NULL CHECK (media_type <> 'video' OR duration_ms IS NULL OR (duration_ms > 0 AND duration_ms <= 15300)),
    bitrate_kbps INT NULL CHECK (media_type <> 'video' OR bitrate_kbps IS NULL OR bitrate_kbps <= 2500),
    original_bitrate_kbps INT NULL,
    was_transcoded BOOLEAN NOT NULL DEFAULT false,
    source_type TEXT NOT NULL DEFAULT 'camera' CHECK (source_type IN ('camera', 'gallery', 'catalog', 'url')),
    exif_verified_live BOOLEAN NOT NULL DEFAULT false,
    exif_confidence_score SMALLINT NOT NULL DEFAULT 0 CHECK (exif_confidence_score BETWEEN -100 AND 100),
    verification_label TEXT NULL CHECK (verification_label IS NULL OR verification_label IN ('En Vivo', 'De Galería')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT product_media_size_policy_check CHECK (
        optimized_bytes IS NULL
        OR (media_type = 'photo' AND optimized_bytes <= 1228800)
        OR (media_type = 'video' AND optimized_bytes <= 5242880)
    )
);

CREATE INDEX IF NOT EXISTS idx_product_media_product_order
    ON public.product_media (product_id, sort_order);

CREATE UNIQUE INDEX IF NOT EXISTS idx_product_media_single_video
    ON public.product_media (product_id)
    WHERE media_type = 'video';

CREATE OR REPLACE FUNCTION private.enforce_max_product_photos()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
    v_count INT;
BEGIN
    IF NEW.media_type = 'photo' THEN
        SELECT COUNT(*)
        INTO v_count
        FROM public.product_media
        WHERE product_id = NEW.product_id
          AND media_type = 'photo'
          AND (TG_OP = 'INSERT' OR id <> NEW.id);

        IF v_count >= 8 THEN
            RAISE EXCEPTION 'Un producto puede tener un máximo de 8 fotos'
                USING ERRCODE = '22023';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.enforce_max_product_photos() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_product_media_max_photos ON public.product_media;
CREATE TRIGGER trg_product_media_max_photos
    BEFORE INSERT OR UPDATE ON public.product_media
    FOR EACH ROW EXECUTE FUNCTION private.enforce_max_product_photos();

ALTER TABLE public.product_media ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.product_media FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.product_media TO authenticated;
GRANT ALL ON public.product_media TO service_role;

DROP POLICY IF EXISTS product_media_select_authenticated ON public.product_media;
CREATE POLICY product_media_select_authenticated
    ON public.product_media
    FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.products p
            WHERE p.id = product_id
              AND ((p.is_active = true AND p.deleted_at IS NULL) OR p.provider_id = (select auth.uid()))
        )
    );

DROP POLICY IF EXISTS product_media_insert_own ON public.product_media;
CREATE POLICY product_media_insert_own
    ON public.product_media
    FOR INSERT
    TO authenticated
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.products p
            WHERE p.id = product_id AND p.provider_id = (select auth.uid())
        )
    );

DROP POLICY IF EXISTS product_media_update_own ON public.product_media;
CREATE POLICY product_media_update_own
    ON public.product_media
    FOR UPDATE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.products p
            WHERE p.id = product_id AND p.provider_id = (select auth.uid())
        )
    )
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.products p
            WHERE p.id = product_id AND p.provider_id = (select auth.uid())
        )
    );

DROP POLICY IF EXISTS product_media_delete_own ON public.product_media;
CREATE POLICY product_media_delete_own
    ON public.product_media
    FOR DELETE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.products p
            WHERE p.id = product_id AND p.provider_id = (select auth.uid())
        )
    );

-- -----------------------------------------------------------------------------
-- 5. Tablas public.flash_offers y public.product_offer_lockouts (Ofertas Relámpago)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.flash_offers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
    provider_id UUID NOT NULL REFERENCES public.provider_profiles(user_id) ON DELETE CASCADE,
    sales_mode TEXT NOT NULL DEFAULT 'retail' CHECK (sales_mode IN ('retail', 'wholesale', 'both')),
    target_unit TEXT NOT NULL DEFAULT 'TODAS',
    discount_type TEXT NOT NULL DEFAULT 'percentage' CHECK (discount_type IN ('percentage', 'fixed_amount')),
    discount_value NUMERIC(12, 2) NOT NULL CHECK (discount_value > 0),
    discount_percent SMALLINT NOT NULL CHECK (discount_percent BETWEEN 1 AND 95),
    original_price NUMERIC(12, 2) NOT NULL CHECK (original_price > 0),
    offer_retail_price NUMERIC(12, 2) NULL CHECK (offer_retail_price IS NULL OR offer_retail_price > 0),
    offer_wholesale_price NUMERIC(12, 2) NULL CHECK (offer_wholesale_price IS NULL OR offer_wholesale_price > 0),
    stock_limit NUMERIC(12, 3) NULL DEFAULT 50 CHECK (stock_limit IS NULL OR stock_limit > 0),
    duration_hours SMALLINT NOT NULL DEFAULT 24 CHECK (duration_hours BETWEEN 1 AND 48),
    starts_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    ends_at TIMESTAMPTZ NOT NULL,
    status TEXT NOT NULL DEFAULT 'active'
        CHECK (status IN ('scheduled', 'active', 'expired', 'cancelled', 'paused')),
    cancelled_at TIMESTAMPTZ NULL,
    ended_early BOOLEAN NOT NULL DEFAULT false,
    views_count INT NOT NULL DEFAULT 0 CHECK (views_count >= 0),
    negotiations_count INT NOT NULL DEFAULT 0 CHECK (negotiations_count >= 0),
    total_sold_qty NUMERIC(12, 3) NOT NULL DEFAULT 0 CHECK (total_sold_qty >= 0),
    total_revenue NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (total_revenue >= 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT flash_offers_dates_check CHECK (ends_at > starts_at),
    CONSTRAINT flash_offers_all_units_pct_check CHECK (
        upper(target_unit) <> 'TODAS' OR discount_type = 'percentage'
    )
);

CREATE INDEX IF NOT EXISTS idx_flash_offers_product_id
    ON public.flash_offers (product_id, status);

CREATE INDEX IF NOT EXISTS idx_flash_offers_provider_id
    ON public.flash_offers (provider_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_flash_offers_active_end
    ON public.flash_offers (ends_at ASC)
    WHERE status = 'active';

CREATE INDEX IF NOT EXISTS idx_flash_offers_early_cancel_window
    ON public.flash_offers (product_id, cancelled_at DESC)
    WHERE status = 'cancelled' AND ended_early = true;

DROP TRIGGER IF EXISTS trg_flash_offers_updated_at ON public.flash_offers;
CREATE TRIGGER trg_flash_offers_updated_at
    BEFORE UPDATE ON public.flash_offers
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.flash_offers ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.flash_offers FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.flash_offers TO authenticated;
GRANT ALL ON public.flash_offers TO service_role;

DROP POLICY IF EXISTS flash_offers_select_authenticated ON public.flash_offers;
CREATE POLICY flash_offers_select_authenticated
    ON public.flash_offers
    FOR SELECT
    TO authenticated
    USING (
        status IN ('active', 'scheduled', 'expired')
        OR (select auth.uid()) = provider_id
    );

DROP POLICY IF EXISTS flash_offers_insert_own ON public.flash_offers;
CREATE POLICY flash_offers_insert_own
    ON public.flash_offers
    FOR INSERT
    TO authenticated
    WITH CHECK (
        (select auth.uid()) = provider_id
        AND EXISTS (
            SELECT 1 FROM public.products p
            WHERE p.id = product_id AND p.provider_id = (select auth.uid())
        )
    );

DROP POLICY IF EXISTS flash_offers_update_own ON public.flash_offers;
CREATE POLICY flash_offers_update_own
    ON public.flash_offers
    FOR UPDATE
    TO authenticated
    USING ((select auth.uid()) = provider_id)
    WITH CHECK ((select auth.uid()) = provider_id);

DROP POLICY IF EXISTS flash_offers_delete_own ON public.flash_offers;
CREATE POLICY flash_offers_delete_own
    ON public.flash_offers
    FOR DELETE
    TO authenticated
    USING ((select auth.uid()) = provider_id);

-- Bloqueo anti-abuso: 3 cancelaciones anticipadas en 60 min => bloqueo 1 hora por producto
CREATE TABLE IF NOT EXISTS public.product_offer_lockouts (
    product_id UUID PRIMARY KEY REFERENCES public.products(id) ON DELETE CASCADE,
    provider_id UUID NOT NULL REFERENCES public.provider_profiles(user_id) ON DELETE CASCADE,
    recent_cancellations_count SMALLINT NOT NULL DEFAULT 0 CHECK (recent_cancellations_count >= 0),
    locked_until TIMESTAMPTZ NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_product_offer_lockouts_provider
    ON public.product_offer_lockouts (provider_id, locked_until DESC);

DROP TRIGGER IF EXISTS trg_product_offer_lockouts_updated_at ON public.product_offer_lockouts;
CREATE TRIGGER trg_product_offer_lockouts_updated_at
    BEFORE UPDATE ON public.product_offer_lockouts
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.product_offer_lockouts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.product_offer_lockouts FROM PUBLIC, anon;
GRANT SELECT ON public.product_offer_lockouts TO authenticated;
GRANT ALL ON public.product_offer_lockouts TO service_role;

DROP POLICY IF EXISTS product_offer_lockouts_select_own ON public.product_offer_lockouts;
CREATE POLICY product_offer_lockouts_select_own
    ON public.product_offer_lockouts
    FOR SELECT
    TO authenticated
    USING ((select auth.uid()) = provider_id);
