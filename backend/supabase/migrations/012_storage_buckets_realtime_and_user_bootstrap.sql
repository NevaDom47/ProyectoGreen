-- =============================================================================
-- El Mercadito (app_mercadito) — Migración 012: Storage Buckets + RLS,
-- Publicación Supabase Realtime y Bootstrap Automático de Tablas Auxiliares
-- Motor: Supabase PostgreSQL 17
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Buckets de Supabase Storage (5 nuevos + user-media ya desplegado)
-- -----------------------------------------------------------------------------
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES
    ('product-media', 'product-media', true, 5242880,
     ARRAY['image/jpeg', 'image/png', 'image/webp', 'video/mp4']),
    ('chat-media', 'chat-media', false, 5242880,
     ARRAY['image/jpeg', 'image/png', 'image/webp']),
    ('negotiation-pdfs', 'negotiation-pdfs', false, 2097152,
     ARRAY['application/pdf']),
    ('provider-verifications', 'provider-verifications', false, 5242880,
     ARRAY['image/jpeg', 'image/png', 'image/webp']),
    ('review-media', 'review-media', true, 3145728,
     ARRAY['image/jpeg', 'image/png', 'image/webp'])
ON CONFLICT (id) DO UPDATE SET
    public = EXCLUDED.public,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

-- Políticas Storage: product-media ({provider_uid}/{product_id}/archivo)
DROP POLICY IF EXISTS product_media_public_read ON storage.objects;
CREATE POLICY product_media_public_read
    ON storage.objects FOR SELECT TO public
    USING (bucket_id = 'product-media');

DROP POLICY IF EXISTS product_media_owner_insert ON storage.objects;
CREATE POLICY product_media_owner_insert
    ON storage.objects FOR INSERT TO authenticated
    WITH CHECK (
        bucket_id = 'product-media'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
        AND EXISTS (SELECT 1 FROM public.provider_profiles pp WHERE pp.user_id = (select auth.uid()))
    );

DROP POLICY IF EXISTS product_media_owner_update ON storage.objects;
CREATE POLICY product_media_owner_update
    ON storage.objects FOR UPDATE TO authenticated
    USING (
        bucket_id = 'product-media'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
    )
    WITH CHECK (
        bucket_id = 'product-media'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
    );

DROP POLICY IF EXISTS product_media_owner_delete ON storage.objects;
CREATE POLICY product_media_owner_delete
    ON storage.objects FOR DELETE TO authenticated
    USING (
        bucket_id = 'product-media'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
    );

-- Políticas Storage: chat-media (PRIVADO: {conversation_id}/{sender_uid}/archivo)
DROP POLICY IF EXISTS chat_media_participant_read ON storage.objects;
CREATE POLICY chat_media_participant_read
    ON storage.objects FOR SELECT TO authenticated
    USING (
        bucket_id = 'chat-media'
        AND EXISTS (
            SELECT 1 FROM public.chat_conversations c
            WHERE c.id::text = (storage.foldername(name))[1]
              AND (c.buyer_id = (select auth.uid()) OR c.provider_id = (select auth.uid()))
        )
    );

DROP POLICY IF EXISTS chat_media_participant_insert ON storage.objects;
CREATE POLICY chat_media_participant_insert
    ON storage.objects FOR INSERT TO authenticated
    WITH CHECK (
        bucket_id = 'chat-media'
        AND (storage.foldername(name))[2] = (select auth.uid())::text
        AND EXISTS (
            SELECT 1 FROM public.chat_conversations c
            WHERE c.id::text = (storage.foldername(name))[1]
              AND (c.buyer_id = (select auth.uid()) OR c.provider_id = (select auth.uid()))
              AND c.negotiation_status = 'active'
              AND NOT EXISTS (
                  SELECT 1 FROM public.user_chat_blocks b
                  WHERE (b.blocker_id = c.buyer_id AND b.blocked_id = c.provider_id)
                     OR (b.blocker_id = c.provider_id AND b.blocked_id = c.buyer_id)
              )
        )
    );

DROP POLICY IF EXISTS chat_media_sender_delete ON storage.objects;
CREATE POLICY chat_media_sender_delete
    ON storage.objects FOR DELETE TO authenticated
    USING (
        bucket_id = 'chat-media'
        AND (storage.foldername(name))[2] = (select auth.uid())::text
    );

-- Políticas Storage: negotiation-pdfs (PRIVADO: {negotiation_id}/archivo.pdf)
DROP POLICY IF EXISTS negotiation_pdfs_participant_read ON storage.objects;
CREATE POLICY negotiation_pdfs_participant_read
    ON storage.objects FOR SELECT TO authenticated
    USING (
        bucket_id = 'negotiation-pdfs'
        AND EXISTS (
            SELECT 1 FROM public.negotiations n
            WHERE n.id::text = (storage.foldername(name))[1]
              AND (n.buyer_id = (select auth.uid()) OR n.provider_id = (select auth.uid()))
        )
    );

DROP POLICY IF EXISTS negotiation_pdfs_buyer_insert ON storage.objects;
CREATE POLICY negotiation_pdfs_buyer_insert
    ON storage.objects FOR INSERT TO authenticated
    WITH CHECK (
        bucket_id = 'negotiation-pdfs'
        AND EXISTS (
            SELECT 1 FROM public.negotiations n
            WHERE n.id::text = (storage.foldername(name))[1]
              AND n.buyer_id = (select auth.uid())
        )
    );

