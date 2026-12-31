import { useState } from "react";
import "./public-site.css";

const repoUrl = "https://github.com/robloxer2318-bit/SOLYX";
const actionsUrl = "https://github.com/robloxer2318-bit/SOLYX/actions/workflows/windows-desktop.yml";
const releasesUrl = "https://github.com/robloxer2318-bit/SOLYX/releases";

const features = [
  { number: "01", title: "Account", text: "Профиль, аватар, настройки приватности и управление учётной записью.", status: "Веб-клиент готовится к проверке" },
  { number: "02", title: "Guard", text: "Двухфакторная защита с приложением-аутентификатором и подтверждением входа.", status: "Нужна проверка на живом проекте" },
  { number: "03", title: "Workshop", text: "Каталог работ, поиск, категории и публикация ZIP-проектов.", status: "Нужна проверка загрузок и скачивания" },
  { number: "04", title: "Studio", text: "Инструменты для создания и управления собственными проектами.", status: "В планах" },
  { number: "05", title: "Launcher", text: "Единая точка запуска и обновления приложений SOLYX.", status: "Разработка ещё не начата" },
];

export default function PublicSite() {
  const [menuOpen, setMenuOpen] = useState(false);
  return (
    <div className="public-site">
      <header className="site-header">
        <a className="site-brand" href="#top" aria-label="SOLYX — главная"><span className="site-logo">S</span><span>SOLYX<span className="brand-dot">.</span></span></a>
        <button className="mobile-menu" onClick={() => setMenuOpen(!menuOpen)} aria-label="Открыть меню">{menuOpen ? "✕" : "☰"}</button>
        <nav className={menuOpen ? "site-nav open" : "site-nav"}>
          <a href="#features" onClick={() => setMenuOpen(false)}>Компоненты</a>
          <a href="#downloads" onClick={() => setMenuOpen(false)}>Загрузки</a>
          <a href="#install" onClick={() => setMenuOpen(false)}>Установка</a>
          <a href="#updates" onClick={() => setMenuOpen(false)}>Обновления</a>
          <a href="#community" onClick={() => setMenuOpen(false)}>Сообщество</a>
        </nav>
        <a className="header-download" href="#downloads">Скачать <span>↗</span></a>
      </header>

      <main id="top">
        <section className="hero-section">
          <div className="hero-orb orb-one" /><div className="hero-orb orb-two" />
          <div className="hero-copy">
            <div className="status-pill"><span className="status-dot" /> ЦИФРОВАЯ ЭКОСИСТЕМА</div>
            <h1>ТВОЁ ПРОСТРАНСТВО.<br/><span>ТВОИ ПРАВИЛА.</span></h1>
            <p className="hero-lead">SOLYX объединяет инструменты, проекты и сообщество в одном месте. Всё нужное — без лишних шагов.</p>
            <div className="hero-actions"><a className="btn-main" href="#downloads">Скачать SOLYX <span>↓</span></a><a className="btn-ghost" href="#features">Узнать больше <span>↗</span></a></div>
            <div className="hero-meta"><span><i/> Публичный сайт</span><span><i/> Сайт без входа</span><span><i/> Информация и загрузки</span></div>
          </div>
          <div className="hero-visual" aria-label="Декоративная иллюстрация интерфейса SOLYX">
            <div className="visual-glow"/>
            <div className="app-window">
              <div className="window-top"><div className="window-dots"><b/><b/><b/></div><span>SOLYX / STUDIO</span><span className="window-status">● PREVIEW</span></div>
              <div className="window-body"><aside className="window-side"><div className="mini-logo">S</div><div className="side-active">▦</div><div>◇</div><div>⌘</div><div>⚙</div></aside><div className="window-content"><div className="window-kicker">PRODUCT PREVIEW</div><div className="window-title">Your space.<br/><em>Your world.</em></div><div className="window-card-row"><div className="window-card"><span>WORKSHOP</span><strong>Explore</strong><small>Community projects</small></div><div className="window-card"><span>LIBRARY</span><strong>Discover</strong><small>Your collection</small></div></div><div className="window-progress"><span>THE SOLYX EXPERIENCE</span><b>01 — 03</b><div><i/></div></div></div></div>
            </div>
            <div className="floating-chip chip-top"><span>✦</span> BUILT FOR CREATORS</div><div className="floating-chip chip-bottom"><span>↗</span> ONE ECOSYSTEM</div>
          </div>
          <a className="scroll-cue" href="#features"><span/> ЛИСТАЙ ВНИЗ</a>
        </section>

        <section className="intro-strip"><span>01 / SOLYX ECOSYSTEM</span><p>Меньше переключений. Больше возможностей.</p><span>EST. 2026</span></section>

        <section className="features-section section-wrap" id="features">
          <div className="section-heading"><div><div className="section-kicker">КОМПОНЕНТЫ SOLYX</div><h2>Пять направлений.<br/><span>Одна экосистема.</span></h2></div><p>У каждого компонента своя задача и свой статус. Отмечаем только то, что действительно реализовано, а не просто задумано.</p></div>
          <div className="feature-grid">{features.map((feature) => <article className="feature-card" key={feature.number}><div className="feature-number">{feature.number}</div><div className="feature-symbol">{feature.number === "01" ? "⌘" : feature.number === "02" ? "▧" : "↗"}</div><h3>{feature.title}</h3><p>{feature.text}</p><span className="feature-status">{feature.status}</span><span className="feature-arrow">↗</span></article>)}</div>
        </section>

        <section className="download-section" id="downloads"><div className="download-panel"><div className="download-copy"><div className="section-kicker">02 / DOWNLOAD CENTER</div><h2>Готов к<br/><span>знакомству?</span></h2><p>Выбери Windows или Linux. Установщики создаются автоматической сборкой проекта; перед публичным стабильным релизом они проходят отдельную проверку.</p><div className="hero-actions"><a className="btn-main" href={actionsUrl} target="_blank" rel="noreferrer">Windows-сборка <span>↗</span></a><a className="btn-ghost" href={releasesUrl} target="_blank" rel="noreferrer">Релизы <span>↗</span></a></div><small>Если в Actions нет успешной сборки, установщик ещё не готов.</small></div><div className="download-file"><div className="file-icon">S<span>✦</span></div><div className="file-info"><span>DESKTOP APP</span><strong>SOLYX</strong><small>Windows x64 · Linux x64</small></div><span className="file-arrow">↗</span><div className="file-line"/></div></div></section>

        <section className="install-section section-wrap" id="install">
          <div className="section-heading"><div><div className="section-kicker">03 / QUICK START</div><h2>Установка<br/><span>за пару шагов.</span></h2></div><p>Инструкции для поддерживаемых систем. Скачивай сборки только из официального репозитория SOLYX.</p></div>
          <div className="install-grid">
            <article className="install-card"><div className="install-icon">W</div><h3>Windows 10 / 11 · x64</h3><ol><li>Открой Windows-сборку в GitHub Actions и выбери последний успешный запуск.</li><li>Внизу страницы скачай артефакт <code>solyx-windows-...</code> и распакуй ZIP.</li><li>Запусти <code>SOLYX-0.1.0-x64.exe</code> (NSIS installer) и следуй мастеру установки.</li><li>Открой SOLYX через меню «Пуск» или ярлык на рабочем столе.</li></ol><p className="install-note">Портативная версия не требует установки. Не запускай сборку, если workflow завершился ошибкой.</p></article>
            <article className="install-card"><div className="install-icon">L</div><h3>Arch / FurrOS</h3><ol><li>Скачай пакет <code>.pacman</code> из Linux workflow artifact и распакуй ZIP.</li><li>Открой терминал в папке с пакетом.</li><li>Выполни команду ниже.</li></ol><pre><code>sudo pacman -U ./SOLYX-0.1.0-x64.pacman</code></pre></article>
            <article className="install-card"><div className="install-icon">D</div><h3>Debian / Ubuntu · x64</h3><ol><li>Скачай и распакуй Linux workflow artifact.</li><li>Открой терминал в папке с файлом <code>.deb</code>.</li><li>Установи пакет командой ниже.</li></ol><pre><code>sudo apt install ./SOLYX-0.1.0-amd64.deb</code></pre></article>
          </div>
          <p className="install-note">Важно: текущая настольная сборка основана на Electron 35 и рассчитана на Windows 10/11 x64. Windows 7 не поддерживается этой версией Electron. Linux-пакеты пока являются CI-сборками для тестирования, а не подписанным стабильным релизом.</p>
        </section>

        <section className="updates-section section-wrap" id="updates"><div className="updates-title"><div className="section-kicker">04 / PROJECT LOG</div><h2>Движение<br/><span>вперёд.</span></h2></div><div className="updates-content"><div className="update-entry"><span className="update-tag">31.12.2026</span><div><h3>Windows x64 packaging и инструкции</h3><p>Добавлена конфигурация Windows NSIS/portable и публичные шаги установки для настольных сборок.</p><a href={repoUrl} target="_blank" rel="noreferrer">История проекта на GitHub ↗</a></div><time>APP</time></div><div className="update-entry"><span className="update-tag muted-tag">ЦЕЛЬ</span><div><h3>Первая публичная версия — 7 января 2027</h3><p>Дата является целью подготовки. Состав релиза будет зависеть от прохождения проверок и наличия готовых сборок.</p></div><time>07.01</time></div></div></section>

        <section className="community-section" id="community"><div className="community-inner"><div className="section-kicker">05 / STAY CONNECTED</div><h2>Будь частью<br/><span>SOLYX.</span></h2><p>Новости проекта, обсуждения и помощь — в официальных сообществах.</p><div className="community-actions"><a className="btn-main" href={repoUrl} target="_blank" rel="noreferrer">GitHub <span>↗</span></a><span className="btn-ghost community-soon">Discord — ссылка появится перед запуском</span></div></div><div className="community-mark">S<span>.</span></div></section>
      </main>
      <footer className="site-footer"><a className="site-brand" href="#top"><span className="site-logo">S</span><span>SOLYX<span className="brand-dot">.</span></span></a><span>ТВОЁ ПРОСТРАНСТВО. ТВОИ ПРАВИЛА.</span><div><a href={repoUrl} target="_blank" rel="noreferrer">GitHub ↗</a><a href="#top">Наверх ↑</a></div><small>© 2026 SOLYX. Независимый проект.</small></footer>
    </div>
  );
}