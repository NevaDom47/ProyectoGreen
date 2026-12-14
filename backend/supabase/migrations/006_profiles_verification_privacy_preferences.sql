-- =============================================================================
-- El Mercadito (app_mercadito) — Migración 006: Extensiones, Enriquecimiento de
-- Perfiles, Verificación Comercial DGII/RNC, Políticas del Vendedor, Privacidad,
-- Preferencias de Usuario y Dispositivos Activos
-- Motor: Supabase PostgreSQL 17
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Extensiones en esquema 'extensions' (buena práctica Supabase Security)
-- -----------------------------------------------------------------------------
CREATE EXTENSION IF NOT EXISTS pg_trgm WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS unaccent WITH SCHEMA extensions;

-- Silenciar lint informativo en tablas privadas existentes (acceso exclusivo service_role)
DROP POLICY IF EXISTS user_recovery_codes_service_all ON private.user_recovery_codes;
CREATE POLICY user_recovery_codes_service_all
    ON private.user_recovery_codes
    FOR ALL
    TO service_role
    USING (true)
    WITH CHECK (true);

DROP POLICY IF EXISTS account_deletion_audit_service_all ON private.account_deletion_audit;
CREATE POLICY account_deletion_audit_service_all
    ON private.account_deletion_audit
    FOR ALL
    TO service_role
    USING (true)
    WITH CHECK (true);

-- -----------------------------------------------------------------------------
-- 2. Enriquecimiento de public.users, buyer_profiles y provider_profiles
-- -----------------------------------------------------------------------------
ALTER TABLE public.users
    ADD COLUMN IF NOT EXISTS is_online BOOLEAN NOT NULL DEFAULT false,
    ADD COLUMN IF NOT EXISTS last_seen_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS two_factor_enabled BOOLEAN NOT NULL DEFAULT false,
    ADD COLUMN IF NOT EXISTS two_factor_method TEXT NULL
        CHECK (two_factor_method IS NULL OR two_factor_method IN ('email', 'sms', 'app'));

ALTER TABLE public.buyer_profiles
    ADD COLUMN IF NOT EXISTS business_type TEXT NULL,
    ADD COLUMN IF NOT EXISTS sector TEXT NULL,
    ADD COLUMN IF NOT EXISTS latitude DOUBLE PRECISION NULL,
    ADD COLUMN IF NOT EXISTS longitude DOUBLE PRECISION NULL,
    ADD COLUMN IF NOT EXISTS rating_avg NUMERIC(3, 2) NOT NULL DEFAULT 0.00
        CHECK (rating_avg BETWEEN 0.00 AND 5.00),
    ADD COLUMN IF NOT EXISTS reviews_count INT NOT NULL DEFAULT 0 CHECK (reviews_count >= 0),
    ADD COLUMN IF NOT EXISTS negotiations_count INT NOT NULL DEFAULT 0 CHECK (negotiations_count >= 0),
    ADD COLUMN IF NOT EXISTS on_time_payment_pct SMALLINT NOT NULL DEFAULT 100
        CHECK (on_time_payment_pct BETWEEN 0 AND 100),
    ADD COLUMN IF NOT EXISTS satisfaction_pct SMALLINT NOT NULL DEFAULT 100
        CHECK (satisfaction_pct BETWEEN 0 AND 100),
    ADD COLUMN IF NOT EXISTS is_good_payer BOOLEAN NOT NULL DEFAULT false;

