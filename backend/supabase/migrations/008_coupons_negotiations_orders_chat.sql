-- =============================================================================
-- El Mercadito (app_mercadito) — Migración 008: Cupones, Billetera del Comprador,
-- Negociaciones Directas, Contraofertas, Pedidos, Facturas, Chats y SLA
-- Motor: Supabase PostgreSQL 17
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Sistema de Cupones (coupons, coupon_target_products, buyer_saved_coupons)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.coupons (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    provider_id UUID NOT NULL REFERENCES public.provider_profiles(user_id) ON DELETE CASCADE,
    code TEXT NOT NULL CHECK (char_length(trim(code)) BETWEEN 3 AND 32),
    title TEXT NOT NULL CHECK (char_length(trim(title)) >= 4),
    category TEXT NOT NULL DEFAULT 'GENERAL',
    icon_code_point INT NULL,
    benefit_type TEXT NOT NULL CHECK (benefit_type IN (
        'percentage', 'fixedAmount', 'freeShipping', 'twoForOne', 'giftProduct', 'specialPrice'
    )),
    benefit_value NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (benefit_value >= 0),
    custom_gift_name TEXT NULL,
    special_price_label TEXT NULL,
    scope TEXT NOT NULL DEFAULT 'allProducts'
        CHECK (scope IN ('allProducts', 'specificProducts', 'specificCategories')),
    target_product_ids UUID[] NOT NULL DEFAULT '{}'::UUID[],
    target_categories TEXT[] NOT NULL DEFAULT '{}'::TEXT[],
    min_purchase NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (min_purchase >= 0),
    total_usage_limit INT NOT NULL DEFAULT 100 CHECK (total_usage_limit >= 1),
    usage_per_buyer INT NOT NULL DEFAULT 1 CHECK (usage_per_buyer >= 1),
    start_date TIMESTAMPTZ NOT NULL,
    end_date TIMESTAMPTZ NOT NULL,
    applicable_days SMALLINT[] NOT NULL DEFAULT '{}'::SMALLINT[],
    audience TEXT NOT NULL DEFAULT 'allBuyers'
        CHECK (audience IN ('allBuyers', 'newBuyers', 'frequentBuyers', 'inactiveBuyers', 'selectedBuyers')),
    inactive_days_threshold INT NOT NULL DEFAULT 15 CHECK (inactive_days_threshold >= 1),
    selected_buyer_ids UUID[] NOT NULL DEFAULT '{}'::UUID[],
    status TEXT NOT NULL DEFAULT 'paused'
        CHECK (status IN ('active', 'paused', 'expired', 'depleted')),
    has_been_activated BOOLEAN NOT NULL DEFAULT false,
    published_count INT NOT NULL DEFAULT 0 CHECK (published_count >= 0),
    views_count INT NOT NULL DEFAULT 0 CHECK (views_count >= 0),
    saved_count INT NOT NULL DEFAULT 0 CHECK (saved_count >= 0),
    redeemed_count INT NOT NULL DEFAULT 0 CHECK (redeemed_count >= 0),
    sales_generated NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (sales_generated >= 0),
    discount_given NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (discount_given >= 0),
    new_buyers_acquired INT NOT NULL DEFAULT 0 CHECK (new_buyers_acquired >= 0),
    average_ticket NUMERIC(12, 2) GENERATED ALWAYS AS (
        CASE WHEN redeemed_count > 0 THEN round(sales_generated / redeemed_count, 2) ELSE 0.00 END
    ) STORED,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (provider_id, code),
    CONSTRAINT coupons_dates_check CHECK (end_date > start_date)
);

CREATE INDEX IF NOT EXISTS idx_coupons_provider_active
    ON public.coupons (provider_id, end_date)
    WHERE status = 'active';

CREATE INDEX IF NOT EXISTS idx_coupons_code_upper
    ON public.coupons (upper(code))
    WHERE status = 'active';

CREATE OR REPLACE FUNCTION private.guard_coupon_lifecycle()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
    v_is_privileged BOOLEAN := current_user IN ('service_role', 'postgres', 'supabase_admin');
    v_spec_changed BOOLEAN := false;
BEGIN
    NEW.code := upper(trim(NEW.code));

    IF TG_OP = 'INSERT' THEN
        IF NOT v_is_privileged THEN
            -- Todo cupón nuevo o duplicado nace pausado y sin activar
            NEW.status := 'paused';
            NEW.has_been_activated := false;
        ELSIF NEW.status = 'active' THEN
            NEW.has_been_activated := true;
        END IF;
        RETURN NEW;
    END IF;

    -- UPDATE: si alguna vez se activó, jamás puede volver a false
    IF OLD.has_been_activated OR NEW.status = 'active' THEN
        NEW.has_been_activated := true;
    END IF;

    IF NOT v_is_privileged THEN
        v_spec_changed :=
            NEW.code IS DISTINCT FROM OLD.code
            OR NEW.title IS DISTINCT FROM OLD.title
            OR NEW.category IS DISTINCT FROM OLD.category
            OR NEW.icon_code_point IS DISTINCT FROM OLD.icon_code_point
            OR NEW.benefit_type IS DISTINCT FROM OLD.benefit_type
            OR NEW.benefit_value IS DISTINCT FROM OLD.benefit_value
            OR NEW.custom_gift_name IS DISTINCT FROM OLD.custom_gift_name
            OR NEW.special_price_label IS DISTINCT FROM OLD.special_price_label
            OR NEW.scope IS DISTINCT FROM OLD.scope
            OR NEW.target_product_ids IS DISTINCT FROM OLD.target_product_ids
            OR NEW.target_categories IS DISTINCT FROM OLD.target_categories
            OR NEW.min_purchase IS DISTINCT FROM OLD.min_purchase
            OR NEW.total_usage_limit IS DISTINCT FROM OLD.total_usage_limit
            OR NEW.usage_per_buyer IS DISTINCT FROM OLD.usage_per_buyer
            OR NEW.start_date IS DISTINCT FROM OLD.start_date
            OR NEW.end_date IS DISTINCT FROM OLD.end_date
            OR NEW.applicable_days IS DISTINCT FROM OLD.applicable_days
            OR NEW.audience IS DISTINCT FROM OLD.audience
            OR NEW.inactive_days_threshold IS DISTINCT FROM OLD.inactive_days_threshold
            OR NEW.selected_buyer_ids IS DISTINCT FROM OLD.selected_buyer_ids;

        IF v_spec_changed AND (OLD.status <> 'paused' OR OLD.has_been_activated = true) THEN
            RAISE EXCEPTION 'Un cupón solo puede editarse cuando está pausado y nunca ha sido activado'
                USING ERRCODE = '42501';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.guard_coupon_lifecycle() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_coupons_lifecycle ON public.coupons;
