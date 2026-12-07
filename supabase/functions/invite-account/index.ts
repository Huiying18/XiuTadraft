import { createClient } from "npm:@supabase/supabase-js@2";

const url = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const service = createClient(url, serviceKey, {
  auth: { persistSession: false, autoRefreshToken: false },
});

function reply(status: number, message: string) {
  return Response.json({ message }, { status });
}

Deno.serve(async (request) => {
  if (request.method !== "POST") return reply(405, "Use POST.");

  const token = request.headers.get("Authorization")?.match(/^Bearer (\S+)$/i)?.[1];
  if (!token) return reply(401, "Sign in again.");
  const { data: identity, error: authenticationError } = await service.auth.getUser(token);
  if (authenticationError || !identity.user) return reply(401, "Sign in again.");

  const { data: actor, error: profileError } = await service.from("profiles")
    .select("role,is_active").eq("id", identity.user.id).maybeSingle();
  if (profileError) return reply(503, "Could not verify access. Try again.");
  if (!actor?.is_active || actor.role !== "admin") return reply(403, "Admin access required.");

  let input;
  try {
    input = await request.json();
  } catch {
    return reply(400, "Invalid account details.");
  }
  if (!input || typeof input !== "object" || Array.isArray(input)) {
    return reply(400, "Invalid account details.");
  }
  const read = (key: string) => typeof input[key] === "string" ? input[key].trim() : "";
  const email = read("email").toLowerCase();
  const role = read("role");
  const displayName = read("display_name");
  const institutionalId = read("institutional_id").toUpperCase();
  const faculty = read("faculty");
  const programme = role === "student" ? read("programme") : "";
  const phone = read("phone");
  const allowedDomains = (Deno.env.get("XIU_TA_EMAIL_DOMAINS") ?? "")
    .split(",").map((domain) => domain.trim().toLowerCase()).filter(Boolean);

  if (!allowedDomains.length) return reply(503, "University email domains must be configured.");
  if (!serviceKey) return reply(503, "Account service is not configured.");
  if (
    !["student", "staff"].includes(role) || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
    email.length > 254 || !allowedDomains.includes(email.split("@")[1]) ||
    !/^[A-Z0-9][A-Z0-9-]{0,39}$/.test(institutionalId) || !displayName ||
    displayName.length > 120 || !faculty || faculty.length > 120 ||
    (role === "student" && !programme) || programme.length > 120 ||
    (phone && !/^[+\d() .-]{5,32}$/.test(phone))
  ) return reply(400, "Check the university email, ID, and required profile fields.");

  const { data: registered, error: lookupError } = await service.from("profiles")
    .select("id").eq("institutional_id", institutionalId).maybeSingle();
  if (lookupError) return reply(503, "Could not check the institutional ID. Try again.");
  if (registered) return reply(409, "That institutional ID is already in use.");
  const { data: existingEmail, error: emailLookupError } = await service.from("profiles")
    .select("id").eq("email", email).maybeSingle();
  if (emailLookupError) return reply(503, "Could not check the email. Try again.");
  if (existingEmail) return reply(409, "That university email is already in use.");

  const { data: invitation, error: inviteError } = await service.auth.admin.inviteUserByEmail(email);
  if (inviteError || !invitation.user) {
    return reply(inviteError?.status === 422 ? 409 : 502,
      "Could not send an invitation. Check whether the email is already registered and SMTP is working.");
  }

  const { error: saveError } = await service.from("profiles").insert({
    id: invitation.user.id, email, role, institutional_id: institutionalId,
    display_name: displayName, faculty, programme: programme || null, phone: phone || null,
  });
  if (saveError) {
    console.error("Invited identity profile write failed", saveError.code);
    return reply(saveError.code === "23505" ? 409 : 500,
      "The email was sent but the profile could not be saved. Review the identity in Supabase before retrying.");
  }
  return reply(201, "Invitation sent.");
});
