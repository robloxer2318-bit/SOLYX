import { useEffect, useState, type FormEvent, type ReactNode } from "react";
import type { Session } from "@supabase/supabase-js";
import { isSupabaseConfigured, supabase } from "./lib/supabase";

type Profile = {
  user_id: string;
  display_name: string;
  avatar_url: string | null;
  avatar_path: string | null;
};

type PrivacySettings = {
  presence_visibility: "everyone" | "friends" | "selected" | "nobody";
  friend_request_visibility: "everyone" | "nobody";
  dm_visibility: "everyone" | "friends" | "nobody";
  searchable: boolean;
  selected_friends: string[];
};

type Friend = {
  user_id: string;
  display_name: string;
};

type WorkshopItem = {
  id: string;
  user_id: string;
  title: string;
  description: string;
  category: "games" | "maps" | "mods" | "skins" | "tools" | "other";
  package_path: string;
  package_name: string;
  package_size: number;
  package_mime: string;
  cover_path: string | null;
  downloads: number;
  created_at: string;
  cover_url?: string | null;
};

type Mode = "signin" | "signup" | "forgot" | "recovery";

type ReleaseAsset = { name: string; browser_download_url: string; size: number; content_type: string };
type SolyxRelease = { id: number; name: string; tag_name: string; body: string | null; html_url: string; published_at: string; prerelease: boolean; draft: boolean; assets: ReleaseAsset[] };