CREATE TRIGGER trg_coupons_lifecycle
    BEFORE INSERT OR UPDATE ON public.coupons
    FOR EACH ROW EXECUTE FUNCTION private.guard_coupon_lifecycle();

DROP TRIGGER IF EXISTS trg_coupons_updated_at ON public.coupons;
CREATE TRIGGER trg_coupons_updated_at
    BEFORE UPDATE ON public.coupons
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.coupons ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.coupons FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.coupons TO authenticated;
GRANT ALL ON public.coupons TO service_role;

DROP POLICY IF EXISTS coupons_select_authenticated ON public.coupons;
CREATE POLICY coupons_select_authenticated
    ON public.coupons
    FOR SELECT
    TO authenticated
    USING (
        (select auth.uid()) = provider_id
        OR status = 'active'
    );

DROP POLICY IF EXISTS coupons_insert_own ON public.coupons;
CREATE POLICY coupons_insert_own
    ON public.coupons
    FOR INSERT
    TO authenticated
    WITH CHECK ((select auth.uid()) = provider_id);

DROP POLICY IF EXISTS coupons_update_own ON public.coupons;
CREATE POLICY coupons_update_own
    ON public.coupons
    FOR UPDATE
    TO authenticated
    USING ((select auth.uid()) = provider_id)
    WITH CHECK ((select auth.uid()) = provider_id);

DROP POLICY IF EXISTS coupons_delete_own ON public.coupons;
CREATE POLICY coupons_delete_own
    ON public.coupons
    FOR DELETE
    TO authenticated
    USING ((select auth.uid()) = provider_id AND has_been_activated = false);

-- Relación normalizada Cupón <-> Producto + Modalidad (Detalle / Mayor)
CREATE TABLE IF NOT EXISTS public.coupon_target_products (
    coupon_id UUID NOT NULL REFERENCES public.coupons(id) ON DELETE CASCADE,
    product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
    sale_type TEXT NOT NULL DEFAULT 'both' CHECK (sale_type IN ('retail', 'wholesale', 'both')),
    PRIMARY KEY (coupon_id, product_id, sale_type)
);

CREATE INDEX IF NOT EXISTS idx_coupon_target_products_product_id
    ON public.coupon_target_products (product_id);

ALTER TABLE public.coupon_target_products ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.coupon_target_products FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.coupon_target_products TO authenticated;
GRANT ALL ON public.coupon_target_products TO service_role;

DROP POLICY IF EXISTS coupon_target_products_select_authenticated ON public.coupon_target_products;
CREATE POLICY coupon_target_products_select_authenticated
    ON public.coupon_target_products
    FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.coupons c
            WHERE c.id = coupon_id
              AND (c.status = 'active' OR c.provider_id = (select auth.uid()))
        )
    );

DROP POLICY IF EXISTS coupon_target_products_insert_own ON public.coupon_target_products;
CREATE POLICY coupon_target_products_insert_own
    ON public.coupon_target_products
    FOR INSERT
    TO authenticated
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.coupons c
            WHERE c.id = coupon_id AND c.provider_id = (select auth.uid())
        )
    );

DROP POLICY IF EXISTS coupon_target_products_delete_own ON public.coupon_target_products;
CREATE POLICY coupon_target_products_delete_own
    ON public.coupon_target_products
    FOR DELETE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.coupons c
            WHERE c.id = coupon_id AND c.provider_id = (select auth.uid())
        )
    );

-- Billetera de cupones guardados/canjeados del comprador (pestaña Activos + Chat)
CREATE TABLE IF NOT EXISTS public.buyer_saved_coupons (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    buyer_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    coupon_id UUID NOT NULL REFERENCES public.coupons(id) ON DELETE CASCADE,
    source TEXT NOT NULL DEFAULT 'manual_code'
        CHECK (source IN ('manual_code', 'auto_audience', 'shared_link')),
    times_used INT NOT NULL DEFAULT 0 CHECK (times_used >= 0),
    is_redeemed BOOLEAN NOT NULL DEFAULT false,
    claimed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    last_used_at TIMESTAMPTZ NULL,
    UNIQUE (buyer_id, coupon_id)
);

CREATE INDEX IF NOT EXISTS idx_buyer_saved_coupons_buyer
    ON public.buyer_saved_coupons (buyer_id, claimed_at DESC);

CREATE INDEX IF NOT EXISTS idx_buyer_saved_coupons_coupon
    ON public.buyer_saved_coupons (coupon_id);

ALTER TABLE public.buyer_saved_coupons ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.buyer_saved_coupons FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.buyer_saved_coupons TO authenticated;
GRANT ALL ON public.buyer_saved_coupons TO service_role;

DROP POLICY IF EXISTS buyer_saved_coupons_select_own ON public.buyer_saved_coupons;
CREATE POLICY buyer_saved_coupons_select_own
    ON public.buyer_saved_coupons
    FOR SELECT
    TO authenticated
    USING ((select auth.uid()) = buyer_id);

