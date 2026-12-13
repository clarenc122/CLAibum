import React, { useEffect, useState, useRef, useLayoutEffect, useContext, createContext } from 'react'
import { createRoot } from 'react-dom/client'
import { GlassButton } from '@/components/liquid-glass/glass-button'
import { GlassCard } from '@/components/liquid-glass/glass-card'
import { GlassTabs } from '@/components/liquid-glass/glass-tabs'
import { browserLanguage, copy, initialMode, saveMode } from './locale'
import './style.css'

const repo = 'https://github.com/clarenc122/CLAibum'
const dmg = repo + '/releases/latest/download/CLAibum-macos-arm64.dmg'
const songs = [
  ['purple', 'Violet Hours', '#8452ff'],
  ['pink', 'Rose Current', '#ff675e'],
  ['blue', 'Blue Drift', '#477cff'],
  ['glass', 'Glass Tides', '#4fdadb'],
]
const reduce = matchMedia('(prefers-reduced-motion: reduce)')
function Icon({ name, size = 20 }) {
  const paths = {
    apple:
      'M17.1 1c.1 1.4-.5 2.8-1.3 3.8-.9 1-2.2 1.8-3.6 1.7-.2-1.4.5-2.8 1.3-3.7.9-1 2.4-1.7 3.6-1.8ZM21 17.1c-.4 1-1 2.2-1.8 3.4-1 1.4-2 2.6-3.5 2.6-1.4 0-1.9-.9-3.7-.9s-2.4.9-3.8.9c-1.5 0-2.6-1.4-3.5-2.7C2.6 17.4 1 12 3.2 8.8a5.5 5.5 0 0 1 4.7-2.6c1.4 0 2.9 1 3.9 1 1 0 2.7-1.2 4.6-1.1a5.5 5.5 0 0 1 4.3 2.3c-3.9 2.4-3.2 7.1.3 8.7Z',
    play: 'M6 4Q6 2 8 3L21 11Q22 12 21 13L8 21Q6 22 6 20Z',
    pause: 'M5 4H10V20H5ZM14 4H19V20H14Z',
    next: 'M2 6Q2 4 4 5L12 11V6Q12 4 14 5L23 11Q24 12 23 13L14 19Q12 20 12 18V13L4 19Q2 20 2 18Z',
    globe: 'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M2 12H22M12 2C6 6 6 18 12 22C18 18 18 6 12 2',
    down: 'M5 9L12 16L19 9',
    expand: 'M4 10V4H10M14 20H20V14M4 14V20H10M14 4H20V10',
    close: 'M5 5L19 19M5 19L19 5',
    music: 'M8 17V5L20 3V15M8 17A3 3 0 1 1 2 17A3 3 0 1 1 8 17M20 15A3 3 0 1 1 14 15A3 3 0 1 1 20 15',
  }
  const stroke = ['globe', 'down', 'expand', 'close', 'music'].includes(name)
  return (
    <svg
      aria-hidden="true"
      viewBox="0 0 24 24"
      width={size}
      height={size}
      fill={stroke ? 'none' : 'currentColor'}
      stroke={stroke ? 'currentColor' : 'none'}
      strokeWidth="1.8"
      strokeLinecap="round"
      strokeLinejoin="round"
    >
      <path d={paths[name]} />
    </svg>
  )
}
const Locale = createContext(null)
const views = ['home', 'vinyl', 'theater', 'library', 'settings']
const privacy = repo + '/blob/main/PRIVACY.md'
const release = repo + '/releases/latest'

function Download() {
  const { t } = useContext(Locale)
  return (
    <GlassButton asChild size="lg" material="tinted" className="bg-[#0071e3] text-white">
      <a href={dmg} className="download">
        <Icon name="apple" />
        {t.downloadMac}
      </a>
    </GlassButton>
  )
}

function Language() {
  const { mode, change, t } = useContext(Locale)
  return (
    <label className="language">
      <Icon name="globe" size={17} />
      {t.current}
      <Icon name="down" size={12} />
      <select value={mode} onChange={(e) => change(e.target.value)} aria-label={t.language}>
        <option value="auto">{t.auto}</option>
        <option lang="zh-Hans" value="zh">
          简体中文
        </option>
        <option lang="en" value="en">
          English
        </option>
      </select>
    </label>
  )
}

