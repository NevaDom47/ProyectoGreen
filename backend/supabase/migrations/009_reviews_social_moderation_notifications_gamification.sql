-- =============================================================================
-- El Mercadito (app_mercadito) — Migración 009: Reseñas, Favoritos, Seguidos,
-- Reportes/Moderación, Comportamiento del Comprador, Notificaciones y Gamificación
-- Motor: Supabase PostgreSQL 17
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Reseñas de Producto por Negociación (product_negotiation_reviews)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.product_negotiation_reviews (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID UNIQUE NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
    negotiation_id UUID NULL REFERENCES public.negotiations(id) ON DELETE SET NULL,
    product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
    buyer_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    provider_id UUID NOT NULL REFERENCES public.provider_profiles(user_id) ON DELETE CASCADE,
    rating SMALLINT NOT NULL CHECK (rating BETWEEN 1 AND 5),
    comment TEXT NOT NULL CHECK (char_length(trim(comment)) >= 1),
    tags TEXT[] NOT NULL DEFAULT '{}'::TEXT[],
    user_photo_url TEXT NULL,
    photo_urls TEXT[] NOT NULL DEFAULT '{}'::TEXT[],
    producer_reply TEXT NULL,
    replied_at TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT product_reviews_distinct_users CHECK (buyer_id <> provider_id)
);

