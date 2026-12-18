import React, { useEffect, useState, useRef, useLayoutEffect, useContext, createContext } from 'react'
import { createRoot } from 'react-dom/client'
import { GlassButton } from '@/components/liquid-glass/glass-button'
import { GlassCard } from '@/components/liquid-glass/glass-card'
import { GlassTabs } from '@/components/liquid-glass/glass-tabs'
import { browserLanguage, copy, initialMode, saveMode } from './locale'
import peaks from './peaks.json'
import { Cursor, Ribbon, Stardust } from './Motion'
import './style.css'
import './interactions.css'
import Soundroom from './Soundroom'
import './edition.css'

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
  const { t, lang } = useContext(Locale)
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
          <a className="navlink" href="#soundroom">{lang === 'zh' ? '空间试听' : 'Sound Lab'}</a>
          <a className="navlink" href="#show">
            {t.tour}
          </a>
          <a className="navlink" href="#listen">
            {t.listen}
          </a>
          <a className="navlink" href="#space">
            {t.space}
          </a>
          <a className="navlink" href="#desktop">
            {t.desktop}
          </a>
          <a className="navlink" href="#services">
            {t.services}
          </a>
          <a className="navlink" href="#faq">
            {t.faq}
          </a>
          <a className="navlink" href="./portfolio/">
            {t.portfolio}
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

