import React, {useEffect, useRef, useState} from 'react'

export default function SiteInfo({lang,t,repo}) {
  const zh = lang === 'zh'
  const tr = (cn,en) => zh ? cn : en
  const pages = {
    announcements: [tr('官方公告','Announcements'), [
      ['2026.12.18　/　'+tr('官网试听','Web previews'),
       tr('戴上耳机，播放同一段音乐，再切换哈曼卡顿 9D 和 Pulse Infinity。两种混音共用播放进度，方便比较人声的位置和空间变化。网页播放的是预先制作的片段。','Put on headphones and switch between Harman Kardon 9D and Pulse Infinity. Both mixes share a playhead so you can compare the same phrase. Web previews use pre-rendered audio.'),
       '#soundroom',tr('对比试听','Compare mixes')],
      ['2026.12.17　/　CLAibum v0.1.19',
       tr('Apple 芯片 Mac 版已发布。发布页提供 DMG、ZIP 和 SHA256SUMS.txt 校验文件。','The Apple silicon build is available as a DMG or ZIP. The release includes SHA256SUMS.txt for verifying the download.'),
       repo+'/releases/tag/v0.1.19',tr('查看发布文件','Release files')]
    ]],
    changelog:[tr('开发日志','Development log'),[
      ['2026.12.18　/　'+tr('音乐与交互','Listening controls'),
       tr('试听曲目改为单列，播放状态和时长放在同一行。鼠标移到封面与控件上时会有局部反光。新增双语公告和项目资料。','The track list now shows playback state and duration in one row. Covers and controls catch the light as the pointer moves. Project notes are available in both languages.'),
       repo+'/commits/gh-pages/',tr('官网提交记录','Site history')],
      ['2026.12.18　/　'+tr('空间音频','Spatial audio'),
       tr('加入两种空间混音的对比试听，更新中英文应用截图。黑胶和封面浏览共用同一组试听曲目。','Added a spatial mix comparison and refreshed the English and Chinese app screenshots. Vinyl and cover browsing share one preview queue.'),
       repo+'/commit/6e8b3352e3cbc77587e95774e94bffe0ef009b8b',tr('查看改动','View changes')],
      ['2026.12.13　/　'+tr('产品设计','Product design'),
       tr('发布双语作品集，记录从专辑浏览到桌面播放的设计。','Published a bilingual portfolio following the listening experience from album browsing to desktop playback.'),
       './portfolio/?lang='+lang,tr('浏览作品集','View portfolio')]
    ]],
    privacy:[tr('隐私政策','Privacy policy'),[
      [tr('访问官网','On this site'),
       tr('切换语言时，网页会把选择保存在浏览器的本地存储中。清除本站数据即可移除。试听从本站加载音频，无需登录或读取你的音乐资料库。网站由 GitHub Pages 托管，访问请求由 GitHub 处理。','The site saves your language choice in browser storage. Clear site data to remove it. Previews load audio from this site without signing in or reading your music library. GitHub Pages hosts the site and handles web requests.'),
       'https://docs.github.com/site-policy/privacy-policies/github-general-privacy-statement',tr('GitHub 隐私声明','GitHub privacy statement')],
      [tr('Mac 上的资料库','Your Mac library'),
       tr('播放历史、歌单索引、音效预设和封面缓存保存在 Mac 上。导入本地歌曲时，应用保存文件引用。连接音乐服务后，登录和播放请求由对应平台处理。','Listening history, playlist indexes, audio presets and artwork caches stay on your Mac. Local imports use file references. Connected music services handle their own sign-in and playback requests.')],
      [tr('权限与更新','Permissions and updates'),
       tr('语音搜索会请求麦克风和语音识别权限。连接 Apple Music 时可能需要媒体资料库或自动化权限。检查更新会访问 GitHub Releases，可在设置中关闭自动检查。','Voice search requests microphone and speech recognition access. Apple Music may require media library or automation access. Update checks contact GitHub Releases. You can disable automatic checks in Settings.'),
       repo+'/blob/main/PRIVACY.md',tr('应用完整隐私政策','Full app policy')]
    ]],
    collaboration:[tr('团队与合作','Team & collaboration'),[
      [tr('CLAibum 开源项目','The CLAibum project'),
       tr('CLAibum 是为 Mac 设计的开源音乐播放器。项目由 clarenc122 维护，参与者与代码贡献记录可在 GitHub 查看。','CLAibum is an open-source music player for Mac maintained by clarenc122. Contributor history is available on GitHub.'),
       repo+'/graphs/contributors',tr('项目贡献者','Contributors')],
      [tr('音乐与设计合作','Music and design'),
       tr('欢迎提出原创试听曲、封面设计和空间音频合作。请简述作品、希望的使用方式和授权范围。GitHub 议题公开可见，请只分享公开链接，勿上传未发行母带、合同或私人联系方式。','For original tracks, artwork or spatial audio collaborations, describe the work, proposed use and licensing scope. GitHub issues are public. Share public links only and keep unreleased masters, contracts and personal details private.'),
       repo+'/issues/new?title='+encodeURIComponent(tr('合作提案 · ','Collaboration · ')),tr('提交合作提案','Propose a collaboration')],
      [tr('开发与翻译','Code and translation'),
       tr('修复问题时请附上复现步骤和 macOS 版本。提交翻译时请标明所在界面与对应语言。','For fixes, include steps to reproduce and your macOS version. For translations, identify the screen and language.'),
       repo+'/pulls',tr('查看合并请求','Pull requests')]
    ]],
    credits:[tr('开源许可与致谢','Licenses & credits'),[
      ['CLAibum　/　MIT',tr('感谢 MELT 项目贡献者。使用或分发代码时，请按 MIT 许可保留版权与许可声明。','Thanks to the MELT contributors. Retain the copyright and permission notices when using or distributing the code under the MIT license.'),repo+'/blob/main/LICENSE',tr('应用许可','App license')],
      [tr('网站组件','Website components'),tr('官网使用 React 等开源组件。组件版权、作者信息与许可条款收录在授权文件中。','This site uses React and other open-source components. See the notices for authors, copyrights and license terms.'),'./licenses.txt',tr('第三方声明','Third-party notices')]
    ]]
  }
  const read = () => location.hash.slice(1)
  const [key,setKey] = useState(read)
  const page = Object.hasOwn(pages,key) ? pages[key] : null
  const dialog = useRef(null)
  useEffect(()=>{
    const sync = () => setKey(read())
    window.addEventListener('hashchange',sync)
    return ()=>window.removeEventListener('hashchange',sync)
  },[])
  useEffect(()=>{
    const box=dialog.current
    if(!page) {
      if(box.open){
        box.close()
        document.getElementById(key)?.scrollIntoView({behavior:'instant'})
      }
      return
    }
    box.showModal()
    box.scrollTop=0
    const before=document.title
    document.title=page[0]+' · CLAibum'
    return ()=>{ document.title=before }
  },[key,lang])
  function close(){
    history.replaceState(history.state,'',location.pathname+location.search)
    setKey('')
  }
  const link = id => ['#'+id,pages[id][0]]
  const groups=[
    [tr('产品','Product'),[['#show',t.tour],['#soundroom',tr('空间试听','Sound Lab')],['#listen',tr('黑胶试听','Vinyl player')],['#space',tr('封面选曲','Cover flow')],['#desktop',t.desktop]]],
    [tr('动态','Updates'),[link('announcements'),link('changelog'),[repo+'/releases',tr('历史版本','Releases')],['./portfolio/?lang='+lang,t.portfolio]]],
    [tr('社区','Community'),[link('collaboration'),[repo,'GitHub ↗'],[repo+'/issues',tr('反馈问题','Report an issue')],['#faq',t.faq]]],
    [tr('政策与许可','Policies'),[link('privacy'),link('credits')]]
  ]
  return <>
    <footer className="wrap site-map">
      <a className="identity" href="#top"><img src="./icon.png" alt=""/>CLAibum</a>
      {groups.map(([heading,links])=><div key={heading}><h3>{heading}</h3>
        {links.map(([href,text])=><a key={href} href={href}>{text}</a>)}
      </div>)}
      <div className="baseline"><small>© 2026 CLAibum</small><a href="#top">{t.top} ↑</a></div>
    </footer>
    <dialog className="site-info" ref={dialog} aria-labelledby="info-heading"
      onCancel={e=>{e.preventDefault();close()}} onClick={e=>{if(e.target===dialog.current)close()}}>
      {page && <article>
        <div className="info-bar"><b>CLAibum</b><button aria-label={tr('关闭','Close')} onClick={close}><svg width="18" height="18" viewBox="0 0 20 20"><path d="M4 4L16 16M16 4L4 16" stroke="currentColor" strokeWidth="1.6"/></svg></button></div>
        <h2 id="info-heading">{page[0]}</h2>
        {page[1].map(([heading,body,href,text])=><section key={heading}>
          <h3>{heading}</h3><p>{body}</p>{href && <a href={href}>{text} ↗</a>}
        </section>)}
      </article>}
    </dialog>
  </>
}