export default function AccountPortal() {
  const [session, setSession] = useState<Session | null>(null);
  const [mode, setMode] = useState<Mode>("signin");
  const [profile, setProfile] = useState<Profile | null>(null);
  const [privacy, setPrivacy] = useState<PrivacySettings | null>(null);
  const [friends, setFriends] = useState<Friend[]>([]);
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [displayName, setDisplayName] = useState("");
  const [newPassword, setNewPassword] = useState("");
  const [avatarFile, setAvatarFile] = useState<File | null>(null);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState("");
  const [error, setError] = useState("");
  const [mfaFactors, setMfaFactors] = useState<Array<{ id: string; status: string; friendly_name?: string }>>([]);
  const [mfaSetup, setMfaSetup] = useState<{ factorId: string; qrCode: string; secret: string; challengeId: string } | null>(null);
  const [mfaCode, setMfaCode] = useState("");
  const [mfaLogin, setMfaLogin] = useState<{ factorId: string; challengeId: string } | null>(null);
  const [mfaGateReady, setMfaGateReady] = useState(false);
  const [guardSection, setGuardSection] = useState<"overview" | "authenticator" | "password">("overview");
  const [workshopTitle, setWorkshopTitle] = useState("Мой проект");
  const [workshopText, setWorkshopText] = useState("Создавай вместе с SOLYX");
  const [workshopSection, setWorkshopSection] = useState<"discover" | "my" | "publish">("discover");
  const [workshopSearch, setWorkshopSearch] = useState("");
  const [workshopCategory, setWorkshopCategory] = useState("Все");

  const [workshopSort, setWorkshopSort] = useState<"Популярное" | "Новое">("Популярное");
  const [workshopItems, setWorkshopItems] = useState<WorkshopItem[]>([]);
  const [workshopPackageFile, setWorkshopPackageFile] = useState<File | null>(null);
  const [workshopCoverFile, setWorkshopCoverFile] = useState<File | null>(null);
  const [workshopLoading, setWorkshopLoading] = useState(false);
  const [releases, setReleases] = useState<SolyxRelease[]>([]);
  const [releasesLoading, setReleasesLoading] = useState(false);
  const [releasesError, setReleasesError] = useState("");

  const [workshopUploading, setWorkshopUploading] = useState(false);
  const [activeTab, setActiveTab] = useState<"home" | "library" | "downloads" | "account" | "guard" | "workshop">("home");
  const workshopCategoryKey = ({ "Игры": "games", "Карты": "maps", "Моды": "mods", "Скины": "skins", "Инструменты": "tools" } as Record<string, string>)[workshopCategory] ?? "other";
  const filteredWorkshopItems = workshopItems
    .filter((item) => workshopCategory === "Все" || item.category === workshopCategoryKey)
    .filter((item) => !workshopSearch.trim() || `${item.title} ${item.description} ${item.package_name}`.toLowerCase().includes(workshopSearch.trim().toLowerCase()))
    .sort((a, b) => workshopSort === "Новое" ? Date.parse(b.created_at) - Date.parse(a.created_at) : b.downloads - a.downloads || Date.parse(b.created_at) - Date.parse(a.created_at));

  useEffect(() => {
    if (!supabase) return;
    let alive = true;

    supabase.auth.getSession().then(({ data, error: sessionError }) => {
      if (!alive) return;
      if (sessionError) setError(sessionError.message);
      setMfaGateReady(!data.session);
      setSession(data.session);
    }).catch((caught) => {
      if (!alive) return;
      setError(caught instanceof Error ? caught.message : "Не удалось восстановить сеанс из-за ошибки сети.");
    });

    const { data: listener } = supabase.auth.onAuthStateChange((event, nextSession) => {
      if (!alive) return;
      setMfaGateReady(!nextSession);
      setSession(nextSession);
      if (event === "PASSWORD_RECOVERY") setMode("recovery");
      if (event === "SIGNED_OUT") setProfile(null);
    });

    return () => {
      alive = false;
      listener.subscription.unsubscribe();
    };
  }, []);

  // Keep the application closed until Supabase confirms the session AAL.
  useEffect(() => {
    if (!supabase || !session?.user) {
      setMfaLogin(null);
      setMfaGateReady(true);
      return;
    }
    let alive = true;
    setMfaGateReady(false);
    (async () => {
      try {
        const { data: assurance, error: assuranceError } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
        if (assuranceError) throw assuranceError;
        if (assurance.nextLevel === "aal2" && assurance.currentLevel !== "aal2") {
          const { data: factors, error: factorsError } = await supabase.auth.mfa.listFactors();
          if (factorsError) throw factorsError;
          const factor = factors.totp.find((entry) => entry.status === "verified");
          if (!factor) throw new Error("Для аккаунта требуется повторная настройка двухфакторной защиты.");
          const { data: challenge, error: challengeError } = await supabase.auth.mfa.challenge({ factorId: factor.id });
          if (challengeError) throw challengeError;
          if (!alive) return;
          setMfaCode("");
          setMfaLogin({ factorId: factor.id, challengeId: challenge.id });
        } else {
          if (!alive) return;
          setMfaLogin(null);
        }
        if (alive) setMfaGateReady(true);
      } catch {
        if (!alive) return;
        setError("Не удалось проверить второй фактор. Сеанс закрыт для безопасности.");
        await supabase.auth.signOut();
        if (alive) setMfaGateReady(true);
      }
    })();
    return () => { alive = false; };
  }, [session?.access_token, session?.user?.id]);

  async function verifyMfaLogin(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!supabase || !mfaLogin) return;
    setBusy(true);
    setError("");
    setNotice("");
    try {
      const { error: verifyError } = await supabase.auth.mfa.verify({
        factorId: mfaLogin.factorId,
        challengeId: mfaLogin.challengeId,
        code: mfaCode.trim(),
      });
      if (verifyError) throw verifyError;
      setMfaLogin(null);
      setMfaCode("");
      setNotice("Вход подтверждён вторым фактором.");
    } catch (caught) {
      setError(caught instanceof Error ? caught.message : "Код не принят.");
    } finally {
      setBusy(false);
    }
  }

  useEffect(() => {
    if (!supabase || !session?.user || !mfaGateReady || mfaLogin) {
      setProfile(null);
      return;
    }

    let alive = true;
    const user = session.user;

    async function loadProfile() {
      const { data, error: readError } = await supabase!
        .from("solyx_profiles")
        .select("user_id,display_name,avatar_url,avatar_path")
        .eq("user_id", user.id)
        .maybeSingle();

      if (!alive) return;
      if (readError) {
        setError("Не удалось загрузить профиль: " + readError.message);
        return;
      }

      if (data) {
        setProfile(data as Profile);
        setDisplayName(data.display_name ?? "");
        return;
      }

      const fallbackName = (
        (typeof user.user_metadata?.display_name === "string" && user.user_metadata.display_name.trim()) ||
        user.email?.split("@")[0] ||
        "SOLYX User"
      ).slice(0, 48);

      const { data: created, error: createError } = await supabase!
        .from("solyx_profiles")
        .upsert(
          { user_id: user.id, display_name: fallbackName },
          { onConflict: "user_id" },
        )
        .select("user_id,display_name,avatar_url,avatar_path")
        .single();

      if (!alive) return;
      if (createError) {
        setError("Аккаунт создан, но профиль не удалось инициализировать: " + createError.message);
        return;
      }
      setProfile(created as Profile);
      setDisplayName(fallbackName);
    }

    void loadProfile().catch((caught) => {
      if (!alive) return;
      setError(
        "Не удалось загрузить профиль: " +
          (caught instanceof Error ? caught.message : "ошибка сети."),
      );
    });
    return () => {
      alive = false;
    };
  }, [session?.user?.id, mfaGateReady, Boolean(mfaLogin)]);

  useEffect(() => {
    if (!supabase || !session?.user || !mfaGateReady || mfaLogin) {
      setPrivacy(null);
      return;
    }
    let alive = true;
    Promise.all([
      supabase.rpc("solyx_get_my_privacy_settings"),
      supabase.rpc("solyx_list_friends"),
    ]).then(([privacyResult, friendsResult]) => {
      if (!alive) return;
      if (privacyResult.error) {
        setError("Не удалось загрузить настройки приватности: " + privacyResult.error.message);
      } else {
        setPrivacy(privacyResult.data as PrivacySettings);
      }
      if (friendsResult.error) {
        setError("Не удалось загрузить список друзей: " + friendsResult.error.message);
      } else {
        setFriends((friendsResult.data ?? []) as Friend[]);
      }
    }).catch((caught) => {
      if (!alive) return;
      setError(
        "Не удалось загрузить настройки аккаунта: " +
          (caught instanceof Error ? caught.message : "ошибка сети."),
      );
    });
    return () => {
      alive = false;
    };
  }, [session?.user?.id, mfaGateReady, Boolean(mfaLogin)]);


  useEffect(() => {
    if (!supabase || !session?.user) { setMfaFactors([]); setMfaSetup(null); return; }
    let alive = true;
    supabase.auth.mfa.listFactors().then(({ data, error: factorError }) => {
      if (!alive) return;
      if (factorError) { setError("Не удалось загрузить методы защиты: " + factorError.message); return; }
      setMfaFactors(data.totp ?? []);
    }).catch((caught) => { if (alive) setError(caught instanceof Error ? caught.message : "Не удалось загрузить методы защиты."); });
    return () => { alive = false; };
  }, [session?.user?.id]);

  async function refreshMfaFactors() {
    if (!supabase) return;
    const { data, error: factorError } = await supabase.auth.mfa.listFactors();
    if (factorError) throw factorError;
    setMfaFactors(data.totp ?? []);
  }

  async function beginMfaSetup() {
    if (!supabase) return;
    setBusy(true); setError(""); setNotice("");
    try {
      const { data, error: enrollError } = await supabase.auth.mfa.enroll({ factorType: "totp", friendlyName: "SOLYX" });
      if (enrollError) throw enrollError;
      const { data: challenge, error: challengeError } = await supabase.auth.mfa.challenge({ factorId: data.id });
      if (challengeError) throw challengeError;
      setMfaSetup({ factorId: data.id, qrCode: data.totp.qr_code, secret: data.totp.secret, challengeId: challenge.id });
      setNotice("Отсканируй QR-код приложением-аутентификатором и введи одноразовый код.");
    } catch (caught) {
      setError(caught instanceof Error ? caught.message : "Не удалось включить двухфакторную защиту.");
    } finally { setBusy(false); }
  }

  async function confirmMfaSetup(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!supabase || !mfaSetup) return;
    setBusy(true); setError(""); setNotice("");
    try {
      const { error: verifyError } = await supabase.auth.mfa.verify({ factorId: mfaSetup.factorId, challengeId: mfaSetup.challengeId, code: mfaCode.trim() });
      if (verifyError) throw verifyError;
      setMfaSetup(null); setMfaCode("");
      await refreshMfaFactors();
      setNotice("Двухфакторная защита включена.");
    } catch (caught) {
      setError(caught instanceof Error ? caught.message : "Код не принят. Проверь время на устройстве и попробуй снова.");
    } finally { setBusy(false); }
  }

  async function removeMfaFactor(factorId: string) {
    if (!supabase) return;
    if (!window.confirm("Отключить этот метод двухфакторной защиты?")) return;
    setBusy(true); setError(""); setNotice("");
    try {
      const { error: removeError } = await supabase.auth.mfa.unenroll({ factorId });
      if (removeError) throw removeError;
      await supabase.auth.refreshSession();
      await refreshMfaFactors();
      setNotice("Метод двухфакторной защиты отключён.");
    } catch (caught) {
      setError(caught instanceof Error ? caught.message : "Не удалось отключить метод защиты.");
    } finally { setBusy(false); }
  }

  async function loadWorkshopItems() {
    if (!supabase) return;
    setWorkshopLoading(true);
    try {
      const { data, error: listError } = await supabase
        .from("workshop_items")
        .select("id,user_id,title,description,category,package_path,package_name,package_size,package_mime,cover_path,downloads,created_at")
        .order("created_at", { ascending: false })
        .limit(100);
      if (listError) throw listError;
      const items = (data ?? []) as WorkshopItem[];
      const withCovers = await Promise.all(items.map(async (item) => {
        if (!item.cover_path) return { ...item, cover_url: null };
        const { data: signed } = await supabase!.storage.from("solyx-workshop").createSignedUrl(item.cover_path, 3600);
        return { ...item, cover_url: signed?.signedUrl ?? null };
      }));
      setWorkshopItems(withCovers);
    } catch (caught) {
      setError("Не удалось загрузить каталог Workshop: " + (caught instanceof Error ? caught.message : "ошибка сети."));
    } finally {
      setWorkshopLoading(false);
    }
  }

  useEffect(() => {
    if (!session?.user?.id || !supabase || !mfaGateReady || mfaLogin) {
      setWorkshopItems([]);
      return;
    }
    void loadWorkshopItems();
  }, [session?.user?.id, mfaGateReady, Boolean(mfaLogin)]);

  useEffect(() => {
    let alive = true;
    setReleasesLoading(true);
    fetch("https://api.github.com/repos/robloxer2318-bit/SOLYX/releases?per_page=12", {
      headers: { Accept: "application/vnd.github+json" },
    })
      .then(async (response) => {
        if (!response.ok) throw new Error(response.status === 403 ? "GitHub временно ограничил запросы. Открой страницу релизов напрямую." : "Не удалось получить список релизов.");
        return response.json() as Promise<SolyxRelease[]>;
      })
      .then((data) => {
        if (!alive) return;
        setReleases(Array.isArray(data) ? data.filter((release) => !release.draft) : []);
        setReleasesError("");
      })
      .catch((caught) => {
        if (!alive) return;
        setReleasesError(caught instanceof Error ? caught.message : "Ошибка сети.");
      })
      .finally(() => { if (alive) setReleasesLoading(false); });
    return () => { alive = false; };
  }, []);

  async function publishWorkshopItem(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!supabase || !session?.user) return;
    const title = workshopTitle.trim();
    const description = workshopText.trim();
    if (title.length < 3 || title.length > 64) {
      setError("Название должно содержать от 3 до 64 символов.");
      return;
    }
    if (description.length > 1200) {
      setError("Описание слишком длинное.");
      return;
    }
    if (!workshopPackageFile) {
      setError("Выбери ZIP-файл проекта.");
      return;
    }
    const lowerName = workshopPackageFile.name.toLowerCase();
    if (!lowerName.endsWith(".zip") || workshopPackageFile.size < 1 || workshopPackageFile.size > 100 * 1024 * 1024) {
      setError("Поддерживается ZIP-файл размером до 100 МБ.");
      return;
    }
    if (workshopCoverFile && (!["image/png", "image/jpeg", "image/webp"].includes(workshopCoverFile.type) || workshopCoverFile.size > 5 * 1024 * 1024)) {
      setError("Обложка должна быть PNG, JPEG или WebP размером до 5 МБ.");
      return;
    }

    setWorkshopUploading(true);
    setError("");
    setNotice("");
    const itemId = crypto.randomUUID();
    const packagePath = `${session.user.id}/${itemId}/package.zip`;
    const coverPath = workshopCoverFile ? `${session.user.id}/${itemId}/cover.${workshopCoverFile.type === "image/png" ? "png" : workshopCoverFile.type === "image/webp" ? "webp" : "jpg"}` : null;
    let rowCreated = false;
    try {
      const { error: insertError } = await supabase.from("workshop_items").insert({
        id: itemId,
        user_id: session.user.id,
        title,
        description,
        category: workshopCategoryKey,
        package_path: packagePath,
        package_name: workshopPackageFile.name.slice(0, 180),
        package_size: workshopPackageFile.size,
        package_mime: "application/zip",
        cover_path: null,
      });
      if (insertError) throw insertError;
      rowCreated = true;

      const { error: packageError } = await supabase.storage.from("solyx-workshop").upload(packagePath, workshopPackageFile, {
        contentType: "application/zip",
        upsert: false,
      });
      if (packageError) throw packageError;

      if (workshopCoverFile && coverPath) {
        const { error: coverError } = await supabase.storage.from("solyx-workshop").upload(coverPath, workshopCoverFile, {
          contentType: workshopCoverFile.type,
          upsert: false,
        });
        if (coverError) throw coverError;
        const { error: coverSaveError } = await supabase.from("workshop_items").update({ cover_path: coverPath }).eq("id", itemId);
        if (coverSaveError) throw coverSaveError;
      }

      setWorkshopPackageFile(null);
      setWorkshopCoverFile(null);
      setWorkshopTitle("Мой проект");
      setWorkshopText("Создавай вместе с SOLYX");
      await loadWorkshopItems();
      setWorkshopSection("my");
      setNotice("Публикация добавлена в SOLYX Workshop.");
    } catch (caught) {
      if (rowCreated) {
        await supabase.from("workshop_items").delete().eq("id", itemId);
        await supabase.storage.from("solyx-workshop").remove([packagePath, ...(coverPath ? [coverPath] : [])]);
      }
      setError("Не удалось опубликовать работу: " + (caught instanceof Error ? caught.message : "ошибка загрузки."));
    } finally {
      setWorkshopUploading(false);
    }
  }

  async function downloadWorkshopItem(item: WorkshopItem) {
    if (!supabase) return;
    try {
      const { data, error: signedError } = await supabase.storage.from("solyx-workshop").createSignedUrl(item.package_path, 300, { download: item.package_name });
      if (signedError) throw signedError;
      const { error: eventError } = await supabase.from("workshop_download_events").insert({
        item_id: item.id,
        user_id: session?.user.id,
      });
      if (!eventError) {
        setWorkshopItems((current) => current.map((entry) => entry.id === item.id ? { ...entry, downloads: entry.downloads + 1 } : entry));
      } else if (eventError.code !== "23505") {
        throw eventError;
      }
      const link = document.createElement("a");
      link.href = data.signedUrl;
      link.target = "_blank";
      link.rel = "noopener noreferrer";
      link.click();
    } catch (caught) {
      setError("Не удалось скачать публикацию: " + (caught instanceof Error ? caught.message : "ошибка доступа."));
    }
  }

  async function deleteWorkshopItem(item: WorkshopItem) {
    if (!supabase || !window.confirm(`Удалить «${item.title}» из Workshop? Это действие нельзя отменить.`)) return;
    try {
      const paths = [item.package_path, ...(item.cover_path ? [item.cover_path] : [])];
      const { error: removeError } = await supabase.storage.from("solyx-workshop").remove(paths);
      if (removeError) throw removeError;
      const { error: rowError } = await supabase.from("workshop_items").delete().eq("id", item.id);
      if (rowError) throw rowError;
      setWorkshopItems((current) => current.filter((entry) => entry.id !== item.id));
      setNotice("Публикация удалена.");
    } catch (caught) {
      setError("Не удалось удалить публикацию: " + (caught instanceof Error ? caught.message : "ошибка сети."));
    }
  }


  async function submitAuth(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!supabase || busy) return;

    const normalizedEmail = email.trim().toLowerCase();
    if (!normalizedEmail) {
      setError("Укажи адрес электронной почты.");
      return;
    }

    setBusy(true);
    setError("");
    setNotice("");

    try {
      if (mode === "signup") {
        const cleanDisplayName = displayName.trim();
        if (cleanDisplayName.length < 1 || cleanDisplayName.length > 48) {
          throw new Error("Имя должно содержать от 1 до 48 символов.");
        }
        if (password.length < 8) {
          throw new Error("Пароль должен содержать минимум 8 символов.");
        }

        const { data, error: authError } = await supabase.auth.signUp({
          email: normalizedEmail,
          password,
          options: { data: { display_name: cleanDisplayName } },
        });
        if (authError) throw authError;

        if (data.session) {
          setNotice("Аккаунт создан. Добро пожаловать в SOLYX.");
        } else {
          setNotice("Письмо для подтверждения отправлено. Подтверди адрес, затем войди.");
          setMode("signin");
        }
        return;
      }

      if (mode === "forgot") {
        const { error: resetError } = await supabase.auth.resetPasswordForEmail(normalizedEmail, {
          redirectTo: window.location.origin,
        });
        if (resetError) throw resetError;
        setNotice("Если адрес зарегистрирован, на него придёт письмо для сброса пароля.");
        return;
      }

      if (mode !== "signin") {
        throw new Error("Выбери действие авторизации и попробуй снова.");
      }
      if (!password) {
        throw new Error("Введи пароль.");
      }

      const { data, error: signInError } = await supabase.auth.signInWithPassword({
        email: normalizedEmail,
        password,
      });
      if (signInError) throw signInError;
      if (!data.session) {
        throw new Error("Supabase не создал сеанс. Проверь подтверждение почты и настройки авторизации.");
      }

      setPassword("");
      setNotice("Пароль принят. Проверяем SOLYX Guard…");
    } catch (caught) {
      const message = caught instanceof Error ? caught.message : "";
      if (message === "Invalid login credentials") {
        setError("Неверная почта или пароль. Проверь адрес, раскладку клавиатуры и попробуй ещё раз.");
      } else {
        setError(message || "Не удалось выполнить запрос. Проверь подключение и повтори попытку.");
      }
    } finally {
      setBusy(false);
    }
  }


  async function saveProfile(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!supabase || !session?.user) return;
    const cleanName = displayName.trim();
    if (cleanName.length < 1 || cleanName.length > 48) {
      setError("Имя должно содержать от 1 до 48 символов.");
      return;
    }

    setBusy(true);
    setError("");
    setNotice("");
    try {
      const { data, error: saveError } = await supabase
        .from("solyx_profiles")
        .upsert(
          { user_id: session.user.id, display_name: cleanName },
          { onConflict: "user_id" },
        )
        .select("user_id,display_name,avatar_url,avatar_path")
        .single();

      if (saveError) {
        setError("Не удалось сохранить профиль: " + saveError.message);
      } else {
        setProfile(data as Profile);
        setNotice("Изменения профиля сохранены.");
      }
    } catch (caught) {
      setError(
        "Не удалось сохранить профиль: " +
          (caught instanceof Error ? caught.message : "ошибка сети."),
      );
    } finally {
      setBusy(false);
    }
  }


  async function uploadAvatar() {
    if (!supabase || !session?.user || !avatarFile) return;
    const allowedTypes = ["image/png", "image/jpeg", "image/webp"];
    if (!allowedTypes.includes(avatarFile.type)) {
      setError("Поддерживаются только PNG, JPEG и WebP.");
      return;
    }
    if (avatarFile.size > 5 * 1024 * 1024) {
      setError("Размер аватара не должен превышать 5 МБ.");
      return;
    }

    setBusy(true);
    setError("");
    setNotice("");
    let uploadedPath: string | null = null;

    try {
      const extension = avatarFile.type === "image/jpeg" ? "jpg" : avatarFile.type.split("/")[1];
      const path = `${session.user.id}/${crypto.randomUUID()}.${extension}`;
      const { error: uploadError } = await supabase.storage
        .from("solyx-avatars")
        .upload(path, avatarFile, {
          cacheControl: "3600",
          contentType: avatarFile.type,
          upsert: false,
        });

      if (uploadError) {
        throw new Error("Не удалось загрузить аватар: " + uploadError.message);
      }
      uploadedPath = path;

      const { data: publicData } = supabase.storage.from("solyx-avatars").getPublicUrl(path);
      const cleanName = (displayName.trim() || profile?.display_name || "SOLYX User").slice(0, 48);
      const { data, error: saveError } = await supabase
        .from("solyx_profiles")
        .upsert(
          {
            user_id: session.user.id,
            display_name: cleanName,
            avatar_url: publicData.publicUrl,
            avatar_path: path,
          },
          { onConflict: "user_id" },
        )
        .select("user_id,display_name,avatar_url,avatar_path")
        .single();

      if (saveError) {
        throw new Error("Файл загружен, но профиль не обновлён: " + saveError.message);
      }

      const previousPath = profile?.avatar_path;
      setProfile(data as Profile);
      setDisplayName(cleanName);
      setAvatarFile(null);
      setNotice("Аватар обновлён.");
      uploadedPath = null;

      if (previousPath && previousPath !== path) {
        try {
          const { error: removeError } = await supabase.storage
            .from("solyx-avatars")
            .remove([previousPath]);
          if (removeError) {
            setNotice("Аватар обновлён, но предыдущий файл не удалось удалить: " + removeError.message);
          }
        } catch {
          setNotice("Аватар обновлён, но предыдущий файл не удалось удалить из-за ошибки сети.");
        }
      }
    } catch (caught) {
      let message =
        caught instanceof Error ? caught.message : "Не удалось загрузить аватар из-за ошибки сети.";
      if (uploadedPath) {
        try {
          const { error: cleanupError } = await supabase.storage
            .from("solyx-avatars")
            .remove([uploadedPath]);
          if (cleanupError) {
            message += " Временный файл не удалось автоматически удалить.";
          }
        } catch {
          message += " Временный файл не удалось автоматически удалить из-за ошибки сети.";
        }
      }
      setError(message);
    } finally {
      setBusy(false);
    }
  }


  async function savePrivacy() {
    if (!supabase || !privacy) return;
    setBusy(true);
    setError("");
    setNotice("");
    try {
      const { data, error: saveError } = await supabase.rpc("solyx_update_my_privacy_settings", {
        p_presence_visibility: privacy.presence_visibility,
        p_friend_request_visibility: privacy.friend_request_visibility,
        p_dm_visibility: privacy.dm_visibility,
        p_searchable: privacy.searchable,
        p_selected_friend_ids: privacy.presence_visibility === "selected" ? privacy.selected_friends : null,
      });
      if (saveError) {
        setError("Не удалось сохранить приватность: " + saveError.message);
      } else {
        setPrivacy(data as PrivacySettings);
        setNotice("Настройки приватности сохранены.");
      }
    } catch (caught) {
      setError(
        "Не удалось сохранить приватность: " +
          (caught instanceof Error ? caught.message : "ошибка сети."),
      );
    } finally {
      setBusy(false);
    }
  }


  async function updatePassword(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!supabase) return;
    if (newPassword.length < 8) {
      setError("Новый пароль должен содержать минимум 8 символов.");
      return;
    }
    setBusy(true);
    setError("");
    setNotice("");
    try {
      const { error: updateError } = await supabase.auth.updateUser({ password: newPassword });
      if (updateError) {
        setError(updateError.message);
      } else {
        setNotice("Пароль обновлён. Теперь можно пользоваться аккаунтом.");
        setMode("signin");
        setNewPassword("");
      }
    } catch (caught) {
      setError(caught instanceof Error ? caught.message : "Не удалось обновить пароль из-за ошибки сети.");
    } finally {
      setBusy(false);
    }
  }


  async function signOut() {
    if (!supabase) return;
    setBusy(true);
    setError("");
    setNotice("");
    try {
      const { error: signOutError } = await supabase.auth.signOut();
      if (signOutError) setError(signOutError.message);
    } catch (caught) {
      setError(caught instanceof Error ? caught.message : "Не удалось завершить сеанс из-за ошибки сети.");
    } finally {
      setBusy(false);
    }
  }

  if (!isSupabaseConfigured || !supabase) {
    return (
      <main className="shell">
        <section className="panel config-panel">
          <div className="brand-mark">S</div>
          <p className="eyebrow">SOLYX ECOSYSTEM</p>
          <h1>Account</h1>
          <p className="muted">Клиент подготовлен. Для подключения к SOLYX Core добавь параметры Supabase в локальный файл <code>.env</code>.</p>
          <div className="config-code">VITE_SUPABASE_URL<br />VITE_SUPABASE_ANON_KEY</div>
          <p className="hint">Используй только публичный ключ Supabase. Service-role key сюда добавлять нельзя.</p>
        </section>
      </main>
    );
  }

  if (session?.user && (!mfaGateReady || mfaLogin)) {
    return (
      <main className="shell auth-shell">
        <section className="panel auth-panel mfa-login-panel">
          <div className="brand-mark">S</div>
          <p className="eyebrow">SOLYX GUARD · MFA</p>
          <h1>{mfaLogin ? "Подтверждение входа" : "Проверка защиты"}</h1>
          <p className="muted">{mfaLogin ? "Введи одноразовый код из приложения-аутентификатора, чтобы завершить вход." : "Проверяем уровень защиты аккаунта. Доступ к данным пока закрыт."}</p>
          {mfaLogin && <form className="form" onSubmit={verifyMfaLogin}>
            <label htmlFor="mfaLoginCode"><span className="label-content"><Icon name="shield-check" />Код аутентификатора</span></label>
            <input id="mfaLoginCode" inputMode="numeric" autoComplete="one-time-code" maxLength={8} value={mfaCode} onChange={(event) => setMfaCode(event.target.value.replace(/\D/g, ""))} required />
            <button className="button primary icon-button" disabled={busy || mfaCode.length < 6}><Icon name="lock" />{busy ? "Проверяем…" : "Подтвердить вход"}</button>
          </form>}
          <Feedback error={error} notice={notice} />
          <button className="switch-link" type="button" onClick={signOut} disabled={busy}><Icon name="log-out" />Выйти из аккаунта</button>
        </section>
        <footer>Доступ к SOLYX откроется после проверки второго фактора.</footer>
      </main>
    );
  }

  if (session?.user && mode !== "recovery" && mfaGateReady) {
    return (
      <main className="shell dashboard-shell"><div className="app-layout"><aside className="app-sidebar"><a className="wordmark sidebar-brand" href="/"><span className="brand-mark small">S</span><span>SOLYX</span></a><p className="sidebar-caption">ПРОСТРАНСТВО</p><nav className="app-nav" aria-label="Разделы SOLYX"><button className={activeTab === "home" ? "nav-item active" : "nav-item"} onClick={() => setActiveTab("home")}><Icon name="home" />Главная</button><button className={activeTab === "library" ? "nav-item active" : "nav-item"} onClick={() => setActiveTab("library")}><Icon name="library" />Библиотека</button><button className={activeTab === "downloads" ? "nav-item active" : "nav-item"} onClick={() => setActiveTab("downloads")}><Icon name="download" />Загрузки</button><p className="sidebar-caption sidebar-caption-spaced">СЕРВИСЫ</p><button className={activeTab === "workshop" ? "nav-item active" : "nav-item"} onClick={() => setActiveTab("workshop")}><Icon name="blocks" />Workshop</button><button className={activeTab === "account" ? "nav-item active" : "nav-item"} onClick={() => setActiveTab("account")}><Icon name="user-round" />Account</button><button className={activeTab === "guard" ? "nav-item active" : "nav-item"} onClick={() => setActiveTab("guard")}><Icon name="shield-check" />Guard</button></nav><div className="sidebar-bottom"><div className="sidebar-user"><div className="avatar">{profile?.avatar_url ? <img src={profile.avatar_url} alt="" /> : (profile?.display_name || session.user.email || "S").slice(0, 1).toUpperCase()}</div><span><strong>{profile?.display_name || "SOLYX User"}</strong><small>Аккаунт SOLYX</small></span></div><button className="button quiet icon-button sidebar-logout" onClick={signOut} disabled={busy}><Icon name="logout" />Выйти</button></div></aside><div className="app-main"><header className="topbar"><div><p className="eyebrow">SOLYX ECOSYSTEM</p><h1 className="page-heading">{activeTab === "home" ? "Главная" : activeTab === "library" ? "Библиотека" : activeTab === "downloads" ? "Загрузки" : activeTab === "account" ? "Account" : activeTab === "guard" ? "Guard" : "Workshop"}</h1></div><span className="topbar-status"><i />Система активна</span></header>
        {activeTab === "home" && <section className="solyx-home-page">
          <div className="home-welcome">
            <div><p className="eyebrow">SOLYX ECOSYSTEM</p><h2>С возвращением, {profile?.display_name || "пользователь"}.</h2><p>Твоё пространство для приложений, проектов и сообщества.</p></div>
            <div className="home-welcome-mark">S<span>.</span></div>
          </div>
          <div className="home-stats-grid">
            <article className="home-stat-card"><span><Icon name="package" /></span><small>ПУБЛИКАЦИИ WORKSHOP</small><strong>{workshopItems.filter((item) => item.user_id === session.user.id).length}</strong><p>Твои опубликованные проекты</p></article>
            <article className="home-stat-card"><span><Icon name="shield-check" /></span><small>ЗАЩИТА АККАУНТА</small><strong>{mfaFactors.some((factor) => factor.status === "verified") ? "2FA включена" : "Базовая"}</strong><p>{mfaFactors.some((factor) => factor.status === "verified") ? "TOTP-аутентификатор подключён" : "Можно усилить через Guard"}</p></article>
            <article className="home-stat-card"><span><Icon name="user-round" /></span><small>ПРОФИЛЬ</small><strong>{profile?.display_name ? "Настроен" : "Загружается"}</strong><p>Единый аккаунт SOLYX</p></article>
          </div>
          <div className="home-section-heading"><div><p className="eyebrow">БЫСТРЫЙ ДОСТУП</p><h3>Продолжить работу</h3></div></div>
          <div className="home-shortcuts">
            <button type="button" className="home-shortcut-card" onClick={() => setActiveTab("library")}><span className="home-shortcut-icon"><Icon name="library" /></span><strong>Библиотека</strong><p>Твои приложения и доступные релизы SOLYX.</p><span className="home-shortcut-arrow">Открыть <Icon name="arrow-right" /></span></button>
            <button type="button" className="home-shortcut-card" onClick={() => setActiveTab("workshop")}><span className="home-shortcut-icon"><Icon name="blocks" /></span><strong>Workshop</strong><p>Открывай проекты сообщества и публикуй свои.</p><span className="home-shortcut-arrow">Открыть <Icon name="arrow-right" /></span></button>
            <button type="button" className="home-shortcut-card" onClick={() => setActiveTab("guard")}><span className="home-shortcut-icon"><Icon name="shield-check" /></span><strong>Guard</strong><p>Проверь защиту аккаунта и второй фактор.</p><span className="home-shortcut-arrow">Открыть <Icon name="arrow-right" /></span></button>
          </div>
          <div className="home-release-note"><span className="home-release-icon"><Icon name="info" /></span><div><strong>Первая версия SOLYX</strong><p>Библиотека и загрузки уже представлены в интерфейсе. Официальные установщики появятся после подготовки и проверки сборок.</p></div><button type="button" className="button quiet" onClick={() => setActiveTab("downloads")}>Статус релизов <Icon name="arrow-right" /></button></div>
        </section>}
        {activeTab === "library" && <section className="panel library-page">
          <div className="library-heading"><div><p className="eyebrow">YOUR COLLECTION</p><h2>Библиотека</h2><p className="muted">Официальные версии SOLYX из GitHub Releases. Игры с ПК появятся после подключения SOLYX Desktop.</p></div><span className="library-count">{releases.length} <small>релизов</small></span></div>
          {releasesLoading ? <div className="library-empty"><div className="empty-art"><Icon name="download" /></div><h3>Обновляем библиотеку…</h3><p>Получаем опубликованные версии из официального репозитория.</p></div> : releases.length === 0 ? <div className="library-empty"><div className="empty-art"><Icon name="library" /></div><h3>{releasesError ? "Не удалось загрузить версии" : "Публичных релизов пока нет"}</h3><p>{releasesError || "Когда появится официальный релиз, он автоматически отобразится здесь."}</p><a className="button primary" href="https://github.com/robloxer2318-bit/SOLYX/releases" target="_blank" rel="noreferrer"><Icon name="external-link" />Открыть GitHub Releases</a></div> : <div className="release-list">{releases.map((release) => <article className="release-card" key={release.id}><div className="release-card-head"><div><span className="release-version">{release.tag_name}</span><h3>{release.name || release.tag_name}</h3><p>{new Date(release.published_at).toLocaleDateString("ru-RU")} · {release.prerelease ? "Предварительная версия" : "Релиз"}</p></div><a href={release.html_url} target="_blank" rel="noreferrer" aria-label="Открыть описание релиза"><Icon name="external-link" /></a></div><p className="release-description">{(release.body || "Описание версии не добавлено.").slice(0, 360)}</p><div className="release-assets">{release.assets.length ? release.assets.map((asset) => <a key={asset.name} href={asset.browser_download_url} target="_blank" rel="noreferrer"><Icon name="download" /><span><strong>{asset.name}</strong><small>{(asset.size / 1048576).toFixed(1)} МБ</small></span></a>) : <span className="hint">Файлы для скачивания не прикреплены.</span>}</div></article>)}</div>}
          <div className="library-footer-note"><Icon name="info" /><span>Это каталог опубликованных файлов, а не список установленных приложений. Android не устанавливает Windows/Linux-программы.</span></div>
        </section>}
        {activeTab === "downloads" && <section className="panel downloads-page">
          <div className="library-heading"><div><p className="eyebrow">DOWNLOAD CENTER</p><h2>Загрузки</h2><p className="muted">Файлы и версии, доступные в официальных релизах.</p></div><span className="download-state-pill"><i/>{releasesLoading ? "Обновление…" : `${releases.reduce((sum, release) => sum + release.assets.length, 0)} файлов`}</span></div>
          {releasesError && <div className="feedback error">{releasesError}</div>}
          {releases.flatMap((release) => release.assets.map((asset) => ({...asset, releaseName: release.name || release.tag_name, releaseTag: release.tag_name}))).length === 0 ? <div className="downloads-empty"><div className="empty-art"><Icon name="download" /></div><h3>{releasesLoading ? "Загружаем файлы…" : "Файлов пока нет"}</h3><p>Когда в GitHub Releases будут опубликованы установщики или архивы, они появятся здесь.</p><a className="button quiet" href="https://github.com/robloxer2318-bit/SOLYX/releases" target="_blank" rel="noreferrer"><Icon name="external-link" />Открыть GitHub Releases</a></div> : <div className="release-assets download-assets">{releases.flatMap((release) => release.assets.map((asset) => ({...asset, releaseName: release.name || release.tag_name, releaseTag: release.tag_name}))).map((asset) => <a key={asset.browser_download_url} href={asset.browser_download_url} target="_blank" rel="noreferrer"><Icon name="download" /><span><strong>{asset.name}</strong><small>{asset.releaseTag} · {(asset.size / 1048576).toFixed(1)} МБ</small></span></a>)}</div>}
          <div className="downloads-info-row"><span><Icon name="shield-check" /></span><div><strong>Только официальные файлы</strong><p>Список берётся из GitHub Releases репозитория SOLYX. Перед установкой проверяй название и описание сборки.</p></div></div>
        </section>}
        {activeTab === "account" && <section className="panel account-panel">
          <p className="eyebrow">ЕДИНЫЙ АККАУНТ</p>
          <h1>Твой SOLYX</h1>
          <p className="muted">Сессия активна. Профиль связан с SOLYX Core.</p>
          <div className="identity">
            <div className="avatar">
              {profile?.avatar_url
                ? <img src={profile.avatar_url} alt="Аватар профиля" />
                : (profile?.display_name || session.user.email || "S").slice(0, 1).toUpperCase()}
            </div>
            <div>
              <strong>{profile?.display_name || "Загрузка профиля…"}</strong>
              <span>{session.user.email}</span>
            </div>
            <span className="status-dot">Активен</span>
          </div>
          <form onSubmit={saveProfile} className="form">
            <label htmlFor="displayName"><span className="label-content"><Icon name="user" />Отображаемое имя</span></label>
            <input id="displayName" value={displayName} onChange={(e) => setDisplayName(e.target.value)} maxLength={48} required />
            <button className="button primary icon-button" disabled={busy}><Icon name="save" />Сохранить профиль</button>
          </form>
          <div className="avatar-upload">
            <label htmlFor="avatarFile"><span className="label-content"><Icon name="image" />Аватар профиля</span></label>
            <input
              id="avatarFile"
              type="file"
              accept="image/png,image/jpeg,image/webp"
              onChange={(e) => setAvatarFile(e.target.files?.[0] ?? null)}
            />
            <span className="hint">PNG, JPEG или WebP · до 5 МБ</span>
            <button className="button quiet" type="button" onClick={uploadAvatar} disabled={busy || !avatarFile}>
              <Icon name="upload" />{busy ? "Загружаю…" : "Загрузить аватар"}
            </button>
          </div>
          {privacy && (
            <section className="privacy-panel">
              <div className="divider" />
              <p className="eyebrow">НАСТРОЙКИ АККАУНТА</p>
              <h2 className="heading-icon"><Icon name="shield" />Приватность</h2>
              <div className="privacy-grid">
                <label>
                  <span className="label-content"><Icon name="eye" />Кто может видеть присутствие</span>
                  <select
                    value={privacy.presence_visibility}
                    onChange={(e) => setPrivacy({ ...privacy, presence_visibility: e.target.value as PrivacySettings["presence_visibility"] })}
                  >
                    <option value="everyone">Все пользователи</option>
                    <option value="friends">Только друзья</option>
                    <option value="selected">Выбранные друзья</option>
                    <option value="nobody">Никто</option>
                  </select>
                </label>
                {privacy.presence_visibility === "selected" && (
                  <div className="selected-friends">
                    <strong>Кому показывать присутствие</strong>
                    {friends.length === 0 ? (
                      <p className="hint">Пока нет друзей для выбора. Добавь друзей, чтобы настроить этот список.</p>
                    ) : friends.map((friend) => (
                      <label key={friend.user_id} className="friend-option">
                        <input
                          type="checkbox"
                          checked={privacy.selected_friends.includes(friend.user_id)}
                          onChange={(event) => setPrivacy({
                            ...privacy,
                            selected_friends: event.target.checked
                              ? [...new Set([...privacy.selected_friends, friend.user_id])]
                              : privacy.selected_friends.filter((id) => id !== friend.user_id),
                          })}
                        />
                        <span>{friend.display_name}</span>
                      </label>
                    ))}
                  </div>
                )}
                <label>
                  <span className="label-content"><Icon name="users" />Кто может отправлять заявки</span>
                  <select
                    value={privacy.friend_request_visibility}
                    onChange={(e) => setPrivacy({ ...privacy, friend_request_visibility: e.target.value as PrivacySettings["friend_request_visibility"] })}
                  >
                    <option value="everyone">Все пользователи</option>
                    <option value="nobody">Никто</option>
                  </select>
                </label>
                <label>
                  <span className="label-content"><Icon name="message" />Кто может писать в личные сообщения</span>
                  <select
                    value={privacy.dm_visibility}
                    onChange={(e) => setPrivacy({ ...privacy, dm_visibility: e.target.value as PrivacySettings["dm_visibility"] })}
                  >
                    <option value="everyone">Все пользователи</option>
                    <option value="friends">Только друзья</option>
                    <option value="nobody">Никто</option>
                  </select>
                </label>
                <label className="privacy-check">
                  <input
                    type="checkbox"
                    checked={privacy.searchable}
                    onChange={(e) => setPrivacy({ ...privacy, searchable: e.target.checked })}
                  />
                  <span className="label-content"><Icon name="search" />Показывать мой профиль в поиске</span>
                </label>
              </div>
              <button className="button primary" type="button" onClick={savePrivacy} disabled={busy}>
                <Icon name="save" />Сохранить приватность
              </button>
              <p className="hint">Ограничения проверяются сервером, а не только интерфейсом.</p>
            </section>
          )}
          <div className="divider" />
        </section>}
        {activeTab === "guard" && <section className="panel module-panel guard-page" id="guard">
          <div className="guard-heading">
            <div>
              <p className="eyebrow">SOLYX GUARD</p>
              <h2 className="heading-icon"><Icon name="shield-check" />Защита аккаунта</h2>
              <p className="muted">Управляй безопасностью входа и настройками защиты аккаунта.</p>
            </div>
            <div className="guard-status-pill"><span className="security-indicator" />{mfaFactors.some((factor) => factor.status === "verified") ? "Защита активна" : "Базовая защита"}</div>
          </div>
          <div className="guard-toolbar">
            <div className="guard-tabs" role="tablist" aria-label="Разделы SOLYX Guard">
              <button type="button" role="tab" aria-selected={guardSection === "overview"} className={guardSection === "overview" ? "guard-tab active" : "guard-tab"} onClick={() => setGuardSection("overview")}><Icon name="layout-dashboard" />Обзор</button>
              <button type="button" role="tab" aria-selected={guardSection === "authenticator"} className={guardSection === "authenticator" ? "guard-tab active" : "guard-tab"} onClick={() => setGuardSection("authenticator")}><Icon name="shield-check" />Аутентификатор</button>
              <button type="button" role="tab" aria-selected={guardSection === "password"} className={guardSection === "password" ? "guard-tab active" : "guard-tab"} onClick={() => setGuardSection("password")}><Icon name="key-round" />Пароль</button>
            </div>
          </div>
          {guardSection === "overview" && <>
            <div className="guard-overview-grid">
              <article className="guard-overview-card">
                <span className="guard-card-icon"><Icon name="user-round-check" /></span>
                <div><small>СЕАНС</small><strong>Активен</strong><p>Ты вошёл в SOLYX Core.</p></div>
                <span className="guard-card-state">Онлайн</span>
              </article>
              <article className="guard-overview-card">
                <span className="guard-card-icon"><Icon name="mail" /></span>
                <div><small>ЭЛЕКТРОННАЯ ПОЧТА</small><strong>{session.user.email_confirmed_at ? "Подтверждена" : "Ожидает подтверждения"}</strong><p>{session.user.email}</p></div>
                <span className={session.user.email_confirmed_at ? "guard-card-state" : "guard-card-state pending"}>{session.user.email_confirmed_at ? "Готово" : "Нужно действие"}</span>
              </article>
              <article className="guard-overview-card">
                <span className="guard-card-icon"><Icon name="shield" /></span>
                <div><small>ДВУХФАКТОРНАЯ ЗАЩИТА</small><strong>{mfaFactors.some((factor) => factor.status === "verified") ? "Включена" : "Не настроена"}</strong><p>{mfaFactors.some((factor) => factor.status === "verified") ? "TOTP-аутентификатор подключён." : "Добавь приложение-аутентификатор."}</p></div>
                <span className={mfaFactors.some((factor) => factor.status === "verified") ? "guard-card-state" : "guard-card-state pending"}>{mfaFactors.some((factor) => factor.status === "verified") ? "Защищено" : "Рекомендуется"}</span>
              </article>
            </div>
            <div className="guard-next-step">
              <div><p className="eyebrow">РЕКОМЕНДАЦИЯ</p><h3>Усиль защиту аккаунта</h3><p>Подключи приложение-аутентификатор, чтобы подтверждать вход одноразовым кодом.</p></div>
              <button className="button primary" type="button" onClick={() => setGuardSection("authenticator")}>Настроить <Icon name="arrow-right" /></button>
            </div>
          </>}
          {guardSection === "authenticator" && <div className="guard-subpage">
            <div className="guard-subpage-heading"><div><p className="eyebrow">TWO-FACTOR AUTHENTICATION</p><h3>Приложение-аутентификатор</h3><p className="hint">Используй Google Authenticator или другое приложение с поддержкой TOTP.</p></div><span className={mfaFactors.some((factor) => factor.status === "verified") ? "guard-card-state" : "guard-card-state pending"}>{mfaFactors.some((factor) => factor.status === "verified") ? "Подключено" : "Не подключено"}</span></div>
            {mfaFactors.map((factor) => <div className="factor-row" key={factor.id}>
              <span><Icon name="key-round" />{factor.friendly_name || "Аутентификатор"} · {factor.status === "verified" ? "Подтверждён" : "Не подтверждён"}</span>
              <button className="button quiet" type="button" disabled={busy} onClick={() => removeMfaFactor(factor.id)}>Отключить</button>
            </div>)}
            {mfaSetup ? <form className="mfa-setup" onSubmit={confirmMfaSetup}>
              <h3>Подключение аутентификатора</h3>
              <p className="hint">Отсканируй QR-код в приложении-аутентификаторе. Если сканирование недоступно, введи секрет вручную.</p>
              <img className="mfa-qr" src={mfaSetup.qrCode} alt="QR-код для настройки двухфакторной защиты" />
              <label>Секретный ключ</label>
              <code className="mfa-secret">{mfaSetup.secret}</code>
              <label htmlFor="mfaCode">Одноразовый код</label>
              <input id="mfaCode" inputMode="numeric" autoComplete="one-time-code" maxLength={8} value={mfaCode} onChange={(event) => setMfaCode(event.target.value.replace(/\D/g, ""))} required />
              <button className="button primary" disabled={busy || mfaCode.length < 6}>Подтвердить и включить</button>
              <button className="button quiet" type="button" onClick={() => { setMfaSetup(null); setMfaCode(""); }}>Отмена</button>
            </form> : <div className="guard-action-panel">
              <div><strong>{mfaFactors.some((factor) => factor.status === "verified") ? "Аутентификатор уже подключён" : "Добавить аутентификатор"}</strong><p>{mfaFactors.some((factor) => factor.status === "verified") ? "Двухфакторная защита настроена для этого аккаунта." : "При следующей настройке отсканируй QR-код и подтверди подключение кодом."}</p></div>
              <button className="button primary" type="button" onClick={beginMfaSetup} disabled={busy || mfaFactors.some((factor) => factor.status === "verified")}><Icon name="shield-check" />Добавить</button>
            </div>}
            <p className="hint">Не передавай QR-код, секретный ключ или одноразовые коды другим людям.</p>
          </div>}
          {guardSection === "password" && <div className="guard-subpage guard-password-page">
            <div className="guard-subpage-heading"><div><p className="eyebrow">ACCOUNT CREDENTIALS</p><h3>Пароль аккаунта</h3><p className="hint">Установи новый пароль для входа в SOLYX.</p></div><span className="guard-card-icon"><Icon name="lock" /></span></div>
            <form className="form guard-password-form" onSubmit={updatePassword}>
              <label htmlFor="guardNewPassword"><span className="label-content"><Icon name="lock" />Новый пароль</span></label>
              <input id="guardNewPassword" type="password" autoComplete="new-password" value={newPassword} onChange={(event) => setNewPassword(event.target.value)} minLength={8} required />
              <p className="hint">Минимум 8 символов. Не используй пароль от других сайтов.</p>
              <button className="button primary icon-button" disabled={busy}><Icon name="key-round" />Обновить пароль</button>
            </form>
          </div>}
        </section>}

        {activeTab === "workshop" && <section className="workshop-page" id="workshop">
          <div className="workshop-hero">
            <div className="workshop-hero-copy">
              <p className="eyebrow">SOLYX COMMUNITY</p>
              <h2>Мастерская</h2>
              <p>Находи пользовательские проекты, делись своими работами и собирай коллекцию.</p>
              <button className="button primary icon-button" type="button" onClick={() => setWorkshopSection("publish")}><Icon name="upload-cloud" />Опубликовать работу</button>
            </div>
            <div className="workshop-hero-art"><div className="hero-art-orbit orbit-one" /><div className="hero-art-orbit orbit-two" /><div className="hero-art-tile"><Icon name="blocks" /></div><span>CREATE · SHARE · PLAY</span></div>
          </div>
          <div className="workshop-toolbar">
            <div className="workshop-tabs" role="tablist" aria-label="Разделы мастерской">
              <button className={workshopSection === "discover" ? "workshop-tab active" : "workshop-tab"} onClick={() => setWorkshopSection("discover")}><Icon name="compass" />Обзор</button>
              <button className={workshopSection === "my" ? "workshop-tab active" : "workshop-tab"} onClick={() => setWorkshopSection("my")}><Icon name="folder" />Мои работы</button>
              <button className={workshopSection === "publish" ? "workshop-tab active" : "workshop-tab"} onClick={() => setWorkshopSection("publish")}><Icon name="plus-square" />Загрузить</button>
            </div>
            {workshopSection === "discover" && <div className="workshop-search"><Icon name="search" /><input aria-label="Поиск в мастерской" placeholder="Поиск по мастерской…" value={workshopSearch} onChange={(event) => setWorkshopSearch(event.target.value)} /></div>}
          </div>
          {workshopSection === "discover" && <>
            <div className="workshop-discovery-layout">
              <aside className="workshop-categories">
                <p className="sidebar-caption">КАТЕГОРИИ</p>
                {["Все", "Игры", "Карты", "Моды", "Скины", "Инструменты"].map((category) => <button key={category} className={workshopCategory === category ? "category-button active" : "category-button"} onClick={() => setWorkshopCategory(category)}>{category}</button>)}
              </aside>
              <div className="workshop-discovery">
                <div className="workshop-section-heading"><div><p className="eyebrow">ОТ СООБЩЕСТВА</p><h3>Популярное в мастерской</h3></div><select aria-label="Сортировка" value={workshopSort} onChange={(event) => setWorkshopSort(event.target.value as typeof workshopSort)}><option>Популярное</option><option>Новое</option></select></div>
                {workshopLoading ? <div className="workshop-empty"><p>Загружаем каталог…</p></div> : filteredWorkshopItems.length === 0 ? <div className="workshop-empty">
                  <div className="empty-art"><Icon name="package-open" /></div>
                  <h3>{workshopItems.length ? "Ничего не найдено" : "Пока нет опубликованных работ"}</h3>
                  <p>{workshopItems.length ? "Измени поисковый запрос или категорию." : "Добавь первую публикацию — она появится здесь у остальных пользователей SOLYX."}</p>
                  <button className="button primary icon-button" onClick={() => setWorkshopSection("publish")}><Icon name="upload-cloud" />Добавить работу</button>
                </div> : <div className="workshop-item-grid">{filteredWorkshopItems.map((item) => <article className="workshop-item-card" key={item.id}>
                  <div className="workshop-item-cover">{item.cover_url ? <img src={item.cover_url} alt="" /> : <div className="workshop-item-cover-placeholder"><Icon name="blocks" /></div>}<span>{({games:"Игра",maps:"Карта",mods:"Мод",skins:"Скин",tools:"Инструмент",other:"Другое"} as Record<string,string>)[item.category]}</span></div>
                  <div className="workshop-item-info"><h4>{item.title}</h4><p>{item.description || "Без описания"}</p><div className="workshop-item-meta"><span><Icon name="download" />{item.downloads}</span><span>{(item.package_size / 1048576).toFixed(1)} МБ</span></div><div className="workshop-item-actions"><button className="button primary" onClick={() => downloadWorkshopItem(item)}><Icon name="download" />Скачать</button>{item.user_id === session.user.id && <button className="button quiet" onClick={() => deleteWorkshopItem(item)} aria-label="Удалить публикацию"><Icon name="trash-2" /></button>}</div></div>
                </article>)}</div>}
              </div>
            </div>
          </>}
          {workshopSection === "my" && <div className="workshop-my-page">
            <div className="workshop-section-heading"><div><p className="eyebrow">CREATOR LIBRARY</p><h3>Мои публикации</h3></div><button className="button primary" onClick={() => setWorkshopSection("publish")}><Icon name="plus" />Добавить</button></div>
            {workshopLoading ? <div className="workshop-empty">Загружаем…</div> : workshopItems.filter((item) => item.user_id === session.user.id).length === 0 ? <div className="workshop-empty personal-empty"><div className="empty-art"><Icon name="folder-open" /></div><h3>Здесь пока пусто</h3><p>Загруженные тобой работы будут отображаться в этой библиотеке.</p><button className="button primary" onClick={() => setWorkshopSection("publish")}>Опубликовать первую работу</button></div> : <div className="workshop-item-grid">{workshopItems.filter((item) => item.user_id === session.user.id).map((item) => <article className="workshop-item-card" key={item.id}><div className="workshop-item-cover">{item.cover_url ? <img src={item.cover_url} alt="" /> : <div className="workshop-item-cover-placeholder"><Icon name="blocks" /></div>}</div><div className="workshop-item-info"><h4>{item.title}</h4><p>{item.description || "Без описания"}</p><div className="workshop-item-meta"><span><Icon name="download" />{item.downloads}</span><span>{new Date(item.created_at).toLocaleDateString("ru-RU")}</span></div><div className="workshop-item-actions"><button className="button primary" onClick={() => downloadWorkshopItem(item)}><Icon name="download" />Скачать</button><button className="button quiet" onClick={() => deleteWorkshopItem(item)}><Icon name="trash-2" />Удалить</button></div></div></article>)}</div>}
          </div>}
          {workshopSection === "publish" && <div className="workshop-publish-layout">
            <div className="workshop-publish-copy"><p className="eyebrow">CREATOR STUDIO</p><h3>Опубликовать проект</h3><p>Добавь ZIP-архив проекта и описание. Публикация появится в общем каталоге SOLYX Workshop.</p><div className="publish-status"><Icon name="shield-check" /><span><strong>Загрузка в SOLYX Core</strong><small>Файлы хранятся в закрытом Storage. Доступ выдаётся через временные ссылки.</small></span></div><div className="publish-status"><Icon name="info" /><span><strong>Ограничения</strong><small>ZIP до 100 МБ. Обложка PNG, JPEG или WebP до 5 МБ.</small></span></div></div>
            <form className="workshop-editor" onSubmit={publishWorkshopItem}>
              <label htmlFor="workshopTitle">Название работы</label><input id="workshopTitle" value={workshopTitle} maxLength={64} onChange={(event) => setWorkshopTitle(event.target.value)} placeholder="Название проекта" required minLength={3} />
              <label htmlFor="workshopText">Описание</label><textarea id="workshopText" rows={4} maxLength={1200} value={workshopText} onChange={(event) => setWorkshopText(event.target.value)} placeholder="Расскажи, что делает твоя работа…" />
              <label htmlFor="workshopCategory">Категория</label><select id="workshopCategory" value={workshopCategory} onChange={(event) => setWorkshopCategory(event.target.value)}><option>Игры</option><option>Карты</option><option>Моды</option><option>Скины</option><option>Инструменты</option><option>Другое</option></select>
              <label htmlFor="workshopPackage">Файл проекта (.zip)</label><input id="workshopPackage" type="file" accept=".zip,application/zip" onChange={(event) => setWorkshopPackageFile(event.target.files?.[0] ?? null)} required /><span className="hint">{workshopPackageFile ? `${workshopPackageFile.name} · ${(workshopPackageFile.size / 1048576).toFixed(1)} МБ` : "ZIP-архив до 100 МБ"}</span>
              <label htmlFor="workshopCover">Обложка (необязательно)</label><input id="workshopCover" type="file" accept="image/png,image/jpeg,image/webp" onChange={(event) => setWorkshopCoverFile(event.target.files?.[0] ?? null)} /><span className="hint">{workshopCoverFile ? workshopCoverFile.name : "PNG, JPEG или WebP · до 5 МБ"}</span>
              <button className="button primary icon-button" type="submit" disabled={workshopUploading}><Icon name="upload-cloud" />{workshopUploading ? "Загружаю…" : "Опубликовать в Workshop"}</button>
            </form>
          </div>}
        </section>}

        <Feedback error={error} notice={notice} />
        <footer>© 2026–2027 SOLYX. Account, Guard и Workshop доступны в этой сборке.</footer></div></div>
      </main>
    );
  }

  return (
    <main className="shell auth-shell">
      <section className="panel auth-panel">
        <div className="brand-mark">S</div>
        <p className="eyebrow">SOLYX ECOSYSTEM</p>
        <h1>{mode === "signup" ? "Создать аккаунт" : mode === "forgot" ? "Восстановление" : mode === "recovery" ? "Новый пароль" : "С возвращением"}</h1>
        <p className="muted">Один аккаунт для сервисов SOLYX.</p>

        {mode === "recovery" ? (
          <form className="form" onSubmit={updatePassword}>
            <label htmlFor="newPassword"><span className="label-content"><Icon name="lock" />Новый пароль</span></label>
            <input id="newPassword" type="password" autoComplete="new-password" value={newPassword} onChange={(e) => setNewPassword(e.target.value)} minLength={8} required />
            <button className="button primary icon-button" disabled={busy}><Icon name="key-round" />{busy ? "Сохраняю…" : "Обновить пароль"}</button>
          </form>
        ) : (
          <form className="form" onSubmit={submitAuth}>
            {mode === "signup" && <>
              <label htmlFor="displayName"><span className="label-content"><Icon name="user" />Имя в SOLYX</span></label>
              <input id="displayName" value={displayName} onChange={(e) => setDisplayName(e.target.value)} maxLength={48} required />
            </>}
            <label htmlFor="email"><span className="label-content"><Icon name="mail" />Электронная почта</span></label>
            <input id="email" type="email" autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} required />
            {mode !== "forgot" && <>
              <label htmlFor="password"><span className="label-content"><Icon name="lock" />Пароль</span></label>
              <input id="password" type="password" autoComplete={mode === "signup" ? "new-password" : "current-password"} value={password} onChange={(e) => setPassword(e.target.value)} minLength={mode === "signup" ? 8 : undefined} required />
            </>}
            <button className="button primary icon-button" disabled={busy}><Icon name={mode === "signup" ? "user-plus" : mode === "forgot" ? "send" : "log-in"} />{busy ? "Подожди…" : mode === "signup" ? "Создать аккаунт" : mode === "forgot" ? "Отправить письмо" : "Войти"}</button>
          </form>
        )}

        <Feedback error={error} notice={notice} />
        <div className="switches">
          {mode !== "signin" && <button className="switch-link" onClick={() => { setMode("signin"); setError(""); setNotice(""); }}><Icon name="log-in" />Войти</button>}
          {mode !== "signup" && mode !== "recovery" && <button className="switch-link" onClick={() => { setMode("signup"); setError(""); setNotice(""); }}><Icon name="user-plus" />Создать аккаунт</button>}
          {mode === "signin" && <button className="switch-link" onClick={() => { setMode("forgot"); setError(""); setNotice(""); }}><Icon name="key-round" />Забыли пароль?</button>}
        </div>
      </section>
      <footer>Безопасная авторизация через Supabase Auth.</footer>
    </main>
  );
}

