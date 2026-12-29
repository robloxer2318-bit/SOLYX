import { useState } from "react";
import "./public-site.css";

const releasesUrl = "https://github.com/robloxer2318-bit/SOLYX/releases";
const repoUrl = "https://github.com/robloxer2318-bit/SOLYX";
const discordUrl = "https://discord.com/";
const telegramUrl = "https://t.me/";

const features = [
  { number: "01", title: "Единая экосистема", text: "Инструменты SOLYX собраны в одном понятном пространстве — без лишней путаницы." },
  { number: "02", title: "Workshop", text: "Каталог проектов и материалов сообщества. Находи интересное и делись собственными работами." },
  { number: "03", title: "Обновления", text: "Следи за новыми версиями, изменениями и планами развития SOLYX." },
];

export default function PublicSite() {
  const [menuOpen, setMenuOpen] = useState(false);
  return (
    <div className="public-site">
      <header className="site-header">
        <a className="site-brand" href="#top" aria-label="SOLYX — главная"><span className="site-logo">S</span><span>SOLYX<span className="brand-dot">.</span></span></a>
        <button className="mobile-menu" onClick={() => setMenuOpen(!menuOpen)} aria-label="Открыть меню">{menuOpen ? "✕" : "☰"}</button>
        <nav className={menuOpen ? "site-nav open" : "site-nav"}>
          <a href="#features" onClick={() => setMenuOpen(false)}>Возможности</a>
          <a href="#downloads" onClick={() => setMenuOpen(false)}>Загрузки</a>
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
            <div className="hero-meta"><span><i/> Публичный сайт</span><span><i/> Без регистрации</span><span><i/> Информация и загрузки</span></div>
          </div>
          <div className="hero-visual" aria-label="Декоративная иллюстрация интерфейса SOLYX">
            <div className="visual-glow"/>
            <div className="app-window">
              <div className="window-top"><div className="window-dots"><b/><b/><b/></div><span>SOLYX / STUDIO</span><span className="window-status">● ONLINE</span></div>
              <div className="window-body"><aside className="window-side"><div className="mini-logo">S</div><div className="side-active">▦</div><div>◇</div><div>⌘</div><div>⚙</div></aside><div className="window-content"><div className="window-kicker">WELCOME BACK</div><div className="window-title">Your space.<br/><em>Your world.</em></div><div className="window-card-row"><div className="window-card"><span>WORKSHOP</span><strong>Explore</strong><small>Community projects</small></div><div className="window-card"><span>LIBRARY</span><strong>Discover</strong><small>Your collection</small></div></div><div className="window-progress"><span>THE SOLYX EXPERIENCE</span><b>01 — 03</b><div><i/></div></div></div></div>
            </div>
            <div className="floating-chip chip-top"><span>✦</span> BUILT FOR CREATORS</div><div className="floating-chip chip-bottom"><span>↗</span> ONE ECOSYSTEM</div>
          </div>
          <a className="scroll-cue" href="#features"><span/> ЛИСТАЙ ВНИЗ</a>
        </section>

        <section className="intro-strip"><span>01 / SOLYX ECOSYSTEM</span><p>Меньше переключений. Больше возможностей.</p><span>EST. 2026</span></section>

        <section className="features-section section-wrap" id="features">
          <div className="section-heading"><div><div className="section-kicker">ЧТО ТАКОЕ SOLYX</div><h2>Всё начинается<br/><span>с одного места.</span></h2></div><p>SOLYX развивается как единая платформа: от полезных приложений до пространства, где проекты находят свою аудиторию.</p></div>
          <div className="feature-grid">{features.map((feature) => <article className="feature-card" key={feature.number}><div className="feature-number">{feature.number}</div><div className="feature-symbol">{feature.number === "01" ? "⌘" : feature.number === "02" ? "▧" : "↗"}</div><h3>{feature.title}</h3><p>{feature.text}</p><span className="feature-arrow">↗</span></article>)}</div>
        </section>

        <section className="download-section" id="downloads"><div className="download-panel"><div className="download-copy"><div className="section-kicker">02 / DOWNLOAD CENTER</div><h2>Готов к<br/><span>знакомству?</span></h2><p>Все официальные файлы и опубликованные версии SOLYX будут собраны здесь. Проверяй версию и описание перед установкой.</p><a className="btn-main" href={releasesUrl} target="_blank" rel="noreferrer">Открыть загрузки <span>↗</span></a><small>Официальный репозиторий SOLYX на GitHub</small></div><div className="download-file"><div className="file-icon">S<span>✦</span></div><div className="file-info"><span>ОФИЦИАЛЬНЫЕ РЕЛИЗЫ</span><strong>SOLYX</strong><small>Последние опубликованные сборки</small></div><span className="file-arrow">↗</span><div className="file-line"/></div></div></section>

        <section className="updates-section section-wrap" id="updates"><div className="updates-title"><div className="section-kicker">03 / WHAT'S NEW</div><h2>Движение<br/><span>вперёд.</span></h2></div><div className="updates-content"><div className="update-entry"><span className="update-tag">PROJECT</span><div><h3>SOLYX продолжает развиваться</h3><p>Следи за изменениями, новыми возможностями и публикацией официальных сборок в репозитории проекта.</p><a href={repoUrl} target="_blank" rel="noreferrer">История проекта на GitHub ↗</a></div><time>2026</time></div><div className="update-entry"><span className="update-tag muted-tag">COMING NEXT</span><div><h3>Новые возможности экосистемы</h3><p>Разделы и сервисы будут появляться по мере готовности — с отдельными заметками к каждому обновлению.</p></div><time>SOON</time></div></div></section>

        <section className="community-section" id="community"><div className="community-inner"><div className="section-kicker">04 / STAY CONNECTED</div><h2>Будь частью<br/><span>SOLYX.</span></h2><p>Новости проекта, обсуждения и помощь — в официальных сообществах.</p><div className="community-actions"><a className="btn-main" href={repoUrl} target="_blank" rel="noreferrer">GitHub <span>↗</span></a><a className="btn-ghost" href="https://discord.com/" target="_blank" rel="noreferrer">Discord <span>↗</span></a></div></div><div className="community-mark">S<span>.</span></div></section>
      </main>
      <footer className="site-footer"><a className="site-brand" href="#top"><span className="site-logo">S</span><span>SOLYX<span className="brand-dot">.</span></span></a><span>ТВОЁ ПРОСТРАНСТВО. ТВОИ ПРАВИЛА.</span><div><a href={repoUrl} target="_blank" rel="noreferrer">GitHub ↗</a><a href="#top">Наверх ↑</a></div><small>© 2026 SOLYX. Независимый проект.</small></footer>
    </div>
  );
}
