import React, { useEffect, useState } from 'react'
import { createRoot } from 'react-dom/client'
import { browserLanguage, initialMode, saveMode } from './locale'
import './portfolio.css'

const GITHUB = 'https://github.com/clarenc122/CLAibum'
const HOME = 'https://clarenc122.github.io/CLAibum/'
const content = {
  zh: {
    back: '返回 CLAibum 官网', language: 'EN', eyebrow: 'MACOS MUSIC PLAYER · PRODUCT CASE STUDY',
    title: <>让唱片封面<br /><i>成为听歌的入口。</i></>,
    intro: 'CLAibum 把本地无损音乐、在线曲库和原生桌面播放，收进一个安静而有空间感的 Mac 音乐体验。',
    visit: '访问产品官网', source: '查看 GitHub', role: '独立音乐播放器', platform: 'macOS · Apple 芯片', stackLabel: '技术', stack: 'Swift 6 · SwiftUI · AppKit',
    chapter: '01 / 产品', opening: '从一张封面开始。', openingCopy: '许多音乐播放器把注意力留给列表。CLAibum 从专辑封面出发，让浏览、挑选和播放成为一段连续的体验。',
    heroLabel: '专辑浏览 · Cover Flow', albumCaption: '专辑封面成为导航本身。左右滑动，顺着视觉线索继续听。',
    craft: '02 / 体验设计', craftTitle: '让界面跟音乐一起呼吸。', craftCopy: '玻璃只放在需要回应的地方。清晰的层级、克制的光线和真实的播放状态，让复杂功能仍然容易找到。',
    feature1: '把专辑放进空间', feature1Copy: '可旋转、可交互的唱片展示，把封面、播放进度和声音氛围放在同一画面里。',
    feature2: '沉浸式剧场', feature2Copy: '一个快捷键收起界面，让唱片和逐行歌词留在视线中心。',
    feature3: '多种音乐来源', feature3Copy: '把本地文件、Apple Music、QQ 音乐与网易云音乐放进同一套曲库与播放界面。',
    desktop: '03 / 原生桌面', deskTitle: '让播放控制靠近桌面。', deskCopy: '状态栏、刘海播放器和媒体键，为音乐提供更贴近 macOS 的控制入口。展开面板后可以查看歌曲、进度和音量。',
    detail: '04 / 设计取舍', detailTitle: '安静的界面，清晰的播放信息。',
    d1: ['统一的播放入口', '让不同音乐来源使用一致的播放控制，并明确呈现当前歌曲与播放进度。'],
    d2: ['音乐留在原处', '本地文件不复制。连接线上服务时，播放仍由对应的服务和账户提供。'],
    d3: ['原生技术组合', 'SwiftUI 和 AppKit 负责桌面体验，WebKit 承载网页音乐服务，AVFoundation 驱动本地音频。'],
    outcome: '05 / 项目概览', platformLabel: '平台', roleLabel: '项目', techLabel: '技术', tech: 'Swift 6 · SwiftUI · AppKit · WebKit · AVFoundation · MusicKit · SceneKit',
    end: <>让下一首歌，<br /><i>从一眼喜欢的封面开始。</i></>, download: '探索 CLAibum', top: '回到顶部',
    slides: ['主页 · 专辑浏览', '黑胶 · 声音空间', '剧场 · 沉浸播放', '曲库 · 多源音乐'],
  },
  en: {
    back: 'Back to CLAibum', language: '中文', eyebrow: 'MACOS MUSIC PLAYER · PRODUCT CASE STUDY',
    title: <>A record cover<br /><i>as the start of listening.</i></>,
    intro: 'CLAibum brings lossless files, online libraries and native desktop playback into one spatial music experience for Mac.',
    visit: 'Visit the product', source: 'View on GitHub', role: 'Independent music player', platform: 'macOS · Apple silicon', stackLabel: 'Technology', stack: 'Swift 6 · SwiftUI · AppKit',
    chapter: '01 / THE PRODUCT', opening: 'Begin with an album cover.', openingCopy: 'Most music players give the playlist the spotlight. CLAibum starts with album art, connecting discovery, selection and playback in one continuous experience.',
    heroLabel: 'Album discovery · Cover Flow', albumCaption: 'Album art becomes the navigation. Swipe through the covers and follow what catches your eye.',
    craft: '02 / EXPERIENCE DESIGN', craftTitle: 'An interface that breathes with the music.', craftCopy: 'Glass appears where the interface needs to respond. Clear hierarchy, restrained light and honest playback states keep the experience easy to follow.',
    feature1: 'Albums in a space', feature1Copy: 'A tactile vinyl stage brings artwork, playback position and sound controls together in one scene.',
    feature2: 'Theater mode', feature2Copy: 'One shortcut clears the interface, keeping the album and timed lyrics in focus.',
    feature3: 'Multiple music sources', feature3Copy: 'Local files, Apple Music, QQ Music and NetEase appear within one library and playback interface.',
    desktop: '03 / NATIVE DESKTOP', deskTitle: 'Playback, closer to the desktop.', deskCopy: 'The menu bar, notch player and media keys bring music controls closer to macOS. Open the panel to see the track, playback position and volume.',
    detail: '04 / DESIGN DECISIONS', detailTitle: 'A calm interface. Clear playback information.',
    d1: ['One place to control playback', 'Give music from different sources a consistent set of controls, with the current track and playback position in view.'],
    d2: ['Music stays where it is', 'Local files are played in place. Online playback remains with its respective service and account.'],
    d3: ['A native technology mix', 'SwiftUI and AppKit shape the desktop experience. WebKit hosts music services, and AVFoundation drives local audio.'],
    outcome: '05 / PROJECT OVERVIEW', platformLabel: 'Platform', roleLabel: 'Project', techLabel: 'Technology', tech: 'Swift 6 · SwiftUI · AppKit · WebKit · AVFoundation · MusicKit · SceneKit',
    end: <>Let the next song start<br /><i>with a cover that catches your eye.</i></>, download: 'Explore CLAibum', top: 'Back to top',
    slides: ['Home · album discovery', 'Vinyl · sound space', 'Theater · immersive playback', 'Library · music sources'],
  },
}

