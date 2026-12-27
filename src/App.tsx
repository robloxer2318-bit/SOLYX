import { useEffect, useState, type FormEvent } from "react";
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

type Mode = "signin" | "signup" | "forgot" | "recovery";

export default function App() {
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

  useEffect(() => {
    if (!supabase) return;
    let alive = true;

    supabase.auth.getSession().then(({ data, error: sessionError }) => {
      if (!alive) return;
      if (sessionError) setError(sessionError.message);
      setSession(data.session);
    }).catch((caught) => {
      if (!alive) return;
      setError(caught instanceof Error ? caught.message : "Не удалось восстановить сеанс из-за ошибки сети.");
    });

    const { data: listener } = supabase.auth.onAuthStateChange((event, nextSession) => {
      if (!alive) return;
      setSession(nextSession);
      if (event === "PASSWORD_RECOVERY") setMode("recovery");
      if (event === "SIGNED_OUT") setProfile(null);
    });

    return () => {
      alive = false;
      listener.subscription.unsubscribe();
    };
  }, []);

  useEffect(() => {
    if (!supabase || !session?.user) {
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
  }, [session?.user?.id]);

  useEffect(() => {
    if (!supabase || !session?.user) {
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
  }, [session?.user?.id]);

  async function submitAuth(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!supabase) return;
    setBusy(true);
    setError("");
    setNotice("");

    try {
      if (mode === "signup") {
        const cleanDisplayName = displayName.trim();
        if (cleanDisplayName.length < 1 || cleanDisplayName.length > 48) {
          setError("Имя должно содержать от 1 до 48 символов.");
          return;
        }
        if (password.length < 8) {
          setError("Пароль должен содержать минимум 8 символов.");
          return;
        }
        const { data, error: authError } = await supabase.auth.signUp({
          email: email.trim(),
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
      } else if (mode === "forgot") {
        const { error: resetError } = await supabase.auth.resetPasswordForEmail(email.trim(), {
          redirectTo: window.location.origin,
        });
        if (resetError) throw resetError;
        setNotice("Если адрес зарегистрирован, на него придёт письмо для сброса пароля.");
      } else {
        const { error: signInError } = await supabase.auth.signInWithPassword({
          email: email.trim(),
          password,
        });
        if (signInError) throw signInError;
        setNotice("Вход выполнен.");
      }
    } catch (caught) {
      setError(caught instanceof Error ? caught.message : "Не удалось выполнить запрос.");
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

  if (session?.user && mode !== "recovery") {
    return (
      <main className="shell">
        <header className="topbar">
          <a className="wordmark" href="/"> <span className="brand-mark small">S</span> SOLYX</a>
          <button className="button quiet" onClick={signOut} disabled={busy}>Выйти</button>
        </header>
        <section className="panel account-panel">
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
            <label htmlFor="displayName">Отображаемое имя</label>
            <input id="displayName" value={displayName} onChange={(e) => setDisplayName(e.target.value)} maxLength={48} required />
            <button className="button primary" disabled={busy}>Сохранить профиль</button>
          </form>
          <div className="avatar-upload">
            <label htmlFor="avatarFile">Аватар профиля</label>
            <input
              id="avatarFile"
              type="file"
              accept="image/png,image/jpeg,image/webp"
              onChange={(e) => setAvatarFile(e.target.files?.[0] ?? null)}
            />
            <span className="hint">PNG, JPEG или WebP · до 5 МБ</span>
            <button className="button quiet" type="button" onClick={uploadAvatar} disabled={busy || !avatarFile}>
              {busy ? "Загружаю…" : "Загрузить аватар"}
            </button>
          </div>
          {privacy && (
            <section className="privacy-panel">
              <div className="divider" />
              <p className="eyebrow">НАСТРОЙКИ АККАУНТА</p>
              <h2>Приватность</h2>
              <div className="privacy-grid">
                <label>
                  Кто может видеть присутствие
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
                  Кто может отправлять заявки
                  <select
                    value={privacy.friend_request_visibility}
                    onChange={(e) => setPrivacy({ ...privacy, friend_request_visibility: e.target.value as PrivacySettings["friend_request_visibility"] })}
                  >
                    <option value="everyone">Все пользователи</option>
                    <option value="nobody">Никто</option>
                  </select>
                </label>
                <label>
                  Кто может писать в личные сообщения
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
                  Показывать мой профиль в поиске
                </label>
              </div>
              <button className="button primary" type="button" onClick={savePrivacy} disabled={busy}>
                Сохранить приватность
              </button>
              <p className="hint">Ограничения проверяются сервером, а не только интерфейсом.</p>
            </section>
          )}
          <div className="divider" />
          <div className="feature-row">
            <div><strong>Account</strong><span>Аккаунт и профиль</span></div>
            <span className="tag ready">Подключён</span>
          </div>
          <div className="feature-row">
            <div><strong>Guard</strong><span>Защита аккаунта</span></div>
            <span className="tag planned">Запланирован</span>
          </div>
          <div className="feature-row">
            <div><strong>Workshop</strong><span>Инструменты экосистемы</span></div>
            <span className="tag planned">Запланирован</span>
          </div>
        </section>
        <Feedback error={error} notice={notice} />
        <footer>© 2026–2027 SOLYX. Статусы сервисов показывают текущую готовность.</footer>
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
            <label htmlFor="newPassword">Новый пароль</label>
            <input id="newPassword" type="password" autoComplete="new-password" value={newPassword} onChange={(e) => setNewPassword(e.target.value)} minLength={8} required />
            <button className="button primary" disabled={busy}>{busy ? "Сохраняю…" : "Обновить пароль"}</button>
          </form>
        ) : (
          <form className="form" onSubmit={submitAuth}>
            {mode === "signup" && <>
              <label htmlFor="displayName">Имя в SOLYX</label>
              <input id="displayName" value={displayName} onChange={(e) => setDisplayName(e.target.value)} maxLength={48} required />
            </>}
            <label htmlFor="email">Электронная почта</label>
            <input id="email" type="email" autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} required />
            {mode !== "forgot" && <>
              <label htmlFor="password">Пароль</label>
              <input id="password" type="password" autoComplete={mode === "signup" ? "new-password" : "current-password"} value={password} onChange={(e) => setPassword(e.target.value)} minLength={mode === "signup" ? 8 : undefined} required />
            </>}
            <button className="button primary" disabled={busy}>{busy ? "Подожди…" : mode === "signup" ? "Создать аккаунт" : mode === "forgot" ? "Отправить письмо" : "Войти"}</button>
          </form>
        )}

        <Feedback error={error} notice={notice} />
        <div className="switches">
          {mode !== "signin" && <button onClick={() => { setMode("signin"); setError(""); setNotice(""); }}>Войти</button>}
          {mode !== "signup" && mode !== "recovery" && <button onClick={() => { setMode("signup"); setError(""); setNotice(""); }}>Создать аккаунт</button>}
          {mode === "signin" && <button onClick={() => { setMode("forgot"); setError(""); setNotice(""); }}>Забыли пароль?</button>}
        </div>
      </section>
      <footer>Безопасная авторизация через Supabase Auth.</footer>
    </main>
  );
}

function Feedback({ error, notice }: { error: string; notice: string }) {
  if (!error && !notice) return null;
  return (
    <div className={error ? "feedback error" : "feedback success"} role="status">
      {error || notice}
    </div>
  );
}
