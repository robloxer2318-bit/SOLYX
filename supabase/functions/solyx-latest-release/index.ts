import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

Deno.serve(async (req: Request) => {
  const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "content-type", "Content-Type": "application/json", "Cache-Control": "no-store" };
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "GET") return new Response(JSON.stringify({ error: "method_not_allowed" }), { status: 405, headers: cors });
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) return new Response(JSON.stringify({ error: "server_not_configured" }), { status: 500, headers: cors });
  const sb = createClient(url, key, { auth: { persistSession: false } });
  const channel = new URL(req.url).searchParams.get("channel") === "beta" ? "beta" : "stable";
  const { data, error } = await sb.from("app_releases").select("version,channel,title,notes,platform,min_windows_build,package_path,package_sha256,package_size,published_at").eq("channel", channel).eq("is_published", true).order("published_at", { ascending: false }).limit(1).maybeSingle();
  if (error) return new Response(JSON.stringify({ error: "release_lookup_failed" }), { status: 500, headers: cors });
  if (!data) return new Response(JSON.stringify({ available: false, channel }), { status: 200, headers: cors });
  const { data: signed, error: signError } = await sb.storage.from("solyx-releases").createSignedUrl(data.package_path, 900);
  if (signError || !signed?.signedUrl) return new Response(JSON.stringify({ error: "package_url_failed" }), { status: 500, headers: cors });
  return new Response(JSON.stringify({ available: true, ...data, download_url: signed.signedUrl }), { status: 200, headers: cors });
});