ALTER TABLE public.provider_profiles
    ADD COLUMN IF NOT EXISTS avg_response_minutes INT NULL CHECK (avg_response_minutes IS NULL OR avg_response_minutes >= 0),
    ADD COLUMN IF NOT EXISTS speed_score_pct SMALLINT NOT NULL DEFAULT 100
        CHECK (speed_score_pct BETWEEN 0 AND 100),
    ADD COLUMN IF NOT EXISTS response_rate_pct SMALLINT NOT NULL DEFAULT 100
        CHECK (response_rate_pct BETWEEN 0 AND 100),
    ADD COLUMN IF NOT EXISTS composite_attention_index SMALLINT NOT NULL DEFAULT 100
        CHECK (composite_attention_index BETWEEN 0 AND 100),
    ADD COLUMN IF NOT EXISTS compliance_pct SMALLINT NOT NULL DEFAULT 100
        CHECK (compliance_pct BETWEEN 0 AND 100),
    ADD COLUMN IF NOT EXISTS recommendation_pct SMALLINT NOT NULL DEFAULT 100
        CHECK (recommendation_pct BETWEEN 0 AND 100);

-- Cooldown de 3 meses para cambio de nombre comercial del proveedor
CREATE OR REPLACE FUNCTION private.guard_provider_commercial_name_cooldown()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
    IF current_user IN ('service_role', 'postgres', 'supabase_admin') THEN
        RETURN NEW;
    END IF;

    IF OLD.commercial_name IS NOT NULL
       AND NEW.commercial_name IS DISTINCT FROM OLD.commercial_name
    THEN
        IF OLD.business_name_last_changed_at IS NOT NULL
           AND now() < (OLD.business_name_last_changed_at + INTERVAL '3 months')
        THEN
            RAISE EXCEPTION 'El nombre comercial solo puede cambiarse una vez cada 3 meses'
                USING ERRCODE = '22023';
        END IF;
        NEW.business_name_last_changed_at := now();
    ELSIF OLD.commercial_name IS NULL AND NEW.commercial_name IS NOT NULL THEN
        NEW.business_name_last_changed_at := COALESCE(NEW.business_name_last_changed_at, now());
    END IF;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.guard_provider_commercial_name_cooldown() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_provider_profiles_name_cooldown ON public.provider_profiles;
CREATE TRIGGER trg_provider_profiles_name_cooldown
    BEFORE UPDATE OF commercial_name ON public.provider_profiles
    FOR EACH ROW EXECUTE FUNCTION private.guard_provider_commercial_name_cooldown();

-- Índices de consulta caliente en provider_profiles y provider_schedules
CREATE INDEX IF NOT EXISTS idx_provider_profiles_verified_rating
    ON public.provider_profiles (is_verified DESC, rating_avg DESC)
    WHERE is_onboarded = true;

CREATE INDEX IF NOT EXISTS idx_provider_profiles_specialty_sales
    ON public.provider_profiles (specialty, sales_type)
    WHERE is_onboarded = true;

CREATE INDEX IF NOT EXISTS idx_provider_profiles_geo
    ON public.provider_profiles (latitude, longitude)
    WHERE is_onboarded = true AND latitude IS NOT NULL AND longitude IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_provider_schedules_provider_id
    ON public.provider_schedules (provider_id);

-- Política única de lectura para catálogo/mapa (evita multiple_permissive_policies)
DROP POLICY IF EXISTS provider_profiles_select_own ON public.provider_profiles;
DROP POLICY IF EXISTS provider_profiles_select_authenticated ON public.provider_profiles;
CREATE POLICY provider_profiles_select_authenticated
    ON public.provider_profiles
    FOR SELECT
    TO authenticated
    USING ((select auth.uid()) = user_id OR is_onboarded = true);

DROP POLICY IF EXISTS provider_schedules_select_own ON public.provider_schedules;
DROP POLICY IF EXISTS provider_schedules_select_authenticated ON public.provider_schedules;
CREATE POLICY provider_schedules_select_authenticated
    ON public.provider_schedules
    FOR SELECT
    TO authenticated
    USING (
        (select auth.uid()) = provider_id
        OR EXISTS (
            SELECT 1
            FROM public.provider_profiles pp
            WHERE pp.user_id = provider_id
              AND pp.is_onboarded = true
        )
    );