function Nav() {
  const { t } = useContext(Locale)
  const [expanded, setExpanded] = useState(false)
  const toggle = useRef(null)
  useEffect(() => {
    if (!expanded) return
    function close(event) {
      if (event.key === 'Escape') {
        setExpanded(false)
        toggle.current?.focus()
      } else if (event.type === 'pointerdown' && !event.target.closest('nav')) {
        setExpanded(false)
      }
    }
    document.addEventListener('keydown', close)
    document.addEventListener('pointerdown', close)
    return () => {
      document.removeEventListener('keydown', close)
      document.removeEventListener('pointerdown', close)
    }
  }, [expanded])
  return (
    <nav
      aria-label={t.nav}
      onBlur={(e) => {
        if (!e.currentTarget.contains(e.relatedTarget)) setExpanded(false)
      }}
      onClick={(e) => {
        if (e.target.closest('a,select')) setExpanded(false)
      }}
    >
      <div className="wrap">
        <a href="#top" className="brand">
          <img width="32" height="32" src="./icon.png" alt="" />
          CLAibum
        </a>
        <button
          className="toggle"
          ref={toggle}
          aria-label={t.nav}
          aria-expanded={expanded}
          aria-controls="sections"
          onClick={() => setExpanded(!expanded)}
        >
          <Icon name="down" size={19} />
        </button>
        <div id="sections" data-expanded={expanded}>
          <a className="navlink" href="#show">
            {t.tour}
          </a>
          <a className="navlink" href="#listen">
            {t.listen}
          </a>
          <a className="navlink" href="#services">
            {t.services}
          </a>
          <a className="navlink" href="#faq">
            {t.faq}
          </a>
          <a href={repo} className="navlink">
            GitHub ↗
          </a>
        </div>
        <Language />
        <a href={dmg} className="compact">
          {t.download}
        </a>
      </div>
    </nav>
  )
}

function Hero({ player }) {
  const { t } = useContext(Locale)
  function listen() {
    if (player.current?.paused)
      player.current.play().catch(() => {
        player.current.dispatchEvent(new Event('error'))
      })
  }
  return (
    <header id="top">
      <h1>{t.headline}</h1>
      <p>{t.intro}</p>
      <div className="actions">
        <Download />
        <a href="#listen" className="listen-link" onClick={listen}>
          {t.playNow}
          <span>
            <Icon name="play" size={12} />
          </span>
        </a>
      </div>
    </header>
  )
}

function Disc({ id }) {
  return (
    <div className="disc" aria-hidden="true">
      <div className="grooves" />
      <div className="label">
        <img src={'./music/' + id + '.jpg'} alt="" />
        <b>CLAibum</b>
      </div>
    </div>
  )
}

function Jacket({ id, title }) {
  return (
    <div className="sleeve" aria-hidden="true">
      <img src={'./music/' + id + '.jpg'} alt="" />
      <div className="print">
        <span>CLAIBUM</span>
        <em>{title}</em>
        <span>STEREO　 33 ⅓ RPM</span>
      </div>
    </div>
  )
}

function Mac({ current, open }) {
  const { t, lang } = useContext(Locale)
  return (
    <div className="display-set">
      <div className="left-lp">
        <Jacket id="pink" title="Rose Current" />
      </div>
      <div className="right-lp">
        <Disc id="purple" />
      </div>
      <div className="macbook">
        <div className="lid">
          <div className="desktop" aria-hidden="true">
            <Icon name="apple" size="1em" />
            <strong>CLAibum</strong>
            <span>
              {lang === 'zh' ? '文件　编辑　显示　窗口　帮助' : 'File　Edit　View　Window　Help'}
            </span>
            <span className="notch" />
            <svg viewBox="0 0 55 12" height="1em" fill="currentColor">
              <rect x="1" y="2" width="15" height="8" rx="2" fill="none" stroke="currentColor" />
              <rect x="2.5" y="3.5" width="11" height="5" rx="1" />
              <path d="M17 4v4q2-2 0-4M23 4q7-7 14 0l-7 7z" />
              <rect x="43" y="1" width="12" height="4.5" rx="2.25" />
              <rect x="43" y="7" width="12" height="4.5" rx="2.25" />
              <circle cx="45.5" cy="3.25" r="1.4" fill="#333" />
              <circle cx="52.5" cy="9.25" r="1.4" fill="#333" />
            </svg>
            <span>9:41</span>
          </div>
          <button className="screen" onClick={open} aria-label={t.enlarge + ' ' + t.scenes[current][0]}>
            {views.map((key, i) => (
              <img
                key={key}
                src={'./previews/' + lang + '-' + key + '.jpg'}
                fetchPriority={i === 0 ? 'high' : 'low'}
                alt={t.scenes[i][0] + ' ' + t.view}
                aria-hidden={i !== current}
                className={i === current ? 'active' : ''}
              />
            ))}
            <span>
              <Icon name="expand" />
            </span>
          </button>
        </div>
        <div className="base" aria-hidden="true">
          <i />
        </div>
      </div>
    </div>
  )
}