CREATE INDEX IF NOT EXISTS idx_product_reviews_product_created
    ON public.product_negotiation_reviews (product_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_product_reviews_provider_pending_reply
    ON public.product_negotiation_reviews (provider_id, created_at DESC)
    WHERE producer_reply IS NULL;

CREATE INDEX IF NOT EXISTS idx_product_reviews_buyer
    ON public.product_negotiation_reviews (buyer_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_product_reviews_negotiation
    ON public.product_negotiation_reviews (negotiation_id)
    WHERE negotiation_id IS NOT NULL;

CREATE OR REPLACE FUNCTION private.guard_product_review_rules()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_order RECORD;
    v_uid UUID := (select auth.uid());
    v_is_privileged BOOLEAN := current_user IN ('service_role', 'postgres', 'supabase_admin');
BEGIN
    IF TG_OP = 'INSERT' THEN
        SELECT o.buyer_id, o.provider_id, o.review_unlocked_at
        INTO v_order
        FROM public.orders o
        WHERE o.id = NEW.order_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Orden no encontrada para reseñar' USING ERRCODE = '23503';
        END IF;

        IF NOT v_is_privileged THEN
            IF v_order.buyer_id <> NEW.buyer_id OR v_order.provider_id <> NEW.provider_id THEN
                RAISE EXCEPTION 'Los participantes de la reseña no coinciden con la orden' USING ERRCODE = '42501';
            END IF;
            IF now() < v_order.review_unlocked_at THEN
                RAISE EXCEPTION 'La reseña aún no está desbloqueada para esta orden' USING ERRCODE = '42501';
            END IF;
            NEW.producer_reply := NULL;
            NEW.replied_at := NULL;
        END IF;
        RETURN NEW;
    END IF;

    -- UPDATE
    IF NOT v_is_privileged THEN
        IF v_uid = OLD.provider_id THEN
            IF NEW.rating IS DISTINCT FROM OLD.rating
               OR NEW.comment IS DISTINCT FROM OLD.comment
               OR NEW.tags IS DISTINCT FROM OLD.tags
               OR NEW.user_photo_url IS DISTINCT FROM OLD.user_photo_url
               OR NEW.photo_urls IS DISTINCT FROM OLD.photo_urls
            THEN
                RAISE EXCEPTION 'El proveedor solo puede responder la reseña sin modificar la valoración del comprador'
                    USING ERRCODE = '42501';
            END IF;
            IF NEW.producer_reply IS DISTINCT FROM OLD.producer_reply AND NULLIF(trim(NEW.producer_reply), '') IS NOT NULL THEN
                NEW.replied_at := now();
            END IF;
        ELSIF v_uid = OLD.buyer_id THEN
            IF NEW.producer_reply IS DISTINCT FROM OLD.producer_reply
               OR NEW.replied_at IS DISTINCT FROM OLD.replied_at
            THEN
                RAISE EXCEPTION 'El comprador no puede modificar la respuesta del proveedor'
                    USING ERRCODE = '42501';
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.guard_product_review_rules() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_product_reviews_guard ON public.product_negotiation_reviews;
CREATE TRIGGER trg_product_reviews_guard
    BEFORE INSERT OR UPDATE ON public.product_negotiation_reviews
    FOR EACH ROW EXECUTE FUNCTION private.guard_product_review_rules();

CREATE OR REPLACE FUNCTION private.recalc_product_and_provider_ratings()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_product_id UUID := COALESCE(NEW.product_id, OLD.product_id);
    v_provider_id UUID := COALESCE(NEW.provider_id, OLD.provider_id);
BEGIN
    UPDATE public.products p
    SET
        rating_avg = COALESCE((
            SELECT round(AVG(r.rating)::NUMERIC, 2)
            FROM public.product_negotiation_reviews r
            WHERE r.product_id = v_product_id
        ), 0.00),
        reviews_count = (
            SELECT COUNT(*)::INT
            FROM public.product_negotiation_reviews r
            WHERE r.product_id = v_product_id
        ),
        updated_at = now()
    WHERE p.id = v_product_id;

    UPDATE public.provider_profiles pp
    SET
        rating_avg = COALESCE((
            SELECT round(AVG(r.rating)::NUMERIC, 2)
            FROM public.product_negotiation_reviews r
            WHERE r.provider_id = v_provider_id
        ), 0.00),
        reviews_count = (
            SELECT COUNT(*)::INT
            FROM public.product_negotiation_reviews r
            WHERE r.provider_id = v_provider_id
        ),
        updated_at = now()
    WHERE pp.user_id = v_provider_id;

    RETURN COALESCE(NEW, OLD);
END;
$$;

REVOKE ALL ON FUNCTION private.recalc_product_and_provider_ratings() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_product_reviews_recalc ON public.product_negotiation_reviews;
CREATE TRIGGER trg_product_reviews_recalc
    AFTER INSERT OR UPDATE OF rating OR DELETE ON public.product_negotiation_reviews
    FOR EACH ROW EXECUTE FUNCTION private.recalc_product_and_provider_ratings();

DROP TRIGGER IF EXISTS trg_product_reviews_updated_at ON public.product_negotiation_reviews;
CREATE TRIGGER trg_product_reviews_updated_at
    BEFORE UPDATE ON public.product_negotiation_reviews
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.product_negotiation_reviews ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.product_negotiation_reviews FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON public.product_negotiation_reviews TO authenticated;
GRANT ALL ON public.product_negotiation_reviews TO service_role;

CREATE POLICY product_reviews_select_authenticated
    ON public.product_negotiation_reviews FOR SELECT TO authenticated USING (true);
CREATE POLICY product_reviews_insert_buyer
    ON public.product_negotiation_reviews FOR INSERT TO authenticated WITH CHECK ((select auth.uid()) = buyer_id);
CREATE POLICY product_reviews_update_participant
    ON public.product_negotiation_reviews FOR UPDATE TO authenticated
    USING ((select auth.uid()) = buyer_id OR (select auth.uid()) = provider_id)
    WITH CHECK ((select auth.uid()) = buyer_id OR (select auth.uid()) = provider_id);

-- -----------------------------------------------------------------------------
-- 2. Reseñas Directas de Perfil con Criterios Ponderados (direct_profile_reviews)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.direct_profile_reviews (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    author_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    author_role TEXT NOT NULL CHECK (author_role IN ('comprador', 'proveedor')),
    target_user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    target_role TEXT NOT NULL CHECK (target_role IN ('comprador', 'proveedor')),
    scores JSONB NOT NULL DEFAULT '{}'::jsonb,
    average_score NUMERIC(3, 2) NOT NULL CHECK (average_score BETWEEN 0.00 AND 5.00),
    comment TEXT NOT NULL CHECK (char_length(trim(comment)) BETWEEN 10 AND 100),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (author_id, target_user_id),
    CONSTRAINT direct_profile_reviews_no_self CHECK (author_id <> target_user_id),
    CONSTRAINT direct_profile_reviews_cross_role CHECK (author_role <> target_role)
);

CREATE INDEX IF NOT EXISTS idx_direct_profile_reviews_target
    ON public.direct_profile_reviews (target_user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_direct_profile_reviews_author
    ON public.direct_profile_reviews (author_id, created_at DESC);

CREATE OR REPLACE FUNCTION private.recalc_direct_profile_reputation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_target_id UUID := COALESCE(NEW.target_user_id, OLD.target_user_id);
    v_target_role TEXT := COALESCE(NEW.target_role, OLD.target_role);
    v_compliance INT;
    v_recommendation INT;
    v_payment INT;
    v_avg NUMERIC(3, 2);
    v_cnt INT;
BEGIN
    IF v_target_role = 'proveedor' THEN
        SELECT
            COALESCE(round((AVG((scores ->> 'Cumplimiento')::NUMERIC) / 5.0) * 100)::INT, 100),
            COALESCE(round((AVG((scores ->> 'Recomendación')::NUMERIC) / 5.0) * 100)::INT, 100)
        INTO v_compliance, v_recommendation
        FROM public.direct_profile_reviews
        WHERE target_user_id = v_target_id;

        UPDATE public.provider_profiles
        SET
            compliance_pct = LEAST(100, GREATEST(0, v_compliance)),
            recommendation_pct = LEAST(100, GREATEST(0, v_recommendation)),
            updated_at = now()
        WHERE user_id = v_target_id;
    ELSE
        SELECT
            COALESCE(round(AVG(average_score)::NUMERIC, 2), 0.00),
            COUNT(*)::INT,
            COALESCE(round((AVG(COALESCE((scores ->> 'Cumplimiento de pago')::NUMERIC, (scores ->> 'Pago')::NUMERIC)) / 5.0) * 100)::INT, 100)
        INTO v_avg, v_cnt, v_payment
        FROM public.direct_profile_reviews
        WHERE target_user_id = v_target_id;

        UPDATE public.buyer_profiles
        SET
            rating_avg = v_avg,
            reviews_count = v_cnt,
            on_time_payment_pct = LEAST(100, GREATEST(0, v_payment)),
            satisfaction_pct = LEAST(100, GREATEST(0, round((v_avg / 5.0) * 100)::INT)),
            is_good_payer = (v_cnt >= 1 AND v_payment >= 85),
            updated_at = now()
        WHERE user_id = v_target_id;
    END IF;

    RETURN COALESCE(NEW, OLD);
END;
$$;

REVOKE ALL ON FUNCTION private.recalc_direct_profile_reputation() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_direct_profile_reviews_recalc ON public.direct_profile_reviews;
CREATE TRIGGER trg_direct_profile_reviews_recalc
    AFTER INSERT OR UPDATE OR DELETE ON public.direct_profile_reviews
    FOR EACH ROW EXECUTE FUNCTION private.recalc_direct_profile_reputation();

DROP TRIGGER IF EXISTS trg_direct_profile_reviews_updated_at ON public.direct_profile_reviews;
CREATE TRIGGER trg_direct_profile_reviews_updated_at
    BEFORE UPDATE ON public.direct_profile_reviews
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.direct_profile_reviews ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.direct_profile_reviews FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON public.direct_profile_reviews TO authenticated;
GRANT ALL ON public.direct_profile_reviews TO service_role;

CREATE POLICY direct_profile_reviews_select_authenticated
    ON public.direct_profile_reviews FOR SELECT TO authenticated USING (true);
CREATE POLICY direct_profile_reviews_insert_own
    ON public.direct_profile_reviews FOR INSERT TO authenticated WITH CHECK ((select auth.uid()) = author_id);
CREATE POLICY direct_profile_reviews_update_own
    ON public.direct_profile_reviews FOR UPDATE TO authenticated
    USING ((select auth.uid()) = author_id)
    WITH CHECK ((select auth.uid()) = author_id);

-- -----------------------------------------------------------------------------
-- 3. Favoritos, Vendedores Seguidos y Reportes de Moderación
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.user_favorites (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    target_type TEXT NOT NULL CHECK (target_type IN ('product', 'provider', 'buyer')),
    target_id UUID NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, target_type, target_id)
);

CREATE INDEX IF NOT EXISTS idx_user_favorites_user_type
    ON public.user_favorites (user_id, target_type, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_user_favorites_target
    ON public.user_favorites (target_type, target_id);

ALTER TABLE public.user_favorites ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_favorites FROM PUBLIC, anon;
GRANT SELECT, INSERT, DELETE ON public.user_favorites TO authenticated;
GRANT ALL ON public.user_favorites TO service_role;

CREATE POLICY user_favorites_select_own ON public.user_favorites FOR SELECT TO authenticated USING ((select auth.uid()) = user_id);
CREATE POLICY user_favorites_insert_own ON public.user_favorites FOR INSERT TO authenticated WITH CHECK ((select auth.uid()) = user_id);
CREATE POLICY user_favorites_delete_own ON public.user_favorites FOR DELETE TO authenticated USING ((select auth.uid()) = user_id);

CREATE TABLE IF NOT EXISTS public.followed_sellers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    follower_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    provider_id UUID NOT NULL REFERENCES public.provider_profiles(user_id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (follower_id, provider_id),
    CONSTRAINT followed_sellers_no_self CHECK (follower_id <> provider_id)
);

CREATE INDEX IF NOT EXISTS idx_followed_sellers_follower ON public.followed_sellers (follower_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_followed_sellers_provider ON public.followed_sellers (provider_id);

ALTER TABLE public.followed_sellers ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.followed_sellers FROM PUBLIC, anon;
GRANT SELECT, INSERT, DELETE ON public.followed_sellers TO authenticated;
GRANT ALL ON public.followed_sellers TO service_role;

CREATE POLICY followed_sellers_select_involved
    ON public.followed_sellers FOR SELECT TO authenticated
    USING ((select auth.uid()) = follower_id OR (select auth.uid()) = provider_id);
CREATE POLICY followed_sellers_insert_own
    ON public.followed_sellers FOR INSERT TO authenticated WITH CHECK ((select auth.uid()) = follower_id);
CREATE POLICY followed_sellers_delete_own
    ON public.followed_sellers FOR DELETE TO authenticated USING ((select auth.uid()) = follower_id);

CREATE SEQUENCE IF NOT EXISTS private.report_code_seq START 1;
REVOKE ALL ON SEQUENCE private.report_code_seq FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS public.user_reports (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    report_code TEXT UNIQUE NOT NULL,
    reporter_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    reporter_role TEXT NOT NULL DEFAULT 'comprador' CHECK (reporter_role IN ('comprador', 'proveedor', 'admin')),
    reported_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    reported_role TEXT NOT NULL CHECK (reported_role IN ('comprador', 'proveedor')),
    reported_location TEXT NULL,
    reasons TEXT[] NOT NULL CHECK (cardinality(reasons) >= 1),
    comment TEXT NOT NULL CHECK (char_length(trim(comment)) BETWEEN 1 AND 200),
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'in_review', 'resolved', 'dismissed')),
    resolution_notes TEXT NULL,
    resolved_at TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT user_reports_no_self CHECK (reporter_id <> reported_id)
);

CREATE INDEX IF NOT EXISTS idx_user_reports_reporter ON public.user_reports (reporter_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_user_reports_reported ON public.user_reports (reported_id, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS idx_user_reports_one_active_per_pair
    ON public.user_reports (reporter_id, reported_id)
    WHERE status IN ('pending', 'in_review');

CREATE OR REPLACE FUNCTION private.guard_user_reports_insert()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_is_privileged BOOLEAN := current_user IN ('service_role', 'postgres', 'supabase_admin');
    v_seq BIGINT;
BEGIN
    IF NEW.report_code IS NULL OR trim(NEW.report_code) = '' THEN
        v_seq := nextval('private.report_code_seq');
        NEW.report_code := 'REP-' || to_char(now(), 'YYYY') || '-' || lpad(v_seq::TEXT, 5, '0');
    END IF;
    IF NOT v_is_privileged THEN
        NEW.status := 'pending';
        NEW.resolution_notes := NULL;
        NEW.resolved_at := NULL;
    END IF;
    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.guard_user_reports_insert() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_user_reports_guard_insert ON public.user_reports;
CREATE TRIGGER trg_user_reports_guard_insert
    BEFORE INSERT ON public.user_reports
    FOR EACH ROW EXECUTE FUNCTION private.guard_user_reports_insert();

DROP TRIGGER IF EXISTS trg_user_reports_updated_at ON public.user_reports;
CREATE TRIGGER trg_user_reports_updated_at
    BEFORE UPDATE ON public.user_reports
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.user_reports ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_reports FROM PUBLIC, anon;
GRANT SELECT, INSERT ON public.user_reports TO authenticated;
GRANT ALL ON public.user_reports TO service_role;

CREATE POLICY user_reports_select_own ON public.user_reports FOR SELECT TO authenticated USING ((select auth.uid()) = reporter_id);
CREATE POLICY user_reports_insert_own ON public.user_reports FOR INSERT TO authenticated WITH CHECK ((select auth.uid()) = reporter_id);

-- -----------------------------------------------------------------------------
-- 4. Comportamiento del Comprador (buyer_purchase_events, buyer_behavior_profiles)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.buyer_purchase_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NULL REFERENCES public.orders(id) ON DELETE SET NULL,
    buyer_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    product_name TEXT NOT NULL,
    category TEXT NOT NULL,
    quantity_kg NUMERIC(12, 3) NOT NULL CHECK (quantity_kg > 0),
    is_wholesale BOOLEAN NOT NULL DEFAULT false,
    payment_method TEXT NOT NULL,
    amount NUMERIC(12, 2) NOT NULL CHECK (amount >= 0),
    purchase_date TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_buyer_purchase_events_buyer_date
    ON public.buyer_purchase_events (buyer_id, purchase_date DESC);

CREATE INDEX IF NOT EXISTS idx_buyer_purchase_events_order
    ON public.buyer_purchase_events (order_id)
    WHERE order_id IS NOT NULL;

ALTER TABLE public.buyer_purchase_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.buyer_purchase_events FROM PUBLIC, anon;
GRANT SELECT ON public.buyer_purchase_events TO authenticated;
GRANT ALL ON public.buyer_purchase_events TO service_role;

CREATE POLICY buyer_purchase_events_select_own
    ON public.buyer_purchase_events FOR SELECT TO authenticated USING ((select auth.uid()) = buyer_id);

CREATE TABLE IF NOT EXISTS public.buyer_behavior_profiles (
    buyer_id UUID PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
    median_volume_kg NUMERIC(12, 3) NOT NULL DEFAULT 0,
    volume_classification TEXT NOT NULL DEFAULT 'Sin historial',
    volume_confidence_pct SMALLINT NOT NULL DEFAULT 0 CHECK (volume_confidence_pct BETWEEN 0 AND 100),
    volume_display TEXT NOT NULL DEFAULT '0 kg por pedido',
    preferred_payment_method TEXT NULL,
    payment_confidence_pct SMALLINT NOT NULL DEFAULT 0 CHECK (payment_confidence_pct BETWEEN 0 AND 100),
    purchase_modality TEXT NOT NULL DEFAULT 'Sin historial',
    wholesale_index_pct SMALLINT NOT NULL DEFAULT 0 CHECK (wholesale_index_pct BETWEEN 0 AND 100),
    modality_confidence_pct SMALLINT NOT NULL DEFAULT 0 CHECK (modality_confidence_pct BETWEEN 0 AND 100),
    frequent_products TEXT[] NOT NULL DEFAULT '{}'::TEXT[],
    frequent_categories TEXT[] NOT NULL DEFAULT '{}'::TEXT[],
    total_purchases_analyzed INT NOT NULL DEFAULT 0 CHECK (total_purchases_analyzed >= 0),
    recalculated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.buyer_behavior_profiles ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.buyer_behavior_profiles FROM PUBLIC, anon;
GRANT SELECT ON public.buyer_behavior_profiles TO authenticated;
GRANT ALL ON public.buyer_behavior_profiles TO service_role;

CREATE POLICY buyer_behavior_profiles_select_own
    ON public.buyer_behavior_profiles FOR SELECT TO authenticated USING ((select auth.uid()) = buyer_id);

-- -----------------------------------------------------------------------------
-- 5. Notificaciones (8 categorías exactas) y Preferencias
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    description TEXT NOT NULL,
    why_it_matters TEXT NULL,
    category TEXT NOT NULL CHECK (category IN (
        'pedidos', 'negociaciones', 'ofertas', 'cupones',
        'mercado', 'vendedores', 'recomendaciones', 'sistema'
    )),
    priority TEXT NOT NULL DEFAULT 'info' CHECK (priority IN ('urgent', 'important', 'info')),
    actions JSONB NOT NULL DEFAULT '[]'::jsonb,
    price_tag TEXT NULL,
    media_url TEXT NULL,
    is_video_media BOOLEAN NOT NULL DEFAULT false,
    group_key TEXT NULL,
    group_count INT NULL,
    route TEXT NULL,
    is_read BOOLEAN NOT NULL DEFAULT false,
    is_action_completed BOOLEAN NOT NULL DEFAULT false,
    action_completed_message TEXT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_notifications_user_created
    ON public.notifications (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_notifications_unread
    ON public.notifications (user_id, created_at DESC)
    WHERE is_read = false;

CREATE INDEX IF NOT EXISTS idx_notifications_user_category
    ON public.notifications (user_id, category, created_at DESC);

ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.notifications FROM PUBLIC, anon;
GRANT SELECT, UPDATE, DELETE ON public.notifications TO authenticated;
GRANT ALL ON public.notifications TO service_role;

CREATE POLICY notifications_select_own ON public.notifications FOR SELECT TO authenticated USING ((select auth.uid()) = user_id);
CREATE POLICY notifications_update_own ON public.notifications FOR UPDATE TO authenticated USING ((select auth.uid()) = user_id) WITH CHECK ((select auth.uid()) = user_id);
CREATE POLICY notifications_delete_own ON public.notifications FOR DELETE TO authenticated USING ((select auth.uid()) = user_id);

CREATE TABLE IF NOT EXISTS public.notification_preferences (
    user_id UUID PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
    notifications_enabled BOOLEAN NOT NULL DEFAULT true,
    push_enabled BOOLEAN NOT NULL DEFAULT true,
    in_app_enabled BOOLEAN NOT NULL DEFAULT true,
    email_enabled BOOLEAN NOT NULL DEFAULT false,
    quiet_hours_enabled BOOLEAN NOT NULL DEFAULT true,
    quiet_hours_start TIME NOT NULL DEFAULT '22:00',
    quiet_hours_end TIME NOT NULL DEFAULT '07:00',
    allow_urgent_during_quiet_hours BOOLEAN NOT NULL DEFAULT true,
    channel_settings JSONB NOT NULL DEFAULT jsonb_build_object(
        'order_updates', true,
        'chat_messages', true,
        'counter_offers', true,
        'flash_sales', true,
        'new_coupons', true,
        'price_drops', true,
        'followed_sellers', true,
        'market_trends', true,
        'smart_recommendations', true
    ),
    category_channels JSONB NOT NULL DEFAULT jsonb_build_object(
        'pedidos', true,
        'negociaciones', true,
        'ofertas', true,
        'cupones', true,
        'mercado', true,
        'vendedores', true,
        'recomendaciones', true,
        'sistema', true
    ),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_notification_preferences_updated_at ON public.notification_preferences;
CREATE TRIGGER trg_notification_preferences_updated_at
    BEFORE UPDATE ON public.notification_preferences
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.notification_preferences ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.notification_preferences FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON public.notification_preferences TO authenticated;
GRANT ALL ON public.notification_preferences TO service_role;

CREATE POLICY notification_preferences_select_own ON public.notification_preferences FOR SELECT TO authenticated USING ((select auth.uid()) = user_id);
CREATE POLICY notification_preferences_insert_own ON public.notification_preferences FOR INSERT TO authenticated WITH CHECK ((select auth.uid()) = user_id);
CREATE POLICY notification_preferences_update_own ON public.notification_preferences FOR UPDATE TO authenticated USING ((select auth.uid()) = user_id) WITH CHECK ((select auth.uid()) = user_id);

-- -----------------------------------------------------------------------------
-- 6. Gamificación y Tareas (gamification_tasks, user_task_progress, user_gamification_stats)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.gamification_tasks (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code TEXT UNIQUE NOT NULL,
    title TEXT NOT NULL,
    description TEXT NOT NULL,
    points INT NOT NULL CHECK (points > 0),
    icon_key TEXT NOT NULL,
    target_role TEXT NOT NULL DEFAULT 'all' CHECK (target_role IN ('all', 'comprador', 'proveedor')),
    frequency TEXT NOT NULL DEFAULT 'daily' CHECK (frequency IN ('daily', 'weekly', 'one_time')),
    steps TEXT[] NOT NULL DEFAULT '{}'::TEXT[],
    validation_criteria TEXT NOT NULL,
    validation_rule_key TEXT NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT true,
    sort_order SMALLINT NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.gamification_tasks ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.gamification_tasks FROM PUBLIC, anon;
GRANT SELECT ON public.gamification_tasks TO authenticated;
GRANT ALL ON public.gamification_tasks TO service_role;

CREATE POLICY gamification_tasks_select_active
    ON public.gamification_tasks FOR SELECT TO authenticated USING (is_active = true);

INSERT INTO public.gamification_tasks (
    code, title, description, points, icon_key, target_role, frequency, steps, validation_criteria, validation_rule_key, sort_order
)
VALUES
    ('task_upload_harvest_reel', 'Subir 1 Reel de Cosecha',
     'Muestra el proceso de recolección de tus productos frescos para atraer más clientes locales.',
     50, 'photo_camera_rounded', 'proveedor', 'daily',
     ARRAY['Graba un video corto de al menos 10 segundos en tu huerto o almacén.','Muestra el estado fresco de tus hortalizas o frutas cosechadas.','Publica con precio de referencia para que los compradores locales te contacten.'],
     'El sistema valida que el reel tenga al menos 10 segundos de duración, audio activo y esté vinculado a un producto de tu catálogo.',
     'video_uploaded_today', 1),
    ('task_reply_pending_messages', 'Responder Mensajes Pendientes',
     'Atiende las consultas de clientes sobre horarios y disponibilidad inmediata.',
     20, 'forum_rounded', 'proveedor', 'daily',
     ARRAY['Abre la bandeja de entrada de tus mensajes pendientes.','Responde a las preguntas sobre disponibilidad de entrega.','Mantén un tiempo promedio de respuesta menor a 30 minutos.'],
     'El sistema comprueba que todos los mensajes de compradores del día hayan recibido respuesta cordial y oportuna.',
     'messages_replied_under_30m', 2),
    ('task_update_market_prices', 'Actualizar Precios de Mercado',
     'Revisa y ajusta los precios de temporada según la oferta y demanda del mercado local.',
     30, 'storefront_rounded', 'proveedor', 'daily',
     ARRAY['Ingresa a tu catálogo de productos agrícolas activos.','Compara tus precios con el índice de referencia de Mercadito.','Guarda los cambios actualizados para que aparezcan en el Mercado.'],
     'El sistema valida que al menos un producto haya actualizado su precio en las últimas 24 horas.',
     'product_price_updated_24h', 3),
    ('task_weekly_inventory', 'Inventario Semanal de Bodega',
     'Realiza el conteo físico de insumos cosechados y registra mermas de almacén.',
     40, 'inventory_2_rounded', 'proveedor', 'weekly',
     ARRAY['Revisa las existencias físicas en tus bodegas o huerto.','Actualiza las cantidades disponibles para venta mayorista.','Registra mermas para mantener tus métricas de confiabilidad intactas.'],
     'El sistema valida el balance de inventario semanal y confirma disponibilidad de stock.',
     'inventory_updated_7d', 4),
    ('task_quality_certification', 'Verificar Certificación de Calidad',
     'Sube una fotografía de tu certificado de buenas prácticas agrícolas o verificación comercial para obtener la insignia verde.',
     60, 'verified_rounded', 'proveedor', 'one_time',
     ARRAY['Adjunta el documento o sello oficial de certificación.','Confirma la vigencia y número de folio del certificado.','Envía a revisión para que el equipo valide el sello de calidad.'],
     'El sistema verifica la legibilidad y vigencia del documento de certificación emitido.',
     'provider_verification_submitted', 5),
    ('task_request_buyer_review', 'Solicitar Reseña a Comprador',
     'Pide una valoración a tu último comprador para sumar reputación a tu perfil.',
     25, 'star_rate_rounded', 'proveedor', 'daily',
     ARRAY['Selecciona un acuerdo cerrado recientemente.','Envía un recordatorio amistoso solicitando feedback.','Recibe la puntuación para impulsar tu visibilidad.'],
     'El sistema registra que la solicitud se envió dentro de las 48 horas posteriores a la entrega.',
     'review_requested_48h', 6),
    ('task_publish_flash_offer', 'Publicar Oferta Relámpago',
     'Lanza un descuento por lote de excedente de cosecha con duración de 24 horas.',
     35, 'bolt_rounded', 'proveedor', 'daily',
     ARRAY['Elige un producto de cosecha con excedente.','Aplica al menos un 10% de descuento sobre el precio base.','Define una ventana de entrega rápida de 24 a 48 horas.'],
     'El sistema comprueba que el precio con descuento sea real y el producto tenga stock disponible.',
     'flash_offer_published_today', 7)
ON CONFLICT (code) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.user_task_progress (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    task_id UUID NOT NULL REFERENCES public.gamification_tasks(id) ON DELETE CASCADE,
    period_date DATE NOT NULL DEFAULT CURRENT_DATE,
    status TEXT NOT NULL DEFAULT 'pendiente'
        CHECK (status IN ('pendiente', 'en_progreso', 'reclamable', 'completado')),
    progress INT NOT NULL DEFAULT 0 CHECK (progress >= 0),
    target INT NOT NULL DEFAULT 1 CHECK (target >= 1),
    has_notification BOOLEAN NOT NULL DEFAULT false,
    completed_at TIMESTAMPTZ NULL,
    claimed_at TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, task_id, period_date)
);

CREATE INDEX IF NOT EXISTS idx_user_task_progress_user_period
    ON public.user_task_progress (user_id, period_date DESC);

CREATE INDEX IF NOT EXISTS idx_user_task_progress_task
    ON public.user_task_progress (task_id);

DROP TRIGGER IF EXISTS trg_user_task_progress_updated_at ON public.user_task_progress;
CREATE TRIGGER trg_user_task_progress_updated_at
    BEFORE UPDATE ON public.user_task_progress
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.user_task_progress ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_task_progress FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON public.user_task_progress TO authenticated;
GRANT ALL ON public.user_task_progress TO service_role;

CREATE POLICY user_task_progress_select_own ON public.user_task_progress FOR SELECT TO authenticated USING ((select auth.uid()) = user_id);
CREATE POLICY user_task_progress_insert_own ON public.user_task_progress FOR INSERT TO authenticated WITH CHECK ((select auth.uid()) = user_id);
CREATE POLICY user_task_progress_update_own ON public.user_task_progress FOR UPDATE TO authenticated USING ((select auth.uid()) = user_id) WITH CHECK ((select auth.uid()) = user_id);

CREATE TABLE IF NOT EXISTS public.user_gamification_stats (
    user_id UUID PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
    total_points INT NOT NULL DEFAULT 0 CHECK (total_points >= 0),
    current_level SMALLINT NOT NULL DEFAULT 1 CHECK (current_level BETWEEN 1 AND 5),
    level_title TEXT NOT NULL DEFAULT 'Nuevo',
    streak_days INT NOT NULL DEFAULT 0 CHECK (streak_days >= 0),
    best_streak_days INT NOT NULL DEFAULT 0 CHECK (best_streak_days >= 0),
    last_activity_date DATE NULL,
    daily_goal_tasks SMALLINT NOT NULL DEFAULT 10 CHECK (daily_goal_tasks >= 1),
    trust_seal_pct SMALLINT NOT NULL DEFAULT 100 CHECK (trust_seal_pct BETWEEN 0 AND 100),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_user_gamification_stats_updated_at ON public.user_gamification_stats;
CREATE TRIGGER trg_user_gamification_stats_updated_at
    BEFORE UPDATE ON public.user_gamification_stats
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.user_gamification_stats ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_gamification_stats FROM PUBLIC, anon;
GRANT SELECT ON public.user_gamification_stats TO authenticated;
GRANT ALL ON public.user_gamification_stats TO service_role;

CREATE POLICY user_gamification_stats_select_own
    ON public.user_gamification_stats FOR SELECT TO authenticated USING ((select auth.uid()) = user_id);