-- -----------------------------------------------------------------------------
-- 3. Tabla public.provider_verifications (Verificación Comercial DGII / RNC)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.provider_verifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    provider_id UUID NOT NULL REFERENCES public.provider_profiles(user_id) ON DELETE CASCADE,
    commercial_name TEXT NOT NULL CHECK (char_length(trim(commercial_name)) >= 2),
    rnc_number TEXT NOT NULL CHECK (char_length(trim(rnc_number)) >= 7),
    business_category TEXT NOT NULL CHECK (business_category IN (
        'Productor Agropecuario',
        'Distribuidor Mayorista',
        'Empacador / Exportador',
        'Comercializador de Insumos',
        'Cooperativa Agrícola'
    )),
    legal_representative_name TEXT NOT NULL CHECK (char_length(trim(legal_representative_name)) >= 3),
    dgii_status TEXT NULL,
    document_type TEXT NOT NULL CHECK (document_type IN (
        'Registro Mercantil Vigente',
        'Constancia de Inscripción al RNC (DGII)',
        'Certificado de Registro ONAPI',
        'Título de Propiedad / Contrato de Finca'
    )),
    document_url TEXT NOT NULL,
    representative_id_url TEXT NOT NULL,
    address_proof_url TEXT NOT NULL,
    veracity_certified BOOLEAN NOT NULL DEFAULT false CHECK (veracity_certified = true),
    status TEXT NOT NULL DEFAULT 'pending'
        CHECK (status IN ('not_submitted', 'pending', 'verified', 'rejected')),
    rejection_reason TEXT NULL,
    rejection_count SMALLINT NOT NULL DEFAULT 0 CHECK (rejection_count >= 0),
    lockout_until TIMESTAMPTZ NULL,
    submitted_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    reviewed_at TIMESTAMPTZ NULL,
    reviewed_by UUID NULL REFERENCES auth.users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (provider_id)
);

CREATE INDEX IF NOT EXISTS idx_provider_verifications_status
    ON public.provider_verifications (status, submitted_at DESC);

CREATE INDEX IF NOT EXISTS idx_provider_verifications_reviewed_by
    ON public.provider_verifications (reviewed_by)
    WHERE reviewed_by IS NOT NULL;

DROP TRIGGER IF EXISTS trg_provider_verifications_updated_at ON public.provider_verifications;
CREATE TRIGGER trg_provider_verifications_updated_at
    BEFORE UPDATE ON public.provider_verifications
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

CREATE OR REPLACE FUNCTION private.guard_provider_verification_lifecycle()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_is_privileged BOOLEAN := current_user IN ('service_role', 'postgres', 'supabase_admin');
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NOT v_is_privileged THEN
            NEW.status := 'pending';
            NEW.rejection_reason := NULL;
            NEW.rejection_count := 0;
            NEW.lockout_until := NULL;
            NEW.reviewed_at := NULL;
            NEW.reviewed_by := NULL;
            NEW.submitted_at := now();
        END IF;
        RETURN NEW;
    END IF;

    -- UPDATE
    IF NOT v_is_privileged THEN
        IF OLD.status IN ('pending', 'verified') THEN
            RAISE EXCEPTION 'No se puede reenviar verificación en estado %', OLD.status
                USING ERRCODE = '42501';
        END IF;
        IF OLD.lockout_until IS NOT NULL AND now() < OLD.lockout_until THEN
            RAISE EXCEPTION 'Verificación bloqueada temporalmente hasta %', OLD.lockout_until
                USING ERRCODE = '42501';
        END IF;
        -- El proveedor solo puede reenviar como 'pending' conservando el conteo de rechazos previos
        NEW.status := 'pending';
        NEW.rejection_reason := NULL;
        NEW.rejection_count := OLD.rejection_count;
        NEW.lockout_until := NULL;
        NEW.reviewed_at := NULL;
        NEW.reviewed_by := NULL;
        NEW.submitted_at := now();
    ELSE
        -- Transición administrativa (revisión DGII / moderación)
        IF NEW.status = 'rejected' AND OLD.status IS DISTINCT FROM 'rejected' THEN
            NEW.rejection_count := OLD.rejection_count + 1;
            NEW.reviewed_at := COALESCE(NEW.reviewed_at, now());
            IF NEW.rejection_count >= 3 THEN
                NEW.lockout_until := now() + INTERVAL '30 days';
            END IF;
        ELSIF NEW.status = 'verified' THEN
            NEW.rejection_count := 0;
            NEW.rejection_reason := NULL;
            NEW.lockout_until := NULL;
            NEW.reviewed_at := COALESCE(NEW.reviewed_at, now());
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.guard_provider_verification_lifecycle() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_provider_verifications_lifecycle ON public.provider_verifications;
CREATE TRIGGER trg_provider_verifications_lifecycle
    BEFORE INSERT OR UPDATE ON public.provider_verifications
    FOR EACH ROW EXECUTE FUNCTION private.guard_provider_verification_lifecycle();

