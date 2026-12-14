-- =============================================================================
-- El Mercadito (app_mercadito) — Migración 013: Endurecimiento de RPCs a
-- SECURITY INVOKER (Principio de Mínimo Privilegio en Supabase)
-- Motor: Supabase PostgreSQL 17
-- =============================================================================

-- 1. Seis RPCs ya compatibles 100% con RLS en modo SECURITY INVOKER
ALTER FUNCTION public.create_flash_offer(UUID, TEXT, TEXT, TEXT, NUMERIC, SMALLINT, NUMERIC, NUMERIC, NUMERIC, NUMERIC, SMALLINT, TIMESTAMPTZ) SECURITY INVOKER;
ALTER FUNCTION public.mark_conversation_read(UUID) SECURITY INVOKER;
ALTER FUNCTION public.send_negotiation_proposal(UUID, UUID, UUID, NUMERIC, NUMERIC, NUMERIC, TEXT, TEXT, BOOLEAN, UUID) SECURITY INVOKER;
ALTER FUNCTION public.respond_negotiation_proposal(UUID, TEXT) SECURITY INVOKER;
ALTER FUNCTION public.reply_to_product_review(UUID, TEXT) SECURITY INVOKER;
ALTER FUNCTION public.submit_buyer_review_and_complete_negotiation(UUID, SMALLINT, TEXT, TEXT[], TEXT[]) SECURITY INVOKER;

-- 2. Reapertura de chat ya activa la conversación antes del mensaje de sistema => SECURITY INVOKER
ALTER FUNCTION public.start_new_negotiation_in_chat(UUID, UUID, TEXT, NUMERIC, TEXT, NUMERIC) SECURITY INVOKER;
ALTER FUNCTION public.reopen_cancelled_chat_with_product(UUID, UUID, NUMERIC, NUMERIC, TEXT, TEXT) SECURITY INVOKER;

-- 3. cancel_negotiation_in_chat: inserta mensaje system_cancelled ANTES de marcar cancelled => SECURITY INVOKER
CREATE OR REPLACE FUNCTION public.cancel_negotiation_in_chat(p_conversation_id UUID, p_reason TEXT, p_comments TEXT DEFAULT NULL)
RETURNS JSONB LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE v_uid UUID := (select auth.uid()); v_conv RECORD; v_role TEXT;
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501'; END IF;
    IF p_reason IN ('Problemas con el proveedor', 'Otro (especificar)') AND (p_comments IS NULL OR char_length(trim(p_comments)) NOT BETWEEN 28 AND 500) THEN
        RAISE EXCEPTION 'Este motivo requiere un comentario detallado entre 28 y 500 caracteres' USING ERRCODE = '22023';
    END IF;
    SELECT * INTO v_conv FROM public.chat_conversations WHERE id = p_conversation_id FOR UPDATE;
    IF NOT FOUND OR (v_conv.buyer_id <> v_uid AND v_conv.provider_id <> v_uid) THEN RAISE EXCEPTION 'Conversación no encontrada o sin permiso' USING ERRCODE = '42501'; END IF;
    v_role := CASE WHEN v_conv.buyer_id = v_uid THEN 'comprador' ELSE 'proveedor' END;

    IF v_conv.negotiation_status = 'active' THEN
        INSERT INTO public.chat_messages (conversation_id, sender_id, sender_role, message_type, body, system_payload)
        VALUES (p_conversation_id, v_uid, 'system', 'system_cancelled', 'Negociación cancelada: ' || p_reason,
                jsonb_build_object('reason', p_reason, 'comments', p_comments, 'cancelledByRole', v_role));
    END IF;

    IF v_conv.active_negotiation_id IS NOT NULL THEN
        UPDATE public.negotiation_offers SET status = 'cancelled', responded_by = v_uid, responded_at = now()
        WHERE negotiation_id = v_conv.active_negotiation_id AND status = 'pending';
        UPDATE public.negotiations SET status = 'cancelled', cancellation_reason = p_reason, cancellation_comments = p_comments,
            cancelled_by = v_uid, cancelled_by_role = v_role, cancelled_at = now(), updated_at = now()
        WHERE id = v_conv.active_negotiation_id;
    END IF;

    UPDATE public.chat_conversations SET negotiation_status = 'cancelled', has_pending_negotiation = false,
        cancellation_reason = p_reason, cancellation_comments = p_comments, cancelled_by_role = v_role,
        cancelled_at = now(), updated_at = now()
    WHERE id = p_conversation_id;

    RETURN jsonb_build_object('conversation_id', p_conversation_id, 'status', 'cancelled', 'cancelled_by_role', v_role);
END;
$$;