function Tour() {
  const { t, lang } = useContext(Locale)
  const outer = useRef(null),
    pin = useRef(null),
    modal = useRef(null)
  const [current, setCurrent] = useState(0)
  const [label, title, body] = t.scenes[current]
  const options = views.map((value, i) => ({ value, label: t.scenes[i][0] }))
  function travel() {
    return outer.current.offsetHeight - pin.current.offsetHeight
  }
  useLayoutEffect(() => {
    let frame = 0
    const el = pin.current
    function update() {
      frame = 0
      const top = outer.current.getBoundingClientRect().top
      const nav = parseFloat(getComputedStyle(el).top)
      const offset = nav - top
      const progress = Math.min(1, Math.max(0, offset / travel()))
      const focus = reduce.matches
        ? Number(offset >= -1)
        : Math.max(0, Math.min(1, 1 + offset / (outer.current.offsetTop - nav)))
      el.style.setProperty('--focus', focus)
      setCurrent(Math.round(progress * (views.length - 1)))
    }
    function queue() {
      if (!frame) frame = requestAnimationFrame(update)
    }
    update()
    window.addEventListener('scroll', queue, { passive: true })
    window.addEventListener('resize', queue)
    reduce.addEventListener('change', queue)
    return () => {
      window.removeEventListener('scroll', queue)
      window.removeEventListener('resize', queue)
      reduce.removeEventListener('change', queue)
      cancelAnimationFrame(frame)
    }
  }, [lang])
  function jump(key) {
    const n = views.indexOf(key)
    const start = outer.current.offsetTop - parseFloat(getComputedStyle(pin.current).top)
    window.scrollTo({ top: start + (n * travel()) / (views.length - 1), behavior: 'instant' })
    setCurrent(n)
  }
  return (
    <section id="show" ref={outer} aria-label={t.tour}>
      <div className="pin" ref={pin}>
        <Mac current={current} open={() => modal.current.showModal()} />
        <div className="tour-info">
          <GlassTabs
            aria-label={t.tour}
            value={views[current]}
            onValueChange={jump}
            options={options}
            className="tour-tabs"
          />
          <div className="scene" key={current} aria-live="polite">
            <h2>{title}</h2>
            <p>{body}</p>
          </div>
        </div>
      </div>
      <dialog ref={modal} aria-label={label} onClick={() => modal.current.close()}>
        <img src={'./previews/' + lang + '-' + views[current] + '.jpg'} alt={label + ' ' + t.view} />
        <button aria-label={t.close}>
          <Icon name="close" />
        </button>
      </dialog>
    </section>
  )
}

function Listen({ player }) {
  const { t } = useContext(Locale)
  const [index, setIndex] = useState(0),
    [playing, setPlaying] = useState(false),
    [elapsed, setElapsed] = useState(0)
  const [error, setError] = useState(false)
  const [id, title, color] = songs[index]
  function play() {
    setError(false)
    player.current.play().catch((e) => {
      if (e.name !== 'AbortError') setError(true)
    })
  }
  function choose(next) {
    if (next !== index) {
      setIndex(next)
      setElapsed(0)
      player.current.src = './music/' + songs[next][0] + '.m4a'
    }
    play()
  }
  return (
    <section id="listen" className="dark" style={{ '--glow': color }}>
      <div className="wrap sample">
        <div className="tracklist">
          <h2>{t.sampleTitle}</h2>
          <p>{t.sampleBody}</p>
          <div>
            {songs.map(([key, name], i) => (
              <button key={key} aria-pressed={i === index} onClick={() => choose(i)}>
                <img src={'./music/' + key + '.jpg'} alt="" />
                {name}
              </button>
            ))}
          </div>
        </div>
        <div className="art" data-play={playing}>
          <div className="record">
            <Disc id={id} />
            <Jacket key={id} id={id} title={title} />
          </div>
          <GlassCard className="player rounded-[26px]" blur={16} tint={0.56}>
            <audio
              ref={player}
              src="./music/purple.m4a"
              preload="metadata"
              onPlay={() => {
                setPlaying(true)
                setError(false)
              }}
              onError={() => setError(true)}
              onPause={() => setPlaying(false)}
              onTimeUpdate={(e) => setElapsed(e.currentTarget.currentTime)}
              onEnded={() => setElapsed(0)}
            />
            <div className="row">
              <img src={'./music/' + id + '.jpg'} alt="" />
              <div className="song" aria-live="polite">
                <b>{title}</b>
                <span>{error ? t.retry : t.sample}</span>
              </div>
              <button
                aria-label={t.prev}
                onClick={() => choose((index + songs.length - 1) % songs.length)}
              >
                <Icon name="next" />
              </button>
              <button
                aria-label={playing ? t.pause : t.play}
                onClick={() => (playing ? player.current.pause() : play())}
              >
                <Icon name={playing ? 'pause' : 'play'} size={27} />
              </button>
              <button aria-label={t.next} onClick={() => choose((index + 1) % songs.length)}>
                <Icon name="next" />
              </button>
            </div>
            <div className="scrub">
              0:{String(Math.floor(elapsed)).padStart(2, '0')}
              <input
                aria-label={t.seek}
                type="range"
                min="0"
                max="24"
                step="0.1"
                value={elapsed}
                style={{ '--fill': (elapsed / 24) * 100 + '%' }}
                onChange={(e) => {
                  const n = +e.target.value
                  player.current.currentTime = n
                  setElapsed(n)
                }}
              />
              0:24
            </div>
          </GlassCard>
        </div>
      </div>
    </section>
  )
}

