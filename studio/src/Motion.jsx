import React, { useEffect, useRef } from 'react'

const tau = Math.PI * 2
const colors = ['#4075ff', '#9164ff', '#ff779e', '#50c9ff']
const limit = (n, a, b) => Math.max(a, Math.min(n, b))
const reduced = matchMedia('(prefers-reduced-motion: reduce)')

// Stop drawing when the scene is outside the viewport or the tab is hidden.
function useScene(render, options) {
  const canvas = useRef(null)
  const props = useRef(options)
  const wake = useRef(null)
  props.current = options
  useEffect(() => {
    wake.current?.()
  }, [options])
  useEffect(() => {
    const el = canvas.current
    const context = el.getContext('2d')
    if (!context) return
    let raf = 0,
      last = 0,
      time = 0,
      visible = false,
      width,
      height
    const pointer = { x: 0, y: 0, dx: 0, dy: 0 }
    const draw = render(context, pointer)
    function frame(now) {
      raf = 0
      if (!visible || document.hidden || !width || !height) return
      if (!reduced.matches) raf = requestAnimationFrame(frame)
      if (!reduced.matches && now - last < 30) return
      time += Math.min(60, now - last) / 1000
      last = now
      pointer.x += (pointer.dx - pointer.x) * 0.1
      pointer.y += (pointer.dy - pointer.y) * 0.1
      context.clearRect(0, 0, width, height)
      draw(width, height, reduced.matches ? 0 : time, props.current, reduced.matches)
    }
    function start() {
      if (!raf && visible && !document.hidden) raf = requestAnimationFrame(frame)
    }
    wake.current = start
    const size = new ResizeObserver(() => {
      width = el.clientWidth
      height = el.clientHeight
      const ratio = Math.min(devicePixelRatio, 1.6)
      el.width = width * ratio
      el.height = height * ratio
      context.setTransform(ratio, 0, 0, ratio, 0, 0)
      last = 0
      start()
    })
    const view = new IntersectionObserver(([entry]) => {
      visible = entry.isIntersecting
      start()
    })
    function move(e) {
      if (!visible || reduced.matches) return
      const r = el.getBoundingClientRect()
      pointer.dx = limit((e.clientX - r.left) / width - 0.5, -0.5, 0.5)
      pointer.dy = limit((e.clientY - r.top) / height - 0.5, -0.5, 0.5)
    }
    size.observe(el)
    view.observe(el)
    window.addEventListener('pointermove', move, { passive: true })
    reduced.addEventListener('change', start)
    document.addEventListener('visibilitychange', start)
    return () => {
      cancelAnimationFrame(raf)
      size.disconnect()
      view.disconnect()
      window.removeEventListener('pointermove', move)
      reduced.removeEventListener('change', start)
      document.removeEventListener('visibilitychange', start)
    }
  }, [render])
  return canvas
}

function ribbon(ctx, mouse) {
  const stars = Array.from({ length: 180 }, () => [
    Math.random(),
    Math.random(),
    Math.random(),
    Math.random(),
  ])
  return (w, h, t) => {
    const grad = ctx.createLinearGradient(0, 0, w, 0)
    ;['#ff8866', '#e569b7', '#6f47ff', '#5378ff', '#51caf7'].forEach((color, i) =>
      grad.addColorStop(i / 4, color),
    )
    ctx.strokeStyle = grad
    ctx.fillStyle = grad
    const y = (x, i) =>
      h *
      (0.55 +
        Math.sin(5 * x + i * 1.55 + Math.sin(t * 0.38) * 0.45) * 0.21 +
        Math.cos(x * 10 - t * 0.42 + i * 3) * 0.064 +
        i * 0.13 +
        mouse.y * 0.32 +
        mouse.x * (x - 0.5) * 0.44)
    for (let j = 0; j < 31; j++) {
      ctx.globalAlpha = 0.058 + 0.065 * Math.cos(j * 0.1) ** 2
      ctx.lineWidth = 0.85
      ctx.beginPath()
      for (let x = 0; x <= w + 8; x += 8) ctx.lineTo(x, y(x / w, j / 30))
      ctx.stroke()
    }
    for (const [x, i, r, p] of stars) {
      const px = (x + t * 0.01) % 1
      const py = y(px, i) + (p - 0.5) * h * 0.68
      ctx.globalAlpha = 0.32 + 0.24 * Math.cos(t * 1.4 + x * 140)
      ctx.beginPath()
      ctx.arc(px * w, py, 0.7 + r * 1.45, 0, tau)
      ctx.fill()
    }
    ctx.globalAlpha = 1
  }
}
export function Ribbon() {
  return <canvas ref={useScene(ribbon)} aria-hidden="true" className="ribbon" />
}

