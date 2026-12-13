import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const USERNAME_REGEX = /^[a-zA-Z0-9_]{4,15}$/;
const RECOVERY_ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ";

function generateRecoveryCode(): string {
  const bytes = new Uint8Array(8);
  crypto.getRandomValues(bytes);
  let raw = "";
  for (let i = 0; i < 8; i++) {
    raw += RECOVERY_ALPHABET[bytes[i] % RECOVERY_ALPHABET.length];
  }
  return `MERC-${raw.slice(0, 4)}-${raw.slice(4, 8)}`;
}

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
    },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "method_not_allowed", message: "Método no permitido." }, 405);
  }

  try {
    const payload = await req.json();
    const username = typeof payload?.username === "string" ? payload.username.trim() : "";
    const password = typeof payload?.password === "string" ? payload.password : "";

    if (!USERNAME_REGEX.test(username)) {
      return jsonResponse(
        {
          error: "invalid_username",
          message: "El nombre de usuario debe tener entre 4 y 15 caracteres (solo letras, números y _).",
        },
        400,
      );
    }

    if (password.length < 8 || password.length > 72) {
      return jsonResponse(
        {
          error: "invalid_password",
          message: "La contraseña debe tener entre 8 y 72 caracteres.",
        },
        400,
      );
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;

    const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { data: existingRows, error: lookupError } = await supabaseAdmin.rpc(
      "auth_lookup_user_for_username",
      { p_username: username },
    );

    if (lookupError) {
      return jsonResponse(
        { error: "lookup_failed", message: "No se pudo validar la disponibilidad del usuario." },
        500,
      );
    }

    if (Array.isArray(existingRows) && existingRows.length > 0) {
      return jsonResponse(
        { error: "username_taken", message: "Este nombre de usuario ya está registrado. Elige otro." },
        409,
      );
    }

    const internalEmail = `${username.toLowerCase()}@username.elmercadito.local`;
    const recoveryCode = generateRecoveryCode();

    const { data: createdData, error: createError } = await supabaseAdmin.auth.admin.createUser({
      email: internalEmail,
      password,
      email_confirm: true,
      user_metadata: {
        username,
        full_name: username,
        is_synthetic_email: true,
      },
      app_metadata: {
        provider: "username",
        providers: ["username"],
      },
    });

    if (createError || !createdData.user) {
      const msg = (createError?.message ?? "").toLowerCase();
      if (msg.includes("already") || msg.includes("registered") || msg.includes("duplicate")) {
        return jsonResponse(
          { error: "username_taken", message: "Este nombre de usuario ya está registrado. Elige otro." },
          409,
        );
      }
      return jsonResponse(
        { error: "create_failed", message: "No se pudo crear la cuenta de usuario." },
        400,
      );
    }

    const createdUser = createdData.user;

    const { error: recoveryError } = await supabaseAdmin.rpc("auth_upsert_recovery_code", {
      p_user_id: createdUser.id,
      p_raw_code: recoveryCode,
    });

    if (recoveryError) {
      await supabaseAdmin.auth.admin.deleteUser(createdUser.id);
      return jsonResponse(
        { error: "recovery_init_failed", message: "No se pudo inicializar la recuperación segura de la cuenta." },
        500,
      );
    }

    const anonClient = createClient(supabaseUrl, anonKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { data: sessionData, error: signInError } = await anonClient.auth.signInWithPassword({
      email: internalEmail,
      password,
    });

    if (signInError || !sessionData.session) {
      return jsonResponse(
        { error: "session_failed", message: "Usuario creado, pero no se pudo abrir sesión automáticamente." },
        500,
      );
    }

    return jsonResponse(
      {
        userId: createdUser.id,
        username,
        recoveryCode,
        session: {
          access_token: sessionData.session.access_token,
          refresh_token: sessionData.session.refresh_token,
        },
      },
      201,
    );
  } catch {
    return jsonResponse({ error: "bad_request", message: "Solicitud inválida." }, 400);
  }
});
