import {useEffect} from 'react'

const controls = [
  '.navlink','.compact','.download','.try-lab','.product-window','.inspect',
  '.view-picker button','.mix-choice button','.lab-shots div button','.ab-player button',
  '.tracklist button','.carousel button','.sleeve-drag','.player','.sources button','.info-bar button'
].join(',')

export default function useHighlights(){
  useEffect(()=>{
    const enabled = matchMedia('(any-hover: hover) and (prefers-reduced-motion: no-preference)')
    let frame, active
    function clear(){
      cancelAnimationFrame(frame)
      active?.removeAttribute('data-lit')
      active=null
    }
    function move(e){
      if(!enabled.matches || e.pointerType==='touch') return
      const target=e.target.closest(controls)
      if(active!==target) clear()
      if(!target)return
      active=target
      cancelAnimationFrame(frame)
      frame=requestAnimationFrame(()=>{
        const rect=target.getBoundingClientRect()
        target.style.setProperty('--x-light',100*(e.clientX-rect.left)/rect.width+'%')
        target.style.setProperty('--y-light',100*(e.clientY-rect.top)/rect.height+'%')
        target.setAttribute('data-lit','')
      })
    }
    const events = new AbortController()
    const opts={signal:events.signal,passive:true}
    document.addEventListener('pointermove',move,opts)
    document.addEventListener('pointerleave',clear,opts)
    window.addEventListener('blur',clear,opts)
    window.addEventListener('scroll',clear,opts)
    enabled.addEventListener('change',clear,opts)
    return ()=>{clear();events.abort()}
  },[])
}