// Project a common set of points into three changing formations. Interpolate
// particle coordinates so moving the lens keeps the individual stars continuous.
function cloud(ctx, mouse) {
  const pts = Array.from({ length: 1950 }, (_, i) => ({
    a: Math.random() * tau,
    r: Math.random(),
    d: Math.random() - 0.5,
    c: i % 5,
    x: 0,
    y: 0,
    z: 0,
  }))
  let initialized = false,
    energy = 0
  return (w, h, t, { mode, playing, tone, levels, audio }, still) => {
    const palette = ['#fff', tone, '#b9a8ff', '#74e9ff', '#ffbeee']
    const n = w < 620 ? 930 : pts.length
    const sample = (audio.current?.currentTime || 0) * 8
    const level = (levels[Math.floor(sample)] || 0) / 100
    energy += ((playing && !still ? level : 0) - energy) * 0.23
    const beat = 1 + energy * 0.14
    const radius = Math.min(w * 0.48, h * 1.19) * beat
    const angle = mouse.x * 0.37 + 0.08 * Math.cos(t * 0.34)
    const sn = Math.sin(angle),
      cs = Math.cos(angle)
    const k = still || !initialized ? 1 : 0.108
    for (let i = 0; i < n; i++) {
      const p = pts[i]
      const a = p.a + t * (0.16 + p.r * 0.055)
      let x, y, z
      if (mode === 'ring') {
        const r = 0.77 + p.d * 0.24 + 0.075 * Math.cos(4 * a + t)
        x = r * Math.cos(a)
        z = r * Math.sin(a)
        y = z * (0.44 + mouse.y * 0.33) + (p.r - 0.5) * 0.12 + 0.05 * Math.sin(a * 7 - t)
      } else if (mode === 'wave') {
        x = (p.r - 0.5) * 2.5
        z = Math.sin(a)
        y =
          0.24 * Math.sin(5 * x - t * 1.1 + p.d * 2) +
          z * (0.1 + 0.085 * Math.sin(8 * x + t)) +
          p.d * 0.13 +
          mouse.y * 0.4
      } else {
        const r = 0.19 + p.r * 0.97
        const phi = p.r * 4 + t * 0.18 + ((i % 3) * tau) / 3 + p.d * 0.63
        x = r * Math.cos(phi)
        z = r * Math.sin(phi)
        y = z * (0.54 + mouse.y * 0.55) + Math.sin(a) * 0.094
      }
      p.x += (x * cs - y * sn - p.x) * k
      p.y += (y * cs + x * sn - p.y) * k
      p.z += (z - p.z) * k
      const scale = 1 + p.z * 0.26
      let px = w / 2 + p.x * radius * scale,
        py = h / 2 + p.y * radius * scale
      const dx = px - w * (0.5 + mouse.x),
        dy = py - h * (0.5 + mouse.y)
      const push = still ? 0 : Math.max(0, 1 - (dx * dx + dy * dy) / 12000)
      px += dx * push * 0.65
      py += dy * push * 0.65
      ctx.fillStyle = palette[p.c]
      ctx.globalAlpha = limit(0.54 + p.z * 0.37 + push * 0.3, 0.16, 1)
      ctx.beginPath()
      ctx.arc(px, py, (0.5 + p.r * 1.15 + push) * scale, 0, tau)
      ctx.fill()
    }
    initialized = true
    ctx.globalAlpha = 1
  }
}
export function Stardust(props) {
  return <canvas className="dust" aria-hidden="true" ref={useScene(cloud, props)} />
}