function Language({ lang, setLang }) {
  return <button className="pf-lang" onClick={() => setLang(lang === 'zh' ? 'en' : 'zh')} aria-label={lang === 'zh' ? 'Switch to English' : '切换到中文'}>{lang === 'zh' ? 'EN ↗' : '中文 ↗'}</button>
}

function Portfolio() {
  const [lang, setLang] = useState(() => {
    const mode = initialMode()
    return mode === 'auto' ? browserLanguage() : mode
  })
  const [slide, setSlide] = useState(0)
  const t = content[lang]

  useEffect(() => {
    document.documentElement.lang = lang === 'zh' ? 'zh-Hans' : 'en'
    document.title = lang === 'zh' ? 'CLAibum · 产品作品集' : 'CLAibum · Product case study'
    document.querySelector('meta[name=description]').content = lang === 'zh'
      ? 'CLAibum for Mac 产品作品集。把本地无损曲库、空间专辑浏览与原生桌面播放，收进一段完整的听歌体验。'
      : 'A CLAibum for Mac product case study. A native music experience for lossless files, spatial album discovery and desktop playback.'
    const observer = new IntersectionObserver((entries) => {
      for (const entry of entries) if (entry.isIntersecting) entry.target.classList.add('pf-in')
    }, { threshold: 0.14 })
    document.querySelectorAll('.pf-reveal').forEach((el) => observer.observe(el))
    return () => observer.disconnect()
  }, [lang])

  function switchLanguage() {
    const next = lang === 'zh' ? 'en' : 'zh'
    saveMode(next)
    setLang(next)
  }

  const shots = [
    ['zh-home.jpg', 'en-home.jpg'], ['zh-vinyl.jpg', 'en-vinyl.jpg'],
    ['zh-theater.jpg', 'en-theater.jpg'], ['zh-library.jpg', 'en-library.jpg'],
  ]

  return (
    <div className="portfolio-page" id="top">
      <div className="pf-grain" aria-hidden="true" />
      <nav className="pf-nav">
        <a href="../" className="pf-brand"><img src="../icon.png" alt="" /> <span>CLAibum</span></a>
        <div className="pf-nav-right"><a href="../">{t.back} ↗</a><Language lang={lang} setLang={switchLanguage} /></div>
      </nav>

      <main>
        <header className="pf-hero">
          <div className="pf-hero-copy">
            <p className="pf-eyebrow"><span />{t.eyebrow}</p>
            <h1>{t.title}</h1>
            <p className="pf-lead">{t.intro}</p>
            <div className="pf-actions">
              <a className="pf-primary" href={HOME}>{t.visit}<span>↗</span></a>
              <a className="pf-secondary" href={GITHUB}>{t.source}<span>↗</span></a>
            </div>
            <div className="pf-facts">
              <div><span>{t.platformLabel}</span><b>{t.platform}</b></div>
              <div><span>{t.roleLabel}</span><b>{t.role}</b></div>
              <div><span>{t.stackLabel}</span><b>{t.stack}</b></div>
            </div>
          </div>
          <a className="pf-hero-art" href="#product" aria-label={t.heroLabel}>
            <div className="pf-orbit pf-orbit-a" /><div className="pf-orbit pf-orbit-b" />
            <div className="pf-float-note">01 <i>—</i> 04</div>
            <img src={`../previews/${lang === 'zh' ? 'zh-home.jpg' : 'en-home.jpg'}`} alt={t.heroLabel} />
            <div className="pf-image-caption"><span>{t.heroLabel}</span><b>↘</b></div>
          </a>
          <a href="#product" className="pf-scroll"><span /> SCROLL TO EXPLORE</a>
        </header>

        <section className="pf-intro pf-reveal" id="product">
          <p className="pf-eyebrow">{t.chapter}</p>
          <div className="pf-intro-layout"><h2>{t.opening}</h2><p>{t.openingCopy}</p></div>
          <div className="pf-showcase">
            <div className="pf-showcase-image" key={`${slide}-${lang}`}>
              <img src={`../previews/${shots[slide][lang === 'zh' ? 0 : 1]}`} alt={t.slides[slide]} />
            </div>
            <div className="pf-showcase-bar">
              <div><span className="pf-live-dot" />{t.slides[slide]}</div>
              <div className="pf-dots" role="group" aria-label="Choose product view">
                {shots.map((_, index) => <button key={index} onClick={() => setSlide(index)} className={index === slide ? 'active' : ''} aria-label={t.slides[index]} aria-pressed={index === slide}><span /></button>)}
              </div>
              <p>{t.albumCaption}</p>
            </div>
          </div>
        </section>

        <section className="pf-craft pf-reveal">
          <div className="pf-craft-head"><p className="pf-eyebrow">{t.craft}</p><h2>{t.craftTitle}</h2><p>{t.craftCopy}</p></div>
          <div className="pf-feature-grid">
            <article className="pf-feature pf-feature-1"><span className="pf-num">A / 01</span><img src={`../previews/${lang}-vinyl.jpg`} alt="" /><div><h3>{t.feature1}</h3><p>{t.feature1Copy}</p></div></article>
            <article className="pf-feature pf-feature-2"><span className="pf-num">A / 02</span><img src={`../previews/${lang}-theater.jpg`} alt="" /><div><h3>{t.feature2}</h3><p>{t.feature2Copy}</p></div></article>
            <article className="pf-feature pf-feature-3"><span className="pf-num">A / 03</span><img src={`../previews/${lang}-library.jpg`} alt="" /><div><h3>{t.feature3}</h3><p>{t.feature3Copy}</p></div></article>
          </div>
        </section>

        <section className="pf-desktop pf-reveal">
          <div className="pf-desktop-copy"><p className="pf-eyebrow">{t.desktop}</p><h2>{t.deskTitle}</h2><p>{t.deskCopy}</p><div className="pf-pills"><span>⌘ Media Keys</span><span>Menu Bar</span><span>Notch Player</span></div></div>
          <div className="pf-desktop-image"><img src={`../previews/${lang === 'zh' ? 'zh-home.jpg' : 'en-home.jpg'}`} alt="CLAibum desktop player" /><div className="pf-island"><span className="pf-island-icon"><i /><i /><i /></span><span className="pf-island-lines"><b /><b /></span><span className="pf-island-wave"><i /><i /><i /><i /><i /></span></div></div>
        </section>

        <section className="pf-decisions pf-reveal">
          <p className="pf-eyebrow">{t.detail}</p><h2>{t.detailTitle}</h2>
          <div className="pf-decision-grid">{[t.d1,t.d2,t.d3].map(([title,copy],i)=><article key={title}><span>0{i+1}</span><h3>{title}</h3><p>{copy}</p></article>)}</div>
        </section>

        <section className="pf-overview pf-reveal">
          <div className="pf-overview-top"><p className="pf-eyebrow">{t.outcome}</p><img src="../icon.png" alt="" /></div>
          <div className="pf-overview-grid"><div><span>{t.platformLabel}</span><b>{t.platform}</b></div><div><span>{lang === 'zh' ? '产品' : 'Product'}</span><b>{t.role}</b></div><div className="wide"><span>{t.techLabel}</span><b>{t.tech}</b></div></div>
        </section>

        <section className="pf-end pf-reveal"><p className="pf-eyebrow">CLAIBUM FOR MAC</p><h2>{t.end}</h2><a className="pf-primary" href={HOME}>{t.download}<span>↗</span></a></section>
      </main>
      <footer className="pf-footer"><a href={HOME}>CLAibum</a><span>© 2026 · {t.role}</span><a href="#top">{t.top} ↑</a></footer>
    </div>
  )
}

createRoot(document.getElementById('portfolio-root')).render(<Portfolio />)