CREATE OR REPLACE FUNCTION private.sync_provider_verified_badge()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    UPDATE public.provider_profiles
    SET
        is_verified = (NEW.status = 'verified'),
        updated_at = now()
    WHERE user_id = NEW.provider_id;
    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.sync_provider_verified_badge() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_provider_verifications_sync_badge ON public.provider_verifications;
CREATE TRIGGER trg_provider_verifications_sync_badge
    AFTER INSERT OR UPDATE OF status ON public.provider_verifications
    FOR EACH ROW EXECUTE FUNCTION private.sync_provider_verified_badge();

ALTER TABLE public.provider_verifications ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.provider_verifications FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON public.provider_verifications TO authenticated;
GRANT ALL ON public.provider_verifications TO service_role;

DROP POLICY IF EXISTS provider_verifications_select_own ON public.provider_verifications;
CREATE POLICY provider_verifications_select_own
    ON public.provider_verifications
    FOR SELECT
    TO authenticated
    USING ((select auth.uid()) = provider_id);

DROP POLICY IF EXISTS provider_verifications_insert_own ON public.provider_verifications;
CREATE POLICY provider_verifications_insert_own
    ON public.provider_verifications
    FOR INSERT
    TO authenticated
    WITH CHECK ((select auth.uid()) = provider_id);

DROP POLICY IF EXISTS provider_verifications_update_own ON public.provider_verifications;
CREATE POLICY provider_verifications_update_own
    ON public.provider_verifications
    FOR UPDATE
    TO authenticated
    USING ((select auth.uid()) = provider_id)
    WITH CHECK ((select auth.uid()) = provider_id);