-- 4. Lockout anti-abuso de ofertas relámpago movido a trigger privado => cancel_flash_offer SECURITY INVOKER
CREATE OR REPLACE FUNCTION private.sync_flash_offer_lockout()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_recent_cancels INT;
BEGIN
    IF NEW.status = 'cancelled' AND NEW.ended_early = true AND OLD.status IS DISTINCT FROM 'cancelled' THEN
        SELECT COUNT(*)::INT INTO v_recent_cancels
        FROM public.flash_offers
        WHERE product_id = NEW.product_id AND status = 'cancelled' AND ended_early = true
          AND cancelled_at >= now() - INTERVAL '1 hour';

        IF v_recent_cancels >= 3 THEN
            INSERT INTO public.product_offer_lockouts (product_id, provider_id, recent_cancellations_count, locked_until)
            VALUES (NEW.product_id, NEW.provider_id, v_recent_cancels, now() + INTERVAL '1 hour')
            ON CONFLICT (product_id) DO UPDATE SET
                recent_cancellations_count = EXCLUDED.recent_cancellations_count,
                locked_until = EXCLUDED.locked_until,
                updated_at = now();
        END IF;
    END IF;
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION private.sync_flash_offer_lockout() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_flash_offers_lockout ON public.flash_offers;
CREATE TRIGGER trg_flash_offers_lockout
    AFTER UPDATE OF status ON public.flash_offers
    FOR EACH ROW EXECUTE FUNCTION private.sync_flash_offer_lockout();

