-- =============================================================================
-- El Mercadito (app_mercadito) — Migración 005: Onboarding de Primer Ingreso,
-- Persistencia de Tutoriales Vistos, Horarios de Proveedor y Storage de Perfil
-- Motor: Supabase PostgreSQL 17
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Columnas adicionales en public.users para control de onboarding y tutoriales
-- -----------------------------------------------------------------------------
ALTER TABLE public.users
    ADD COLUMN IF NOT EXISTS has_seen_welcome BOOLEAN NOT NULL DEFAULT false,
    ADD COLUMN IF NOT EXISTS onboarding_completed_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS completed_tutorials TEXT[] NOT NULL DEFAULT '{}'::TEXT[];

-- -----------------------------------------------------------------------------
-- 2. Secuencias privadas y generador de public_code (BUY-XXXXXXXX / PROV-XXXXXXXX)
-- -----------------------------------------------------------------------------
CREATE SEQUENCE IF NOT EXISTS private.buyer_code_seq START 1;
CREATE SEQUENCE IF NOT EXISTS private.provider_code_seq START 1;

REVOKE ALL ON SEQUENCE private.buyer_code_seq, private.provider_code_seq FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.next_public_code(p_role TEXT)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_role TEXT := lower(trim(COALESCE(p_role, 'comprador')));
    v_seq BIGINT;
BEGIN
    IF v_role = 'proveedor' THEN
        v_seq := nextval('private.provider_code_seq');
        RETURN 'PROV-' || lpad(v_seq::TEXT, 8, '0');
    END IF;

    v_seq := nextval('private.buyer_code_seq');
    RETURN 'BUY-' || lpad(v_seq::TEXT, 8, '0');
END;
$$;

REVOKE ALL ON FUNCTION private.next_public_code(TEXT) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.assign_public_code_on_role()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF NEW.public_code IS NULL AND NEW.role IN ('comprador', 'proveedor') THEN
        NEW.public_code := private.next_public_code(NEW.role);
    END IF;
    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.assign_public_code_on_role() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_users_assign_public_code ON public.users;
CREATE TRIGGER trg_users_assign_public_code
    BEFORE INSERT OR UPDATE OF role ON public.users
    FOR EACH ROW EXECUTE FUNCTION private.assign_public_code_on_role();

-- -----------------------------------------------------------------------------
-- 3. Tabla public.provider_schedules (Bloque 1 de DesarrolloDB.md)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.provider_schedules (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    provider_id UUID NOT NULL REFERENCES public.provider_profiles(user_id) ON DELETE CASCADE,
    day_of_week SMALLINT NOT NULL CHECK (day_of_week BETWEEN 1 AND 7),
    day_name TEXT NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT true,
    open_time TIME NOT NULL DEFAULT '08:00',
    close_time TIME NOT NULL DEFAULT '18:00',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (provider_id, day_of_week)
);

DROP TRIGGER IF EXISTS trg_provider_schedules_updated_at ON public.provider_schedules;
CREATE TRIGGER trg_provider_schedules_updated_at
    BEFORE UPDATE ON public.provider_schedules
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.provider_schedules ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.provider_schedules FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.provider_schedules TO authenticated;

DROP POLICY IF EXISTS provider_schedules_select_own ON public.provider_schedules;
CREATE POLICY provider_schedules_select_own
    ON public.provider_schedules
    FOR SELECT
    TO authenticated
    USING ((select auth.uid()) = provider_id);

DROP POLICY IF EXISTS provider_schedules_insert_own ON public.provider_schedules;
CREATE POLICY provider_schedules_insert_own
    ON public.provider_schedules
    FOR INSERT
    TO authenticated
    WITH CHECK ((select auth.uid()) = provider_id);

DROP POLICY IF EXISTS provider_schedules_update_own ON public.provider_schedules;
CREATE POLICY provider_schedules_update_own
    ON public.provider_schedules
    FOR UPDATE
    TO authenticated
    USING ((select auth.uid()) = provider_id)
    WITH CHECK ((select auth.uid()) = provider_id);

DROP POLICY IF EXISTS provider_schedules_delete_own ON public.provider_schedules;
CREATE POLICY provider_schedules_delete_own
    ON public.provider_schedules
    FOR DELETE
    TO authenticated
    USING ((select auth.uid()) = provider_id);

