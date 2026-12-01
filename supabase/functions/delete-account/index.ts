import {
  createClient,
  type SupabaseClient,
} from "npm:@supabase/supabase-js@2.120.0";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const auth = { persistSession: false, autoRefreshToken: false };

function response(status: number) {
  return Response.json({ deleted: status === 200 }, {
    status,
    headers: corsHeaders,
  });
}

async function removeReceipts(
  bucket: ReturnType<SupabaseClient["storage"]["from"]>,
  prefix: string,
) {
  // Each batch is removed before requesting the next page at the same offset.
  for (;;) {
    const { data: entries, error } = await bucket.list(prefix, { limit: 100 });
    if (error) throw error;
    if (entries.length === 0) return;

    const paths: string[] = [];
    for (const entry of entries) {
      const path = `${prefix}/${entry.name}`;
      if (entry.id === null) {
        await removeReceipts(bucket, path);
      } else {
        paths.push(path);
      }
    }
    if (paths.length > 0) {
      const { error: removalError } = await bucket.remove(paths);
      if (removalError) throw removalError;
    }
  }
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders });
  }
  if (request.method !== "POST") return response(405);

  const token = request.headers.get("Authorization")?.match(
    /^Bearer ([^\s]+)$/i,
  )?.[1];
  if (!token) return response(401);

  const url = Deno.env.get("SUPABASE_URL")!;
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth,
  });
  const { data: { user }, error: authError } = await admin.auth.getUser(token);
  if (authError || !user?.email) return response(401);

  const body = await request.json().catch(() => null);
  if (typeof body?.password !== "string" || body.password.length === 0) {
    return response(400);
  }

  const verifier = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    auth,
  });
  const { data: verified, error: passwordError } = await verifier.auth
    .signInWithPassword({
      email: user.email,
      password: body.password,
    });
  if (passwordError?.status === 429) return response(429);
  if (passwordError && passwordError.status !== 400) return response(503);
  if (verified.user?.id !== user.id || !verified.session) return response(403);
  await verifier.auth.signOut({ scope: "local" });

  // Pause uploads before listing files. The lease expires if the function is interrupted.
  const now = new Date();
  const pauseUntil = new Date(now.getTime() + 10 * 60 * 1000).toISOString();
  const { data: profile, error: pauseError } = await admin.from("profiles")
    .update({ receipt_uploads_paused_until: pauseUntil })
    .eq("id", user.id)
    .or(
      `receipt_uploads_paused_until.is.null,receipt_uploads_paused_until.lte.${now.toISOString()}`,
    )
    .select("id")
    .maybeSingle();
  if (pauseError) {
    console.error("Could not pause receipt uploads", pauseError.code);
    return response(500);
  }
  if (!profile) return response(409);

  try {
    await removeReceipts(admin.storage.from("expense-receipts"), user.id);
    const { error } = await admin.auth.admin.deleteUser(user.id);
    if (error) throw error;
    return response(200);
  } catch (error) {
    console.error(
      "Could not finish removing account data",
      error instanceof Error ? error.name : "Unknown error",
    );
    const { error: releaseError } = await admin.from("profiles")
      .update({ receipt_uploads_paused_until: null })
      .eq("id", user.id)
      .eq("receipt_uploads_paused_until", pauseUntil);
    if (releaseError) {
      console.error("Could not resume receipt uploads", releaseError.code);
    }
    return response(500);
  }
});
