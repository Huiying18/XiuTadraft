import { createClient } from "npm:@supabase/supabase-js@2";

const url = Deno.env.get("SUPABASE_URL") ?? "";

function defaultKey(variable: string): string | null {
  try {
    const keys = JSON.parse(Deno.env.get(variable) ?? "{}");
    return typeof keys.default === "string" ? keys.default : null;
  } catch {
    return null;
  }
}

const serviceKey =
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ??
  defaultKey("SUPABASE_SECRET_KEYS") ??
  "";
const publishableKey =
  Deno.env.get("SUPABASE_ANON_KEY") ??
  Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ??
  defaultKey("SUPABASE_PUBLISHABLE_KEYS") ??
  "";

const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function reply(status: number, message: string) {
  return Response.json({ message }, { status, headers });
}

const admin = createClient(url, serviceKey, {
  auth: { persistSession: false, autoRefreshToken: false },
});
const passwordAuth = createClient(url, publishableKey, {
  auth: { persistSession: false, autoRefreshToken: false },
});

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers });
  }
  if (request.method !== "POST") return reply(405, "Use POST.");
  if (!url || !serviceKey || !publishableKey) {
    return reply(503, "Sign-in service is not configured.");
  }

  let input: unknown;
  try {
    input = await request.json();
  } catch {
    return reply(400, "Enter your student ID and password.");
  }
  if (!input || typeof input !== "object" || Array.isArray(input)) {
    return reply(400, "Enter your student ID and password.");
  }

  const values = input as Record<string, unknown>;
  const studentId = typeof values.student_id === "string"
    ? values.student_id.trim().toUpperCase()
    : "";
  const password = typeof values.password === "string" ? values.password : "";
  if (!/^[A-Z0-9][A-Z0-9 -]{0,39}$/.test(studentId) || !password || password.length > 128) {
    return reply(400, "Enter your student ID and password.");
  }

  const { data: profile, error: lookupError } = await admin
    .from("profiles")
    .select("email")
    .eq("institutional_id", studentId)
    .maybeSingle();
  if (lookupError) {
    console.error("Student sign-in lookup failed", lookupError.code);
    return reply(503, "Could not sign in right now. Try again.");
  }
  if (!profile?.email) return reply(401, "Student ID or password is incorrect.");

  const { data, error } = await passwordAuth.auth.signInWithPassword({
    email: profile.email,
    password,
  });
  if (error || !data.session) {
    return reply(401, "Student ID or password is incorrect.");
  }

  return Response.json(
    {
      access_token: data.session.access_token,
      refresh_token: data.session.refresh_token,
    },
    { status: 200, headers },
  );
});
