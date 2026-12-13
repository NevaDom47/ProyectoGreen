-- =============================================================================
-- El Mercadito (app_mercadito) — Migración 004: Verificación obligatoria para
-- cambio de correo y asociación de correo en cuentas registradas con usuario
-- Motor: Supabase PostgreSQL 17
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Guardián en public.users para impedir mutación directa de correo/estado
--    verificado desde clientes authenticated (solo triggers internos/service_role)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.guard_public_users_verified_fields()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
    IF current_setting('app.internal_auth_sync', true) = 'on'
       OR current_user IN ('postgres', 'supabase_admin', 'service_role') THEN
        RETURN NEW;
    END IF;

    IF NEW.email IS DISTINCT FROM OLD.email
       OR NEW.is_email_verified IS DISTINCT FROM OLD.is_email_verified
       OR NEW.auth_provider IS DISTINCT FROM OLD.auth_provider
       OR NEW.username IS DISTINCT FROM OLD.username
       OR NEW.google_sub IS DISTINCT FROM OLD.google_sub THEN
        RAISE EXCEPTION 'Direct modification of verified identity fields is not permitted'
            USING ERRCODE = '42501';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.guard_public_users_verified_fields() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_guard_public_users_verified_fields ON public.users;
CREATE TRIGGER trg_guard_public_users_verified_fields
    BEFORE UPDATE ON public.users
    FOR EACH ROW EXECUTE FUNCTION private.guard_public_users_verified_fields();

-- Actualizar triggers de auth.users para activar la bandera interna transaccional
-- y preservar auth_provider = 'username' cuando un usuario asocia su correo real.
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
    v_is_synthetic_email BOOLEAN;
    v_public_email TEXT;
    v_is_email_verified BOOLEAN;
BEGIN
    PERFORM set_config('app.internal_auth_sync', 'on', true);

    v_raw_provider := lower(COALESCE(NEW.raw_app_meta_data ->> 'provider', 'email'));
    v_is_synthetic_email := COALESCE((NEW.raw_user_meta_data ->> 'is_synthetic_email')::boolean, false)
        OR (NEW.email IS NOT NULL AND NEW.email LIKE '%@username.elmercadito.local');

    v_username := NULLIF(trim(COALESCE(NEW.raw_user_meta_data ->> 'username', '')), '');
    IF v_username IS NOT NULL AND v_username !~ '^[a-zA-Z0-9_]{4,15}$' THEN
        v_username := NULL;
    END IF;

    v_auth_provider := CASE
        WHEN v_raw_provider = 'google' THEN 'google'
        WHEN v_raw_provider = 'username' OR (v_username IS NOT NULL AND v_is_synthetic_email) THEN 'username'
        ELSE 'email'
    END;

    v_public_email := CASE
        WHEN v_auth_provider = 'username' OR v_is_synthetic_email THEN NULL
        ELSE NEW.email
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

    v_is_email_verified := CASE
        WHEN v_auth_provider = 'username' OR v_is_synthetic_email THEN false
        ELSE (NEW.email_confirmed_at IS NOT NULL)
            OR COALESCE((NEW.raw_user_meta_data ->> 'email_verified')::boolean, false)
    END;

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
        v_public_email,
        v_username,
        v_is_email_verified,
        v_avatar_url
    )
    ON CONFLICT (id) DO UPDATE SET
        auth_provider = COALESCE(public.users.auth_provider, EXCLUDED.auth_provider),
        google_sub = COALESCE(public.users.google_sub, EXCLUDED.google_sub),
        full_name = COALESCE(public.users.full_name, EXCLUDED.full_name),
        email = COALESCE(EXCLUDED.email, public.users.email),
        username = COALESCE(public.users.username, EXCLUDED.username),
        is_email_verified = public.users.is_email_verified OR EXCLUDED.is_email_verified,
        profile_picture_url = COALESCE(public.users.profile_picture_url, EXCLUDED.profile_picture_url),
        updated_at = now();

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.handle_new_auth_user() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.handle_auth_user_updated()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_is_synthetic_email BOOLEAN;
    v_public_email TEXT;
    v_email_confirmed BOOLEAN;