function Hero() {
  const {t,lang}=useContext(Locale)
  const {audio,playing,toggle,id,title,step}=useContext(Playback)
  const zh=lang==='zh'
  return <>
    <header id="top">
      <div className="edition wrap">
        <div className="lead">
          <a className="eyeline" href={release}>CLAIBUM　 /　 macOS　　↗</a>
          <h1>{zh?<>翻开专辑，<br/><em>让音乐环绕。</em></>:<>Pick a record.<br/><em>Step inside.</em></>}</h1>
          <p>{zh?'在 Mac 上翻看专辑封面，播放本地音乐和在线歌单。戴上耳机，试试 Pulse Infinity 空间震波。':'Browse albums, spin vinyl and hear your music move around you with Pulse Infinity on Mac.'}</p>
          <div className="actions"><Download/><a className="try-lab" href="#soundroom">{zh?'对比试听':'Compare mixes'} ↓</a></div>
          <small>Apple silicon　 ·　 macOS 14+</small>
        </div>
        <div className="pressing">
          <div className="record-art" data-playing={playing}>
            <div className="wax"><img alt="" src={'./music/'+id+'.jpg'}/></div>
            <img className="album-art" src={'./music/'+id+'.jpg'} alt={title}/>
          </div>
          <div className="mini-deck">
            <button aria-label={playing?t.pause:t.playNow} onClick={toggle}><Icon name={playing?'pause':'play'} size={17}/></button>
            <span>{title}<small>CLAibum Studio</small></span>
            <button aria-label={t.next} onClick={()=>step(1)}><Icon name="next" size={17}/></button>
          </div>
        </div>
      </div>
    </header>
    <Soundroom lang={lang} audio={audio}/>
  </>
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
  const { playing, id, index, step, toggle } = useContext(Playback)
  const [nextId, nextTitle] = songs[wrap(index + 1)]
  return (
    <div className="display-set">
      <button
        className="left-lp"
        onClick={() => step(1)}
        title={t.next + ' · ' + nextTitle}
        aria-label={t.next + ' · ' + nextTitle}
      >
        <Jacket id={nextId} title={nextTitle} />
      </button>
      <button
        className="right-lp"
        title={playing ? t.pause : t.play}
        onClick={toggle}
        aria-label={playing ? t.pause : t.play}
        data-play={playing}
      >
        <Disc id={id} />
        <span className="lp-cue">
          <Icon name={playing ? 'pause' : 'play'} size={19} />
        </span>
      </button>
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
          <button
            className="screen"
            onClick={open}
            aria-label={t.enlarge + ' ' + t.scenes[current][0]}
          >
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
    const bookends = el.querySelectorAll('.left-lp,.right-lp')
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
      for (const button of bookends) {
        if (button.inert !== focus > 0.55) button.inert = focus > 0.55
      }
      el.style.setProperty('--tour-progress', progress)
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
        <Ribbon />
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

const Playback = createContext(null)
const Clock = createContext(0)
const wrap = (n) => (n + songs.length) % songs.length

function PreviewProvider({ children }) {
  const audio = useRef(null)
  const [index, setIndex] = useState(0)
  const [elapsed, setElapsed] = useState(0)
  const [playing, setPlaying] = useState(false)
  const [error, setError] = useState(false)
  const [id, title, color] = songs[index]
  const selected = useRef(0)
  const play = () => {
    setError(false)
    if (audio.current.error) audio.current.load()
    audio.current.play().catch((e) => {
      if (e.name !== 'AbortError') setError(true)
    })
  }
  function choose(next) {
    const i = wrap(next)
    if (selected.current !== i) {
      selected.current = i
      setIndex(i)
      setElapsed(0)
      audio.current.src = './music/' + songs[i][0] + '.m4a'
    }
    play()
  }
  function seek(seconds) {
    const a = audio.current
    if (a.readyState === 0) {
      a.currentTime = Math.max(0, Math.min(24, seconds))
      setElapsed(a.currentTime)
      return
    }
    if (!Number.isFinite(a.duration)) return
    a.currentTime = Math.max(0, Math.min(a.duration, seconds))
    setElapsed(a.currentTime)
  }
  function toggle() {
    if (audio.current.paused) play()
    else audio.current.pause()
  }
  const value = React.useMemo(
    () => ({
      audio,
      index,
      id,
      title,
      color,
      playing,
      error,
      choose,
      seek,
      toggle,
      play,
      step: (delta) => choose(selected.current + delta),
    }),
    [index, playing, error],
  )
  return (
    <Playback.Provider value={value}>
      <audio
        ref={audio}
        preload="metadata"
        src="./music/purple.m4a"
        onPlay={() => {
          setPlaying(true)
          setError(false)
        }}
        onTimeUpdate={(e) => setElapsed(e.currentTarget.currentTime)}
        onPause={() => setPlaying(false)}
        onError={() => setError(true)}
        onEnded={() => {
          if (selected.current < songs.length - 1) choose(selected.current + 1)
          else seek(0)
        }}
      />
      <Clock.Provider value={elapsed}>{children}</Clock.Provider>
    </Playback.Provider>
  )
}

function Transport() {
  const { t } = useContext(Locale)
  const { playing, toggle, step } = useContext(Playback)
  return (
    <>
      <button aria-label={t.prev} onClick={() => step(-1)}>
        <Icon name="next" />
      </button>
      <button aria-label={playing ? t.pause : t.play} onClick={toggle}>
        <Icon name={playing ? 'pause' : 'play'} size={27} />
      </button>
      <button aria-label={t.next} onClick={() => step(1)}>
        <Icon name="next" />
      </button>
    </>
  )
}
function Scrub() {
  const { t } = useContext(Locale)
  const { seek } = useContext(Playback)
  const elapsed = useContext(Clock)
  return (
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
        onChange={(e) => seek(+e.target.value)}
      />
      0:24
    </div>
  )
}

// Keep vertical scrolling native. Capture horizontal movement on the sleeve;
// measure angular increments around the spindle when turning the exposed vinyl.
function useDrag(vinyl = false, sharedDrag) {
  const state = useRef(null),
    localDrag = useRef(false)
  const dragged = sharedDrag || localDrag
  const { audio, step, seek, toggle } = useContext(Playback)
  function end(e, cancel) {
    const s = state.current
    if (!s || e.pointerId !== s.id) return
    state.current = null
    const el = e.currentTarget
    el.removeAttribute('data-grab')
    el.style.removeProperty('--dx')
    el.style.removeProperty('--turn')
    if (!cancel && !vinyl && Math.abs(e.clientX - s.x) > 34) step(e.clientX < s.x ? 1 : -1)
  }
  return {
    onPointerDown(e) {
      if (!e.isPrimary || e.button !== 0) return
      const el = e.currentTarget
      const r = el.getBoundingClientRect()
      const cx = r.left + r.width / 2,
        cy = r.top + r.height / 2
      state.current = {
        id: e.pointerId,
        x: e.clientX,
        y: e.clientY,
        cx,
        cy,
        angle: Math.atan2(e.clientY - cy, e.clientX - cx),
        turn: 0,
        start: audio.current.currentTime,
      }
      dragged.current = false
      el.setPointerCapture(e.pointerId)
    },
    onPointerMove(e) {
      const s = state.current
      const el = e.currentTarget
      if (!s && !vinyl && !reduce.matches && e.pointerType !== 'touch') {
        const r = el.getBoundingClientRect()
        el.style.setProperty('--tilt', ((e.clientX - r.left) / r.width - 0.5) * 18 + 'deg')
      }
      if (!s || s.id !== e.pointerId) return
      const dx = e.clientX - s.x
      if (!dragged.current && Math.hypot(dx, e.clientY - s.y) < 6) return
      dragged.current = true
      el.dataset.grab = 'true'
      if (vinyl) {
        const a = Math.atan2(e.clientY - s.cy, e.clientX - s.cx)
        s.turn += Math.atan2(Math.sin(a - s.angle), Math.cos(a - s.angle))
        s.angle = a
        el.style.setProperty('--turn', s.turn + 'rad')
        seek(s.start + (s.turn * 12) / Math.PI)
      } else el.style.setProperty('--dx', Math.max(-100, Math.min(100, dx * 0.62)) + 'px')
    },
    onPointerLeave: (e) => e.currentTarget.style.removeProperty('--tilt'),
    onPointerUp: (e) => end(e, false),
    onPointerCancel: (e) => end(e, true),
    onLostPointerCapture: (e) => end(e, true),
    onClick(e) {
      if (!e.detail || !dragged.current) toggle()
    },
    onKeyDown(e) {
      if (!['ArrowLeft', 'ArrowRight'].includes(e.key)) return
      e.preventDefault()
      const d = e.key === 'ArrowLeft' ? -1 : 1
      if (vinyl) seek(audio.current.currentTime + d * 2)
      else step(d)
    },
  }
}

function Listen() {
  const { t } = useContext(Locale)
  const { id, title, index, playing, color, choose, toggle, error } = useContext(Playback)
  const sleeve = useDrag(),
    disc = useDrag(true)
  return (
    <section id="listen" className="dark" style={{ '--glow': color }}>
      <div className="wrap sample">
        <div className="tracklist">
          <h2>{t.sampleTitle}</h2>
          <p>{t.sampleBody}</p>
          <div>
            {songs.map(([key, name], i) => (
              <button
                key={key}
                aria-pressed={index === i}
                onClick={() => (index === i ? toggle() : choose(i))}
              >
                <img src={'./music/' + key + '.jpg'} alt="" draggable={false} />
                {name}
              </button>
            ))}
          </div>
          <p className="hint">{t.gesture}</p>
        </div>
        <div className="art" data-play={playing}>
          <div className="record">
            <button className="vinyl-drag" aria-label={t.spin} {...disc}>
              <Disc id={id} />
            </button>
            <button className="sleeve-drag" aria-label={t.flip} {...sleeve}>
              <Jacket key={id} id={id} title={title} />
            </button>
          </div>
          <GlassCard className="player rounded-[26px]" blur={16} tint={0.56}>
            <div className="row">
              <img src={'./music/' + id + '.jpg'} alt="" />
              <div className="song" aria-live="polite">
                <b>{title}</b>
                <span>{error ? t.retry : t.sample}</span>
              </div>
              <Transport />
            </div>
            <Scrub />
          </GlassCard>
        </div>
      </div>
    </section>
  )
}

function Waveform() {
  const { t } = useContext(Locale)
  const { id, seek } = useContext(Playback)
  const time = useContext(Clock)
  const path = React.useMemo(
    () =>
      peaks[id]
        .map((v, i) => {
          const h = 2 + v * 0.48
          return 'M' + (i * 4 + 2) + ' ' + (52 - h) + 'v' + 2 * h
        })
        .join(' '),
    [id],
  )
  return (
    <div className="waveform" style={{ '--played': Math.min(100, (time / 24) * 100) + '%' }}>
      <svg aria-hidden="true" viewBox="0 0 768 104" preserveAspectRatio="none">
        <path d={path} />
        <path d={path} />
      </svg>
      <input
        aria-label={t.seek}
        type="range"
        min="0"
        max="24"
        step="0.1"
        value={time}
        onChange={(e) => seek(+e.target.value)}
      />
    </div>
  )
}

function Space() {
  const { t } = useContext(Locale)
  const { index, title, id, color, playing, choose, error, audio } = useContext(Playback)
  const [form, setForm] = useState('ring')
  const swiped = useRef(false)
  const drag = useDrag(false, swiped)
  return (
    <section id="space" className="dark" style={{ '--glow': color }}>
      <div className="wrap">
        <h2>{t.spatialTitle}</h2>
        <p>{t.spatialCopy}</p>
        <GlassTabs
          aria-label={t.formLabel}
          value={form}
          onValueChange={setForm}
          options={['ring', 'nebula', 'wave'].map((value, i) => ({ value, label: t.forms[i] }))}
        />
      </div>
      <div className="universe">
        <Stardust mode={form} tone={color} playing={playing} levels={peaks[id]} audio={audio} />
        <div
          className="carousel"
          onPointerDownCapture={() => {
            swiped.current = false
          }}
          onClickCapture={(event) => {
            // The sleeve just moved to a side slot. Ignore the click synthesized
            // after its pointerup, which would otherwise reselect the old track.
            if (swiped.current && event.detail) {
              event.preventDefault()
              event.stopPropagation()
            }
          }}
        >
          {songs.map(([key, name], i) => {
            const slot = wrap(i - index)
            return (
              <button
                key={key}
                data-slot={slot}
                tabIndex={slot === 2 ? -1 : 0}
                aria-hidden={slot === 2}
                aria-label={slot === 0 ? name + ' · ' + t.flip : t.play + ' ' + name}
                {...(slot === 0 ? drag : { onClick: () => choose(i) })}
              >
                <img draggable={false} src={'./music/' + key + '.jpg'} alt="" />
                {slot === 0 && (
                  <span className="cover-play">
                    <Icon name={playing ? 'pause' : 'play'} size={26} />
                  </span>
                )}
              </button>
            )
          })}
        </div>
      </div>
      <Waveform />
      <div className="space-controls">
        <GlassButton aria-label={t.prev} onClick={() => choose(index - 1)} size="lg">
          <Icon name="next" />
        </GlassButton>
        <span key={id} aria-live="polite">
          {title}
          <small>{error ? t.retry : '0' + (index + 1) + ' / 04'}</small>
        </span>
        <GlassButton aria-label={t.next} onClick={() => choose(index + 1)} size="lg">
          <Icon name="next" />
        </GlassButton>
      </div>
    </section>
  )
}

function Lyrics() {
  const { t, lang } = useContext(Locale)
  const { playing, toggle } = useContext(Playback)
  const time = useContext(Clock) / 6
  const i = Math.floor(time) % 4
  const words = t.sampleLyrics[i].split(lang === 'zh' ? '' : ' ')
  return (
    <button className="verse" onClick={toggle} aria-label={playing ? t.pause : t.play}>
      <span key={i}>
        {words.map((word, j) => (
          <span key={j} className={j <= (time % 1) * words.length ? 'lit' : ''}>
            {word}
            {lang === 'en' ? ' ' : ''}
          </span>
        ))}
      </span>
      <small>{t.lyricHint}</small>
    </button>
  )
}

function Desktop() {
  const { t } = useContext(Locale)
  const { id, title, playing, error } = useContext(Playback)
  const [open, setOpen] = useState(false)
  return (
    <section className="wrap reveal" id="desktop">
      <h2>{t.islandTitle}</h2>
      <p>{t.islandCopy}</p>
      <div
        className="wall dark"
        data-play={playing}
        style={{ '--wall': 'url(' + new URL('./music/' + id + '.jpg', document.baseURI).href + ')' }}
      >
        <div className="menu-line" aria-hidden="true">
          <Icon name="apple" size={17} /> CLAibum <span>9:41</span>
        </div>
        <div className="island" data-open={open}>
          <button
            className="island-toggle"
            onClick={() => setOpen(!open)}
            aria-expanded={open}
            aria-label={open ? t.compact : t.expand}
          >
            <img src={'./music/' + id + '.jpg'} alt="" />
            <span>{error ? t.retry : title}</span>
            <span className="meter" aria-hidden="true">
              <i />
              <i />
              <i />
              <i />
              <i />
            </span>
            <Icon name="down" size={16} />
          </button>
          <div className="island-body" inert={!open}>
            <div className="row">
              <Transport />
            </div>
            <Scrub />
          </div>
        </div>
        <Lyrics />
      </div>
      <div className="capabilities">
        {t.features.map(([name, text]) => (
          <div key={name}>
            <h3>{name}</h3>
            <p>{text}</p>
          </div>
        ))}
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
        <h2>{lang==='zh'?'把唱片架搬到 Mac 上。':'Your record shelf, on Mac.'}</h2>
        <Download />
        <small>{t.compatible}</small>
      </section>
      <footer className="wrap">
        <span>© CLAibum</span>
        <a href="#soundroom">{lang==='zh'?'空间试听':'Sound Lab'}</a>
        <a href={repo+'/issues'}>{lang==='zh'?'反馈问题':'Report an issue'} ↗</a>
        <a href="./portfolio/">{t.portfolio} ↗</a>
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
      <Cursor />
      <Nav />
      <PreviewProvider>
        <main>
          <Hero />
          <Tour />
          <Listen />
          <Space />
          <Desktop />
          <More />
        </main>
      </PreviewProvider>
    </Locale.Provider>
  )
}

createRoot(document.getElementById('root')).render(<App />)
