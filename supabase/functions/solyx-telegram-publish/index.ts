import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const BOT_TOKEN = Deno.env.get("SOLYX_TELEGRAM_BOT_TOKEN");
const PUBLISH_KEY = Deno.env.get("SOLYX_TELEGRAM_PUBLISH_KEY");
const SUPABASE_URL = Deno.env.get("SUPABASE_URL");
const LEGACY_SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
const SECRET_KEYS_RAW = Deno.env.get("SUPABASE_SECRET_KEYS");
const CHANNEL = "@SOLYXlauncher";

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8" },
  });
}

function escapeHtml(value: string) {
  return value.replace(/[&<>"']/g, (ch) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
  })[ch]!);
}

function getDatabaseKey(): { key: string; legacy: boolean } | null {
  if (LEGACY_SERVICE_KEY) return { key: LEGACY_SERVICE_KEY, legacy: true };
  try {
    const keys = JSON.parse(SECRET_KEYS_RAW ?? "{}");
    if (typeof keys.default === "string" && keys.default) {
      return { key: keys.default, legacy: false };
    }
  } catch {
    // Ignore malformed optional key dictionary.
  }
  return null;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  if (!BOT_TOKEN || !PUBLISH_KEY) return json({ error: "Telegram secrets are not configured" }, 500);
  if (!SUPABASE_URL) return json({ error: "Supabase URL is unavailable" }, 500);

  const suppliedKey = req.headers.get("x-publish-key") ?? "";
  if (suppliedKey.length !== PUBLISH_KEY.length || suppliedKey !== PUBLISH_KEY) {
    return json({ error: "Unauthorized" }, 401);
  }

  const databaseKey = getDatabaseKey();
  if (!databaseKey) return json({ error: "Supabase server key is unavailable in Edge Function environment" }, 500);

  let body: Record<string, unknown>;
  try { body = await req.json(); }
  catch { return json({ error: "Invalid JSON body" }, 400); }

  const version = typeof body.version === "string" ? body.version.trim() : "";
  const title = typeof body.title === "string" ? body.title.trim() : "Обновление SOLYX Launcher";
  const notes = typeof body.notes === "string" ? body.notes.trim() : "";
  const retryStale = body.retry_stale === true;

  if (!version || version.length > 40) return json({ error: "version is required (max 40 characters)" }, 400);
  if (!title || title.length > 120 || notes.length > 2500) return json({ error: "Invalid title or notes length" }, 400);

  const dbHeaders: Record<string, string> = {
    "apikey": databaseKey.key,
    "Content-Type": "application/json",
  };
  if (databaseKey.legacy) dbHeaders["Authorization"] = "Bearer " + databaseKey.key;

  const tableUrl = SUPABASE_URL.replace(/\/$/, "") + "/rest/v1/telegram_release_publications";

  // A stale pending reservation is never removed automatically: Telegram may have
  // accepted the post before the function crashed. Require an explicit recovery flag
  // after an operator has checked the channel for that version.
  if (retryStale) {
    const staleBefore = new Date(Date.now() - 10 * 60 * 1000).toISOString();
    const staleUrl = tableUrl
      + "?version=eq." + encodeURIComponent(version)
      + "&status=eq.pending"
      + "&created_at=lt." + encodeURIComponent(staleBefore);
    const staleResponse = await fetch(staleUrl, {
      method: "DELETE",
      headers: { ...dbHeaders, "Prefer": "return=representation" },
    });
    if (!staleResponse.ok) {
      console.error("Could not inspect stale publication reservation:", staleResponse.status, await staleResponse.text());
      return json({ error: "Could not recover stale publication reservation" }, 500);
    }
    const removed = await staleResponse.json().catch(() => []);
    if (!Array.isArray(removed) || removed.length === 0) {
      return json({
        error: "No stale pending reservation older than 10 minutes was found. Check the version and its publication status.",
        version,
      }, 409);
    }
  }

  // Claim this version before contacting Telegram. The primary key makes this atomic.
  const claimResponse = await fetch(tableUrl, {
    method: "POST",
    headers: { ...dbHeaders, "Prefer": "return=minimal" },
    body: JSON.stringify({ version, status: "pending" }),
  });

  if (claimResponse.status === 409) {
    return json({ error: "Эта версия уже опубликована или сейчас публикуется", version }, 409);
  }
  if (!claimResponse.ok) {
    console.error("Could not claim release version:", claimResponse.status, await claimResponse.text());
    return json({ error: "Could not reserve release version in database" }, 500);
  }

  const publishedDate = new Intl.DateTimeFormat("ru-RU", {
    day: "2-digit", month: "long", year: "numeric", timeZone: "Asia/Krasnoyarsk",
  }).format(new Date());

  const lines = [
    "🟣 <b>SOLYX Launcher — новое обновление</b>",
    "",
    "<b>" + escapeHtml(title) + "</b>",
    "<b>Версия:</b> <code>" + escapeHtml(version) + "</code>",
    "<b>Дата:</b> " + escapeHtml(publishedDate),
  ];
  if (notes) lines.push("", "<b>Что нового:</b>", escapeHtml(notes));
  lines.push("", "Канал обновлений: https://t.me/SOLYXlauncher");

  try {
    const telegramResponse = await fetch("https://api.telegram.org/bot" + BOT_TOKEN + "/sendMessage", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        chat_id: CHANNEL,
        text: lines.join("\n"),
        parse_mode: "HTML",
        disable_web_page_preview: true,
      }),
    });

    const result = await telegramResponse.json().catch(() => null);
    if (!telegramResponse.ok || !result?.ok) {
      // Telegram explicitly rejected the request, so it is safe to release the claim.
      await fetch(tableUrl + "?version=eq." + encodeURIComponent(version), {
        method: "DELETE",
        headers: dbHeaders,
      });
      console.error("Telegram rejected message:", telegramResponse.status);
      return json({ error: "Telegram rejected the message; this version can be retried" }, 502);
    }

    const messageId = result.result?.message_id ?? null;
    const updateResponse = await fetch(tableUrl + "?version=eq." + encodeURIComponent(version), {
      method: "PATCH",
      headers: { ...dbHeaders, "Prefer": "return=minimal" },
      body: JSON.stringify({
        status: "sent",
        telegram_message_id: messageId,
        published_at: new Date().toISOString(),
      }),
    });

    if (!updateResponse.ok) {
      console.error("Message sent, but publication record update failed:", updateResponse.status, await updateResponse.text());
      return json({ ok: true, message_id: messageId, warning: "Posted to Telegram, but database status update needs review" }, 200);
    }

    return json({ ok: true, message_id: messageId, version });
  } catch (error) {
    // Network failure is ambiguous: Telegram may have accepted the post even if
    // this function did not receive its response. Keep the pending claim to prevent
    // duplicate posts; an operator must inspect the channel before retry_stale.
    console.error("Publication request failed; pending reservation retained:", error);
    return json({ error: "Publication outcome is unknown; reservation retained for manual review" }, 502);
  }
});