-- -----------------------------------------------------------------------------
-- 4. Tabla public.provider_policies (Políticas del Vendedor — máx. 5, 80 chars)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.provider_policies (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    provider_id UUID NOT NULL REFERENCES public.provider_profiles(user_id) ON DELETE CASCADE,
    policy_text TEXT NOT NULL CHECK (char_length(trim(policy_text)) BETWEEN 1 AND 80),
    sort_order SMALLINT NOT NULL DEFAULT 0 CHECK (sort_order BETWEEN 0 AND 4),
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_provider_policies_provider_order
    ON public.provider_policies (provider_id, sort_order)
    WHERE is_active = true;

DROP TRIGGER IF EXISTS trg_provider_policies_updated_at ON public.provider_policies;
CREATE TRIGGER trg_provider_policies_updated_at
    BEFORE UPDATE ON public.provider_policies
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

CREATE OR REPLACE FUNCTION private.enforce_max_provider_policies()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
    v_count INT;
BEGIN
    IF NEW.is_active THEN
        SELECT COUNT(*)
        INTO v_count
        FROM public.provider_policies
        WHERE provider_id = NEW.provider_id
          AND is_active = true
          AND (TG_OP = 'INSERT' OR id <> NEW.id);

        IF v_count >= 5 THEN
            RAISE EXCEPTION 'Un proveedor puede tener un máximo de 5 políticas activas'
                USING ERRCODE = '22023';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.enforce_max_provider_policies() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_provider_policies_max_five ON public.provider_policies;
CREATE TRIGGER trg_provider_policies_max_five
    BEFORE INSERT OR UPDATE ON public.provider_policies
    FOR EACH ROW EXECUTE FUNCTION private.enforce_max_provider_policies();

ALTER TABLE public.provider_policies ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.provider_policies FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.provider_policies TO authenticated;
GRANT ALL ON public.provider_policies TO service_role;

DROP POLICY IF EXISTS provider_policies_select_authenticated ON public.provider_policies;
CREATE POLICY provider_policies_select_authenticated
    ON public.provider_policies
    FOR SELECT
    TO authenticated
    USING (is_active = true OR (select auth.uid()) = provider_id);

DROP POLICY IF EXISTS provider_policies_insert_own ON public.provider_policies;
CREATE POLICY provider_policies_insert_own
    ON public.provider_policies
    FOR INSERT
    TO authenticated
    WITH CHECK ((select auth.uid()) = provider_id);

DROP POLICY IF EXISTS provider_policies_update_own ON public.provider_policies;
CREATE POLICY provider_policies_update_own
    ON public.provider_policies
    FOR UPDATE
    TO authenticated
    USING ((select auth.uid()) = provider_id)
    WITH CHECK ((select auth.uid()) = provider_id);

DROP POLICY IF EXISTS provider_policies_delete_own ON public.provider_policies;
CREATE POLICY provider_policies_delete_own
    ON public.provider_policies
    FOR DELETE
    TO authenticated
    USING ((select auth.uid()) = provider_id);

-- -----------------------------------------------------------------------------
-- 5. Tabla public.user_privacy_settings (8 claves comprador + 5 claves proveedor)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.user_privacy_settings (
    user_id UUID PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
    buyer_settings JSONB NOT NULL DEFAULT jsonb_build_object(
        'show_profile_picture', true,
        'show_name', true,
        'show_location', true,
        'show_public_profile', true,
        'show_negotiation_history', true,
        'show_loyalty_level', true,
        'show_shopping_preferences', true,
        'allow_provider_offers', true
    ),
    provider_settings JSONB NOT NULL DEFAULT jsonb_build_object(
        'show_location', true,
        'show_contact_info', true,
        'show_business_hours', true,
        'show_online_status', true,
        'show_last_seen', true
    ),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_user_privacy_settings_updated_at ON public.user_privacy_settings;
CREATE TRIGGER trg_user_privacy_settings_updated_at
    BEFORE UPDATE ON public.user_privacy_settings
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.user_privacy_settings ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_privacy_settings FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON public.user_privacy_settings TO authenticated;
GRANT ALL ON public.user_privacy_settings TO service_role;

DROP POLICY IF EXISTS user_privacy_settings_select_own ON public.user_privacy_settings;
CREATE POLICY user_privacy_settings_select_own
    ON public.user_privacy_settings
    FOR SELECT
    TO authenticated
    USING ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS user_privacy_settings_insert_own ON public.user_privacy_settings;
CREATE POLICY user_privacy_settings_insert_own
    ON public.user_privacy_settings
    FOR INSERT
    TO authenticated
    WITH CHECK ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS user_privacy_settings_update_own ON public.user_privacy_settings;
CREATE POLICY user_privacy_settings_update_own
    ON public.user_privacy_settings
    FOR UPDATE
    TO authenticated
    USING ((select auth.uid()) = user_id)
    WITH CHECK ((select auth.uid()) = user_id);

-- -----------------------------------------------------------------------------
-- 6. Tabla public.user_preferences (Tema Día/Noche, Idioma y Sonidos)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.user_preferences (
    user_id UUID PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
    theme_preference TEXT NOT NULL DEFAULT 'automatic'
        CHECK (theme_preference IN ('day', 'night', 'automatic')),
    language TEXT NOT NULL DEFAULT 'Spanish'
        CHECK (language IN ('Spanish', 'English', 'French', 'German', 'Italian', 'Portuguese')),
    sound_muted BOOLEAN NOT NULL DEFAULT false,
    sound_volume NUMERIC(3, 2) NOT NULL DEFAULT 1.00
        CHECK (sound_volume BETWEEN 0.00 AND 1.00),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_user_preferences_updated_at ON public.user_preferences;
CREATE TRIGGER trg_user_preferences_updated_at
    BEFORE UPDATE ON public.user_preferences
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.user_preferences ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_preferences FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON public.user_preferences TO authenticated;
GRANT ALL ON public.user_preferences TO service_role;

DROP POLICY IF EXISTS user_preferences_select_own ON public.user_preferences;
CREATE POLICY user_preferences_select_own
    ON public.user_preferences
    FOR SELECT
    TO authenticated
    USING ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS user_preferences_insert_own ON public.user_preferences;
CREATE POLICY user_preferences_insert_own
    ON public.user_preferences
    FOR INSERT
    TO authenticated
    WITH CHECK ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS user_preferences_update_own ON public.user_preferences;
CREATE POLICY user_preferences_update_own
    ON public.user_preferences
    FOR UPDATE
    TO authenticated
    USING ((select auth.uid()) = user_id)
    WITH CHECK ((select auth.uid()) = user_id);

-- -----------------------------------------------------------------------------
-- 7. Tabla public.user_devices (Sesiones Activas y Tokens FCM Push)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.user_devices (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    device_identifier TEXT NOT NULL,
    device_name TEXT NOT NULL,
    device_type TEXT NOT NULL DEFAULT 'mobile'
        CHECK (device_type IN ('mobile', 'tablet', 'desktop', 'laptop', 'web')),
    platform TEXT NOT NULL DEFAULT 'android'
        CHECK (platform IN ('android', 'ios', 'web', 'windows', 'macos', 'linux')),
    location_label TEXT NULL,
    ip_address INET NULL,
    fcm_token TEXT NULL,
    last_active_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    revoked_at TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, device_identifier)
);

CREATE INDEX IF NOT EXISTS idx_user_devices_user_active
    ON public.user_devices (user_id, last_active_at DESC)
    WHERE revoked_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_user_devices_fcm_active
    ON public.user_devices (user_id)
    WHERE fcm_token IS NOT NULL AND revoked_at IS NULL;

DROP TRIGGER IF EXISTS trg_user_devices_updated_at ON public.user_devices;
CREATE TRIGGER trg_user_devices_updated_at
    BEFORE UPDATE ON public.user_devices
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

ALTER TABLE public.user_devices ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_devices FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.user_devices TO authenticated;
GRANT ALL ON public.user_devices TO service_role;

DROP POLICY IF EXISTS user_devices_select_own ON public.user_devices;
CREATE POLICY user_devices_select_own
    ON public.user_devices
    FOR SELECT
    TO authenticated
    USING ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS user_devices_insert_own ON public.user_devices;
CREATE POLICY user_devices_insert_own
    ON public.user_devices
    FOR INSERT
    TO authenticated
    WITH CHECK ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS user_devices_update_own ON public.user_devices;
CREATE POLICY user_devices_update_own
    ON public.user_devices
    FOR UPDATE
    TO authenticated
    USING ((select auth.uid()) = user_id)
    WITH CHECK ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS user_devices_delete_own ON public.user_devices;
CREATE POLICY user_devices_delete_own
    ON public.user_devices
    FOR DELETE
    TO authenticated
    USING ((select auth.uid()) = user_id);