CREATE OR REPLACE FUNCTION public.cancel_flash_offer(p_offer_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE v_uid UUID := (select auth.uid()); v_offer RECORD; v_early BOOLEAN; v_recent_cancels INT := 0; v_locked_until TIMESTAMPTZ := NULL;
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501'; END IF;
    SELECT * INTO v_offer FROM public.flash_offers WHERE id = p_offer_id AND provider_id = v_uid FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Oferta relámpago no encontrada o sin permiso' USING ERRCODE = '42501'; END IF;
    IF v_offer.status IN ('cancelled', 'expired') THEN RETURN jsonb_build_object('cancelled', false, 'reason', 'already_closed'); END IF;
    v_early := now() < v_offer.ends_at;
    UPDATE public.flash_offers SET status = 'cancelled', cancelled_at = now(), ended_early = v_early, updated_at = now() WHERE id = p_offer_id;
    SELECT recent_cancellations_count, locked_until INTO v_recent_cancels, v_locked_until
    FROM public.product_offer_lockouts WHERE product_id = v_offer.product_id AND locked_until > now();
    RETURN jsonb_build_object('cancelled', true, 'ended_early', v_early, 'recent_cancellations_count', COALESCE(v_recent_cancels, 0), 'locked_until', v_locked_until);
END;
$$;

-- 5. Contador saved_count de cupones movido a trigger privado => claim_coupon_code SECURITY INVOKER
CREATE OR REPLACE FUNCTION private.increment_coupon_saved_count()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
    UPDATE public.coupons SET saved_count = saved_count + 1, updated_at = now() WHERE id = NEW.coupon_id;
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION private.increment_coupon_saved_count() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_buyer_saved_coupons_inc ON public.buyer_saved_coupons;
CREATE TRIGGER trg_buyer_saved_coupons_inc
    AFTER INSERT ON public.buyer_saved_coupons
    FOR EACH ROW EXECUTE FUNCTION private.increment_coupon_saved_count();

CREATE OR REPLACE FUNCTION public.claim_coupon_code(p_code TEXT)
RETURNS JSONB LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE
    v_uid UUID := (select auth.uid()); v_clean_code TEXT := upper(trim(COALESCE(p_code, '')));
    v_coupon RECORD; v_buyer_deals INT; v_last_deal TIMESTAMPTZ; v_saved_id UUID;
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501'; END IF;
    SELECT * INTO v_coupon FROM public.coupons WHERE upper(code) = v_clean_code AND status = 'active' AND start_date <= now() AND end_date >= now();
    IF NOT FOUND THEN RAISE EXCEPTION 'Cupón no encontrado, inactivo o expirado' USING ERRCODE = '22023'; END IF;
    IF v_coupon.provider_id = v_uid THEN RAISE EXCEPTION 'No puedes canjear tu propio cupón' USING ERRCODE = '42501'; END IF;
    IF v_coupon.redeemed_count >= v_coupon.total_usage_limit THEN RAISE EXCEPTION 'Este cupón ha alcanzado su límite total de usos' USING ERRCODE = '22023'; END IF;
    IF v_coupon.audience <> 'allBuyers' THEN
        SELECT COUNT(*)::INT, MAX(realized_at) INTO v_buyer_deals, v_last_deal FROM public.negotiations WHERE buyer_id = v_uid AND provider_id = v_coupon.provider_id AND status IN ('realized', 'completed');
        IF v_coupon.audience = 'newBuyers' AND v_buyer_deals <> 1 THEN RAISE EXCEPTION 'Cupón reservado para compradores nuevos de este proveedor' USING ERRCODE = '42501';
        ELSIF v_coupon.audience = 'frequentBuyers' AND v_buyer_deals <= 2 THEN RAISE EXCEPTION 'Cupón reservado para compradores frecuentes de este proveedor' USING ERRCODE = '42501';
        ELSIF v_coupon.audience = 'inactiveBuyers' AND (v_last_deal IS NULL OR v_last_deal > now() - make_interval(days => v_coupon.inactive_days_threshold)) THEN RAISE EXCEPTION 'No cumples el criterio de audiencia de este cupón' USING ERRCODE = '42501';
        ELSIF v_coupon.audience = 'selectedBuyers' AND NOT (v_uid = ANY(v_coupon.selected_buyer_ids)) THEN RAISE EXCEPTION 'Cupón reservado para compradores seleccionados' USING ERRCODE = '42501';
        END IF;
    END IF;
    INSERT INTO public.buyer_saved_coupons (buyer_id, coupon_id, source) VALUES (v_uid, v_coupon.id, 'manual_code') ON CONFLICT (buyer_id, coupon_id) DO NOTHING RETURNING id INTO v_saved_id;
    IF v_saved_id IS NULL THEN RAISE EXCEPTION 'Ya tienes este cupón guardado en tu billetera' USING ERRCODE = '23505'; END IF;
    RETURN jsonb_build_object('saved_id', v_saved_id, 'coupon_id', v_coupon.id, 'code', v_coupon.code, 'title', v_coupon.title, 'end_date', v_coupon.end_date);
END;
$$;

-- 6. Acreditación de XP/Nivel/Racha movida a trigger privado => claim_task_reward SECURITY INVOKER
CREATE OR REPLACE FUNCTION private.award_gamification_on_task_claim()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_points INT; v_stats RECORD; v_new_points INT; v_new_level SMALLINT; v_new_streak INT; v_title TEXT;
BEGIN
    IF OLD.status = 'reclamable' AND NEW.status = 'completado' AND OLD.claimed_at IS NULL AND NEW.claimed_at IS NOT NULL THEN
        SELECT points INTO v_points FROM public.gamification_tasks WHERE id = NEW.task_id;
        INSERT INTO public.user_gamification_stats (user_id) VALUES (NEW.user_id) ON CONFLICT (user_id) DO NOTHING;
        SELECT * INTO v_stats FROM public.user_gamification_stats WHERE user_id = NEW.user_id FOR UPDATE;
        v_new_points := v_stats.total_points + COALESCE(v_points, 0);
        v_new_level := LEAST(5, GREATEST(1, (v_new_points / 1000) + 1))::SMALLINT;
        v_title := CASE v_new_level WHEN 1 THEN 'Nuevo' WHEN 2 THEN 'Productor Activo' WHEN 3 THEN 'Productor Confiable' WHEN 4 THEN 'Productor Oro' ELSE 'Productor Maestro' END;
        v_new_streak := CASE WHEN v_stats.last_activity_date = CURRENT_DATE THEN GREATEST(1, v_stats.streak_days) WHEN v_stats.last_activity_date = CURRENT_DATE - 1 THEN v_stats.streak_days + 1 ELSE 1 END;
        UPDATE public.user_gamification_stats
        SET total_points = v_new_points, current_level = v_new_level, level_title = v_title,
            streak_days = v_new_streak, best_streak_days = GREATEST(best_streak_days, v_new_streak),
            last_activity_date = CURRENT_DATE, updated_at = now()
        WHERE user_id = NEW.user_id;
    END IF;
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION private.award_gamification_on_task_claim() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_user_task_progress_award ON public.user_task_progress;
CREATE TRIGGER trg_user_task_progress_award
    AFTER UPDATE OF status, claimed_at ON public.user_task_progress
    FOR EACH ROW EXECUTE FUNCTION private.award_gamification_on_task_claim();

CREATE OR REPLACE FUNCTION public.claim_task_reward(p_task_progress_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE v_uid UUID := (select auth.uid()); v_prog RECORD; v_stats RECORD;
BEGIN
    IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501'; END IF;
    SELECT utp.*, gt.points INTO v_prog FROM public.user_task_progress utp JOIN public.gamification_tasks gt ON gt.id = utp.task_id WHERE utp.id = p_task_progress_id AND utp.user_id = v_uid FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Progreso de misión no encontrado' USING ERRCODE = '22023'; END IF;
    IF v_prog.status <> 'reclamable' THEN RAISE EXCEPTION 'Esta misión no está lista para reclamar' USING ERRCODE = '22023'; END IF;
    UPDATE public.user_task_progress SET status = 'completado', claimed_at = now(), completed_at = COALESCE(completed_at, now()), has_notification = false, updated_at = now() WHERE id = p_task_progress_id;
    SELECT * INTO v_stats FROM public.user_gamification_stats WHERE user_id = v_uid;
    RETURN jsonb_build_object('points_awarded', v_prog.points, 'total_points', v_stats.total_points, 'current_level', v_stats.current_level, 'level_title', v_stats.level_title, 'streak_days', v_stats.streak_days);
END;
$$;