BEGIN
    PERFORM set_config('app.internal_auth_sync', 'on', true);

    v_is_synthetic_email := COALESCE((NEW.raw_user_meta_data ->> 'is_synthetic_email')::boolean, false)
        OR (NEW.email IS NOT NULL AND NEW.email LIKE '%@username.elmercadito.local');

    v_public_email := CASE
        WHEN v_is_synthetic_email THEN NULL
        ELSE NEW.email
    END;

    v_email_confirmed := (NOT v_is_synthetic_email) AND (NEW.email_confirmed_at IS NOT NULL);

    UPDATE public.users
    SET
        email = COALESCE(v_public_email, public.users.email),
        is_email_verified = CASE
            WHEN v_public_email IS DISTINCT FROM public.users.email THEN v_email_confirmed
            ELSE public.users.is_email_verified OR v_email_confirmed
        END,
        updated_at = now()
    WHERE id = NEW.id;

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.handle_auth_user_updated() FROM PUBLIC, anon, authenticated;

-- -----------------------------------------------------------------------------
-- 2. RPC interna (solo service_role) para verificar que el nuevo correo de una
--    cuenta por username (correo sintético .local) ya fue confirmado por GoTrue
--    antes de promoverlo en auth.users sin bloquearse por el correo sintético.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.auth_check_synthetic_email_change_verified(
    p_user_id UUID,
    p_new_email TEXT
)
RETURNS TABLE (
    ok BOOLEAN,
    status TEXT,
    normalized_email TEXT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_auth_email TEXT;
    v_email_change TEXT;
    v_confirm_status SMALLINT;
    v_auth_provider TEXT;
    v_target_email TEXT;
    v_conflict_exists BOOLEAN;
BEGIN
    v_target_email := lower(trim(COALESCE(p_new_email, '')));
    IF v_target_email = '' OR v_target_email LIKE '%@username.elmercadito.local' THEN
        RETURN QUERY SELECT false, 'invalid_email'::TEXT, NULL::TEXT;
        RETURN;
    END IF;

    SELECT
        au.email::TEXT,
        au.email_change::TEXT,
        COALESCE(au.email_change_confirm_status, 0)::SMALLINT,
        u.auth_provider
    INTO v_auth_email, v_email_change, v_confirm_status, v_auth_provider
    FROM auth.users au
    JOIN public.users u ON u.id = au.id
    WHERE au.id = p_user_id
      AND au.deleted_at IS NULL
    LIMIT 1;

    IF v_auth_email IS NULL THEN
        RETURN QUERY SELECT false, 'user_not_found'::TEXT, NULL::TEXT;
        RETURN;
    END IF;

    IF lower(v_auth_email) = v_target_email THEN
        RETURN QUERY SELECT true, 'already_completed'::TEXT, v_target_email;
        RETURN;
    END IF;

    IF v_auth_provider <> 'username' OR v_auth_email NOT LIKE '%@username.elmercadito.local' THEN
        RETURN QUERY SELECT false, 'not_synthetic_account'::TEXT, NULL::TEXT;
        RETURN;
    END IF;

    IF v_email_change IS NULL OR lower(trim(v_email_change)) <> v_target_email THEN
        RETURN QUERY SELECT false, 'pending_verification'::TEXT, NULL::TEXT;
        RETURN;
    END IF;

    IF v_confirm_status < 1 THEN
        RETURN QUERY SELECT false, 'pending_verification'::TEXT, NULL::TEXT;
        RETURN;
    END IF;

    SELECT EXISTS (
        SELECT 1
        FROM auth.users other_au
        WHERE other_au.id <> p_user_id
          AND other_au.deleted_at IS NULL
          AND lower(other_au.email) = v_target_email
    ) OR EXISTS (
        SELECT 1
        FROM public.users other_u
        WHERE other_u.id <> p_user_id
          AND other_u.email IS NOT NULL
          AND lower(other_u.email) = v_target_email
    ) INTO v_conflict_exists;

    IF v_conflict_exists THEN
        RETURN QUERY SELECT false, 'email_taken'::TEXT, NULL::TEXT;
        RETURN;
    END IF;

    RETURN QUERY SELECT true, 'verified'::TEXT, v_target_email;
END;
$$;

REVOKE ALL ON FUNCTION public.auth_check_synthetic_email_change_verified(UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.auth_check_synthetic_email_change_verified(UUID, TEXT) TO service_role;