export function Cursor() {
  const canvas = useRef(null)
  useEffect(() => {
    const el = canvas.current,
      ctx = el.getContext('2d')
    if (!ctx) return
    let x = 0,
      y = 0,
      cx = 0,
      cy = 0,
      hasPointer = false,
      over = false,
      scroll = scrollY
    let frame = 0,
      last = 0,
      until = 0,
      radius = 16,
      particles = []
    function resize() {
      const scale = Math.min(devicePixelRatio, 1.5)
      el.width = innerWidth * scale
      el.height = innerHeight * scale
      ctx.setTransform(scale, 0, 0, scale, 0, 0)
    }
    function emit(n, burst = false, drift = 0) {
      if (reduced.matches || document.hidden) return
      for (let i = 0; i < n; i++) {
        const a = Math.random() * tau,
          v = (burst ? 4 : 1.4) * (0.4 + Math.random())
        particles.push({
          x,
          y,
          vx: Math.cos(a) * v,
          vy: Math.sin(a) * v + drift,
          age: 0,
          life: burst ? 40 : 26,
          size: Math.random() * 2 + 0.7,
          color: colors[i % 4],
        })
      }
      if (particles.length > 88) particles.splice(0, particles.length - 88)
      until = performance.now() + 900
      if (!frame) frame = requestAnimationFrame(paint)
    }
    function paint(now) {
      frame = 0
      ctx.clearRect(0, 0, innerWidth, innerHeight)
      if (reduced.matches || document.hidden) return
      const dt = limit((now - last) / 16.67, 0.25, 2)
      last = now
      cx += (x - cx) * 0.23 * dt
      cy += (y - cy) * 0.23 * dt
      radius += ((over ? 26 : 15) - radius) * 0.16 * dt
      for (const p of particles) {
        p.x += p.vx * dt
        p.y += p.vy * dt
        p.age += dt
        p.vy += 0.025 * dt
        ctx.globalAlpha = limit(1 - p.age / p.life, 0, 1) * 0.84
        ctx.fillStyle = p.color
        ctx.beginPath()
        ctx.arc(p.x, p.y, p.size, 0, tau)
        ctx.fill()
      }
      particles = particles.filter((p) => p.age < p.life)
      if (hasPointer && now < until) {
        ctx.globalAlpha = Math.min(1, (until - now) / 440)
        ctx.lineWidth = 1.25
        for (let i = 0; i < 3; i++) {
          const a = now * 0.0033 + (i * tau) / 3
          ctx.strokeStyle = ctx.fillStyle = colors[i]
          ctx.beginPath()
          ctx.arc(cx, cy, radius, a - (over ? 1.45 : 0.87), a)
          ctx.stroke()
          ctx.beginPath()
          ctx.arc(cx + radius * Math.cos(a), cy + radius * Math.sin(a), 1.85, 0, tau)
          ctx.fill()
        }
      }
      ctx.globalAlpha = 1
      if (particles.length || (hasPointer && now < until)) frame = requestAnimationFrame(paint)
    }
    function move(e) {
      if (e.pointerType === 'touch' || reduced.matches) return
      x = e.clientX
      y = e.clientY
      if (!hasPointer) {
        cx = x
        cy = y
      }
      hasPointer = true
      over = !!e.target.closest?.('button,a,input,summary,select,[role=radio]')
      emit(3)
    }
    function down(e) {
      if (e.pointerType === 'touch') hasPointer = false
      x = e.clientX
      y = e.clientY
      emit(22, true)
    }
    function roll() {
      const v = limit((scroll - scrollY) * 0.04, -3, 3)
      scroll = scrollY
      if (hasPointer && v) emit(5, false, v)
    }
    function leave() {
      hasPointer = false
    }
    function reset() {
      cancelAnimationFrame(frame)
      frame = 0
      particles = []
      leave()
      ctx.clearRect(0, 0, innerWidth, innerHeight)
    }
    resize()
    const events = { resize, pointermove: move, pointerdown: down, scroll: roll, blur: reset }
    for (const [name, fn] of Object.entries(events))
      window.addEventListener(name, fn, { passive: true })
    document.documentElement.addEventListener('pointerleave', leave)
    reduced.addEventListener('change', reset)
    document.addEventListener('visibilitychange', reset)
    return () => {
      reset()
      for (const [name, fn] of Object.entries(events)) window.removeEventListener(name, fn)
      document.documentElement.removeEventListener('pointerleave', leave)
      reduced.removeEventListener('change', reset)
      document.removeEventListener('visibilitychange', reset)
    }
  }, [])
  return <canvas aria-hidden="true" className="orbit-cursor" ref={canvas} />
}