DROP POLICY IF EXISTS negotiation_pdfs_buyer_update ON storage.objects;
CREATE POLICY negotiation_pdfs_buyer_update
    ON storage.objects FOR UPDATE TO authenticated
    USING (
        bucket_id = 'negotiation-pdfs'
        AND EXISTS (
            SELECT 1 FROM public.negotiations n
            WHERE n.id::text = (storage.foldername(name))[1]
              AND n.buyer_id = (select auth.uid())
        )
    )
    WITH CHECK (
        bucket_id = 'negotiation-pdfs'
        AND EXISTS (
            SELECT 1 FROM public.negotiations n
            WHERE n.id::text = (storage.foldername(name))[1]
              AND n.buyer_id = (select auth.uid())
        )
    );

-- Políticas Storage: provider-verifications (PRIVADO DGII/RNC: {provider_uid}/archivo)
DROP POLICY IF EXISTS provider_verifications_owner_read ON storage.objects;
CREATE POLICY provider_verifications_owner_read
    ON storage.objects FOR SELECT TO authenticated
    USING (
        bucket_id = 'provider-verifications'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
    );

DROP POLICY IF EXISTS provider_verifications_owner_insert ON storage.objects;
CREATE POLICY provider_verifications_owner_insert
    ON storage.objects FOR INSERT TO authenticated
    WITH CHECK (
        bucket_id = 'provider-verifications'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
    );

DROP POLICY IF EXISTS provider_verifications_owner_update ON storage.objects;
CREATE POLICY provider_verifications_owner_update
    ON storage.objects FOR UPDATE TO authenticated
    USING (
        bucket_id = 'provider-verifications'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
    )
    WITH CHECK (
        bucket_id = 'provider-verifications'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
    );

DROP POLICY IF EXISTS provider_verifications_owner_delete ON storage.objects;
CREATE POLICY provider_verifications_owner_delete
    ON storage.objects FOR DELETE TO authenticated
    USING (
        bucket_id = 'provider-verifications'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
    );

-- Políticas Storage: review-media ({buyer_uid}/archivo)
DROP POLICY IF EXISTS review_media_public_read ON storage.objects;
CREATE POLICY review_media_public_read
    ON storage.objects FOR SELECT TO public
    USING (bucket_id = 'review-media');

DROP POLICY IF EXISTS review_media_owner_insert ON storage.objects;
CREATE POLICY review_media_owner_insert
    ON storage.objects FOR INSERT TO authenticated
    WITH CHECK (
        bucket_id = 'review-media'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
    );

DROP POLICY IF EXISTS review_media_owner_update ON storage.objects;
CREATE POLICY review_media_owner_update
    ON storage.objects FOR UPDATE TO authenticated
    USING (
        bucket_id = 'review-media'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
    )
    WITH CHECK (
        bucket_id = 'review-media'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
    );

DROP POLICY IF EXISTS review_media_owner_delete ON storage.objects;
CREATE POLICY review_media_owner_delete
    ON storage.objects FOR DELETE TO authenticated
    USING (
        bucket_id = 'review-media'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
    );

-- -----------------------------------------------------------------------------
-- 2. Bootstrap Automático de Registros Auxiliares por Usuario + Backfill
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.bootstrap_user_auxiliary_rows()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    INSERT INTO public.user_privacy_settings (user_id) VALUES (NEW.id) ON CONFLICT (user_id) DO NOTHING;
    INSERT INTO public.user_preferences (user_id) VALUES (NEW.id) ON CONFLICT (user_id) DO NOTHING;
    INSERT INTO public.notification_preferences (user_id) VALUES (NEW.id) ON CONFLICT (user_id) DO NOTHING;
    INSERT INTO public.user_gamification_stats (user_id) VALUES (NEW.id) ON CONFLICT (user_id) DO NOTHING;
    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.bootstrap_user_auxiliary_rows() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_users_bootstrap_auxiliary ON public.users;
CREATE TRIGGER trg_users_bootstrap_auxiliary
    AFTER INSERT ON public.users
    FOR EACH ROW EXECUTE FUNCTION private.bootstrap_user_auxiliary_rows();

-- Backfill seguro para los usuarios existentes en public.users
INSERT INTO public.user_privacy_settings (user_id)
SELECT id FROM public.users ON CONFLICT (user_id) DO NOTHING;

INSERT INTO public.user_preferences (user_id)
SELECT id FROM public.users ON CONFLICT (user_id) DO NOTHING;

INSERT INTO public.notification_preferences (user_id)
SELECT id FROM public.users ON CONFLICT (user_id) DO NOTHING;

INSERT INTO public.user_gamification_stats (user_id)
SELECT id FROM public.users ON CONFLICT (user_id) DO NOTHING;

-- -----------------------------------------------------------------------------
-- 3. Publicación Supabase Realtime (Chat, Propuestas, Ofertas Relámpago, Notificaciones)
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_tbl TEXT;
    v_tables TEXT[] := ARRAY[
        'chat_messages',
        'chat_conversations',
        'negotiation_offers',
        'flash_offers',
        'notifications'
    ];
BEGIN
    FOREACH v_tbl IN ARRAY v_tables LOOP
        IF NOT EXISTS (
            SELECT 1
            FROM pg_publication_tables
            WHERE pubname = 'supabase_realtime'
              AND schemaname = 'public'
              AND tablename = v_tbl
        ) THEN
            EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', v_tbl);
        END IF;
    END LOOP;
END
$$;