DROP POLICY IF EXISTS buyer_saved_coupons_insert_own ON public.buyer_saved_coupons;
CREATE POLICY buyer_saved_coupons_insert_own
    ON public.buyer_saved_coupons
    FOR INSERT
    TO authenticated
    WITH CHECK ((select auth.uid()) = buyer_id);

DROP POLICY IF EXISTS buyer_saved_coupons_update_own ON public.buyer_saved_coupons;
CREATE POLICY buyer_saved_coupons_update_own
    ON public.buyer_saved_coupons
    FOR UPDATE
    TO authenticated
    USING ((select auth.uid()) = buyer_id)
    WITH CHECK ((select auth.uid()) = buyer_id);

DROP POLICY IF EXISTS buyer_saved_coupons_delete_own ON public.buyer_saved_coupons;
CREATE POLICY buyer_saved_coupons_delete_own
    ON public.buyer_saved_coupons
    FOR DELETE
    TO authenticated
    USING ((select auth.uid()) = buyer_id);

-- -----------------------------------------------------------------------------
-- 2. Conversaciones y Bloqueos Bidireccionales de Chat
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.chat_conversations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    buyer_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    provider_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    active_product_id UUID NULL REFERENCES public.products(id) ON DELETE SET NULL,
    active_negotiation_id UUID NULL,
    active_product_snapshot JSONB NULL,
    negotiation_status TEXT NOT NULL DEFAULT 'active'
        CHECK (negotiation_status IN ('active', 'cancelled', 'finalized')),
    has_pending_negotiation BOOLEAN NOT NULL DEFAULT false,
    cancellation_reason TEXT NULL,
    cancellation_comments TEXT NULL,
    cancelled_by_role TEXT NULL CHECK (cancelled_by_role IS NULL OR cancelled_by_role IN ('comprador', 'proveedor')),
    cancelled_at TIMESTAMPTZ NULL,
    reopened_by_trigger TEXT NULL
        CHECK (reopened_by_trigger IS NULL OR reopened_by_trigger IN ('buyer_new_negotiation', 'provider_product_offer')),
    reopened_at TIMESTAMPTZ NULL,
    last_message_preview TEXT NULL,
    last_message_at TIMESTAMPTZ NULL,
    unread_buyer INT NOT NULL DEFAULT 0 CHECK (unread_buyer >= 0),
    unread_provider INT NOT NULL DEFAULT 0 CHECK (unread_provider >= 0),
    deleted_by_buyer_at TIMESTAMPTZ NULL,
    deleted_by_provider_at TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (buyer_id, provider_id),
    CONSTRAINT chat_conversations_distinct_users CHECK (buyer_id <> provider_id)
);

CREATE INDEX IF NOT EXISTS idx_chat_conversations_buyer_recent
    ON public.chat_conversations (buyer_id, last_message_at DESC NULLS LAST)
    WHERE deleted_by_buyer_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_chat_conversations_provider_recent
    ON public.chat_conversations (provider_id, last_message_at DESC NULLS LAST)
    WHERE deleted_by_provider_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_chat_conversations_cancelled
    ON public.chat_conversations (provider_id, buyer_id)
    WHERE negotiation_status = 'cancelled';

CREATE INDEX IF NOT EXISTS idx_chat_conversations_active_product
    ON public.chat_conversations (active_product_id)
    WHERE active_product_id IS NOT NULL;

DROP TRIGGER IF EXISTS trg_chat_conversations_updated_at ON public.chat_conversations;
CREATE TRIGGER trg_chat_conversations_updated_at
    BEFORE UPDATE ON public.chat_conversations
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.chat_conversations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.chat_conversations FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON public.chat_conversations TO authenticated;
GRANT ALL ON public.chat_conversations TO service_role;

DROP POLICY IF EXISTS chat_conversations_select_participant ON public.chat_conversations;
CREATE POLICY chat_conversations_select_participant
    ON public.chat_conversations
    FOR SELECT
    TO authenticated
    USING ((select auth.uid()) = buyer_id OR (select auth.uid()) = provider_id);

DROP POLICY IF EXISTS chat_conversations_insert_participant ON public.chat_conversations;
CREATE POLICY chat_conversations_insert_participant
    ON public.chat_conversations
    FOR INSERT
    TO authenticated
    WITH CHECK ((select auth.uid()) = buyer_id OR (select auth.uid()) = provider_id);

DROP POLICY IF EXISTS chat_conversations_update_participant ON public.chat_conversations;
CREATE POLICY chat_conversations_update_participant
    ON public.chat_conversations
    FOR UPDATE
    TO authenticated
    USING ((select auth.uid()) = buyer_id OR (select auth.uid()) = provider_id)
    WITH CHECK ((select auth.uid()) = buyer_id OR (select auth.uid()) = provider_id);

