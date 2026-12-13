-- =============================================================================
-- El Mercadito (app_mercadito) — Migración 001: Usuarios, Perfiles y Google Auth
-- Motor: Supabase PostgreSQL 17
-- =============================================================================

CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.set_updated_at() FROM PUBLIC, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Tabla principal de usuarios vinculada 1:1 con auth.users
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.users (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    public_code TEXT UNIQUE NULL,
    role TEXT NULL CHECK (role IS NULL OR role IN ('comprador', 'proveedor')),
    auth_provider TEXT NOT NULL DEFAULT 'email' CHECK (auth_provider IN ('email', 'username', 'google')),
    google_sub TEXT UNIQUE NULL,
    full_name TEXT NULL,
    email TEXT UNIQUE NULL,
    username TEXT UNIQUE NULL CHECK (username IS NULL OR username ~ '^[a-zA-Z0-9_]{4,15}$'),
    phone TEXT NULL,
    country TEXT NULL,
    state_province TEXT NULL,
    street_address TEXT NULL,
    birth_date DATE NULL,
    is_email_verified BOOLEAN NOT NULL DEFAULT false,
    has_adult_consent BOOLEAN NOT NULL DEFAULT false,
    has_accepted_terms BOOLEAN NOT NULL DEFAULT false,
    terms_accepted_at TIMESTAMPTZ NULL,
    privacy_accepted_at TIMESTAMPTZ NULL,
    profile_picture_url TEXT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT users_identity_check CHECK (
        email IS NOT NULL OR username IS NOT NULL OR google_sub IS NOT NULL
    )
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_users_email_lower
    ON public.users (lower(email))
    WHERE email IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_users_username_lower
    ON public.users (lower(username))
    WHERE username IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_users_google_sub
    ON public.users (google_sub)
    WHERE google_sub IS NOT NULL;

DROP TRIGGER IF EXISTS trg_users_updated_at ON public.users;
CREATE TRIGGER trg_users_updated_at
    BEFORE UPDATE ON public.users
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

-- -----------------------------------------------------------------------------
-- Perfiles por rol (comprador y proveedor)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.buyer_profiles (
    user_id UUID PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
    loyalty_level TEXT NOT NULL DEFAULT 'Bronce',
    is_onboarded BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_buyer_profiles_updated_at ON public.buyer_profiles;
CREATE TRIGGER trg_buyer_profiles_updated_at
    BEFORE UPDATE ON public.buyer_profiles
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

CREATE TABLE IF NOT EXISTS public.provider_profiles (
    user_id UUID PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
    commercial_name TEXT NULL,
    specialty TEXT NULL,
    sales_type TEXT NULL CHECK (sales_type IS NULL OR sales_type IN ('Mayorista', 'Al Detalle', 'Ambos')),
    business_description TEXT NULL,
    banner_picture_url TEXT NULL,
    sector TEXT NULL,
    latitude DOUBLE PRECISION NULL,
    longitude DOUBLE PRECISION NULL,
    rating_avg NUMERIC(3, 2) NOT NULL DEFAULT 0.00,
    reviews_count INT NOT NULL DEFAULT 0,
    traded_count INT NOT NULL DEFAULT 0,
    level TEXT NOT NULL DEFAULT 'Nuevo',
    is_verified BOOLEAN NOT NULL DEFAULT false,
    business_name_last_changed_at TIMESTAMPTZ NULL,
    is_onboarded BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_provider_profiles_updated_at ON public.provider_profiles;
CREATE TRIGGER trg_provider_profiles_updated_at
    BEFORE UPDATE ON public.provider_profiles
    FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

-- -----------------------------------------------------------------------------
-- Privilegios y Row Level Security (RLS)
-- -----------------------------------------------------------------------------
ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.buyer_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.provider_profiles ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.users, public.buyer_profiles, public.provider_profiles FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON public.users, public.buyer_profiles, public.provider_profiles TO authenticated;

DROP POLICY IF EXISTS users_select_own ON public.users;
CREATE POLICY users_select_own
    ON public.users
    FOR SELECT
    TO authenticated
    USING ((select auth.uid()) = id);

DROP POLICY IF EXISTS users_insert_own ON public.users;
CREATE POLICY users_insert_own
    ON public.users
    FOR INSERT
    TO authenticated
    WITH CHECK ((select auth.uid()) = id);

DROP POLICY IF EXISTS users_update_own ON public.users;
CREATE POLICY users_update_own
    ON public.users
    FOR UPDATE
    TO authenticated
    USING ((select auth.uid()) = id)
    WITH CHECK ((select auth.uid()) = id);

DROP POLICY IF EXISTS buyer_profiles_select_own ON public.buyer_profiles;
CREATE POLICY buyer_profiles_select_own
    ON public.buyer_profiles
    FOR SELECT
    TO authenticated
    USING ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS buyer_profiles_insert_own ON public.buyer_profiles;
CREATE POLICY buyer_profiles_insert_own
    ON public.buyer_profiles
    FOR INSERT
    TO authenticated
    WITH CHECK ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS buyer_profiles_update_own ON public.buyer_profiles;
CREATE POLICY buyer_profiles_update_own
    ON public.buyer_profiles
    FOR UPDATE
    TO authenticated
    USING ((select auth.uid()) = user_id)
    WITH CHECK ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS provider_profiles_select_own ON public.provider_profiles;
CREATE POLICY provider_profiles_select_own
    ON public.provider_profiles
    FOR SELECT
    TO authenticated
    USING ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS provider_profiles_insert_own ON public.provider_profiles;
CREATE POLICY provider_profiles_insert_own
    ON public.provider_profiles
    FOR INSERT
    TO authenticated
    WITH CHECK ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS provider_profiles_update_own ON public.provider_profiles;
CREATE POLICY provider_profiles_update_own
    ON public.provider_profiles
    FOR UPDATE
    TO authenticated
    USING ((select auth.uid()) = user_id)
    WITH CHECK ((select auth.uid()) = user_id);

-- -----------------------------------------------------------------------------
-- Sincronización automática desde auth.users (Google / Email / Username)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.handle_new_auth_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_raw_provider TEXT;
    v_auth_provider TEXT;
    v_google_sub TEXT;
    v_full_name TEXT;
    v_avatar_url TEXT;
    v_username TEXT;
    v_is_email_verified BOOLEAN;
BEGIN
    v_raw_provider := lower(COALESCE(NEW.raw_app_meta_data ->> 'provider', 'email'));
    v_username := NULLIF(trim(COALESCE(NEW.raw_user_meta_data ->> 'username', '')), '');
    IF v_username IS NOT NULL AND v_username !~ '^[a-zA-Z0-9_]{4,15}$' THEN
        v_username := NULL;
    END IF;

    v_auth_provider := CASE
        WHEN v_raw_provider = 'google' THEN 'google'
        WHEN v_username IS NOT NULL AND NEW.email IS NULL THEN 'username'
        ELSE 'email'
    END;

    v_google_sub := CASE
        WHEN v_auth_provider = 'google' THEN NULLIF(
            COALESCE(NEW.raw_user_meta_data ->> 'provider_id', NEW.raw_user_meta_data ->> 'sub'),
            ''
        )
        ELSE NULL
    END;

    v_full_name := NULLIF(
        trim(COALESCE(NEW.raw_user_meta_data ->> 'full_name', NEW.raw_user_meta_data ->> 'name', '')),
        ''
    );

    v_avatar_url := NULLIF(
        trim(COALESCE(NEW.raw_user_meta_data ->> 'avatar_url', NEW.raw_user_meta_data ->> 'picture', '')),
        ''
    );

    v_is_email_verified := (NEW.email_confirmed_at IS NOT NULL)
        OR COALESCE((NEW.raw_user_meta_data ->> 'email_verified')::boolean, false);

    INSERT INTO public.users (
        id,
        auth_provider,
        google_sub,
        full_name,
        email,
        username,
        is_email_verified,
        profile_picture_url
    )
    VALUES (
        NEW.id,
        v_auth_provider,
        v_google_sub,
        v_full_name,
        NEW.email,
        v_username,
        v_is_email_verified,
        v_avatar_url
    )
    ON CONFLICT (id) DO UPDATE SET
        auth_provider = COALESCE(EXCLUDED.auth_provider, public.users.auth_provider),
        google_sub = COALESCE(public.users.google_sub, EXCLUDED.google_sub),
        full_name = COALESCE(public.users.full_name, EXCLUDED.full_name),
        email = COALESCE(EXCLUDED.email, public.users.email),
        is_email_verified = public.users.is_email_verified OR EXCLUDED.is_email_verified,
        profile_picture_url = COALESCE(public.users.profile_picture_url, EXCLUDED.profile_picture_url),
        updated_at = now();

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.handle_new_auth_user() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION private.handle_new_auth_user();