-- -----------------------------------------------------------------------------
-- 4. RPCs atómicas para tutoriales y finalización de onboarding Comprador / Proveedor
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.mark_tutorials_seen_batch(p_tutorial_keys TEXT[])
RETURNS TIMESTAMPTZ
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_allowed CONSTANT TEXT[] := ARRAY[
        'nav',
        'add_product',
        'tasks',
        'negotiations',
        'coupons_manager',
        'flash_offers_manager',
        'market_analysis'
    ];
    v_existing TEXT[];
    v_merged TEXT[];
    v_updated_at TIMESTAMPTZ;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    SELECT COALESCE(u.completed_tutorials, '{}'::TEXT[]), u.updated_at
    INTO v_existing, v_updated_at
    FROM public.users u
    WHERE u.id = v_uid;

    SELECT COALESCE(array_agg(DISTINCT k ORDER BY k), '{}'::TEXT[])
    INTO v_merged
    FROM unnest(
        COALESCE(v_existing, '{}'::TEXT[]) || COALESCE(p_tutorial_keys, '{}'::TEXT[])
    ) AS k
    WHERE k = ANY(v_allowed);

    IF v_merged IS DISTINCT FROM COALESCE(v_existing, '{}'::TEXT[]) THEN
        UPDATE public.users
        SET
            completed_tutorials = v_merged,
            updated_at = now()
        WHERE id = v_uid
        RETURNING updated_at INTO v_updated_at;
    END IF;

    RETURN v_updated_at;
END;
$$;