CREATE TABLE IF NOT EXISTS public.user_chat_blocks (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    blocker_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    blocked_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    conversation_id UUID NULL REFERENCES public.chat_conversations(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (blocker_id, blocked_id),
    CONSTRAINT user_chat_blocks_no_self CHECK (blocker_id <> blocked_id)
);

CREATE INDEX IF NOT EXISTS idx_user_chat_blocks_blocked
    ON public.user_chat_blocks (blocked_id, blocker_id);

CREATE INDEX IF NOT EXISTS idx_user_chat_blocks_conversation
    ON public.user_chat_blocks (conversation_id)
    WHERE conversation_id IS NOT NULL;

ALTER TABLE public.user_chat_blocks ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_chat_blocks FROM PUBLIC, anon;
GRANT SELECT, INSERT, DELETE ON public.user_chat_blocks TO authenticated;
GRANT ALL ON public.user_chat_blocks TO service_role;

DROP POLICY IF EXISTS user_chat_blocks_select_involved ON public.user_chat_blocks;
CREATE POLICY user_chat_blocks_select_involved
    ON public.user_chat_blocks
    FOR SELECT
    TO authenticated
    USING ((select auth.uid()) = blocker_id OR (select auth.uid()) = blocked_id);

DROP POLICY IF EXISTS user_chat_blocks_insert_own ON public.user_chat_blocks;
CREATE POLICY user_chat_blocks_insert_own
    ON public.user_chat_blocks
    FOR INSERT
    TO authenticated
    WITH CHECK ((select auth.uid()) = blocker_id);

DROP POLICY IF EXISTS user_chat_blocks_delete_own ON public.user_chat_blocks;
CREATE POLICY user_chat_blocks_delete_own
    ON public.user_chat_blocks
    FOR DELETE
    TO authenticated
    USING ((select auth.uid()) = blocker_id);

-- -----------------------------------------------------------------------------
-- 3. Negociaciones Directas e Ítems (negotiations, negotiation_items)
-- -----------------------------------------------------------------------------
CREATE SEQUENCE IF NOT EXISTS private.negotiation_code_seq START 1;
CREATE SEQUENCE IF NOT EXISTS private.order_code_seq START 1;
REVOKE ALL ON SEQUENCE private.negotiation_code_seq, private.order_code_seq FROM PUBLIC, anon, authenticated;

CREATE TABLE IF NOT EXISTS public.negotiations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    negotiation_number TEXT UNIQUE NULL,
    conversation_id UUID NULL REFERENCES public.chat_conversations(id) ON DELETE SET NULL,
    buyer_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    provider_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    product_id UUID NULL REFERENCES public.products(id) ON DELETE SET NULL,
    sale_type TEXT NOT NULL DEFAULT 'retail' CHECK (sale_type IN ('retail', 'wholesale')),
    quality_tier TEXT NULL,
    applied_coupon_id UUID NULL REFERENCES public.coupons(id) ON DELETE SET NULL,
    coupon_code_snapshot TEXT NULL,
    coupon_description_snapshot TEXT NULL,
    status TEXT NOT NULL DEFAULT 'open' CHECK (status IN (
        'open', 'counter_offer', 'accepted', 'realized', 'completed', 'cancelled', 'rejected', 'expired'
    )),
    initial_price NUMERIC(12, 2) NOT NULL CHECK (initial_price >= 0),
    current_offer_price NUMERIC(12, 2) NOT NULL CHECK (current_offer_price >= 0),
    agreed_price NUMERIC(12, 2) NULL CHECK (agreed_price IS NULL OR agreed_price >= 0),
    quantity NUMERIC(12, 3) NOT NULL DEFAULT 1 CHECK (quantity > 0),
    unit_label TEXT NOT NULL DEFAULT 'LB',
    subtotal NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (subtotal >= 0),
    discount_amount NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),
    final_total NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (final_total >= 0),
    delivery_method TEXT NULL,
    payment_method TEXT NULL,
    payment_terms TEXT NULL,
    cancellation_reason TEXT NULL,
    cancellation_comments TEXT NULL,
    cancelled_by UUID NULL REFERENCES public.users(id) ON DELETE SET NULL,
    cancelled_by_role TEXT NULL CHECK (cancelled_by_role IS NULL OR cancelled_by_role IN ('comprador', 'proveedor')),
    cancelled_at TIMESTAMPTZ NULL,
    suggested_product_ids UUID[] NOT NULL DEFAULT '{}'::UUID[],
    has_buyer_review BOOLEAN NOT NULL DEFAULT false,
    buyer_review_submitted_at TIMESTAMPTZ NULL,
    is_provider_reply_completed BOOLEAN NOT NULL DEFAULT false,
    review_unlocked_at TIMESTAMPTZ NULL,
    pdf_url TEXT NULL,
    pdf_snapshot JSONB NULL,
    expires_at TIMESTAMPTZ NULL,
    accepted_at TIMESTAMPTZ NULL,
    realized_at TIMESTAMPTZ NULL,
    completed_at TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT negotiations_distinct_users CHECK (buyer_id <> provider_id),
    CONSTRAINT negotiations_cancellation_comments_check CHECK (
        cancellation_reason IS NULL
        OR cancellation_reason NOT IN ('Problemas con el proveedor', 'Otro (especificar)')
        OR (cancellation_comments IS NOT NULL AND char_length(trim(cancellation_comments)) BETWEEN 28 AND 500)
    )
);

