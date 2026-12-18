import React, {useEffect,useRef,useState} from 'react'

export default function Soundroom({lang, audio}) {
  const zh = lang === 'zh'
  const [view, setView] = useState(1)
  const [mode, setMode] = useState(1)
  const [state,setState] = useState('idle')
  const [time,setTime] = useState(0)
  const player=useRef({offset:0, mode:1})
  const modal=useRef(null)
  const views=[
    ['lab',zh?'声学实验室':'Sound Lab',zh?'九种音效预设，三组个人方案。':'Nine sound presets and three slots for your own mixes.'],
    ['infinity','Pulse Infinity',zh?'调节环绕速度和低频起伏，听声音在双耳间靠近、绕行。':'Set the orbit time and bass pulse as the sound circles your headphones.'],
    ['studio',zh?'3D 空间工作台':'3D Studio',zh?'拖动声源，改变方位、高度与距离。':'Drag the sound source to change its angle, height and distance.']
  ]
  const [id,title,desc]=views[view]
  const src='./previews/'+lang+'-'+id+'.jpg'
  function pause() {
    const p=player.current
    p.token=(p.token||0)+1
    if(p.sources){
      p.offset=Math.min(24,Math.max(0,p.ctx.currentTime-p.start))
      p.sources.forEach(s=>s.stop())
      p.sources=null
    }
    cancelAnimationFrame(p.frame)
    setState('idle')
  }
  useEffect(()=>{
    const el=audio.current
    el.addEventListener('play',pause)
    return ()=>{el.removeEventListener('play',pause);pause();player.current.ctx?.close()}
  },[audio])
  async function toggle(){
    if(state==='playing'||state==='loading')return pause()
    const p=player.current
    audio.current.pause()
    const token=p.token=(p.token||0)+1
    setState('loading')
    try {
      const ctx=p.ctx??=new AudioContext()
      await ctx.resume()
      p.buffers??=await Promise.all(['dome','infinity'].map(async file=>{
        const r=await fetch('./music/'+file+'.wav')
        if(!r.ok)throw Error()
        return ctx.decodeAudioData(await r.arrayBuffer())
      }))
      if(p.token!==token)return
      if(p.offset>=23.99)p.offset=0
      const start=ctx.currentTime+.04
      p.start=start-p.offset
      p.gains=[]
      p.sources=p.buffers.map((buffer,i)=>{
        const s=ctx.createBufferSource(),g=ctx.createGain()
        g.gain.value=Number(i===p.mode)
        p.gains.push(g)
        s.buffer=buffer
        s.connect(g).connect(ctx.destination)
        s.start(start,p.offset)
        return s
      })
      setState('playing')
      function tick(){
        const pos=Math.max(0,ctx.currentTime-p.start)
        if(pos>=24){pause();p.offset=0;setTime(0);return}
        setTime(pos)
        p.frame=requestAnimationFrame(tick)
      }
      tick()
    }catch{if(token===p.token)setState('error')}
  }
  function select(i){
    const p=player.current
    setMode(i);p.mode=i
    p.gains?.forEach((g,n)=>g.gain.setTargetAtTime(Number(n===i),p.ctx.currentTime,.012))
  }
  return <section id="soundroom">
    <div className="wrap sound-grid">
      <div>
        <div className="eyeline">ULTRA　 /　 SOUND LAB</div>
        <h2>{zh?'声音绕着你走。':'Hear the orbit.'}</h2>
        <p>{zh?'戴上耳机，播放《Glass Tides》。在同一个节拍上切换两种音效，听低频和声场的变化。':'Put on headphones and play Glass Tides. Switch between the two mixes without losing your place.'}</p>
        <div className="mix-choice">{[zh?'哈曼 9D':'Harman 9D','Pulse Infinity'].map((name,i)=><button key={i} aria-pressed={mode===i} onClick={()=>select(i)}>{name}</button>)}</div>
        <div className="ab-player">
          <button onClick={toggle} aria-label={state==='playing'?(zh?'暂停':'Pause'):(zh?'播放对比':'Play comparison')}>{state==='loading'?'…':state==='playing'?'Ⅱ':'▶'}</button>
          <div><strong>Glass Tides</strong><progress max={24} value={time}/></div>
          <time>0:{String(Math.floor(time)).padStart(2,'0')} / 0:24</time>
        </div>
        {state==='error'&&<a href={mode?'./music/infinity.wav':'./music/dome.wav'}>{zh?'直接打开试听音频':'Open audio file'}</a>}
      </div>
      <div className="lab-shots">
        <button className="inspect" onClick={()=>modal.current.showModal()} aria-label={zh?'放大截图':'Enlarge screenshot'}><img src={src} alt={title}/><span>⤢</span></button>
        <div>{views.map(([key,name],i)=><button key={key} aria-pressed={view===i} onClick={()=>setView(i)}>{name}</button>)}</div>
        <p>{desc}</p>
      </div>
    </div>
    <dialog ref={modal} aria-label={title} onClick={()=>modal.current.close()}><img src={src} alt={title}/><button aria-label={zh?'关闭':'Close'}>×</button></dialog>
  </section>
}
