import React, {useEffect, useState, useRef} from 'react'
import {createRoot} from 'react-dom/client'
import {GlassButton} from '@/components/liquid-glass/glass-button'
import {GlassCard} from '@/components/liquid-glass/glass-card'
import {GlassTabs} from '@/components/liquid-glass/glass-tabs'
import './style.css'

const repo='https://github.com/clarenc122/CLAibum'
const dmg=repo+'/releases/latest/download/CLAibum-macos-arm64.dmg'
const songs=[
  ['purple','Violet Hours','#8452ff'],
  ['pink','Rose Current','#ff675e'],
  ['blue','Blue Drift','#477cff'],
  ['glass','Glass Tides','#4fdadb']
]
const scenes=[
  ['home','专辑','看见封面，就想起旋律。','左右翻阅专辑，像在唱片架前挑选下一张。记得歌名？按 ⌘ K 就能搜索。','#6753ed'],
  ['vinyl','黑胶','给黑胶，调一束光。','在唱盘舞台切换 33、45 或 78 转，调整唱片的光泽和透明度，看光影沿着盘面流动。','#a060fc'],
  ['theater','剧场','把整块屏幕留给音乐。','按 ⌘ ⇧ F 进入剧场，收起侧栏和歌单，跟着封面听完整张专辑。按 Esc 即可返回。','#2c91cb'],
  ['library','曲库','按歌手找，按专辑听。','按专辑、歌手或歌单浏览收藏。导入本地音乐时只记录文件位置，原来的文件夹保持不变。','#547dfc'],
  ['settings','外观','今天，想听什么颜色？','挑选主题色，调节玻璃的透明度和背景模糊程度，也可以让明暗外观跟随 Mac。','#ed6f99']
]
const options=scenes.map(([value,label])=>({value,label}))
const reduce=matchMedia('(prefers-reduced-motion: reduce)')
function Icon({name,size=20}){
  const paths={
    apple:'M17.1 1c.1 1.4-.5 2.8-1.3 3.8-.9 1-2.2 1.8-3.6 1.7-.2-1.4.5-2.8 1.3-3.7.9-1 2.4-1.7 3.6-1.8ZM21 17.1c-.4 1-1 2.2-1.8 3.4-1 1.4-2 2.6-3.5 2.6-1.4 0-1.9-.9-3.7-.9s-2.4.9-3.8.9c-1.5 0-2.6-1.4-3.5-2.7C2.6 17.4 1 12 3.2 8.8a5.5 5.5 0 0 1 4.7-2.6c1.4 0 2.9 1 3.9 1 1 0 2.7-1.2 4.6-1.1a5.5 5.5 0 0 1 4.3 2.3c-3.9 2.4-3.2 7.1.3 8.7Z',
    play:'M6 4Q6 2 8 3L21 11Q22 12 21 13L8 21Q6 22 6 20Z',
    pause:'M5 4H10V20H5ZM14 4H19V20H14Z',
    next:'M2 6Q2 4 4 5L12 11V6Q12 4 14 5L23 11Q24 12 23 13L14 19Q12 20 12 18V13L4 19Q2 20 2 18Z',
    down:'M5 9L12 16L19 9',expand:'M4 10V4H10M14 20H20V14M4 14V20H10M14 4H20V10',
    close:'M5 5L19 19M5 19L19 5',music:'M8 17V5L20 3V15M8 17A3 3 0 1 1 2 17A3 3 0 1 1 8 17M20 15A3 3 0 1 1 14 15A3 3 0 1 1 20 15'
  }
  const stroke=['down','expand','close','music'].includes(name)
  return <svg aria-hidden="true" viewBox="0 0 24 24" width={size} height={size} fill={stroke?'none':'currentColor'} stroke={stroke?'currentColor':'none'} strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round"><path d={paths[name]}/></svg>
}
function Download(){
  return <GlassButton asChild size="lg" material="tinted" className="bg-white text-black"><a href={dmg}><Icon name="apple"/>下载 Mac 版</a></GlassButton>
}
function Nav(){
  useEffect(()=>{
    // The initial fragment may be resolved before React has mounted its target.
    const target=document.getElementById(location.hash.slice(1))
    if(target && window.scrollY===0) target.scrollIntoView({behavior:'instant'})
  },[])

  return <nav><div className="wrap">
    <a href="#top" className="brand"><img src="./icon.png" alt=""/>CLAibum</a>
    <a className="navlink" href="#show">功能预览</a><a className="navlink" href="#services">音乐服务</a><a className="navlink" href="#faq">常见问题</a>
    <a href={repo}>GitHub ↗</a><GlassButton size="sm" asChild material="tinted" className="bg-blue-600 text-white"><a href={dmg}>下载</a></GlassButton>
  </div></nav>
}
function Hero(){
  const [index,setIndex]=useState(0), [playing,setPlaying]=useState(false), [elapsed,setElapsed]=useState(0)
  const [error,setError]=useState(false)
  const audio=useRef(null),hero=useRef(null)
  const [id,title,color]=songs[index]
  function play(){
    setError(false)
    audio.current.play().catch(e=>{if(e.name!=='AbortError')setError(true)})
  }
  function skip(delta){
    const next=(index+delta+songs.length)%songs.length
    setIndex(next)
    setElapsed(0)
    audio.current.src='./music/'+songs[next][0]+'.m4a'
    play()
  }
  useEffect(()=>{
    const el=hero.current
    function move(){
      if(scrollY>el.offsetHeight+100)return
      el.style.setProperty('--progress',reduce.matches?0:Math.min(1,scrollY/el.offsetHeight))
    }
    move()
    window.addEventListener('scroll',move,{passive:true})
    return ()=>window.removeEventListener('scroll',move)
  },[])
  return <header ref={hero} style={{'--glow':color}} id="top">
    <div className="wrap intro">
      <div className="copy">
        <div className="tag"><span className="sound">{[12,22,16,27,19,10].map(h=><i key={h} style={{height:h}}/>)}</span>CLAibum for Mac</div>
        <h1>让音乐，<br/><span>转起来。</span></h1>
        <p>在 Mac 上翻阅专辑，转动黑胶。<br/>从本地无损到在线歌单，随心听。</p>
        <div className="actions"><Download/><GlassButton asChild size="lg" tint={0.38}><a href="#show">探索功能 <Icon name="down"/></a></GlassButton></div>
        <small>适用于 Apple 芯片 · macOS 14 或更高版本</small>
      </div>
      <div className="art" data-play={playing}>
        <div className="halo"/>
        <div className="record" aria-hidden="true">
          <div className="disc"><div className="grooves"/><div className="label"><img src={'./music/'+id+'.jpg'} alt=""/><b>CLAibum</b></div></div>
          <div className="sleeve" key={id}><img src={'./music/'+id+'.jpg'} alt=""/><div className="print"><span>CLAIBUM　✳　0{index+1}</span><em>{title}</em><span>STEREO　　33 ⅓ RPM</span></div></div>
        </div>
        <GlassCard className="player rounded-[26px]" blur={16} tint={0.56}>
          <audio ref={audio} src="./music/purple.m4a" preload="metadata" onPlay={()=>setPlaying(true)} onPause={()=>setPlaying(false)} onTimeUpdate={e=>setElapsed(e.currentTarget.currentTime)} onEnded={()=>setElapsed(0)}/>
          <div className="row">
            <img src={'./music/'+id+'.jpg'} alt=""/>
            <div className="song" aria-live="polite"><b>{title}</b><span>{error?'加载失败，请重试':'CLAibum · 原创试听'}</span></div>
            <button aria-label="上一首" onClick={()=>skip(-1)}><Icon name="next"/></button>
            <button aria-label={playing?'暂停':'播放试听'} onClick={()=>playing?audio.current.pause():play()}><Icon name={playing?'pause':'play'} size={27}/></button>
            <button aria-label="下一首" onClick={()=>skip(1)}><Icon name="next"/></button>
          </div>
          <div className="scrub">0:{String(Math.floor(elapsed)).padStart(2,'0')}<input aria-label="试听进度" type="range" min="0" max="24" step="0.1" value={elapsed} style={{'--fill':elapsed/24*100+'%'}} onChange={e=>{const n=+e.target.value;audio.current.currentTime=n;setElapsed(n)}}/>0:24</div>
        </GlassCard>
      </div>
    </div>
    <a className="hint" href="#show">向下滚动，探索 CLAibum<Icon name="down" size={17}/></a>
  </header>
}
function Tour(){
  const outer=useRef(null),pin=useRef(null),modal=useRef(null)
  const [current,setCurrent]=useState(0)
  const [id,label,title,body,light]=scenes[current]
  const span=()=>outer.current.offsetHeight-pin.current.offsetHeight
  useEffect(()=>{
    let frame=0
    function update(){
      frame=0
      const value=Math.max(0,Math.min(1,-outer.current.getBoundingClientRect().top/span()))
      const position=value*(scenes.length-1)
      const index=Math.round(position)
      setCurrent(index)
      pin.current.style.setProperty('--zoom',reduce.matches?1:1-Math.abs(position-index)*.08)
      pin.current.style.setProperty('--read',value)
    }
    function queue(){if(!frame)frame=requestAnimationFrame(update)}
    update()
    window.addEventListener('scroll',queue,{passive:true})
    window.addEventListener('resize',queue)
    return ()=>{window.removeEventListener('scroll',queue);window.removeEventListener('resize',queue);cancelAnimationFrame(frame)}
  },[])
  function jump(key){
    const n=scenes.findIndex(scene=>scene[0]===key)
    window.scrollTo({top:outer.current.offsetTop+n*span()/(scenes.length-1),behavior:'instant'})
    setCurrent(n)
  }
  return <section id="show" ref={outer} aria-label="功能预览">
    <div className="pin" ref={pin} style={{'--light':light}}>
      <div className="scene" key={id} aria-live="polite"><b>0{current+1}　/　05　　 {label}</b><h2>{title}</h2><p>{body}</p></div>
      <button className="screen" onClick={()=>modal.current.showModal()} aria-label={'放大'+label+'截图'}>
        {scenes.map(([key,label])=><img key={key} src={'./'+key+'.jpg'} alt={'CLAibum '+label} aria-hidden={id!==key} className={key===id?'visible':''}/>)}
        <span><Icon name="expand"/></span>
      </button>
      <GlassTabs aria-label="选择预览" value={id} onValueChange={jump} options={options} className="tour-tabs" highlightClassName="bg-indigo-500"/>
      <div className="progress"/>
    </div>
    <dialog ref={modal} aria-label={label+'大图'} onClick={()=>modal.current.close()}>
      <img src={'./'+id+'.jpg'} alt={label+'界面'}/><button aria-label="关闭"><Icon name="close"/></button>
    </dialog>
  </section>
}
const services=[
  ['local','本地音乐','导入 FLAC、ALAC、WAV 等音频，直接播放 Mac 上的无损收藏。'],
  ['apple','Apple Music','通过 MusicKit 连接 Apple Music，浏览资料库中的专辑和播放列表。'],
  ['qq','QQ 音乐','连接 Mac 上的 QQ 音乐，读取已有曲库，或登录账号同步歌单。'],
  ['netease','网易云音乐','登录网易云音乐，把云端歌单同步到 CLAibum，在熟悉的唱盘上播放。']
]
const faq=[
  ['我的 Mac 可以安装吗？','当前提供的 DMG 适用于搭载 Apple 芯片的 Mac，系统需为 macOS 14 或更高版本。在苹果菜单中打开“关于本机”即可查看芯片和系统版本。'],
  ['如何安装 CLAibum？',<>点击下载按钮，打开 DMG 文件，将 CLAibum 拖入“应用程序”文件夹。你可以在 <a href={repo+'/releases/latest'}>GitHub 发布页 ↗</a> 查看版本说明和校验文件。</>],
  ['一定要登录音乐账号吗？','播放本地音乐无需登录。在线服务需要各自的账号，曲目可用性和订阅权益由对应平台决定。网页上的四段试听均为 CLAibum 原创音乐。'],
  ['导入的音乐会上传吗？',<>本地曲目保留在原来的位置，CLAibum 不会将它们上传到开发者的服务器。只有在你选择连接相应服务后，应用才会访问外部音乐资料库。<a href={repo+'/blob/main/PRIVACY.md'}>查看隐私说明 ↗</a></>]
]
function More(){
  const [service,select]=useState(0)
  useEffect(()=>{
    const observer=new IntersectionObserver(entries=>entries.forEach(({target,isIntersecting})=>{if(isIntersecting){target.classList.add('in');observer.unobserve(target)}}),{threshold:.08})
    document.querySelectorAll('.reveal').forEach(el=>observer.observe(el))
    return ()=>observer.disconnect()
  },[])
  return <>
    <section id="services" className="wrap reveal">
      <div><h2>你的音乐，<br/>在这里相遇。</h2>
      <div className="sources">{services.map(([file,name],i)=><button key={file} aria-pressed={i===service} onClick={()=>select(i)}>{i?<img alt="" src={'./'+file+'.png'}/>:<span><Icon name="music" size={28}/></span>}{name}</button>)}</div>
      <p key={service} aria-live="polite">{services[service][2]}</p></div>
      <img src="./services.jpg" loading="lazy" alt="CLAibum 音乐服务连接界面"/>
    </section>
    <section className="mac reveal"><h2>手不离键盘，<br/>音乐不中断。</h2>
      <p>用 Mac 的媒体键控制播放，或从控制中心切换歌曲。</p>
      <div className="keys">{[['⌘','K','快速搜索'],['⌘','⇧','F','全屏剧场'],['Esc','退出剧场']].map(keys=><div key={keys.at(-1)}>{keys.slice(0,-1).map(key=><kbd key={key}>{key}</kbd>)}<span>{keys.at(-1)}</span></div>)}</div>
    </section>
    <section id="faq" className="wrap reveal"><h2>常见问题</h2>{faq.map(([q,a])=><details key={q}><summary>{q}</summary><p>{a}</p></details>)}</section>
    <section className="end reveal"><img src="./icon.png" alt=""/><h2>让第一张唱片转起来。</h2><Download/><small>Apple 芯片 · macOS 14 或更高版本</small></section>
    <footer className="wrap"><span>© CLAibum</span><a href={repo}>GitHub ↗</a><a href={repo+'/blob/main/PRIVACY.md'}>隐私说明</a><a href="#top">返回顶部 ↑</a></footer>
  </>
}
createRoot(document.getElementById('root')).render(<><Nav/><main><Hero/><Tour/><More/></main></>)