CREATE INDEX IF NOT EXISTS idx_negotiations_buyer_created
    ON public.negotiations (buyer_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_negotiations_provider_created
    ON public.negotiations (provider_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_negotiations_conversation
    ON public.negotiations (conversation_id)
    WHERE conversation_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_negotiations_product
    ON public.negotiations (product_id)
    WHERE product_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_negotiations_applied_coupon_id
    ON public.negotiations (applied_coupon_id)
    WHERE applied_coupon_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_negotiations_cancelled_by
    ON public.negotiations (cancelled_by)
    WHERE cancelled_by IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_negotiations_status_provider
    ON public.negotiations (provider_id, status, realized_at DESC);

DROP TRIGGER IF EXISTS trg_negotiations_updated_at ON public.negotiations;
CREATE TRIGGER trg_negotiations_updated_at
    BEFORE UPDATE ON public.negotiations
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.negotiations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.negotiations FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON public.negotiations TO authenticated;
GRANT ALL ON public.negotiations TO service_role;

DROP POLICY IF EXISTS negotiations_select_participant ON public.negotiations;
CREATE POLICY negotiations_select_participant
    ON public.negotiations
    FOR SELECT
    TO authenticated
    USING ((select auth.uid()) = buyer_id OR (select auth.uid()) = provider_id);

DROP POLICY IF EXISTS negotiations_insert_participant ON public.negotiations;
CREATE POLICY negotiations_insert_participant
    ON public.negotiations
    FOR INSERT
    TO authenticated
    WITH CHECK ((select auth.uid()) = buyer_id OR (select auth.uid()) = provider_id);

DROP POLICY IF EXISTS negotiations_update_participant ON public.negotiations;
CREATE POLICY negotiations_update_participant
    ON public.negotiations
    FOR UPDATE
    TO authenticated
    USING ((select auth.uid()) = buyer_id OR (select auth.uid()) = provider_id)
    WITH CHECK ((select auth.uid()) = buyer_id OR (select auth.uid()) = provider_id);

-- FK diferida en chat_conversations.active_negotiation_id
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'chat_conversations_active_negotiation_id_fkey'
    ) THEN
        ALTER TABLE public.chat_conversations
            ADD CONSTRAINT chat_conversations_active_negotiation_id_fkey
            FOREIGN KEY (active_negotiation_id) REFERENCES public.negotiations(id) ON DELETE SET NULL;
    END IF;
END
$$;

CREATE INDEX IF NOT EXISTS idx_chat_conversations_active_negotiation
    ON public.chat_conversations (active_negotiation_id)
    WHERE active_negotiation_id IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.negotiation_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    negotiation_id UUID NOT NULL REFERENCES public.negotiations(id) ON DELETE CASCADE,
    product_id UUID NULL REFERENCES public.products(id) ON DELETE SET NULL,
    sku TEXT NULL,
    product_name TEXT NOT NULL,
    category TEXT NULL,
    quality_tier TEXT NULL,
    unit_label TEXT NOT NULL,
    quantity NUMERIC(12, 3) NOT NULL CHECK (quantity > 0),
    unit_price NUMERIC(12, 2) NOT NULL CHECK (unit_price >= 0),
    original_unit_price NUMERIC(12, 2) NOT NULL CHECK (original_unit_price >= 0),
    line_subtotal NUMERIC(12, 2) NOT NULL CHECK (line_subtotal >= 0),
    image_url TEXT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_negotiation_items_negotiation
    ON public.negotiation_items (negotiation_id);

CREATE INDEX IF NOT EXISTS idx_negotiation_items_product
    ON public.negotiation_items (product_id)
    WHERE product_id IS NOT NULL;

ALTER TABLE public.negotiation_items ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.negotiation_items FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.negotiation_items TO authenticated;
GRANT ALL ON public.negotiation_items TO service_role;

DROP POLICY IF EXISTS negotiation_items_select_participant ON public.negotiation_items;
CREATE POLICY negotiation_items_select_participant
    ON public.negotiation_items
    FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.negotiations n
            WHERE n.id = negotiation_id
              AND (n.buyer_id = (select auth.uid()) OR n.provider_id = (select auth.uid()))
        )
    );

DROP POLICY IF EXISTS negotiation_items_insert_participant ON public.negotiation_items;
CREATE POLICY negotiation_items_insert_participant
    ON public.negotiation_items
    FOR INSERT
    TO authenticated
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.negotiations n
            WHERE n.id = negotiation_id
              AND (n.buyer_id = (select auth.uid()) OR n.provider_id = (select auth.uid()))
        )
    );

DROP POLICY IF EXISTS negotiation_items_update_participant ON public.negotiation_items;
CREATE POLICY negotiation_items_update_participant
    ON public.negotiation_items
    FOR UPDATE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.negotiations n
            WHERE n.id = negotiation_id
              AND (n.buyer_id = (select auth.uid()) OR n.provider_id = (select auth.uid()))
        )
    )
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.negotiations n
            WHERE n.id = negotiation_id
              AND (n.buyer_id = (select auth.uid()) OR n.provider_id = (select auth.uid()))
        )
    );

DROP POLICY IF EXISTS negotiation_items_delete_participant ON public.negotiation_items;
CREATE POLICY negotiation_items_delete_participant
    ON public.negotiation_items
    FOR DELETE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.negotiations n
            WHERE n.id = negotiation_id
              AND (n.buyer_id = (select auth.uid()) OR n.provider_id = (select auth.uid()))
        )
    );

-- -----------------------------------------------------------------------------
-- 4. Mensajes de Chat y Ofertas de Negociación (chat_messages, negotiation_offers)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.chat_messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    conversation_id UUID NOT NULL REFERENCES public.chat_conversations(id) ON DELETE CASCADE,
    sender_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    sender_role TEXT NOT NULL CHECK (sender_role IN ('buyer', 'provider', 'system')),
    message_type TEXT NOT NULL DEFAULT 'text' CHECK (message_type IN (
        'text', 'image', 'proposal', 'live_request',
        'system_cancelled', 'system_reopened', 'system_finalized'
    )),
    body TEXT NULL,
    reply_to_message_id UUID NULL REFERENCES public.chat_messages(id) ON DELETE SET NULL,
    proposal_payload JSONB NULL,
    negotiation_offer_id UUID NULL,
    system_payload JSONB NULL,
    attachment_url TEXT NULL,
    attachment_storage_path TEXT NULL,
    attachment_mime_type TEXT NULL,
    attachment_is_live BOOLEAN NULL,
    attachment_verification_score SMALLINT NULL CHECK (
        attachment_verification_score IS NULL OR attachment_verification_score BETWEEN -100 AND 100
    ),
    attachment_verification_label TEXT NULL
        CHECK (attachment_verification_label IS NULL OR attachment_verification_label IN ('En Vivo', 'De Galería')),
    is_read BOOLEAN NOT NULL DEFAULT false,
    read_at TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_chat_messages_conv_created
    ON public.chat_messages (conversation_id, created_at DESC, id DESC);

CREATE INDEX IF NOT EXISTS idx_chat_messages_sender
    ON public.chat_messages (sender_id);

