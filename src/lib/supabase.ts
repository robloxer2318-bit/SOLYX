import { createClient } from "@supabase/supabase-js";

const url = import.meta.env.VITE_SUPABASE_URL?.trim();
const anonKey = import.meta.env.VITE_SUPABASE_ANON_KEY?.trim();

function isValidSupabaseUrl(value: string | undefined): value is string {
  if (!value) return false;
  try {
    const parsed = new URL(value);
    const isLocalDevelopment =
      parsed.protocol === "http:" &&
      (parsed.hostname === "localhost" || parsed.hostname === "127.0.0.1");
    return parsed.protocol === "https:" || isLocalDevelopment;
  } catch {
    return false;
  }
}

export const isSupabaseConfigured = isValidSupabaseUrl(url) && Boolean(anonKey);

export const supabase = isSupabaseConfigured
  ? createClient(url, anonKey!, {
      auth: {
        autoRefreshToken: true,
        persistSession: true,
        detectSessionInUrl: true,
      },
    })
  : null;
