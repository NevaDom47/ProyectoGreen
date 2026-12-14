-- =============================================================================
-- El Mercadito (app_mercadito) — Migración 011: Vistas Públicas y RPCs
-- Transaccionales de Producción (Productos, Ofertas Flash, Cupones,
-- Negociaciones, Pedidos, Chat, Reseñas, SLA, Comportamiento, Gamificación,
-- Dashboard y Perfiles Públicos con Privacidad en Servidor)
-- Motor: Supabase PostgreSQL 17
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Vista Pública de Ofertas Relámpago Activas (security_invoker = true)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW public.v_active_flash_offers
WITH (security_invoker = true) AS
SELECT
    fo.id,
    fo.product_id,
    fo.provider_id,
    fo.sales_mode,
    fo.target_unit,
    fo.discount_type,
    fo.discount_value,
    fo.discount_percent,
    fo.original_price,
    fo.offer_retail_price,
    fo.offer_wholesale_price,
    fo.stock_limit,
    fo.duration_hours,
    fo.starts_at,
    fo.ends_at,
    fo.status,
    p.sku,
    p.name AS product_name,
    p.category,
    p.quality_tier,
    p.image_url,
    p.retail_unit,
    p.wholesale_unit,
    p.rating_avg AS product_rating,
    pp.commercial_name AS provider_name,
    pp.is_verified AS provider_verified,
    pp.sector AS provider_sector,
    pp.rating_avg AS provider_rating
FROM public.flash_offers fo
JOIN public.products p ON p.id = fo.product_id
JOIN public.provider_profiles pp ON pp.user_id = fo.provider_id
WHERE fo.status = 'active'
  AND fo.ends_at > now()
  AND p.is_active = true
  AND p.deleted_at IS NULL;

GRANT SELECT ON public.v_active_flash_offers TO authenticated, service_role;