CREATE INDEX IF NOT EXISTS idx_chat_messages_reply_to
    ON public.chat_messages (reply_to_message_id)
    WHERE reply_to_message_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_chat_messages_unread
    ON public.chat_messages (conversation_id, sender_id)
    WHERE is_read = false;

ALTER TABLE public.chat_messages ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.chat_messages FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON public.chat_messages TO authenticated;
GRANT ALL ON public.chat_messages TO service_role;

DROP POLICY IF EXISTS chat_messages_select_participant ON public.chat_messages;
CREATE POLICY chat_messages_select_participant
    ON public.chat_messages
    FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.chat_conversations c
            WHERE c.id = conversation_id
              AND (c.buyer_id = (select auth.uid()) OR c.provider_id = (select auth.uid()))
        )
    );

-- RLS estricta: participante activo, chat no cancelado/finalizado y sin bloqueo bidireccional
DROP POLICY IF EXISTS chat_messages_insert_active_unblocked ON public.chat_messages;
CREATE POLICY chat_messages_insert_active_unblocked
    ON public.chat_messages
    FOR INSERT
    TO authenticated
    WITH CHECK (
        sender_id = (select auth.uid())
        AND EXISTS (
            SELECT 1
            FROM public.chat_conversations c
            WHERE c.id = conversation_id
              AND (c.buyer_id = (select auth.uid()) OR c.provider_id = (select auth.uid()))
              AND c.negotiation_status = 'active'
              AND NOT EXISTS (
                  SELECT 1
                  FROM public.user_chat_blocks b
                  WHERE (b.blocker_id = c.buyer_id AND b.blocked_id = c.provider_id)
                     OR (b.blocker_id = c.provider_id AND b.blocked_id = c.buyer_id)
              )
        )
    );

DROP POLICY IF EXISTS chat_messages_update_read_participant ON public.chat_messages;
CREATE POLICY chat_messages_update_read_participant
    ON public.chat_messages
    FOR UPDATE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.chat_conversations c
            WHERE c.id = conversation_id
              AND (c.buyer_id = (select auth.uid()) OR c.provider_id = (select auth.uid()))
        )
    )
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.chat_conversations c
            WHERE c.id = conversation_id
              AND (c.buyer_id = (select auth.uid()) OR c.provider_id = (select auth.uid()))
        )
    );

-- Trigger ligero para sincronizar last_message_at, preview y contadores unread
CREATE OR REPLACE FUNCTION private.sync_conversation_on_message()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_preview TEXT;
BEGIN
    v_preview := CASE
        WHEN NEW.message_type = 'image' THEN '📷 Foto adjunta'
        WHEN NEW.message_type = 'proposal' THEN '🤝 Nueva propuesta de negociación'
        WHEN NEW.message_type = 'live_request' THEN '📸 Solicitud de foto en vivo'
        WHEN NEW.message_type = 'system_cancelled' THEN '❌ Negociación cancelada'
        WHEN NEW.message_type = 'system_reopened' THEN '🔄 Conversación reabierta'
        WHEN NEW.message_type = 'system_finalized' THEN '✅ Negociación finalizada'
        ELSE left(COALESCE(NEW.body, ''), 120)
    END;

    UPDATE public.chat_conversations c
    SET
        last_message_at = NEW.created_at,
        last_message_preview = v_preview,
        unread_buyer = CASE
            WHEN NEW.sender_id = c.provider_id AND NEW.sender_role <> 'system' THEN c.unread_buyer + 1
            ELSE c.unread_buyer
        END,
        unread_provider = CASE
            WHEN NEW.sender_id = c.buyer_id AND NEW.sender_role <> 'system' THEN c.unread_provider + 1
            ELSE c.unread_provider
        END,
        deleted_by_buyer_at = CASE WHEN NEW.sender_id = c.provider_id THEN NULL ELSE c.deleted_by_buyer_at END,
        deleted_by_provider_at = CASE WHEN NEW.sender_id = c.buyer_id THEN NULL ELSE c.deleted_by_provider_at END,
        updated_at = now()
    WHERE c.id = NEW.conversation_id;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.sync_conversation_on_message() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_chat_messages_sync_conversation ON public.chat_messages;
CREATE TRIGGER trg_chat_messages_sync_conversation
    AFTER INSERT ON public.chat_messages
    FOR EACH ROW EXECUTE FUNCTION private.sync_conversation_on_message();

-- Tabla de ofertas y contraofertas estructuradas
CREATE TABLE IF NOT EXISTS public.negotiation_offers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    negotiation_id UUID NOT NULL REFERENCES public.negotiations(id) ON DELETE CASCADE,
    chat_message_id UUID NULL REFERENCES public.chat_messages(id) ON DELETE SET NULL,
    sender_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    sender_role TEXT NOT NULL CHECK (sender_role IN ('buyer', 'provider')),
    product_id UUID NULL REFERENCES public.products(id) ON DELETE SET NULL,
    is_provider_product_offer BOOLEAN NOT NULL DEFAULT false,
    proposed_price NUMERIC(12, 2) NOT NULL CHECK (proposed_price > 0),
    original_price NUMERIC(12, 2) NOT NULL CHECK (original_price >= 0),
    proposed_quantity NUMERIC(12, 3) NOT NULL CHECK (proposed_quantity > 0),
    unit_label TEXT NOT NULL DEFAULT 'LB',
    discount_pct NUMERIC(6, 2) NOT NULL DEFAULT 0,
    total_amount NUMERIC(12, 2) NOT NULL CHECK (total_amount >= 0),
    note TEXT NULL,
    status TEXT NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'accepted', 'rejected', 'cancelled')),
    responded_by UUID NULL REFERENCES public.users(id) ON DELETE SET NULL,
    responded_at TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_negotiation_offers_negotiation
    ON public.negotiation_offers (negotiation_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_negotiation_offers_chat_message
    ON public.negotiation_offers (chat_message_id)
    WHERE chat_message_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_negotiation_offers_sender
    ON public.negotiation_offers (sender_id);

CREATE INDEX IF NOT EXISTS idx_negotiation_offers_product
    ON public.negotiation_offers (product_id)
    WHERE product_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_negotiation_offers_responded_by
    ON public.negotiation_offers (responded_by)
    WHERE responded_by IS NOT NULL;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'chat_messages_negotiation_offer_id_fkey'
    ) THEN
        ALTER TABLE public.chat_messages
            ADD CONSTRAINT chat_messages_negotiation_offer_id_fkey
            FOREIGN KEY (negotiation_offer_id) REFERENCES public.negotiation_offers(id) ON DELETE SET NULL;
    END IF;
