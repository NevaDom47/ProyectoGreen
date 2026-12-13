import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const USERNAME_REGEX = /^[a-zA-Z0-9_]{4,15}$/;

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

    if (!USERNAME_REGEX.test(username) || password.length === 0) {
      return jsonResponse(
        { error: "invalid_credentials", message: "Usuario o contraseña incorrectos." },
        401,
      );
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;

    const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { data: rows, error: lookupError } = await supabaseAdmin.rpc(
      "auth_lookup_user_for_username",
      { p_username: username },
    );

    if (lookupError || !Array.isArray(rows) || rows.length === 0) {
      return jsonResponse(
        { error: "invalid_credentials", message: "Usuario o contraseña incorrectos." },
        401,
      );
    }

    const authEmail = rows[0]?.auth_email;
    if (typeof authEmail !== "string" || authEmail.length === 0) {
      return jsonResponse(
        { error: "invalid_credentials", message: "Usuario o contraseña incorrectos." },
        401,
      );
    }

    const anonClient = createClient(supabaseUrl, anonKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { data: sessionData, error: signInError } = await anonClient.auth.signInWithPassword({
      email: authEmail,
      password,
    });

    if (signInError || !sessionData.session) {
      return jsonResponse(
        { error: "invalid_credentials", message: "Usuario o contraseña incorrectos." },
        401,
      );
    }

    return jsonResponse({
      session: {
        access_token: sessionData.session.access_token,
        refresh_token: sessionData.session.refresh_token,
      },
    });
  } catch {
    return jsonResponse({ error: "bad_request", message: "Solicitud inválida." }, 400);
  }
});