-- -----------------------------------------------------------------------------
-- 2. RPC: Crear / Actualizar Producto con Unidades Multi-Presentación
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_or_update_product_with_units(
    p_product_id UUID DEFAULT NULL,
    p_catalog_product_id UUID DEFAULT NULL,
    p_sku TEXT DEFAULT NULL,
    p_name TEXT DEFAULT NULL,
    p_category TEXT DEFAULT NULL,
    p_description TEXT DEFAULT '',
    p_quality_tier TEXT DEFAULT 'Primera Calidad',
    p_sales_mode TEXT DEFAULT 'retail_only',
    p_stock_qty NUMERIC DEFAULT 100,
    p_min_stock_alert NUMERIC DEFAULT 15,
    p_origin TEXT DEFAULT NULL,
    p_harvest_date DATE DEFAULT NULL,
    p_tags TEXT[] DEFAULT '{}'::TEXT[],
    p_image_url TEXT DEFAULT NULL,
    p_video_url TEXT DEFAULT NULL,
    p_exif_verified_live BOOLEAN DEFAULT false,
    p_exif_confidence_score SMALLINT DEFAULT 0,
    p_is_active BOOLEAN DEFAULT true,
    p_unit_configs JSONB DEFAULT '[]'::jsonb
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_pid UUID;
    v_catalog RECORD;
    v_sku TEXT;
    v_retail_price NUMERIC(12, 2);
    v_retail_unit TEXT;
    v_wholesale_price NUMERIC(12, 2);
    v_wholesale_unit TEXT;
    v_wholesale_min NUMERIC(12, 3);
    v_wholesale_max NUMERIC(12, 3);
    v_units TEXT[];
    v_item JSONB;
    v_idx INT := 0;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    IF p_catalog_product_id IS NOT NULL THEN
        SELECT id, name, category, sku_prefix INTO v_catalog
        FROM public.standard_catalog_products
        WHERE id = p_catalog_product_id AND is_active = true;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Producto del catálogo estándar no válido' USING ERRCODE = '22023';
        END IF;
    END IF;

    -- Extraer precios principales desde p_unit_configs (unidad default o primera)
    SELECT
        (elem ->> 'price')::NUMERIC(12, 2),
        elem ->> 'unit'
    INTO v_retail_price, v_retail_unit
    FROM jsonb_array_elements(COALESCE(p_unit_configs, '[]'::jsonb)) AS elem
    WHERE elem ->> 'sale_type' = 'retail'
    ORDER BY COALESCE((elem ->> 'is_default')::BOOLEAN, false) DESC
    LIMIT 1;

    SELECT
        (elem ->> 'price')::NUMERIC(12, 2),
        elem ->> 'unit',
        NULLIF(elem ->> 'min_qty', '')::NUMERIC(12, 3),
        NULLIF(elem ->> 'max_qty', '')::NUMERIC(12, 3)
    INTO v_wholesale_price, v_wholesale_unit, v_wholesale_min, v_wholesale_max
    FROM jsonb_array_elements(COALESCE(p_unit_configs, '[]'::jsonb)) AS elem
    WHERE elem ->> 'sale_type' = 'wholesale'
    ORDER BY COALESCE((elem ->> 'is_default')::BOOLEAN, false) DESC
    LIMIT 1;

    SELECT COALESCE(array_agg(DISTINCT elem ->> 'unit'), '{}'::TEXT[])
    INTO v_units
    FROM jsonb_array_elements(COALESCE(p_unit_configs, '[]'::jsonb)) AS elem
    WHERE NULLIF(trim(elem ->> 'unit'), '') IS NOT NULL;

    v_sku := COALESCE(
        NULLIF(upper(trim(COALESCE(p_sku, ''))), ''),
        COALESCE(v_catalog.sku_prefix, 'PRD-GEN') || '-' || lpad(((floor(random() * 90) + 10)::INT)::TEXT, 2, '0')
    );

    IF p_product_id IS NULL THEN
        INSERT INTO public.products (
            provider_id, catalog_product_id, sku, name, category, description,
            quality_tier, sales_mode, retail_price, retail_unit,
            wholesale_price, wholesale_unit, wholesale_min_qty, wholesale_max_qty,
            available_units, tags, stock_qty, min_stock_alert, origin, harvest_date,
            image_url, video_url, exif_verified_live, exif_confidence_score, is_active
        )
        VALUES (
            v_uid, p_catalog_product_id, v_sku,
            COALESCE(NULLIF(trim(COALESCE(p_name, '')), ''), v_catalog.name),
            COALESCE(NULLIF(trim(COALESCE(p_category, '')), ''), v_catalog.category),
            COALESCE(p_description, ''),
            p_quality_tier, p_sales_mode, v_retail_price, v_retail_unit,
            v_wholesale_price, v_wholesale_unit, v_wholesale_min, v_wholesale_max,
            v_units, COALESCE(p_tags, '{}'::TEXT[]), p_stock_qty, p_min_stock_alert,
            p_origin, p_harvest_date, p_image_url, p_video_url,
            p_exif_verified_live, p_exif_confidence_score, p_is_active
        )
        RETURNING id INTO v_pid;
    ELSE
        UPDATE public.products
        SET
            catalog_product_id = COALESCE(p_catalog_product_id, catalog_product_id),
            sku = COALESCE(NULLIF(upper(trim(COALESCE(p_sku, ''))), ''), sku),
            name = COALESCE(NULLIF(trim(COALESCE(p_name, '')), ''), name),
            category = COALESCE(NULLIF(trim(COALESCE(p_category, '')), ''), category),
            description = COALESCE(p_description, description),
            quality_tier = COALESCE(p_quality_tier, quality_tier),
            sales_mode = COALESCE(p_sales_mode, sales_mode),
            old_retail_price = CASE WHEN v_retail_price IS DISTINCT FROM retail_price THEN retail_price ELSE old_retail_price END,
            retail_price = COALESCE(v_retail_price, retail_price),
            retail_unit = COALESCE(v_retail_unit, retail_unit),
            old_wholesale_price = CASE WHEN v_wholesale_price IS DISTINCT FROM wholesale_price THEN wholesale_price ELSE old_wholesale_price END,
            wholesale_price = COALESCE(v_wholesale_price, wholesale_price),
            wholesale_unit = COALESCE(v_wholesale_unit, wholesale_unit),
            wholesale_min_qty = COALESCE(v_wholesale_min, wholesale_min_qty),
            wholesale_max_qty = v_wholesale_max,
            available_units = CASE WHEN cardinality(v_units) > 0 THEN v_units ELSE available_units END,
            tags = COALESCE(p_tags, tags),
            stock_qty = COALESCE(p_stock_qty, stock_qty),
            min_stock_alert = COALESCE(p_min_stock_alert, min_stock_alert),
            origin = COALESCE(p_origin, origin),
            harvest_date = COALESCE(p_harvest_date, harvest_date),
            image_url = COALESCE(p_image_url, image_url),
            video_url = COALESCE(p_video_url, video_url),
            exif_verified_live = COALESCE(p_exif_verified_live, exif_verified_live),
            exif_confidence_score = COALESCE(p_exif_confidence_score, exif_confidence_score),
            is_active = COALESCE(p_is_active, is_active),
            updated_at = now()
        WHERE id = p_product_id AND provider_id = v_uid
        RETURNING id INTO v_pid;

        IF v_pid IS NULL THEN
            RAISE EXCEPTION 'Producto no encontrado o sin permiso' USING ERRCODE = '42501';
        END IF;
    END IF;

    IF jsonb_typeof(p_unit_configs) = 'array' AND jsonb_array_length(p_unit_configs) > 0 THEN
        DELETE FROM public.product_unit_configs WHERE product_id = v_pid;
        FOR v_item IN SELECT jsonb_array_elements(p_unit_configs)
        LOOP
            INSERT INTO public.product_unit_configs (
                product_id, sale_type, unit, price, min_qty, max_qty, is_default, sort_order
            )
            VALUES (
                v_pid,
                v_item ->> 'sale_type',
                trim(v_item ->> 'unit'),
                (v_item ->> 'price')::NUMERIC(12, 2),
                NULLIF(v_item ->> 'min_qty', '')::NUMERIC(12, 3),
                NULLIF(v_item ->> 'max_qty', '')::NUMERIC(12, 3),
                COALESCE((v_item ->> 'is_default')::BOOLEAN, false),
                v_idx
            );
            v_idx := v_idx + 1;
        END LOOP;
    END IF;

    RETURN v_pid;
END;
$$;

REVOKE ALL ON FUNCTION public.create_or_update_product_with_units(UUID, UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, NUMERIC, NUMERIC, TEXT, DATE, TEXT[], TEXT, TEXT, BOOLEAN, SMALLINT, BOOLEAN, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_or_update_product_with_units(UUID, UUID, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, NUMERIC, NUMERIC, TEXT, DATE, TEXT[], TEXT, TEXT, BOOLEAN, SMALLINT, BOOLEAN, JSONB) TO authenticated;

-- -----------------------------------------------------------------------------
-- 3. RPCs: Ofertas Relámpago (Anti-Duplicados + Lockout 3 en 60m => 1 hora)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_flash_offer(
    p_product_id UUID,
    p_sales_mode TEXT,
    p_target_unit TEXT,
    p_discount_type TEXT,
    p_discount_value NUMERIC,
    p_discount_percent SMALLINT,
    p_original_price NUMERIC,
    p_offer_retail_price NUMERIC DEFAULT NULL,
    p_offer_wholesale_price NUMERIC DEFAULT NULL,
    p_stock_limit NUMERIC DEFAULT 50,
    p_duration_hours SMALLINT DEFAULT 24,
    p_starts_at TIMESTAMPTZ DEFAULT now()
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_prod_owner UUID;
    v_locked_until TIMESTAMPTZ;
    v_overlap BOOLEAN;
    v_offer_id UUID;
    v_unit TEXT := upper(trim(COALESCE(p_target_unit, 'TODAS')));
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    SELECT provider_id INTO v_prod_owner
    FROM public.products
    WHERE id = p_product_id AND deleted_at IS NULL
    FOR UPDATE;

    IF v_prod_owner IS NULL OR v_prod_owner <> v_uid THEN
        RAISE EXCEPTION 'Producto no encontrado o no pertenece al proveedor' USING ERRCODE = '42501';
    END IF;

    IF v_unit = 'TODAS' AND p_discount_type <> 'percentage' THEN
        RAISE EXCEPTION 'Cuando aplica a TODAS las unidades solo se permite descuento por porcentaje' USING ERRCODE = '22023';
    END IF;

    SELECT locked_until INTO v_locked_until
    FROM public.product_offer_lockouts
    WHERE product_id = p_product_id AND locked_until > now();

    IF v_locked_until IS NOT NULL THEN
        RAISE EXCEPTION 'Producto bloqueado temporalmente para ofertas relámpago hasta %', v_locked_until USING ERRCODE = '42501';
    END IF;

    SELECT EXISTS (
        SELECT 1
        FROM public.flash_offers fo
        WHERE fo.product_id = p_product_id
          AND fo.status = 'active'
          AND fo.ends_at > now()
          AND (
              fo.sales_mode = 'both'
              OR p_sales_mode = 'both'
              OR fo.sales_mode = p_sales_mode
          )
          AND (
              upper(fo.target_unit) = 'TODAS'
              OR v_unit = 'TODAS'
              OR upper(fo.target_unit) = v_unit
          )
    ) INTO v_overlap;

    IF v_overlap THEN
        RAISE EXCEPTION 'Ya existe una oferta relámpago activa para este producto, modalidad y unidad' USING ERRCODE = '23505';
    END IF;

    INSERT INTO public.flash_offers (
        product_id, provider_id, sales_mode, target_unit, discount_type,
        discount_value, discount_percent, original_price, offer_retail_price,
        offer_wholesale_price, stock_limit, duration_hours, starts_at, ends_at, status
    )
    VALUES (
        p_product_id, v_uid, p_sales_mode, v_unit, p_discount_type,
        p_discount_value, p_discount_percent, p_original_price, p_offer_retail_price,
        p_offer_wholesale_price, p_stock_limit, p_duration_hours,
        COALESCE(p_starts_at, now()),
        COALESCE(p_starts_at, now()) + make_interval(hours => p_duration_hours),
        CASE WHEN COALESCE(p_starts_at, now()) > now() THEN 'scheduled' ELSE 'active' END
    )
    RETURNING id INTO v_offer_id;

    RETURN v_offer_id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_flash_offer(UUID, TEXT, TEXT, TEXT, NUMERIC, SMALLINT, NUMERIC, NUMERIC, NUMERIC, NUMERIC, SMALLINT, TIMESTAMPTZ) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_flash_offer(UUID, TEXT, TEXT, TEXT, NUMERIC, SMALLINT, NUMERIC, NUMERIC, NUMERIC, NUMERIC, SMALLINT, TIMESTAMPTZ) TO authenticated;

CREATE OR REPLACE FUNCTION public.cancel_flash_offer(p_offer_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_offer RECORD;
    v_early BOOLEAN;
    v_recent_cancels INT := 0;
    v_locked_until TIMESTAMPTZ := NULL;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_offer
    FROM public.flash_offers
    WHERE id = p_offer_id AND provider_id = v_uid
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Oferta relámpago no encontrada o sin permiso' USING ERRCODE = '42501';
    END IF;

    IF v_offer.status IN ('cancelled', 'expired') THEN
        RETURN jsonb_build_object('cancelled', false, 'reason', 'already_closed');
    END IF;

    v_early := now() < v_offer.ends_at;

    UPDATE public.flash_offers
    SET
        status = 'cancelled',
        cancelled_at = now(),
        ended_early = v_early,
        updated_at = now()
    WHERE id = p_offer_id;

    IF v_early THEN
        SELECT COUNT(*)::INT INTO v_recent_cancels
        FROM public.flash_offers
        WHERE product_id = v_offer.product_id
          AND status = 'cancelled'
          AND ended_early = true
          AND cancelled_at >= now() - INTERVAL '1 hour';

        IF v_recent_cancels >= 3 THEN
            v_locked_until := now() + INTERVAL '1 hour';
            INSERT INTO public.product_offer_lockouts (product_id, provider_id, recent_cancellations_count, locked_until)
            VALUES (v_offer.product_id, v_uid, v_recent_cancels, v_locked_until)
            ON CONFLICT (product_id) DO UPDATE SET
                recent_cancellations_count = EXCLUDED.recent_cancellations_count,
                locked_until = EXCLUDED.locked_until,
                updated_at = now();
        END IF;
    END IF;

    RETURN jsonb_build_object(
        'cancelled', true,
        'ended_early', v_early,
        'recent_cancellations_count', v_recent_cancels,
        'locked_until', v_locked_until
    );
END;
$$;

REVOKE ALL ON FUNCTION public.cancel_flash_offer(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_flash_offer(UUID) TO authenticated;

-- -----------------------------------------------------------------------------
-- 4. RPCs: Cupones (Canje a Billetera + Cambio de Estado)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.claim_coupon_code(p_code TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_clean_code TEXT := upper(trim(COALESCE(p_code, '')));
    v_coupon RECORD;
    v_buyer_deals INT;
    v_last_deal TIMESTAMPTZ;
    v_saved_id UUID;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_coupon
    FROM public.coupons
    WHERE upper(code) = v_clean_code
      AND status = 'active'
      AND start_date <= now()
      AND end_date >= now()
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Cupón no encontrado, inactivo o expirado' USING ERRCODE = '22023';
    END IF;

    IF v_coupon.provider_id = v_uid THEN
        RAISE EXCEPTION 'No puedes canjear tu propio cupón' USING ERRCODE = '42501';
    END IF;

    IF v_coupon.redeemed_count >= v_coupon.total_usage_limit THEN
        RAISE EXCEPTION 'Este cupón ha alcanzado su límite total de usos' USING ERRCODE = '22023';
    END IF;

    -- Validar audiencia si no es allBuyers
    IF v_coupon.audience <> 'allBuyers' THEN
        SELECT COUNT(*)::INT, MAX(realized_at)
        INTO v_buyer_deals, v_last_deal
        FROM public.negotiations
        WHERE buyer_id = v_uid AND provider_id = v_coupon.provider_id
          AND status IN ('realized', 'completed');

        IF v_coupon.audience = 'newBuyers' AND v_buyer_deals <> 1 THEN
            RAISE EXCEPTION 'Cupón reservado para compradores nuevos de este proveedor' USING ERRCODE = '42501';
        ELSIF v_coupon.audience = 'frequentBuyers' AND v_buyer_deals <= 2 THEN
            RAISE EXCEPTION 'Cupón reservado para compradores frecuentes de este proveedor' USING ERRCODE = '42501';
        ELSIF v_coupon.audience = 'inactiveBuyers' AND (v_last_deal IS NULL OR v_last_deal > now() - make_interval(days => v_coupon.inactive_days_threshold)) THEN
            RAISE EXCEPTION 'No cumples el criterio de audiencia de este cupón' USING ERRCODE = '42501';
        ELSIF v_coupon.audience = 'selectedBuyers' AND NOT (v_uid = ANY(v_coupon.selected_buyer_ids)) THEN
            RAISE EXCEPTION 'Cupón reservado para compradores seleccionados' USING ERRCODE = '42501';
        END IF;
    END IF;

    INSERT INTO public.buyer_saved_coupons (buyer_id, coupon_id, source)
    VALUES (v_uid, v_coupon.id, 'manual_code')
    ON CONFLICT (buyer_id, coupon_id) DO NOTHING
    RETURNING id INTO v_saved_id;

    IF v_saved_id IS NULL THEN
        RAISE EXCEPTION 'Ya tienes este cupón guardado en tu billetera' USING ERRCODE = '23505';
    END IF;

    UPDATE public.coupons
    SET saved_count = saved_count + 1, updated_at = now()
    WHERE id = v_coupon.id;

    RETURN jsonb_build_object(
        'saved_id', v_saved_id,
        'coupon_id', v_coupon.id,
        'code', v_coupon.code,
        'title', v_coupon.title,
        'end_date', v_coupon.end_date
    );
END;
$$;

REVOKE ALL ON FUNCTION public.claim_coupon_code(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.claim_coupon_code(TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.toggle_coupon_status(p_coupon_id UUID, p_new_status TEXT)
RETURNS TABLE (id UUID, status TEXT, has_been_activated BOOLEAN)
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    IF p_new_status NOT IN ('active', 'paused', 'expired') THEN
        RAISE EXCEPTION 'Estado de cupón no permitido' USING ERRCODE = '22023';
    END IF;

    RETURN QUERY
    UPDATE public.coupons c
    SET
        status = p_new_status,
        has_been_activated = (c.has_been_activated OR p_new_status = 'active'),
        updated_at = now()
    WHERE c.id = p_coupon_id AND c.provider_id = v_uid
    RETURNING c.id, c.status, c.has_been_activated;
END;
$$;

REVOKE ALL ON FUNCTION public.toggle_coupon_status(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.toggle_coupon_status(UUID, TEXT) TO authenticated;

-- -----------------------------------------------------------------------------
-- 5. RPCs: Chat y Negociaciones (Propuestas, Cancelación, Reapertura, Cierre)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.mark_conversation_read(p_conversation_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_conv RECORD;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    SELECT buyer_id, provider_id INTO v_conv
    FROM public.chat_conversations
    WHERE id = p_conversation_id;

    IF NOT FOUND OR (v_conv.buyer_id <> v_uid AND v_conv.provider_id <> v_uid) THEN
        RAISE EXCEPTION 'Conversación no encontrada o sin permiso' USING ERRCODE = '42501';
    END IF;

    UPDATE public.chat_messages
    SET is_read = true, read_at = now()
    WHERE conversation_id = p_conversation_id
      AND sender_id <> v_uid
      AND is_read = false;

    UPDATE public.chat_conversations
    SET
        unread_buyer = CASE WHEN buyer_id = v_uid THEN 0 ELSE unread_buyer END,
        unread_provider = CASE WHEN provider_id = v_uid THEN 0 ELSE unread_provider END,
        updated_at = now()
    WHERE id = p_conversation_id;
END;
$$;

REVOKE ALL ON FUNCTION public.mark_conversation_read(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_conversation_read(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.send_negotiation_proposal(
    p_conversation_id UUID,
    p_negotiation_id UUID,
    p_product_id UUID,
    p_proposed_price NUMERIC,
    p_original_price NUMERIC,
    p_proposed_quantity NUMERIC,
    p_unit_label TEXT,
    p_note TEXT DEFAULT NULL,
    p_is_provider_product_offer BOOLEAN DEFAULT false,
    p_replace_offer_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_conv RECORD;
    v_sender_role TEXT;
    v_discount_pct NUMERIC(6, 2);
    v_total NUMERIC(12, 2);
    v_offer_id UUID;
    v_msg_id UUID;
    v_prod RECORD;
    v_payload JSONB;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_conv
    FROM public.chat_conversations
    WHERE id = p_conversation_id
    FOR UPDATE;

    IF NOT FOUND OR (v_conv.buyer_id <> v_uid AND v_conv.provider_id <> v_uid) THEN
        RAISE EXCEPTION 'Conversación no encontrada o sin permiso' USING ERRCODE = '42501';
    END IF;

    IF v_conv.negotiation_status <> 'active' THEN
        RAISE EXCEPTION 'El chat no está activo para propuestas' USING ERRCODE = '42501';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.user_chat_blocks b
        WHERE (b.blocker_id = v_conv.buyer_id AND b.blocked_id = v_conv.provider_id)
           OR (b.blocker_id = v_conv.provider_id AND b.blocked_id = v_conv.buyer_id)
    ) THEN
        RAISE EXCEPTION 'Existe un bloqueo activo entre los participantes' USING ERRCODE = '42501';
    END IF;

    v_sender_role := CASE WHEN v_conv.buyer_id = v_uid THEN 'buyer' ELSE 'provider' END;
    v_total := round(p_proposed_price * p_proposed_quantity, 2);
    v_discount_pct := CASE
        WHEN p_original_price > 0 THEN round(((p_original_price - p_proposed_price) / p_original_price) * 100.0, 2)
        ELSE 0.00
    END;

    IF p_replace_offer_id IS NOT NULL THEN
        UPDATE public.negotiation_offers
        SET status = 'cancelled', responded_by = v_uid, responded_at = now()
        WHERE id = p_replace_offer_id AND negotiation_id = p_negotiation_id AND status = 'pending';
    END IF;

    SELECT name, image_url, quality_tier INTO v_prod
    FROM public.products
    WHERE id = p_product_id;

    v_payload := jsonb_build_object(
        'proposedPrice', p_proposed_price,
        'originalPrice', p_original_price,
        'quantity', p_proposed_quantity,
        'unit', p_unit_label,
        'total', v_total,
        'discount', v_discount_pct,
        'message', COALESCE(p_note, ''),
        'status', 'pending',
        'isProviderProductOffer', p_is_provider_product_offer,
        'productId', p_product_id,
        'productName', v_prod.name,
        'productImage', v_prod.image_url,
        'productQuality', v_prod.quality_tier
    );

    INSERT INTO public.negotiation_offers (
        negotiation_id, sender_id, sender_role, product_id, is_provider_product_offer,
        proposed_price, original_price, proposed_quantity, unit_label,
        discount_pct, total_amount, note, status
    )
    VALUES (
        p_negotiation_id, v_uid, v_sender_role, p_product_id, p_is_provider_product_offer,
        p_proposed_price, p_original_price, p_proposed_quantity, p_unit_label,
        v_discount_pct, v_total, p_note, 'pending'
    )
    RETURNING id INTO v_offer_id;

    INSERT INTO public.chat_messages (
        conversation_id, sender_id, sender_role, message_type, body,
        proposal_payload, negotiation_offer_id
    )
    VALUES (
        p_conversation_id, v_uid, v_sender_role, 'proposal',
        COALESCE(NULLIF(trim(COALESCE(p_note, '')), ''), 'Propuesta de negociación'),
        v_payload || jsonb_build_object('offerId', v_offer_id),
        v_offer_id
    )
    RETURNING id INTO v_msg_id;

    UPDATE public.negotiation_offers SET chat_message_id = v_msg_id WHERE id = v_offer_id;

    UPDATE public.negotiations
    SET
        status = 'counter_offer',
        current_offer_price = p_proposed_price,
        quantity = p_proposed_quantity,
        unit_label = p_unit_label,
        subtotal = v_total,
        final_total = GREATEST(0, v_total - discount_amount),
        updated_at = now()
    WHERE id = p_negotiation_id;

    UPDATE public.chat_conversations
    SET has_pending_negotiation = true, updated_at = now()
    WHERE id = p_conversation_id;

    RETURN jsonb_build_object('offer_id', v_offer_id, 'message_id', v_msg_id, 'total', v_total);
END;
$$;

REVOKE ALL ON FUNCTION public.send_negotiation_proposal(UUID, UUID, UUID, NUMERIC, NUMERIC, NUMERIC, TEXT, TEXT, BOOLEAN, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.send_negotiation_proposal(UUID, UUID, UUID, NUMERIC, NUMERIC, NUMERIC, TEXT, TEXT, BOOLEAN, UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.respond_negotiation_proposal(
    p_offer_id UUID,
    p_action TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_offer RECORD;
    v_neg RECORD;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    IF p_action NOT IN ('accepted', 'rejected', 'cancelled') THEN
        RAISE EXCEPTION 'Acción de propuesta no válida' USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_offer FROM public.negotiation_offers WHERE id = p_offer_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Propuesta no encontrada' USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_neg FROM public.negotiations WHERE id = v_offer.negotiation_id FOR UPDATE;
    IF v_neg.buyer_id <> v_uid AND v_neg.provider_id <> v_uid THEN
        RAISE EXCEPTION 'Sin permiso para responder esta propuesta' USING ERRCODE = '42501';
    END IF;

    IF p_action IN ('accepted', 'rejected') AND v_offer.sender_id = v_uid THEN
        RAISE EXCEPTION 'No puedes aceptar o rechazar tu propia propuesta' USING ERRCODE = '42501';
    END IF;

    UPDATE public.negotiation_offers
    SET status = p_action, responded_by = v_uid, responded_at = now()
    WHERE id = p_offer_id;

    IF v_offer.chat_message_id IS NOT NULL THEN
        UPDATE public.chat_messages
        SET proposal_payload = COALESCE(proposal_payload, '{}'::jsonb) || jsonb_build_object('status', p_action)
        WHERE id = v_offer.chat_message_id;
    END IF;

    IF p_action = 'accepted' THEN
        UPDATE public.negotiations
        SET
            status = 'accepted',
            agreed_price = v_offer.proposed_price,
            current_offer_price = v_offer.proposed_price,
            quantity = v_offer.proposed_quantity,
            unit_label = v_offer.unit_label,
            subtotal = v_offer.total_amount,
            final_total = GREATEST(0, v_offer.total_amount - discount_amount),
            accepted_at = now(),
            updated_at = now()
        WHERE id = v_neg.id;
    END IF;

    RETURN jsonb_build_object('offer_id', p_offer_id, 'status', p_action);
END;
$$;

REVOKE ALL ON FUNCTION public.respond_negotiation_proposal(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.respond_negotiation_proposal(UUID, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.cancel_negotiation_in_chat(
    p_conversation_id UUID,
    p_reason TEXT,
    p_comments TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_conv RECORD;
    v_role TEXT;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    IF p_reason IN ('Problemas con el proveedor', 'Otro (especificar)')
       AND (p_comments IS NULL OR char_length(trim(p_comments)) NOT BETWEEN 28 AND 500)
    THEN
        RAISE EXCEPTION 'Este motivo requiere un comentario detallado entre 28 y 500 caracteres' USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_conv FROM public.chat_conversations WHERE id = p_conversation_id FOR UPDATE;
    IF NOT FOUND OR (v_conv.buyer_id <> v_uid AND v_conv.provider_id <> v_uid) THEN
        RAISE EXCEPTION 'Conversación no encontrada o sin permiso' USING ERRCODE = '42501';
    END IF;

    v_role := CASE WHEN v_conv.buyer_id = v_uid THEN 'comprador' ELSE 'proveedor' END;

    IF v_conv.active_negotiation_id IS NOT NULL THEN
        UPDATE public.negotiation_offers
        SET status = 'cancelled', responded_by = v_uid, responded_at = now()
        WHERE negotiation_id = v_conv.active_negotiation_id AND status = 'pending';

        UPDATE public.negotiations
        SET
            status = 'cancelled',
            cancellation_reason = p_reason,
            cancellation_comments = p_comments,
            cancelled_by = v_uid,
            cancelled_by_role = v_role,
            cancelled_at = now(),
            updated_at = now()
        WHERE id = v_conv.active_negotiation_id;
    END IF;

    UPDATE public.chat_conversations
    SET
        negotiation_status = 'cancelled',
        has_pending_negotiation = false,
        cancellation_reason = p_reason,
        cancellation_comments = p_comments,
        cancelled_by_role = v_role,
        cancelled_at = now(),
        updated_at = now()
    WHERE id = p_conversation_id;

    INSERT INTO public.chat_messages (
        conversation_id, sender_id, sender_role, message_type, body, system_payload
    )
    VALUES (
        p_conversation_id, v_uid, 'system', 'system_cancelled',
        'Negociación cancelada: ' || p_reason,
        jsonb_build_object('reason', p_reason, 'comments', p_comments, 'cancelledByRole', v_role)
    );

    RETURN jsonb_build_object('conversation_id', p_conversation_id, 'status', 'cancelled', 'cancelled_by_role', v_role);
END;
$$;

REVOKE ALL ON FUNCTION public.cancel_negotiation_in_chat(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_negotiation_in_chat(UUID, TEXT, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.start_new_negotiation_in_chat(
    p_provider_id UUID,
    p_product_id UUID,
    p_sale_type TEXT DEFAULT 'retail',
    p_quantity NUMERIC DEFAULT 1,
    p_unit_label TEXT DEFAULT 'LB',
    p_initial_price NUMERIC DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_prod RECORD;
    v_conv_id UUID;
    v_was_closed BOOLEAN := false;
    v_neg_id UUID;
    v_price NUMERIC(12, 2);
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    IF v_uid = p_provider_id THEN
        RAISE EXCEPTION 'No puedes iniciar una negociación contigo mismo' USING ERRCODE = '22023';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.user_chat_blocks b
        WHERE (b.blocker_id = v_uid AND b.blocked_id = p_provider_id)
           OR (b.blocker_id = p_provider_id AND b.blocked_id = v_uid)
    ) THEN
        RAISE EXCEPTION 'Existe un bloqueo activo entre los usuarios' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_prod FROM public.products WHERE id = p_product_id AND provider_id = p_provider_id AND deleted_at IS NULL;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Producto no encontrado para este proveedor' USING ERRCODE = '22023';
    END IF;

    v_price := COALESCE(
        p_initial_price,
        CASE WHEN p_sale_type = 'wholesale' THEN COALESCE(v_prod.wholesale_price, v_prod.retail_price) ELSE COALESCE(v_prod.retail_price, v_prod.wholesale_price) END,
        0
    );

    SELECT id, (negotiation_status IN ('cancelled', 'finalized'))
    INTO v_conv_id, v_was_closed
    FROM public.chat_conversations
    WHERE buyer_id = v_uid AND provider_id = p_provider_id
    FOR UPDATE;

    IF v_conv_id IS NULL THEN
        INSERT INTO public.chat_conversations (buyer_id, provider_id, active_product_id, negotiation_status)
        VALUES (v_uid, p_provider_id, p_product_id, 'active')
        RETURNING id INTO v_conv_id;
    END IF;

    INSERT INTO public.negotiations (
        conversation_id, buyer_id, provider_id, product_id, sale_type, quality_tier,
        status, initial_price, current_offer_price, quantity, unit_label, subtotal, final_total
    )
    VALUES (
        v_conv_id, v_uid, p_provider_id, p_product_id, p_sale_type, v_prod.quality_tier,
        'open', v_price, v_price, p_quantity, p_unit_label,
        round(v_price * p_quantity, 2), round(v_price * p_quantity, 2)
    )
    RETURNING id INTO v_neg_id;

    UPDATE public.chat_conversations
    SET
        active_product_id = p_product_id,
        active_negotiation_id = v_neg_id,
        active_product_snapshot = jsonb_build_object(
            'id', v_prod.id, 'name', v_prod.name, 'price', v_price,
            'unit', p_unit_label, 'quantity', p_quantity, 'imageUrl', v_prod.image_url,
            'quality', v_prod.quality_tier, 'saleType', p_sale_type
        ),
        negotiation_status = 'active',
        has_pending_negotiation = true,
        cancellation_reason = NULL,
        cancellation_comments = NULL,
        cancelled_by_role = NULL,
        cancelled_at = NULL,
        reopened_by_trigger = CASE WHEN v_was_closed THEN 'buyer_new_negotiation' ELSE reopened_by_trigger END,
        reopened_at = CASE WHEN v_was_closed THEN now() ELSE reopened_at END,
        deleted_by_buyer_at = NULL,
        deleted_by_provider_at = NULL,
        updated_at = now()
    WHERE id = v_conv_id;

    IF v_was_closed THEN
        INSERT INTO public.chat_messages (conversation_id, sender_id, sender_role, message_type, body, system_payload)
        VALUES (
            v_conv_id, v_uid, 'system', 'system_reopened',
            'Nueva negociación iniciada: ' || v_prod.name,
            jsonb_build_object('reopenBy', 'buyer_new_negotiation', 'productName', v_prod.name)
        );
    END IF;

    RETURN jsonb_build_object('conversation_id', v_conv_id, 'negotiation_id', v_neg_id, 'reopened', v_was_closed);
END;
$$;

REVOKE ALL ON FUNCTION public.start_new_negotiation_in_chat(UUID, UUID, TEXT, NUMERIC, TEXT, NUMERIC) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_new_negotiation_in_chat(UUID, UUID, TEXT, NUMERIC, TEXT, NUMERIC) TO authenticated;

CREATE OR REPLACE FUNCTION public.reopen_cancelled_chat_with_product(
    p_conversation_id UUID,
    p_product_id UUID,
    p_proposed_price NUMERIC,
    p_proposed_quantity NUMERIC,
    p_unit_label TEXT,
    p_note TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_conv RECORD;
    v_prod RECORD;
    v_neg_id UUID;
    v_proposal JSONB;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_conv FROM public.chat_conversations WHERE id = p_conversation_id FOR UPDATE;
    IF NOT FOUND OR v_conv.provider_id <> v_uid THEN
        RAISE EXCEPTION 'Solo el proveedor titular puede reabrir enviando una oferta de producto' USING ERRCODE = '42501';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.user_chat_blocks b
        WHERE (b.blocker_id = v_conv.buyer_id AND b.blocked_id = v_conv.provider_id)
           OR (b.blocker_id = v_conv.provider_id AND b.blocked_id = v_conv.buyer_id)
    ) THEN
        RAISE EXCEPTION 'Existe un bloqueo activo entre los participantes' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_prod FROM public.products WHERE id = p_product_id AND provider_id = v_uid AND deleted_at IS NULL;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Producto no encontrado en tu catálogo' USING ERRCODE = '22023';
    END IF;

    INSERT INTO public.negotiations (
        conversation_id, buyer_id, provider_id, product_id, sale_type, quality_tier,
        status, initial_price, current_offer_price, quantity, unit_label, subtotal, final_total
    )
    VALUES (
        p_conversation_id, v_conv.buyer_id, v_uid, p_product_id, 'retail', v_prod.quality_tier,
        'counter_offer', COALESCE(v_prod.retail_price, p_proposed_price), p_proposed_price,
        p_proposed_quantity, p_unit_label,
        round(p_proposed_price * p_proposed_quantity, 2), round(p_proposed_price * p_proposed_quantity, 2)
    )
    RETURNING id INTO v_neg_id;

    UPDATE public.chat_conversations
    SET
        active_product_id = p_product_id,
        active_negotiation_id = v_neg_id,
        active_product_snapshot = jsonb_build_object(
            'id', v_prod.id, 'name', v_prod.name, 'price', p_proposed_price,
            'unit', p_unit_label, 'quantity', p_proposed_quantity, 'imageUrl', v_prod.image_url,
            'quality', v_prod.quality_tier
        ),
        negotiation_status = 'active',
        has_pending_negotiation = true,
        cancellation_reason = NULL,
        cancellation_comments = NULL,
        cancelled_by_role = NULL,
        cancelled_at = NULL,
        reopened_by_trigger = 'provider_product_offer',
        reopened_at = now(),
        deleted_by_buyer_at = NULL,
        deleted_by_provider_at = NULL,
        updated_at = now()
    WHERE id = p_conversation_id;

    INSERT INTO public.chat_messages (conversation_id, sender_id, sender_role, message_type, body, system_payload)
    VALUES (
        p_conversation_id, v_uid, 'system', 'system_reopened',
        'El proveedor reabrió el chat con una oferta de ' || v_prod.name,
        jsonb_build_object('reopenBy', 'provider_product_offer', 'productName', v_prod.name)
    );

    v_proposal := public.send_negotiation_proposal(
        p_conversation_id, v_neg_id, p_product_id,
        p_proposed_price, COALESCE(v_prod.retail_price, p_proposed_price),
        p_proposed_quantity, p_unit_label, p_note, true, NULL
    );

    RETURN jsonb_build_object('conversation_id', p_conversation_id, 'negotiation_id', v_neg_id, 'proposal', v_proposal);
END;
$$;

REVOKE ALL ON FUNCTION public.reopen_cancelled_chat_with_product(UUID, UUID, NUMERIC, NUMERIC, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reopen_cancelled_chat_with_product(UUID, UUID, NUMERIC, NUMERIC, TEXT, TEXT) TO authenticated;

-- -----------------------------------------------------------------------------
-- 6. RPC: Recalcular Comportamiento de Compra (Mediana + Decaimiento e^-0.035t)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.recalculate_buyer_behavior(p_buyer_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_n INT;
    v_median NUMERIC(12, 3);
    v_vol_class TEXT;
    v_vol_conf SMALLINT;
    v_pref_payment TEXT;
    v_pay_conf SMALLINT;
    v_wholesale_pct SMALLINT;
    v_modality TEXT;
    v_mod_conf SMALLINT;
    v_top_products TEXT[];
    v_top_categories TEXT[];
BEGIN
    SELECT COUNT(*)::INT INTO v_n FROM public.buyer_purchase_events WHERE buyer_id = p_buyer_id;

    IF v_n = 0 THEN
        INSERT INTO public.buyer_behavior_profiles (buyer_id, total_purchases_analyzed, recalculated_at)
        VALUES (p_buyer_id, 0, now())
        ON CONFLICT (buyer_id) DO UPDATE SET total_purchases_analyzed = 0, recalculated_at = now();
        RETURN;
    END IF;

    SELECT COALESCE(percentile_cont(0.5) WITHIN GROUP (ORDER BY quantity_kg), 0)::NUMERIC(12, 3)
    INTO v_median
    FROM public.buyer_purchase_events WHERE buyer_id = p_buyer_id;

    v_vol_class := CASE
        WHEN v_median <= 10 THEN 'Volumen bajo'
        WHEN v_median <= 50 THEN 'Volumen medio'
        WHEN v_median <= 200 THEN 'Volumen alto'
        ELSE 'Volumen mayorista'
    END;
    v_vol_conf := LEAST(96, GREATEST(60, (v_n * 9) + 25));

    SELECT payment_method, LEAST(98, round((COUNT(*)::NUMERIC / v_n) * 100)::SMALLINT)
    INTO v_pref_payment, v_pay_conf
    FROM public.buyer_purchase_events
    WHERE buyer_id = p_buyer_id
    GROUP BY payment_method
    ORDER BY COUNT(*) DESC
    LIMIT 1;

    SELECT round((COUNT(*) FILTER (WHERE is_wholesale)::NUMERIC / v_n) * 100)::SMALLINT
    INTO v_wholesale_pct
    FROM public.buyer_purchase_events WHERE buyer_id = p_buyer_id;

    v_modality := CASE
        WHEN v_wholesale_pct <= 30 THEN 'Principalmente detalle'
        WHEN v_wholesale_pct <= 65 THEN 'Ambos (Mayoreo y Detalle)'
        ELSE 'Principalmente mayorista'
    END;
    v_mod_conf := LEAST(95, GREATEST(65, 50 + (v_n * 6)));

    SELECT COALESCE(array_agg(product_name ORDER BY score DESC), '{}'::TEXT[])
    INTO v_top_products
    FROM (
        SELECT
            product_name,
            SUM(exp(-0.035 * GREATEST(0, EXTRACT(EPOCH FROM (now() - purchase_date)) / 86400.0)) * (quantity_kg / NULLIF(v_median, 0))) AS score
        FROM public.buyer_purchase_events
        WHERE buyer_id = p_buyer_id
        GROUP BY product_name
        ORDER BY score DESC
        LIMIT 4
    ) t;

    SELECT COALESCE(array_agg(category ORDER BY score DESC), '{}'::TEXT[])
    INTO v_top_categories
    FROM (
        SELECT
            category,
            SUM(exp(-0.035 * GREATEST(0, EXTRACT(EPOCH FROM (now() - purchase_date)) / 86400.0)) * (quantity_kg / NULLIF(v_median, 0))) AS score
        FROM public.buyer_purchase_events
        WHERE buyer_id = p_buyer_id
        GROUP BY category
        ORDER BY score DESC
        LIMIT 4
    ) t;

    INSERT INTO public.buyer_behavior_profiles (
        buyer_id, median_volume_kg, volume_classification, volume_confidence_pct,
        volume_display, preferred_payment_method, payment_confidence_pct,
        purchase_modality, wholesale_index_pct, modality_confidence_pct,
        frequent_products, frequent_categories, total_purchases_analyzed, recalculated_at
    )
    VALUES (
        p_buyer_id, v_median, v_vol_class, v_vol_conf,
        round(v_median, 1)::TEXT || ' kg por pedido', v_pref_payment, v_pay_conf,
        v_modality, v_wholesale_pct, v_mod_conf,
        v_top_products, v_top_categories, v_n, now()
    )
    ON CONFLICT (buyer_id) DO UPDATE SET
        median_volume_kg = EXCLUDED.median_volume_kg,
        volume_classification = EXCLUDED.volume_classification,
        volume_confidence_pct = EXCLUDED.volume_confidence_pct,
        volume_display = EXCLUDED.volume_display,
        preferred_payment_method = EXCLUDED.preferred_payment_method,
        payment_confidence_pct = EXCLUDED.payment_confidence_pct,
        purchase_modality = EXCLUDED.purchase_modality,
        wholesale_index_pct = EXCLUDED.wholesale_index_pct,
        modality_confidence_pct = EXCLUDED.modality_confidence_pct,
        frequent_products = EXCLUDED.frequent_products,
        frequent_categories = EXCLUDED.frequent_categories,
        total_purchases_analyzed = EXCLUDED.total_purchases_analyzed,
        recalculated_at = now();
END;
$$;

REVOKE ALL ON FUNCTION public.recalculate_buyer_behavior(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.recalculate_buyer_behavior(UUID) TO service_role;

-- -----------------------------------------------------------------------------
-- 7. RPC Transaccional: Finalizar Negociación por el Comprador (Cierre + Orden + Cupón + PDF Snapshot)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.finalize_negotiation_by_buyer(
    p_negotiation_id UUID,
    p_applied_coupon_id UUID DEFAULT NULL,
    p_payment_method TEXT DEFAULT 'Acordado en El Mercadito',
    p_delivery_method TEXT DEFAULT 'Acordado en chat',
    p_delivery_fee NUMERIC DEFAULT 0,
    p_shipping_address TEXT DEFAULT NULL,
    p_notes TEXT DEFAULT NULL,
    p_pdf_snapshot JSONB DEFAULT NULL,
    p_allow_immediate_review BOOLEAN DEFAULT true
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_neg RECORD;
    v_prod RECORD;
    v_buyer RECORD;
    v_prov RECORD;
    v_coupon RECORD;
    v_subtotal NUMERIC(12, 2);
    v_discount NUMERIC(12, 2) := 0;
    v_final_total NUMERIC(12, 2);
    v_seq BIGINT;
    v_token TEXT;
    v_neg_number TEXT;
    v_order_code TEXT;
    v_order_id UUID;
    v_review_unlock TIMESTAMPTZ;
    v_suggested UUID[];
    v_buyer_deals INT;
    v_discount_label TEXT := '';
    v_buyer_coupon_uses INT := 0;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_neg FROM public.negotiations WHERE id = p_negotiation_id FOR UPDATE;
    IF NOT FOUND OR v_neg.buyer_id <> v_uid THEN
        RAISE EXCEPTION 'Solo el comprador titular puede finalizar esta negociación' USING ERRCODE = '42501';
    END IF;

    IF v_neg.status IN ('realized', 'completed', 'cancelled') THEN
        RAISE EXCEPTION 'Esta negociación ya fue cerrada o cancelada' USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_prod FROM public.products WHERE id = v_neg.product_id;
    SELECT u.full_name, u.state_province, u.street_address INTO v_buyer FROM public.users u WHERE u.id = v_neg.buyer_id;
    SELECT pp.commercial_name, u.state_province, u.street_address, u.phone INTO v_prov
    FROM public.provider_profiles pp JOIN public.users u ON u.id = pp.user_id WHERE pp.user_id = v_neg.provider_id;

    -- Aceptar oferta pendiente si existiera
    UPDATE public.negotiation_offers
    SET status = 'accepted', responded_by = v_uid, responded_at = now()
    WHERE negotiation_id = p_negotiation_id AND status = 'pending';

    v_subtotal := round(COALESCE(v_neg.agreed_price, v_neg.current_offer_price) * v_neg.quantity, 2);

    -- Validar y redimir cupón atómicamente si aplica
    IF p_applied_coupon_id IS NOT NULL THEN
        SELECT * INTO v_coupon
        FROM public.coupons
        WHERE id = p_applied_coupon_id
          AND provider_id = v_neg.provider_id
          AND status = 'active'
          AND start_date <= now()
          AND end_date >= now()
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'El cupón seleccionado ya no está vigente' USING ERRCODE = '22023';
        END IF;

        IF v_coupon.redeemed_count >= v_coupon.total_usage_limit THEN
            RAISE EXCEPTION 'El cupón alcanzó su límite total de redenciones' USING ERRCODE = '22023';
        END IF;

        SELECT COUNT(*)::INT INTO v_buyer_coupon_uses
        FROM public.coupon_redemptions
        WHERE coupon_id = v_coupon.id AND buyer_id = v_uid AND is_expired = false;

        IF v_buyer_coupon_uses >= v_coupon.usage_per_buyer THEN
            RAISE EXCEPTION 'Has alcanzado el límite de uso de este cupón' USING ERRCODE = '22023';
        END IF;

        IF v_subtotal < v_coupon.min_purchase THEN
            RAISE EXCEPTION 'El subtotal no alcanza el mínimo de compra del cupón (RD$%)', v_coupon.min_purchase USING ERRCODE = '22023';
        END IF;

        IF v_coupon.benefit_type = 'percentage' THEN
            v_discount := round(v_subtotal * (v_coupon.benefit_value / 100.0), 2);
            v_discount_label := round(v_coupon.benefit_value, 0)::TEXT || '% OFF';
        ELSIF v_coupon.benefit_type = 'fixedAmount' THEN
            v_discount := LEAST(v_subtotal, v_coupon.benefit_value);
            v_discount_label := 'RD$' || round(v_coupon.benefit_value, 2)::TEXT || ' OFF';
        ELSIF v_coupon.benefit_type = 'freeShipping' THEN
            v_discount := COALESCE(p_delivery_fee, 0);
            v_discount_label := 'Envío Gratis';
        ELSIF v_coupon.benefit_type = 'twoForOne' THEN
            v_discount_label := 'Promoción 2x1';
        ELSIF v_coupon.benefit_type = 'giftProduct' THEN
            v_discount_label := 'Regalo: ' || COALESCE(v_coupon.custom_gift_name, 'Producto');
        ELSE
            v_discount_label := COALESCE(v_coupon.special_price_label, 'Precio Especial');
        END IF;
    END IF;

    v_final_total := GREATEST(0, v_subtotal - v_discount + COALESCE(p_delivery_fee, 0));

    -- Generar código único #NEG-<TOKEN>-<5_DIGITS> y código de orden
    v_seq := nextval('private.negotiation_code_seq');
    v_token := upper(left(regexp_replace(COALESCE(v_prod.name, 'PROD'), '[^A-Za-z0-9]', '', 'g'), 6));
    IF v_token = '' THEN v_token := 'PROD'; END IF;
    v_neg_number := '#NEG-' || v_token || '-' || lpad(v_seq::TEXT, 5, '0');
    v_order_code := 'ORD-' || to_char(now(), 'YYYY') || '-' || lpad(nextval('private.order_code_seq')::TEXT, 6, '0');
    v_review_unlock := CASE WHEN p_allow_immediate_review THEN now() ELSE now() + INTERVAL '3 days' END;

    -- Hasta 3 sugerencias de productos activos distintos
    SELECT COALESCE(array_agg(p.id), '{}'::UUID[])
    INTO v_suggested
    FROM (
        SELECT id FROM public.products
        WHERE is_active = true AND deleted_at IS NULL
          AND id IS DISTINCT FROM v_neg.product_id
        ORDER BY (provider_id = v_neg.provider_id) DESC, rating_avg DESC, negotiations_count DESC
        LIMIT 3
    ) p;

    UPDATE public.negotiations
    SET
        negotiation_number = v_neg_number,
        applied_coupon_id = p_applied_coupon_id,
        coupon_code_snapshot = v_coupon.code,
        coupon_description_snapshot = v_discount_label,
        status = 'realized',
        agreed_price = COALESCE(agreed_price, current_offer_price),
        subtotal = v_subtotal,
        discount_amount = v_discount,
        final_total = v_final_total,
        payment_method = p_payment_method,
        delivery_method = p_delivery_method,
        suggested_product_ids = v_suggested,
        review_unlocked_at = v_review_unlock,
        pdf_snapshot = p_pdf_snapshot,
        realized_at = now(),
        updated_at = now()
    WHERE id = p_negotiation_id;

    INSERT INTO public.orders (
        order_code, invoice_number, buyer_id, provider_id, negotiation_id, coupon_id,
        subtotal, discount_total, delivery_fee, total_amount, payment_method, delivery_method,
        shipping_address, buyer_province, provider_province, provider_address, provider_phone,
        notes, status, negotiation_stage, has_buyer_review, review_unlocked_at, pdf_snapshot, completed_at
    )
    VALUES (
        v_order_code, v_neg_number, v_neg.buyer_id, v_neg.provider_id, v_neg.id, p_applied_coupon_id,
        v_subtotal, v_discount, COALESCE(p_delivery_fee, 0), v_final_total, p_payment_method, p_delivery_method,
        COALESCE(p_shipping_address, v_buyer.street_address), v_buyer.state_province,
        v_prov.state_province, v_prov.street_address, v_prov.phone,
        p_notes, 'confirmed', 'realizada', false, v_review_unlock, p_pdf_snapshot, now()
    )
    RETURNING id INTO v_order_id;

    -- Insertar ítems del pedido desde negotiation_items o desde la cabecera de la negociación
    IF EXISTS (SELECT 1 FROM public.negotiation_items WHERE negotiation_id = p_negotiation_id) THEN
        INSERT INTO public.order_items (
            order_id, product_id, sku, product_name, quality_tier, unit_label,
            is_wholesale, quantity, unit_price, original_unit_price, line_total, image_url_snapshot
        )
        SELECT
            v_order_id, ni.product_id, ni.sku, ni.product_name, ni.quality_tier, ni.unit_label,
            (v_neg.sale_type = 'wholesale'), ni.quantity, ni.unit_price, ni.original_unit_price,
            ni.line_subtotal, ni.image_url
        FROM public.negotiation_items ni
        WHERE ni.negotiation_id = p_negotiation_id;
    ELSE
        INSERT INTO public.order_items (
            order_id, product_id, sku, product_name, quality_tier, unit_label,
            is_wholesale, quantity, unit_price, original_unit_price, line_total, image_url_snapshot
        )
        VALUES (
            v_order_id, v_neg.product_id, v_prod.sku, COALESCE(v_prod.name, 'Producto'),
            COALESCE(v_neg.quality_tier, v_prod.quality_tier), v_neg.unit_label,
            (v_neg.sale_type = 'wholesale'), v_neg.quantity,
            COALESCE(v_neg.agreed_price, v_neg.current_offer_price), v_neg.initial_price,
            v_subtotal, v_prod.image_url
        );
    END IF;

    -- Registrar redención de cupón e incrementar métricas
    IF p_applied_coupon_id IS NOT NULL THEN
        INSERT INTO public.coupon_redemptions (
            coupon_id, buyer_id, order_id, negotiation_id,
            coupon_code_snapshot, coupon_title_snapshot, category_snapshot,
            discount_label_snapshot, provider_name_snapshot,
            discount_amount, order_amount, product_details
        )
        VALUES (
            v_coupon.id, v_uid, v_order_id, v_neg.id,
            v_coupon.code, v_coupon.title, v_coupon.category,
            v_discount_label, COALESCE(v_prov.commercial_name, ''),
            v_discount, v_final_total,
            jsonb_build_array(jsonb_build_object(
                'sku', v_prod.sku, 'name', v_prod.name, 'isWholesale', (v_neg.sale_type = 'wholesale')
            ))
        );

        UPDATE public.coupons
        SET
            redeemed_count = redeemed_count + 1,
            sales_generated = sales_generated + v_final_total,
            discount_given = discount_given + v_discount,
            status = CASE WHEN redeemed_count + 1 >= total_usage_limit THEN 'depleted' ELSE status END,
            updated_at = now()
        WHERE id = v_coupon.id;

        UPDATE public.buyer_saved_coupons
        SET
            times_used = times_used + 1,
            is_redeemed = (times_used + 1 >= v_coupon.usage_per_buyer),
            last_used_at = now()
        WHERE buyer_id = v_uid AND coupon_id = v_coupon.id;
    END IF;

    -- Actualizar contadores de producto, proveedor y comprador
    IF v_neg.product_id IS NOT NULL THEN
        UPDATE public.products SET negotiations_count = negotiations_count + 1, updated_at = now() WHERE id = v_neg.product_id;
    END IF;

    UPDATE public.provider_profiles SET traded_count = traded_count + 1, updated_at = now() WHERE user_id = v_neg.provider_id;

    UPDATE public.buyer_profiles
    SET
        negotiations_count = negotiations_count + 1,
        loyalty_level = CASE
            WHEN negotiations_count + 1 >= 25 THEN 'Nivel 4'
            WHEN negotiations_count + 1 >= 12 THEN 'Nivel 3'
            WHEN negotiations_count + 1 >= 5 THEN 'Nivel 2'
            ELSE 'Nivel 1'
        END,
        updated_at = now()
    WHERE user_id = v_neg.buyer_id;

    -- Actualizar chat y emitir tarjeta de sistema
    IF v_neg.conversation_id IS NOT NULL THEN
        UPDATE public.chat_conversations
        SET negotiation_status = 'finalized', has_pending_negotiation = false, updated_at = now()
        WHERE id = v_neg.conversation_id;

        INSERT INTO public.chat_messages (conversation_id, sender_id, sender_role, message_type, body, system_payload)
        VALUES (
            v_neg.conversation_id, v_uid, 'system', 'system_finalized',
            'Negociación finalizada: ' || v_neg_number,
            jsonb_build_object(
                'negotiationNumber', v_neg_number,
                'orderId', v_order_id,
                'orderCode', v_order_code,
                'finalTotal', v_final_total,
                'suggestedProductIds', v_suggested
            )
        );
    END IF;

    -- Registrar evento de compra y recalcular perfil de comportamiento del comprador
    INSERT INTO public.buyer_purchase_events (
        order_id, buyer_id, product_name, category, quantity_kg, is_wholesale, payment_method, amount
    )
    VALUES (
        v_order_id, v_neg.buyer_id, COALESCE(v_prod.name, 'Producto'),
        COALESCE(v_prod.category, 'General'), v_neg.quantity,
        (v_neg.sale_type = 'wholesale'), p_payment_method, v_final_total
    );

    PERFORM public.recalculate_buyer_behavior(v_neg.buyer_id);

    RETURN jsonb_build_object(
        'negotiation_id', v_neg.id,
        'negotiation_number', v_neg_number,
        'order_id', v_order_id,
        'order_code', v_order_code,
        'subtotal', v_subtotal,
        'discount_amount', v_discount,
        'final_total', v_final_total,
        'suggested_product_ids', v_suggested,
        'review_unlocked_at', v_review_unlock
    );
END;
$$;

REVOKE ALL ON FUNCTION public.finalize_negotiation_by_buyer(UUID, UUID, TEXT, TEXT, NUMERIC, TEXT, TEXT, JSONB, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_negotiation_by_buyer(UUID, UUID, TEXT, TEXT, NUMERIC, TEXT, TEXT, JSONB, BOOLEAN) TO authenticated;

-- -----------------------------------------------------------------------------
-- 8. RPCs: Reseñas (Promoción Realizada -> Completada, Respuesta, Reseña Directa)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.submit_buyer_review_and_complete_negotiation(
    p_order_id UUID,
    p_rating SMALLINT,
    p_comment TEXT,
    p_tags TEXT[] DEFAULT '{}'::TEXT[],
    p_photo_urls TEXT[] DEFAULT '{}'::TEXT[]
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_order RECORD;
    v_product_id UUID;
    v_review_id UUID;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_order FROM public.orders WHERE id = p_order_id AND buyer_id = v_uid FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Orden no encontrada o sin permiso para reseñar' USING ERRCODE = '42501';
    END IF;

    IF now() < v_order.review_unlocked_at THEN
        RAISE EXCEPTION 'La reseña todavía no está desbloqueada' USING ERRCODE = '42501';
    END IF;

    SELECT product_id INTO v_product_id FROM public.order_items WHERE order_id = p_order_id AND product_id IS NOT NULL LIMIT 1;

    INSERT INTO public.product_negotiation_reviews (
        order_id, negotiation_id, product_id, buyer_id, provider_id,
        rating, comment, tags, user_photo_url, photo_urls
    )
    VALUES (
        p_order_id, v_order.negotiation_id, v_product_id, v_uid, v_order.provider_id,
        p_rating, trim(p_comment), COALESCE(p_tags, '{}'::TEXT[]),
        CASE WHEN cardinality(COALESCE(p_photo_urls, '{}'::TEXT[])) > 0 THEN p_photo_urls[1] ELSE NULL END,
        COALESCE(p_photo_urls, '{}'::TEXT[])
    )
    RETURNING id INTO v_review_id;

    UPDATE public.orders
    SET
        has_buyer_review = true,
        negotiation_stage = 'completada',
        status = 'completed',
        updated_at = now()
    WHERE id = p_order_id;

    IF v_order.negotiation_id IS NOT NULL THEN
        UPDATE public.negotiations
        SET
            status = 'completed',
            has_buyer_review = true,
            buyer_review_submitted_at = now(),
            completed_at = now(),
            updated_at = now()
        WHERE id = v_order.negotiation_id;
    END IF;

    RETURN v_review_id;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_buyer_review_and_complete_negotiation(UUID, SMALLINT, TEXT, TEXT[], TEXT[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_buyer_review_and_complete_negotiation(UUID, SMALLINT, TEXT, TEXT[], TEXT[]) TO authenticated;

CREATE OR REPLACE FUNCTION public.reply_to_product_review(p_review_id UUID, p_reply TEXT)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_neg_id UUID;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    UPDATE public.product_negotiation_reviews
    SET producer_reply = trim(p_reply), replied_at = now(), updated_at = now()
    WHERE id = p_review_id AND provider_id = v_uid
    RETURNING negotiation_id INTO v_neg_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Reseña no encontrada o sin permiso' USING ERRCODE = '42501';
    END IF;

    IF v_neg_id IS NOT NULL THEN
        UPDATE public.negotiations
        SET is_provider_reply_completed = true, updated_at = now()
        WHERE id = v_neg_id;
    END IF;

    RETURN p_review_id;
END;
$$;

REVOKE ALL ON FUNCTION public.reply_to_product_review(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reply_to_product_review(UUID, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.submit_direct_profile_review(
    p_target_user_id UUID,
    p_scores JSONB,
    p_comment TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_author_role TEXT;
    v_target_role TEXT;
    v_has_history BOOLEAN;
    v_avg NUMERIC(3, 2);
    v_review_id UUID;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    IF v_uid = p_target_user_id THEN
        RAISE EXCEPTION 'No puedes calificarte a ti mismo' USING ERRCODE = '22023';
    END IF;

    SELECT role INTO v_author_role FROM public.users WHERE id = v_uid;
    SELECT role INTO v_target_role FROM public.users WHERE id = p_target_user_id;

    IF v_author_role IS NULL OR v_target_role IS NULL OR v_author_role = v_target_role THEN
        RAISE EXCEPTION 'Solo se permiten calificaciones entre comprador y proveedor' USING ERRCODE = '22023';
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.negotiations n
        WHERE (n.buyer_id = v_uid AND n.provider_id = p_target_user_id)
           OR (n.provider_id = v_uid AND n.buyer_id = p_target_user_id)
    ) INTO v_has_history;

    IF NOT v_has_history THEN
        RAISE EXCEPTION 'Debes tener al menos una negociación previa para calificar este perfil' USING ERRCODE = '42501';
    END IF;

    SELECT round(AVG(val::NUMERIC), 2)
    INTO v_avg
    FROM jsonb_each_text(p_scores) AS kv(k, val);

    IF v_avg IS NULL THEN
        RAISE EXCEPTION 'Debes proporcionar puntuaciones válidas' USING ERRCODE = '22023';
    END IF;

    INSERT INTO public.direct_profile_reviews (
        author_id, author_role, target_user_id, target_role, scores, average_score, comment
    )
    VALUES (
        v_uid, v_author_role, p_target_user_id, v_target_role, p_scores, v_avg, trim(p_comment)
    )
    ON CONFLICT (author_id, target_user_id) DO UPDATE SET
        scores = EXCLUDED.scores,
        average_score = EXCLUDED.average_score,
        comment = EXCLUDED.comment,
        updated_at = now()
    RETURNING id INTO v_review_id;

    RETURN v_review_id;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_direct_profile_review(UUID, JSONB, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_direct_profile_review(UUID, JSONB, TEXT) TO authenticated;

-- -----------------------------------------------------------------------------
-- 9. RPCs: SLA de Atención, Gamificación y Dashboard del Proveedor
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.calculate_provider_response_metrics(p_provider_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_avg_min INT;
    v_speed SMALLINT;
    v_rate SMALLINT;
    v_composite SMALLINT;
BEGIN
    WITH recent AS (
        SELECT effective_response_minutes, speed_points, was_answered
        FROM public.provider_attention_logs
        WHERE provider_id = p_provider_id
        ORDER BY buyer_message_at DESC
        LIMIT 100
    )
    SELECT
        COALESCE(round(AVG(effective_response_minutes))::INT, 0),
        COALESCE(round(AVG(speed_points))::SMALLINT, 100),
        CASE WHEN COUNT(*) > 0 THEN round((COUNT(*) FILTER (WHERE was_answered)::NUMERIC / COUNT(*)) * 100)::SMALLINT ELSE 100 END
    INTO v_avg_min, v_speed, v_rate
    FROM recent;

    v_composite := round((v_speed * 0.7) + (v_rate * 0.3))::SMALLINT;

    UPDATE public.provider_profiles
    SET
        avg_response_minutes = v_avg_min,
        speed_score_pct = v_speed,
        response_rate_pct = v_rate,
        composite_attention_index = v_composite,
        updated_at = now()
    WHERE user_id = p_provider_id;

    RETURN jsonb_build_object(
        'avg_response_minutes', v_avg_min,
        'speed_score_pct', v_speed,
        'response_rate_pct', v_rate,
        'composite_attention_index', v_composite
    );
END;
$$;

REVOKE ALL ON FUNCTION public.calculate_provider_response_metrics(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.calculate_provider_response_metrics(UUID) TO service_role;

CREATE OR REPLACE FUNCTION public.claim_task_reward(p_task_progress_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_prog RECORD;
    v_points INT;
    v_stats RECORD;
    v_new_points INT;
    v_new_level SMALLINT;
    v_new_streak INT;
    v_title TEXT;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    SELECT utp.*, gt.points
    INTO v_prog
    FROM public.user_task_progress utp
    JOIN public.gamification_tasks gt ON gt.id = utp.task_id
    WHERE utp.id = p_task_progress_id AND utp.user_id = v_uid
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Progreso de misión no encontrado' USING ERRCODE = '22023';
    END IF;

    IF v_prog.status <> 'reclamable' THEN
        RAISE EXCEPTION 'Esta misión no está lista para reclamar' USING ERRCODE = '22023';
    END IF;

    UPDATE public.user_task_progress
    SET status = 'completado', claimed_at = now(), completed_at = COALESCE(completed_at, now()), has_notification = false, updated_at = now()
    WHERE id = p_task_progress_id;

    INSERT INTO public.user_gamification_stats (user_id) VALUES (v_uid) ON CONFLICT (user_id) DO NOTHING;

    SELECT * INTO v_stats FROM public.user_gamification_stats WHERE user_id = v_uid FOR UPDATE;

    v_new_points := v_stats.total_points + v_prog.points;
    v_new_level := LEAST(5, GREATEST(1, (v_new_points / 1000) + 1))::SMALLINT;
    v_title := CASE v_new_level
        WHEN 1 THEN 'Nuevo'
        WHEN 2 THEN 'Productor Activo'
        WHEN 3 THEN 'Productor Confiable'
        WHEN 4 THEN 'Productor Oro'
        ELSE 'Productor Maestro'
    END;

    v_new_streak := CASE
        WHEN v_stats.last_activity_date = CURRENT_DATE THEN GREATEST(1, v_stats.streak_days)
        WHEN v_stats.last_activity_date = CURRENT_DATE - 1 THEN v_stats.streak_days + 1
        ELSE 1
    END;

    UPDATE public.user_gamification_stats
    SET
        total_points = v_new_points,
        current_level = v_new_level,
        level_title = v_title,
        streak_days = v_new_streak,
        best_streak_days = GREATEST(best_streak_days, v_new_streak),
        last_activity_date = CURRENT_DATE,
        updated_at = now()
    WHERE user_id = v_uid;

    RETURN jsonb_build_object(
        'points_awarded', v_prog.points,
        'total_points', v_new_points,
        'current_level', v_new_level,
        'level_title', v_title,
        'streak_days', v_new_streak
    );
END;
$$;

REVOKE ALL ON FUNCTION public.claim_task_reward(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.claim_task_reward(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_provider_dashboard(
    p_period TEXT DEFAULT '30d',
    p_start_date DATE DEFAULT NULL,
    p_end_date DATE DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_start TIMESTAMPTZ;
    v_end TIMESTAMPTZ;
    v_span INTERVAL;
    v_prev_start TIMESTAMPTZ;
    v_sales NUMERIC(12, 2);
    v_prev_sales NUMERIC(12, 2);
    v_realized INT;
    v_completed INT;
    v_total_negs INT;
    v_clients INT;
    v_rating NUMERIC(3, 2);
    v_active_coupons INT;
    v_recent JSONB;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    v_end := COALESCE((p_end_date + 1)::TIMESTAMPTZ, now());
    v_start := COALESCE(
        p_start_date::TIMESTAMPTZ,
        CASE p_period
            WHEN '7d' THEN v_end - INTERVAL '7 days'
            WHEN '90d' THEN v_end - INTERVAL '90 days'
            ELSE v_end - INTERVAL '30 days'
        END
    );
    v_span := v_end - v_start;
    v_prev_start := v_start - v_span;

    SELECT COALESCE(SUM(final_total) FILTER (WHERE status IN ('realized', 'completed')), 0),
           COUNT(*) FILTER (WHERE status = 'realized')::INT,
           COUNT(*) FILTER (WHERE status = 'completed')::INT,
           COUNT(*)::INT,
           COUNT(DISTINCT buyer_id) FILTER (WHERE status IN ('realized', 'completed'))::INT
    INTO v_sales, v_realized, v_completed, v_total_negs, v_clients
    FROM public.negotiations
    WHERE provider_id = v_uid
      AND created_at >= v_start AND created_at < v_end;

    SELECT COALESCE(SUM(final_total), 0)
    INTO v_prev_sales
    FROM public.negotiations
    WHERE provider_id = v_uid
      AND status IN ('realized', 'completed')
      AND created_at >= v_prev_start AND created_at < v_start;

    SELECT COALESCE(rating_avg, 0.00) INTO v_rating FROM public.provider_profiles WHERE user_id = v_uid;

    SELECT COUNT(*)::INT INTO v_active_coupons
    FROM public.coupons
    WHERE provider_id = v_uid AND status = 'active' AND end_date >= now();

    SELECT COALESCE(jsonb_agg(row_to_json(r)), '[]'::jsonb)
    INTO v_recent
    FROM (
        SELECT
            n.id,
            n.negotiation_number,
            COALESCE(p.name, 'Producto') AS product_name,
            p.image_url,
            COALESCE(u.full_name, 'Comprador') AS buyer_name,
            n.final_total AS amount,
            n.status,
            n.created_at
        FROM public.negotiations n
        LEFT JOIN public.products p ON p.id = n.product_id
        LEFT JOIN public.users u ON u.id = n.buyer_id
        WHERE n.provider_id = v_uid
        ORDER BY n.created_at DESC
        LIMIT 5
    ) r;

    RETURN jsonb_build_object(
        'period', p_period,
        'total_sales_rd', v_sales,
        'prev_sales_rd', v_prev_sales,
        'realized_count', v_realized,
        'completed_count', v_completed,
        'negotiations_total', v_realized + v_completed,
        'closing_rate_pct', CASE WHEN v_total_negs > 0 THEN round(((v_realized + v_completed)::NUMERIC / v_total_negs) * 100, 1) ELSE 0 END,
        'unique_clients_count', v_clients,
        'rating_avg', v_rating,
        'active_coupons_count', v_active_coupons,
        'recent_negotiations', v_recent
    );
END;
$$;

REVOKE ALL ON FUNCTION public.get_provider_dashboard(TEXT, DATE, DATE) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_provider_dashboard(TEXT, DATE, DATE) TO authenticated;

-- -----------------------------------------------------------------------------
-- 10. RPCs: Perfiles Públicos y Mapa de Proveedores (Evaluando Privacidad en Servidor)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_public_provider_profile(p_provider_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_is_self BOOLEAN;
    v_u RECORD;
    v_pp RECORD;
    v_priv JSONB;
    v_show_loc BOOLEAN;
    v_show_contact BOOLEAN;
    v_show_hours BOOLEAN;
    v_show_online BOOLEAN;
    v_show_last_seen BOOLEAN;
    v_schedules JSONB;
    v_policies JSONB;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    v_is_self := (v_uid = p_provider_id);

    SELECT id, public_code, full_name, phone, country, state_province, profile_picture_url, is_online, last_seen_at
    INTO v_u FROM public.users WHERE id = p_provider_id;
    IF NOT FOUND THEN RETURN NULL; END IF;

    SELECT * INTO v_pp FROM public.provider_profiles WHERE user_id = p_provider_id;
    IF NOT FOUND THEN RETURN NULL; END IF;

    SELECT provider_settings INTO v_priv FROM public.user_privacy_settings WHERE user_id = p_provider_id;
    v_priv := COALESCE(v_priv, '{}'::jsonb);

    v_show_loc := v_is_self OR COALESCE((v_priv ->> 'show_location')::BOOLEAN, true);
    v_show_contact := v_is_self OR COALESCE((v_priv ->> 'show_contact_info')::BOOLEAN, true);
    v_show_hours := v_is_self OR COALESCE((v_priv ->> 'show_business_hours')::BOOLEAN, true);
    v_show_online := v_is_self OR COALESCE((v_priv ->> 'show_online_status')::BOOLEAN, true);
    v_show_last_seen := v_is_self OR COALESCE((v_priv ->> 'show_last_seen')::BOOLEAN, true);

    IF v_show_hours THEN
        SELECT COALESCE(jsonb_agg(jsonb_build_object(
            'day_of_week', day_of_week, 'day_name', day_name, 'is_active', is_active,
            'open_time', open_time, 'close_time', close_time
        ) ORDER BY day_of_week), '[]'::jsonb)
        INTO v_schedules
        FROM public.provider_schedules WHERE provider_id = p_provider_id;
    ELSE
        v_schedules := '[]'::jsonb;
    END IF;

    SELECT COALESCE(jsonb_agg(policy_text ORDER BY sort_order), '[]'::jsonb)
    INTO v_policies
    FROM public.provider_policies WHERE provider_id = p_provider_id AND is_active = true;

    RETURN jsonb_build_object(
        'user_id', v_pp.user_id,
        'public_code', v_u.public_code,
        'commercial_name', COALESCE(v_pp.commercial_name, v_u.full_name),
        'specialty', v_pp.specialty,
        'sales_type', v_pp.sales_type,
        'business_description', v_pp.business_description,
        'profile_picture_url', v_u.profile_picture_url,
        'banner_picture_url', v_pp.banner_picture_url,
        'phone', CASE WHEN v_show_contact THEN v_u.phone ELSE NULL END,
        'country', CASE WHEN v_show_loc THEN v_u.country ELSE NULL END,
        'state_province', CASE WHEN v_show_loc THEN v_u.state_province ELSE NULL END,
        'sector', CASE WHEN v_show_loc THEN v_pp.sector ELSE 'Ubicación privada' END,
        'latitude', CASE WHEN v_show_loc THEN v_pp.latitude ELSE NULL END,
        'longitude', CASE WHEN v_show_loc THEN v_pp.longitude ELSE NULL END,
        'rating_avg', v_pp.rating_avg,
        'reviews_count', v_pp.reviews_count,
        'traded_count', v_pp.traded_count,
        'level', v_pp.level,
        'is_verified', v_pp.is_verified,
        'avg_response_minutes', v_pp.avg_response_minutes,
        'speed_score_pct', v_pp.speed_score_pct,
        'response_rate_pct', v_pp.response_rate_pct,
        'composite_attention_index', v_pp.composite_attention_index,
        'compliance_pct', v_pp.compliance_pct,
        'recommendation_pct', v_pp.recommendation_pct,
        'is_online', CASE WHEN v_show_online THEN v_u.is_online ELSE NULL END,
        'last_seen_at', CASE WHEN v_show_last_seen THEN v_u.last_seen_at ELSE NULL END,
        'show_business_hours', v_show_hours,
        'schedules', v_schedules,
        'policies', v_policies
    );
END;
$$;

REVOKE ALL ON FUNCTION public.get_public_provider_profile(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_public_provider_profile(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_public_buyer_profile(p_buyer_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_is_self BOOLEAN;
    v_u RECORD;
    v_bp RECORD;
    v_priv JSONB;
    v_behavior JSONB := NULL;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    v_is_self := (v_uid = p_buyer_id);

    SELECT id, public_code, full_name, country, state_province, profile_picture_url
    INTO v_u FROM public.users WHERE id = p_buyer_id;
    IF NOT FOUND THEN RETURN NULL; END IF;

    SELECT * INTO v_bp FROM public.buyer_profiles WHERE user_id = p_buyer_id;
    IF NOT FOUND THEN RETURN NULL; END IF;

    SELECT buyer_settings INTO v_priv FROM public.user_privacy_settings WHERE user_id = p_buyer_id;
    v_priv := COALESCE(v_priv, '{}'::jsonb);

    IF NOT v_is_self AND COALESCE((v_priv ->> 'show_public_profile')::BOOLEAN, true) = false THEN
        RETURN jsonb_build_object(
            'user_id', p_buyer_id,
            'public_code', v_u.public_code,
            'is_private', true
        );
    END IF;

    IF v_is_self OR COALESCE((v_priv ->> 'show_shopping_preferences')::BOOLEAN, true) THEN
        SELECT to_jsonb(bbp) INTO v_behavior FROM public.buyer_behavior_profiles bbp WHERE bbp.buyer_id = p_buyer_id;
    END IF;

    RETURN jsonb_build_object(
        'user_id', p_buyer_id,
        'public_code', v_u.public_code,
        'is_private', false,
        'full_name', CASE WHEN v_is_self OR COALESCE((v_priv ->> 'show_name')::BOOLEAN, true) THEN v_u.full_name ELSE 'Comprador ' || COALESCE(v_u.public_code, '') END,
        'profile_picture_url', CASE WHEN v_is_self OR COALESCE((v_priv ->> 'show_profile_picture')::BOOLEAN, true) THEN v_u.profile_picture_url ELSE NULL END,
        'country', CASE WHEN v_is_self OR COALESCE((v_priv ->> 'show_location')::BOOLEAN, true) THEN v_u.country ELSE NULL END,
        'state_province', CASE WHEN v_is_self OR COALESCE((v_priv ->> 'show_location')::BOOLEAN, true) THEN v_u.state_province ELSE 'Ubicación privada' END,
        'sector', CASE WHEN v_is_self OR COALESCE((v_priv ->> 'show_location')::BOOLEAN, true) THEN v_bp.sector ELSE 'Ubicación privada' END,
        'business_type', v_bp.business_type,
        'loyalty_level', CASE WHEN v_is_self OR COALESCE((v_priv ->> 'show_loyalty_level')::BOOLEAN, true) THEN v_bp.loyalty_level ELSE NULL END,
        'rating_avg', v_bp.rating_avg,
        'reviews_count', v_bp.reviews_count,
        'negotiations_count', CASE WHEN v_is_self OR COALESCE((v_priv ->> 'show_negotiation_history')::BOOLEAN, true) THEN v_bp.negotiations_count ELSE NULL END,
        'on_time_payment_pct', v_bp.on_time_payment_pct,
        'satisfaction_pct', v_bp.satisfaction_pct,
        'is_good_payer', v_bp.is_good_payer,
        'allow_provider_offers', COALESCE((v_priv ->> 'allow_provider_offers')::BOOLEAN, true),
        'behavior_profile', v_behavior
    );
END;
$$;

REVOKE ALL ON FUNCTION public.get_public_buyer_profile(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_public_buyer_profile(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_public_providers_map(
    p_user_lat DOUBLE PRECISION DEFAULT NULL,
    p_user_lng DOUBLE PRECISION DEFAULT NULL,
    p_specialty TEXT DEFAULT NULL,
    p_sales_type TEXT DEFAULT NULL,
    p_only_verified BOOLEAN DEFAULT false,
    p_search TEXT DEFAULT NULL,
    p_limit INT DEFAULT 50
)
RETURNS TABLE (
    provider_id UUID,
    public_code TEXT,
    commercial_name TEXT,
    specialty TEXT,
    sales_type TEXT,
    sector TEXT,
    profile_picture_url TEXT,
    rating_avg NUMERIC(3, 2),
    reviews_count INT,
    traded_count INT,
    level TEXT,
    is_verified BOOLEAN,
    latitude DOUBLE PRECISION,
    longitude DOUBLE PRECISION,
    distance_km DOUBLE PRECISION,
    is_open_now BOOLEAN,
    close_time TIME
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_now_rd TIMESTAMP := (now() AT TIME ZONE 'America/Santo_Domingo');
    v_dow SMALLINT := EXTRACT(ISODOW FROM v_now_rd)::SMALLINT;
    v_time TIME := v_now_rd::TIME;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    RETURN QUERY
    SELECT
        pp.user_id AS provider_id,
        u.public_code,
        COALESCE(pp.commercial_name, u.full_name) AS commercial_name,
        pp.specialty,
        pp.sales_type,
        CASE WHEN COALESCE((ups.provider_settings ->> 'show_location')::BOOLEAN, true) THEN pp.sector ELSE 'Ubicación privada' END AS sector,
        u.profile_picture_url,
        pp.rating_avg,
        pp.reviews_count,
        pp.traded_count,
        pp.level,
        pp.is_verified,
        CASE WHEN COALESCE((ups.provider_settings ->> 'show_location')::BOOLEAN, true) THEN pp.latitude ELSE NULL END AS latitude,
        CASE WHEN COALESCE((ups.provider_settings ->> 'show_location')::BOOLEAN, true) THEN pp.longitude ELSE NULL END AS longitude,
        CASE
            WHEN p_user_lat IS NOT NULL AND p_user_lng IS NOT NULL
                 AND pp.latitude IS NOT NULL AND pp.longitude IS NOT NULL
                 AND COALESCE((ups.provider_settings ->> 'show_location')::BOOLEAN, true)
            THEN round((6371.0 * acos(LEAST(1.0, GREATEST(-1.0,
                cos(radians(p_user_lat)) * cos(radians(pp.latitude)) * cos(radians(pp.longitude) - radians(p_user_lng))
                + sin(radians(p_user_lat)) * sin(radians(pp.latitude))
            ))))::NUMERIC, 2)::DOUBLE PRECISION
            ELSE NULL
        END AS distance_km,
        CASE
            WHEN COALESCE((ups.provider_settings ->> 'show_business_hours')::BOOLEAN, true)
            THEN COALESCE(ps.is_active AND v_time >= ps.open_time AND v_time <= ps.close_time, false)
            ELSE NULL
        END AS is_open_now,
        CASE
            WHEN COALESCE((ups.provider_settings ->> 'show_business_hours')::BOOLEAN, true) THEN ps.close_time
            ELSE NULL
        END AS close_time
    FROM public.provider_profiles pp
    JOIN public.users u ON u.id = pp.user_id
    LEFT JOIN public.user_privacy_settings ups ON ups.user_id = pp.user_id
    LEFT JOIN public.provider_schedules ps ON ps.provider_id = pp.user_id AND ps.day_of_week = v_dow
    WHERE pp.is_onboarded = true
      AND (p_specialty IS NULL OR p_specialty = 'Todas' OR lower(COALESCE(pp.specialty, '')) = lower(p_specialty))
      AND (p_sales_type IS NULL OR p_sales_type = 'Todos' OR pp.sales_type = p_sales_type OR pp.sales_type = 'Ambos')
      AND (NOT p_only_verified OR pp.is_verified = true)
      AND (
          p_search IS NULL OR trim(p_search) = ''
          OR COALESCE(pp.commercial_name, '') ILIKE '%' || trim(p_search) || '%'
          OR COALESCE(pp.sector, '') ILIKE '%' || trim(p_search) || '%'
          OR COALESCE(pp.specialty, '') ILIKE '%' || trim(p_search) || '%'
      )
    ORDER BY distance_km ASC NULLS LAST, pp.is_verified DESC, pp.rating_avg DESC
    LIMIT LEAST(100, GREATEST(1, COALESCE(p_limit, 50)));
END;
$$;

REVOKE ALL ON FUNCTION public.get_public_providers_map(DOUBLE PRECISION, DOUBLE PRECISION, TEXT, TEXT, BOOLEAN, TEXT, INT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_public_providers_map(DOUBLE PRECISION, DOUBLE PRECISION, TEXT, TEXT, BOOLEAN, TEXT, INT) TO authenticated;
