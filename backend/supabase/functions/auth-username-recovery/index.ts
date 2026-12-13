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
    const recoveryCode = typeof payload?.recoveryCode === "string" ? payload.recoveryCode.trim() : "";
    const newPassword = typeof payload?.newPassword === "string" ? payload.newPassword : "";

    if (!USERNAME_REGEX.test(username)) {
      return jsonResponse(
        { error: "invalid_username", message: "Ingresa un nombre de usuario válido (4 a 15 caracteres)." },
        400,
      );
    }

    if (recoveryCode.replace(/[^A-Za-z0-9]/g, "").length < 8) {
      return jsonResponse(
        { error: "invalid_recovery_code", message: "Ingresa tu código de recuperación válido." },
        400,
      );
    }

    if (newPassword.length < 8 || newPassword.length > 72) {
      return jsonResponse(
        { error: "invalid_password", message: "La nueva contraseña debe tener entre 8 y 72 caracteres." },
        400,
      );
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

    const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const newRecoveryCode = generateRecoveryCode();

    const { data: rows, error: rpcError } = await supabaseAdmin.rpc(
      "auth_verify_and_rotate_recovery_code",
      {
        p_username: username,
        p_raw_code: recoveryCode,
        p_new_raw_code: newRecoveryCode,
      },
    );

    if (rpcError || !Array.isArray(rows) || rows.length === 0) {
      return jsonResponse(
        { error: "recovery_failed", message: "No se pudo validar la recuperación en este momento." },
        500,
      );
    }

    const result = rows[0];
    if (!result.ok) {
      if (result.reason === "email_recovery_required") {
        return jsonResponse(
          {
            error: "email_recovery_required",
            message:
              "Esta cuenta está vinculada a un correo electrónico. Usa el método de Correo electrónico para restablecer tu clave.",
          },
          400,
        );
      }
      if (result.reason === "locked") {
        return jsonResponse(
          {
            error: "locked",
            message: "Demasiados intentos fallidos. Espera 15 minutos antes de intentar de nuevo.",
            lockedUntil: result.locked_until,
          },
          429,
        );
      }
      return jsonResponse(
        {
          error: "invalid_credentials",
          message: "El nombre de usuario o el código de recuperación es incorrecto.",
        },
        401,
      );
    }

    const { error: updateError } = await supabaseAdmin.auth.admin.updateUserById(result.user_id, {
      password: newPassword,
    });

    if (updateError) {
      return jsonResponse(
        { error: "password_update_failed", message: "No se pudo actualizar la contraseña." },
        500,
      );
    }

    return jsonResponse({
      success: true,
      newRecoveryCode,
    });
  } catch {
    return jsonResponse({ error: "bad_request", message: "Solicitud inválida." }, 400);
  }
});
