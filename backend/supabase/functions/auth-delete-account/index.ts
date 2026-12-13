import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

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
      return jsonResponse(
        { error: "unauthorized", message: "Sesión requerida para eliminar la cuenta." },
        401,
      );
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

    // Verifica la identidad del usuario titular a partir del JWT del solicitante.
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { data: userData, error: userError } = await userClient.auth.getUser();
    if (userError || !userData?.user) {
      return jsonResponse(
        { error: "unauthorized", message: "Tu sesión expiró. Inicia sesión nuevamente para eliminar la cuenta." },
        401,
      );
    }

    const user = userData.user;
    const provider = String(user.app_metadata?.provider ?? "email");

    const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    // Registra únicamente UUID y proveedor sin PII antes del borrado definitivo en cascada.
    const { error: auditError } = await supabaseAdmin.rpc("auth_record_account_deletion", {
      p_user_id: user.id,
      p_auth_provider: provider,
    });

    if (auditError) {
      return jsonResponse(
        { error: "audit_failed", message: "No se pudo registrar la solicitud de eliminación." },
        500,
      );
    }

    // Hard delete en auth.users -> ON DELETE CASCADE elimina public.users, buyer_profiles,
    // provider_profiles y private.user_recovery_codes, e invalida sesiones activas.
    const { error: deleteError } = await supabaseAdmin.auth.admin.deleteUser(user.id, false);
    if (deleteError) {
      return jsonResponse(
        { error: "delete_failed", message: "No se pudo eliminar la cuenta definitivamente." },
        500,
      );
    }

    return jsonResponse({
      success: true,
      deletedUserId: user.id,
    });
  } catch {
    return jsonResponse({ error: "bad_request", message: "Solicitud inválida." }, 400);
  }
});