function Icon({ name }: { name: string }) {
  const paths: Record<string, ReactNode> = {
    home: <><path d="m3 10 9-7 9 7" /><path d="M5 9v11h14V9M9 20v-6h6v6" /></>,
    library: <><rect x="3" y="4" width="18" height="16" rx="2" /><path d="M7 8h10M7 12h10M7 16h6" /></>,
    package: <><path d="m12 3 8 4.5v9L12 21l-8-4.5v-9L12 3Z" /><path d="m4.5 7.7 7.5 4.2 7.5-4.2M12 12v9" /></>,
    "arrow-right": <><path d="M5 12h14m-6-6 6 6-6 6" /></>,
    "external-link": <><path d="M14 3h7v7m0-7L10 14" /><path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6" /></>,
    user: <><path d="M20 21a8 8 0 0 0-16 0" /><circle cx="12" cy="8" r="4" /></>,
    "user-round": <><circle cx="12" cy="8" r="4" /><path d="M5 21a7 7 0 0 1 14 0" /></>,
    "user-plus": <><path d="M15 21v-2a4 4 0 0 0-4-4H7a4 4 0 0 0-4 4v2" /><circle cx="9" cy="7" r="4" /><path d="M19 8v6m-3-3h6" /></>,
    mail: <><rect x="3" y="5" width="18" height="14" rx="2" /><path d="m3 7 9 6 9-6" /></>,
    lock: <><rect x="4" y="10" width="16" height="11" rx="2" /><path d="M8 10V7a4 4 0 1 1 8 0v3" /></>,
    "key-round": <><circle cx="8" cy="15" r="5" /><path d="m12 11 8-8m-3 3 3 3m-6 0 3 3" /></>,
    save: <><path d="M19 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11l5 5v11a2 2 0 0 1-2 2Z" /><path d="M17 21v-8H7v8M7 3v5h8" /></>,
    image: <><rect x="3" y="3" width="18" height="18" rx="2" /><circle cx="8.5" cy="8.5" r="1.5" /><path d="m21 15-5-5L5 21" /></>,
    upload: <><path d="M12 16V4m-4 4 4-4 4 4" /><path d="M20 16.5V19a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-2.5" /></>,
    shield: <><path d="M12 22s8-4 8-11V5l-8-3-8 3v6c0 7 8 11 8 11Z" /><path d="m9 12 2 2 4-4" /></>,
    "shield-check": <><path d="M12 22s8-4 8-11V5l-8-3-8 3v6c0 7 8 11 8 11Z" /><path d="m9 12 2 2 4-4" /></>,
    eye: <><path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12Z" /><circle cx="12" cy="12" r="3" /></>,
    users: <><path d="M16 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2" /><circle cx="10" cy="7" r="4" /><path d="M20 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75" /></>,
    message: <><path d="M21 11.5a8.4 8.4 0 0 1-.9 3.8 8.5 8.5 0 0 1-7.6 4.7 8.4 8.4 0 0 1-3.8-.9L3 21l1.9-5.7a8.4 8.4 0 0 1-.9-3.8 8.5 8.5 0 0 1 4.7-7.6 8.4 8.4 0 0 1 3.8-.9h.5a8.5 8.5 0 0 1 8 8v.5Z" /></>,
    search: <><circle cx="11" cy="11" r="7" /><path d="m20 20-4-4" /></>,
    blocks: <><rect x="3" y="3" width="8" height="8" rx="2" /><rect x="13" y="3" width="8" height="5" rx="2" /><rect x="13" y="10" width="8" height="11" rx="2" /><rect x="3" y="13" width="8" height="8" rx="2" /></>,
    logout: <><path d="M10 17l5-5-5-5m5 5H3" /><path d="M12 3h6a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-6" /></>,
    "log-in": <><path d="M10 17l5-5-5-5m5 5H3" /><path d="M12 3h6a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-6" /></>,
    send: <><path d="m22 2-7 20-4-9-9-4Z" /><path d="M22 2 11 13" /></>,
    download: <><path d="M12 3v12m-5-5 5 5 5-5" /><path d="M4 17v3h16v-3" /></>
  };
  return <svg className="ui-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{paths[name] ?? <circle cx="12" cy="12" r="8" />}</svg>;
}

function Feedback({ error, notice }: { error: string; notice: string }) {
  if (!error && !notice) return null;
  return (
    <div className={error ? "feedback error" : "feedback success"} role="status">
      {error || notice}
    </div>
  );
}