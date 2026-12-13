import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const EMAIL_REGEX = /^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$/;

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
    const authHeader = req.headers.get("Authorization") ?? "";
    if (!authHeader.startsWith("Bearer ")) {
      return jsonResponse({ error: "unauthorized", message: "Sesión no autorizada." }, 401);
    }

    const payload = await req.json();
    const newEmail = typeof payload?.newEmail === "string" ? payload.newEmail.trim().toLowerCase() : "";

    if (!EMAIL_REGEX.test(newEmail) || newEmail.endsWith("@username.elmercadito.local")) {
      return jsonResponse(
        { error: "invalid_email", message: "Ingresa un correo electrónico válido." },
        400,
      );
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;

    const supabaseUserClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { data: userData, error: getUserError } = await supabaseUserClient.auth.getUser();
    if (getUserError || !userData.user) {
      return jsonResponse({ error: "unauthorized", message: "La sesión ha expirado." }, 401);
    }

    const authUser = userData.user;
    const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { data: checkRows, error: checkError } = await supabaseAdmin.rpc(
      "auth_check_synthetic_email_change_verified",
      {
        p_user_id: authUser.id,
        p_new_email: newEmail,
      },
    );

    if (checkError || !Array.isArray(checkRows) || checkRows.length === 0) {
      return jsonResponse(
        { error: "check_failed", message: "No se pudo validar la verificación del correo." },
        500,
      );
    }

    const row = checkRows[0] as { ok: boolean; status: string; normalized_email: string | null };

    if (!row.ok) {
      if (row.status === "email_taken") {
        return jsonResponse(
          {
            error: "email_taken",
            message: "Este correo electrónico ya está registrado en otra cuenta.",
          },
          409,
        );
      }
      if (row.status === "pending_verification") {
        return jsonResponse(
          {
            error: "pending_verification",
            message: "El correo electrónico aún no ha sido verificado.",
          },
          409,
        );
      }
      return jsonResponse(
        {
          error: row.status || "association_not_allowed",
          message: "No se pudo completar la asociación de correo para esta cuenta.",
        },
        400,
      );
    }

    if (row.status === "already_completed") {
      return jsonResponse({
        success: true,
        email: row.normalized_email ?? newEmail,
      });
    }

    const verifiedEmail = row.normalized_email ?? newEmail;
    const existingMeta =
      authUser.user_metadata && typeof authUser.user_metadata === "object"
        ? { ...authUser.user_metadata }
        : {};

    const { error: updateError } = await supabaseAdmin.auth.admin.updateUserById(authUser.id, {
      email: verifiedEmail,
      email_confirm: true,
      user_metadata: {
        ...existingMeta,
        email_verified: true,
        is_synthetic_email: false,
      },
    });

    if (updateError) {
      const msg = (updateError.message ?? "").toLowerCase();
      if (msg.includes("already") || msg.includes("registered") || msg.includes("exists")) {
        return jsonResponse(
          {
            error: "email_taken",
            message: "Este correo electrónico ya está registrado en otra cuenta.",
          },
          409,
        );
      }
      return jsonResponse(
        { error: "update_failed", message: "No se pudo finalizar la asociación del correo." },
        500,
      );
    }

    return jsonResponse({
      success: true,
      email: verifiedEmail,
    });
  } catch (_) {
    return jsonResponse({ error: "bad_request", message: "Solicitud inválida." }, 400);
  }
});