function More() {
  const { t, lang } = useContext(Locale)
  const [service, select] = useState(0)
  useEffect(() => {
    const observer = new IntersectionObserver(
      (entries) =>
        entries.forEach(({ target, isIntersecting }) => {
          if (isIntersecting) {
            target.classList.add('in')
            observer.unobserve(target)
          }
        }),
      { threshold: 0.08 },
    )
    document.querySelectorAll('.reveal').forEach((el) => observer.observe(el))
    return () => observer.disconnect()
  }, [])
  return (
    <>
      <section id="services" className="wrap reveal">
        <div>
          <h2>{t.sourcesTitle}</h2>
          <div className="sources">
            {t.sources.map(([name], i) => (
              <button key={i} aria-pressed={i === service} onClick={() => select(i)}>
                {i ? (
                  <img alt="" src={'./' + ['', 'apple', 'qq', 'netease'][i] + '.png'} />
                ) : (
                  <span>
                    <Icon name="music" size={28} />
                  </span>
                )}
                {name}
              </button>
            ))}
          </div>
          <p key={service} aria-live="polite">
            {t.sources[service][1]}
          </p>
        </div>
        <img
          src={'./previews/' + lang + '-services.jpg'}
          width="2048"
          height="1280"
          loading="lazy"
          alt={t.services}
        />
      </section>
      <section className="keyboard reveal">
        <h2>{t.shortcuts}</h2>
        <div className="keys">
          {[['⌘', 'K'], ['⌘', '⇧', 'F'], ['Esc']].map((keys, i) => (
            <div key={i}>
              {keys.map((key) => (
                <kbd key={key}>{key}</kbd>
              ))}
              <span>{t.keys[i]}</span>
            </div>
          ))}
        </div>
        <p>{t.controls}</p>
      </section>
      <section id="faq" className="wrap reveal">
        <h2>{t.faq}</h2>
        {t.questions.map(([q, a, link], i) => (
          <details key={i}>
            <summary>{q}</summary>
            <p>
              {a}
              {link && (
                <>
                  {' '}
                  <a href={i === 1 ? release : privacy}>{link} ↗</a>
                </>
              )}
            </p>
          </details>
        ))}
      </section>
      <section className="end reveal">
        <img src="./icon.png" alt="" />
        <h2>CLAibum</h2>
        <Download />
        <small>{t.compatible}</small>
      </section>
      <footer className="wrap">
        <span>© CLAibum</span>
        <a href={repo}>GitHub ↗</a>
        <a href={release}>{t.version}</a>
        <a href={privacy}>{t.privacy}</a>
        <a href="#top">{t.top} ↑</a>
      </footer>
    </>
  )
}

function App() {
  const [mode, setMode] = useState(initialMode)
  const [auto, setAuto] = useState(browserLanguage)
  const player = useRef(null)
  const lang = mode === 'auto' ? auto : mode
  const t = copy[lang]
  function change(next) {
    saveMode(next)
    setAuto(browserLanguage())
    setMode(next)
  }
  useLayoutEffect(() => {
    document.documentElement.lang = lang === 'zh' ? 'zh-Hans' : 'en'
    document.title = t.title
    document.querySelector('meta[name=description]').content = t.description
  }, [lang, t])
  useEffect(() => {
    // React mounts after the browser first attempts to resolve section links.
    const target = document.getElementById(location.hash.slice(1))
    if (target && window.scrollY === 0) target.scrollIntoView({ behavior: 'instant' })
    const sync = () => setAuto(browserLanguage())
    window.addEventListener('languagechange', sync)
    return () => window.removeEventListener('languagechange', sync)
  }, [])
  return (
    <Locale.Provider value={{ t, mode, lang, change }}>
      <Nav />
      <main>
        <Hero player={player} />
        <Tour />
        <Listen player={player} />
        <More />
      </main>
    </Locale.Provider>
  )
}

createRoot(document.getElementById('root')).render(<App />)