END
$$;

CREATE INDEX IF NOT EXISTS idx_chat_messages_negotiation_offer
    ON public.chat_messages (negotiation_offer_id)
    WHERE negotiation_offer_id IS NOT NULL;

ALTER TABLE public.negotiation_offers ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.negotiation_offers FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON public.negotiation_offers TO authenticated;
GRANT ALL ON public.negotiation_offers TO service_role;

DROP POLICY IF EXISTS negotiation_offers_select_participant ON public.negotiation_offers;
CREATE POLICY negotiation_offers_select_participant
    ON public.negotiation_offers
    FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.negotiations n
            WHERE n.id = negotiation_id
              AND (n.buyer_id = (select auth.uid()) OR n.provider_id = (select auth.uid()))
        )
    );

DROP POLICY IF EXISTS negotiation_offers_insert_participant ON public.negotiation_offers;
CREATE POLICY negotiation_offers_insert_participant
    ON public.negotiation_offers
    FOR INSERT
    TO authenticated
    WITH CHECK (
        sender_id = (select auth.uid())
        AND EXISTS (
            SELECT 1 FROM public.negotiations n
            WHERE n.id = negotiation_id
              AND (n.buyer_id = (select auth.uid()) OR n.provider_id = (select auth.uid()))
        )
    );

DROP POLICY IF EXISTS negotiation_offers_update_participant ON public.negotiation_offers;
CREATE POLICY negotiation_offers_update_participant
    ON public.negotiation_offers
    FOR UPDATE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.negotiations n
            WHERE n.id = negotiation_id
              AND (n.buyer_id = (select auth.uid()) OR n.provider_id = (select auth.uid()))
        )
    )
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.negotiations n
            WHERE n.id = negotiation_id
              AND (n.buyer_id = (select auth.uid()) OR n.provider_id = (select auth.uid()))
        )
    );

-- -----------------------------------------------------------------------------
-- 5. Pedidos, Ítems de Pedido, Redenciones de Cupones y Logs de Atención (SLA)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.orders (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_code TEXT UNIQUE NOT NULL,
    invoice_number TEXT UNIQUE NULL,
    buyer_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    provider_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    negotiation_id UUID NULL REFERENCES public.negotiations(id) ON DELETE SET NULL,
    coupon_id UUID NULL REFERENCES public.coupons(id) ON DELETE SET NULL,
    subtotal NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (subtotal >= 0),
    discount_total NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (discount_total >= 0),
    delivery_fee NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (delivery_fee >= 0),
    total_amount NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (total_amount >= 0),
    payment_method TEXT NULL,
    delivery_method TEXT NULL,
    shipping_address TEXT NULL,
    buyer_province TEXT NULL,
    provider_province TEXT NULL,
    provider_address TEXT NULL,
    provider_phone TEXT NULL,
    cancel_reason TEXT NULL,
    notes TEXT NULL,
    status TEXT NOT NULL DEFAULT 'confirmed'
        CHECK (status IN ('pending', 'confirmed', 'in_transit', 'delivered', 'completed', 'cancelled')),
    negotiation_stage TEXT NOT NULL DEFAULT 'realizada'
        CHECK (negotiation_stage IN ('realizada', 'completada')),
    has_buyer_review BOOLEAN NOT NULL DEFAULT false,
    review_unlocked_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    pdf_url TEXT NULL,
    pdf_snapshot JSONB NULL,
    completed_at TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_orders_buyer_created
    ON public.orders (buyer_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_orders_provider_created
    ON public.orders (provider_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_orders_negotiation
    ON public.orders (negotiation_id)
    WHERE negotiation_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_orders_coupon
    ON public.orders (coupon_id)
    WHERE coupon_id IS NOT NULL;

DROP TRIGGER IF EXISTS trg_orders_updated_at ON public.orders;
CREATE TRIGGER trg_orders_updated_at
    BEFORE UPDATE ON public.orders
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.orders FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON public.orders TO authenticated;
GRANT ALL ON public.orders TO service_role;

DROP POLICY IF EXISTS orders_select_participant ON public.orders;
CREATE POLICY orders_select_participant
    ON public.orders
    FOR SELECT
    TO authenticated
    USING ((select auth.uid()) = buyer_id OR (select auth.uid()) = provider_id);

DROP POLICY IF EXISTS orders_insert_participant ON public.orders;
CREATE POLICY orders_insert_participant
    ON public.orders
    FOR INSERT
    TO authenticated
    WITH CHECK ((select auth.uid()) = buyer_id OR (select auth.uid()) = provider_id);

DROP POLICY IF EXISTS orders_update_participant ON public.orders;
CREATE POLICY orders_update_participant
    ON public.orders
    FOR UPDATE
    TO authenticated
    USING ((select auth.uid()) = buyer_id OR (select auth.uid()) = provider_id)
    WITH CHECK ((select auth.uid()) = buyer_id OR (select auth.uid()) = provider_id);

CREATE TABLE IF NOT EXISTS public.order_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
    product_id UUID NULL REFERENCES public.products(id) ON DELETE SET NULL,
    sku TEXT NULL,
    product_name TEXT NOT NULL,
    quality_tier TEXT NULL,
    unit_label TEXT NOT NULL DEFAULT 'LB',
    is_wholesale BOOLEAN NOT NULL DEFAULT false,
    quantity NUMERIC(12, 3) NOT NULL CHECK (quantity > 0),
    unit_price NUMERIC(12, 2) NOT NULL CHECK (unit_price >= 0),
    original_unit_price NUMERIC(12, 2) NULL CHECK (original_unit_price IS NULL OR original_unit_price >= 0),
    line_total NUMERIC(12, 2) NOT NULL CHECK (line_total >= 0),
    image_url_snapshot TEXT NULL
);

CREATE INDEX IF NOT EXISTS idx_order_items_order
    ON public.order_items (order_id);

CREATE INDEX IF NOT EXISTS idx_order_items_product
    ON public.order_items (product_id)
    WHERE product_id IS NOT NULL;

ALTER TABLE public.order_items ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.order_items FROM PUBLIC, anon;
GRANT SELECT, INSERT ON public.order_items TO authenticated;
GRANT ALL ON public.order_items TO service_role;

DROP POLICY IF EXISTS order_items_select_participant ON public.order_items;
CREATE POLICY order_items_select_participant
    ON public.order_items
    FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.orders o
            WHERE o.id = order_id
              AND (o.buyer_id = (select auth.uid()) OR o.provider_id = (select auth.uid()))
        )
    );