REVOKE ALL ON FUNCTION public.mark_tutorials_seen_batch(TEXT[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_tutorials_seen_batch(TEXT[]) TO authenticated;

CREATE OR REPLACE FUNCTION public.complete_buyer_onboarding(
    p_full_name TEXT,
    p_phone TEXT,
    p_country TEXT,
    p_state_province TEXT,
    p_street_address TEXT DEFAULT '',
    p_profile_picture_url TEXT DEFAULT NULL,
    p_birth_date DATE DEFAULT NULL,
    p_has_adult_consent BOOLEAN DEFAULT NULL
)
RETURNS TABLE (
    public_code TEXT,
    updated_at TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_next_code TEXT;
    v_result_updated_at TIMESTAMPTZ;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    UPDATE public.users u
    SET
        full_name = NULLIF(trim(COALESCE(p_full_name, '')), ''),
        phone = NULLIF(trim(COALESCE(p_phone, '')), ''),
        country = NULLIF(trim(COALESCE(p_country, '')), ''),
        state_province = NULLIF(trim(COALESCE(p_state_province, '')), ''),
        street_address = COALESCE(trim(p_street_address), ''),
        profile_picture_url = COALESCE(NULLIF(trim(COALESCE(p_profile_picture_url, '')), ''), u.profile_picture_url),
        role = 'comprador',
        has_seen_welcome = true,
        has_accepted_terms = true,
        terms_accepted_at = COALESCE(u.terms_accepted_at, now()),
        privacy_accepted_at = COALESCE(u.privacy_accepted_at, now()),
        birth_date = COALESCE(p_birth_date, u.birth_date),
        has_adult_consent = COALESCE(p_has_adult_consent, u.has_adult_consent),
        onboarding_completed_at = COALESCE(u.onboarding_completed_at, now()),
        updated_at = now()
    WHERE u.id = v_uid
    RETURNING u.public_code, u.updated_at INTO v_next_code, v_result_updated_at;

    INSERT INTO public.buyer_profiles (user_id, is_onboarded)
    VALUES (v_uid, true)
    ON CONFLICT (user_id) DO UPDATE SET
        is_onboarded = true,
        updated_at = now();

    RETURN QUERY SELECT v_next_code, v_result_updated_at;
END;
$$;

REVOKE ALL ON FUNCTION public.complete_buyer_onboarding(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, DATE, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_buyer_onboarding(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, DATE, BOOLEAN) TO authenticated;

CREATE OR REPLACE FUNCTION public.complete_provider_onboarding(
    p_commercial_name TEXT,
    p_phone TEXT,
    p_specialty TEXT,
    p_sales_type TEXT,
    p_business_description TEXT,
    p_country TEXT,
    p_state_province TEXT,
    p_street_address TEXT,
    p_weekly_schedule JSONB DEFAULT '[]'::jsonb,
    p_profile_picture_url TEXT DEFAULT NULL,
    p_banner_picture_url TEXT DEFAULT NULL,
    p_birth_date DATE DEFAULT NULL,
    p_has_adult_consent BOOLEAN DEFAULT NULL
)
RETURNS TABLE (
    public_code TEXT,
    updated_at TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
    v_uid UUID := (select auth.uid());
    v_next_code TEXT;
    v_result_updated_at TIMESTAMPTZ;
    v_item JSONB;
    v_day INT;
    v_day_name TEXT;
    v_is_active BOOLEAN;
    v_open TIME;
    v_close TIME;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;

    UPDATE public.users u
    SET
        full_name = NULLIF(trim(COALESCE(p_commercial_name, '')), ''),
        phone = NULLIF(trim(COALESCE(p_phone, '')), ''),
        country = NULLIF(trim(COALESCE(p_country, '')), ''),
        state_province = NULLIF(trim(COALESCE(p_state_province, '')), ''),
        street_address = COALESCE(trim(p_street_address), ''),
        profile_picture_url = COALESCE(NULLIF(trim(COALESCE(p_profile_picture_url, '')), ''), u.profile_picture_url),
        role = 'proveedor',
        has_seen_welcome = true,
        has_accepted_terms = true,
        terms_accepted_at = COALESCE(u.terms_accepted_at, now()),
        privacy_accepted_at = COALESCE(u.privacy_accepted_at, now()),
        birth_date = COALESCE(p_birth_date, u.birth_date),
        has_adult_consent = COALESCE(p_has_adult_consent, u.has_adult_consent),
        onboarding_completed_at = COALESCE(u.onboarding_completed_at, now()),
        updated_at = now()
    WHERE u.id = v_uid
    RETURNING u.public_code, u.updated_at INTO v_next_code, v_result_updated_at;

    INSERT INTO public.provider_profiles (
        user_id,
        commercial_name,
        specialty,
        sales_type,
        business_description,
        banner_picture_url,
        is_onboarded
    )
    VALUES (
        v_uid,
        NULLIF(trim(COALESCE(p_commercial_name, '')), ''),
        NULLIF(trim(COALESCE(p_specialty, '')), ''),
        CASE
            WHEN p_sales_type IN ('Mayorista', 'Al Detalle', 'Ambos') THEN p_sales_type
            ELSE NULL
        END,
        COALESCE(trim(p_business_description), ''),
        NULLIF(trim(COALESCE(p_banner_picture_url, '')), ''),
        true
    )
    ON CONFLICT (user_id) DO UPDATE SET
        commercial_name = EXCLUDED.commercial_name,
        specialty = EXCLUDED.specialty,
        sales_type = EXCLUDED.sales_type,
        business_description = EXCLUDED.business_description,
        banner_picture_url = COALESCE(EXCLUDED.banner_picture_url, public.provider_profiles.banner_picture_url),
        is_onboarded = true,
        updated_at = now();

    IF jsonb_typeof(p_weekly_schedule) = 'array' THEN
        FOR v_item IN SELECT jsonb_array_elements(p_weekly_schedule)
        LOOP
            v_day := COALESCE((v_item ->> 'day_of_week')::INT, 0);
            IF v_day BETWEEN 1 AND 7 THEN
                v_day_name := COALESCE(NULLIF(trim(v_item ->> 'day_name'), ''), 'Día ' || v_day);
                v_is_active := COALESCE((v_item ->> 'is_active')::BOOLEAN, true);
                v_open := COALESCE(NULLIF(trim(v_item ->> 'open_time'), '')::TIME, '08:00'::TIME);
                v_close := COALESCE(NULLIF(trim(v_item ->> 'close_time'), '')::TIME, '18:00'::TIME);

                INSERT INTO public.provider_schedules (
                    provider_id,
                    day_of_week,
                    day_name,
                    is_active,
                    open_time,
                    close_time
                )
                VALUES (
                    v_uid,
                    v_day,
                    v_day_name,
                    v_is_active,
                    v_open,
                    v_close
                )
                ON CONFLICT (provider_id, day_of_week) DO UPDATE SET
                    day_name = EXCLUDED.day_name,
                    is_active = EXCLUDED.is_active,
                    open_time = EXCLUDED.open_time,
                    close_time = EXCLUDED.close_time,
                    updated_at = now();
            END IF;
        END LOOP;
    END IF;

    RETURN QUERY SELECT v_next_code, v_result_updated_at;
END;
$$;

REVOKE ALL ON FUNCTION public.complete_provider_onboarding(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, JSONB, TEXT, TEXT, DATE, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_provider_onboarding(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, JSONB, TEXT, TEXT, DATE, BOOLEAN) TO authenticated;

-- -----------------------------------------------------------------------------
-- 5. Bucket Supabase Storage 'user-media' y políticas RLS por carpeta del titular
-- -----------------------------------------------------------------------------
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'user-media',
    'user-media',
    true,
    2097152,
    ARRAY['image/jpeg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO UPDATE SET
    public = EXCLUDED.public,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS user_media_public_read ON storage.objects;
CREATE POLICY user_media_public_read
    ON storage.objects
    FOR SELECT
    TO public
    USING (bucket_id = 'user-media');

DROP POLICY IF EXISTS user_media_owner_insert ON storage.objects;
CREATE POLICY user_media_owner_insert
    ON storage.objects
    FOR INSERT
    TO authenticated
    WITH CHECK (
        bucket_id = 'user-media'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
    );

DROP POLICY IF EXISTS user_media_owner_update ON storage.objects;
CREATE POLICY user_media_owner_update
    ON storage.objects
    FOR UPDATE
    TO authenticated
    USING (
        bucket_id = 'user-media'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
    )
    WITH CHECK (
        bucket_id = 'user-media'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
    );

DROP POLICY IF EXISTS user_media_owner_delete ON storage.objects;
CREATE POLICY user_media_owner_delete
    ON storage.objects
    FOR DELETE
    TO authenticated
    USING (
        bucket_id = 'user-media'
        AND (storage.foldername(name))[1] = (select auth.uid())::text
    );