DROP POLICY IF EXISTS order_items_insert_participant ON public.order_items;
CREATE POLICY order_items_insert_participant
    ON public.order_items
    FOR INSERT
    TO authenticated
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.orders o
            WHERE o.id = order_id
              AND (o.buyer_id = (select auth.uid()) OR o.provider_id = (select auth.uid()))
        )
    );

CREATE TABLE IF NOT EXISTS public.coupon_redemptions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    coupon_id UUID NOT NULL REFERENCES public.coupons(id) ON DELETE CASCADE,
    buyer_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    order_id UUID NULL REFERENCES public.orders(id) ON DELETE SET NULL,
    negotiation_id UUID NULL REFERENCES public.negotiations(id) ON DELETE SET NULL,
    coupon_code_snapshot TEXT NOT NULL,
    coupon_title_snapshot TEXT NOT NULL,
    category_snapshot TEXT NOT NULL DEFAULT 'GENERAL',
    discount_label_snapshot TEXT NOT NULL DEFAULT '',
    provider_name_snapshot TEXT NOT NULL DEFAULT '',
    discount_amount NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),
    order_amount NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (order_amount >= 0),
    product_details JSONB NOT NULL DEFAULT '[]'::jsonb,
    is_expired BOOLEAN NOT NULL DEFAULT false,
    used_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_coupon_redemptions_coupon
    ON public.coupon_redemptions (coupon_id, used_at DESC);

CREATE INDEX IF NOT EXISTS idx_coupon_redemptions_buyer
    ON public.coupon_redemptions (buyer_id, used_at DESC);

CREATE INDEX IF NOT EXISTS idx_coupon_redemptions_order
    ON public.coupon_redemptions (order_id)
    WHERE order_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_coupon_redemptions_negotiation
    ON public.coupon_redemptions (negotiation_id)
    WHERE negotiation_id IS NOT NULL;

ALTER TABLE public.coupon_redemptions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.coupon_redemptions FROM PUBLIC, anon;
GRANT SELECT ON public.coupon_redemptions TO authenticated;
GRANT ALL ON public.coupon_redemptions TO service_role;

DROP POLICY IF EXISTS coupon_redemptions_select_involved ON public.coupon_redemptions;
CREATE POLICY coupon_redemptions_select_involved
    ON public.coupon_redemptions
    FOR SELECT
    TO authenticated
    USING (
        (select auth.uid()) = buyer_id
        OR EXISTS (
            SELECT 1 FROM public.coupons c
            WHERE c.id = coupon_id AND c.provider_id = (select auth.uid())
        )
    );

CREATE TABLE IF NOT EXISTS public.provider_attention_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    provider_id UUID NOT NULL REFERENCES public.provider_profiles(user_id) ON DELETE CASCADE,
    conversation_id UUID NOT NULL REFERENCES public.chat_conversations(id) ON DELETE CASCADE,
    buyer_message_id UUID NULL REFERENCES public.chat_messages(id) ON DELETE SET NULL,
    buyer_message_at TIMESTAMPTZ NOT NULL,
    provider_first_reply_at TIMESTAMPTZ NULL,
    effective_response_minutes INT NULL CHECK (effective_response_minutes IS NULL OR effective_response_minutes >= 0),
    speed_points SMALLINT NULL CHECK (speed_points IS NULL OR speed_points BETWEEN 0 AND 100),
    was_answered BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_provider_attention_logs_provider_recent
    ON public.provider_attention_logs (provider_id, buyer_message_at DESC);

CREATE INDEX IF NOT EXISTS idx_provider_attention_logs_conversation
    ON public.provider_attention_logs (conversation_id);

CREATE INDEX IF NOT EXISTS idx_provider_attention_logs_buyer_message
    ON public.provider_attention_logs (buyer_message_id)
    WHERE buyer_message_id IS NOT NULL;

ALTER TABLE public.provider_attention_logs ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.provider_attention_logs FROM PUBLIC, anon;
GRANT SELECT ON public.provider_attention_logs TO authenticated;
GRANT ALL ON public.provider_attention_logs TO service_role;

DROP POLICY IF EXISTS provider_attention_logs_select_own ON public.provider_attention_logs;
CREATE POLICY provider_attention_logs_select_own
    ON public.provider_attention_logs
    FOR SELECT
    TO authenticated
    USING ((select auth.uid()) = provider_id);
