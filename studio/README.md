# CLAibum 网站

在 studio 文件夹中执行 npm ci 和 npm run build。构建会更新上一级的 index.html 和 assets。用静态 HTTP 服务器从仓库根目录预览，再将构建结果与源文件一起提交到 gh-pages。

截图、图标、封面和试听音乐来自 CLAibum 主分支的 media 和 Resources。四段原创试听由 WAV 转为 AAC。音乐服务图标仅用于识别对应服务，商标归各自所有者。

Liquid Glass 组件沿用项目 WebUI 中的 bilalgursen/liquid-glass，授权见 src/components/liquid-glass/LICENSE。其他依赖授权见 ../licenses.txt。

网站首次访问按浏览器首选语言顺序选择中文或英文，其他语言默认英文。网址参数 ?lang=zh、?lang=en 和 ?lang=auto 只对本次打开的链接生效。用户在导航栏手动选择后，网站会移除该参数，并在浏览器允许时保存偏好。

previews 目录是 v0.1.19 的 WebUI 在中英文模式下的截图。展示时使用项目的 Demo 音乐和示例服务状态，无需连接真实账号。封面和播放控件可在 #listen 试听，#show 可直接打开滚动介绍。


## 官网交互

- #listen 提供四段原创试听，拖动封套换歌，转动黑胶调整进度。方向键也能控制封套和唱片。
- #space 展示可切换的星环、星云和波浪。src/peaks.json 存放每首试听的 192 个归一化音量采样点，波形和粒子共用这份数据。
- #desktop 模拟展开刘海播放器，歌词是演示文案。各区共用一个音频元素，只有用户操作才开始试听。
- 使用支持 HTTP Range 的静态服务器测试音频跳转。系统开启减少动态效果时，光标轨迹和持续动画会停用。

- #soundroom 提供 Glass Tides 的哈曼 9D 与 Pulse Infinity 同步试听。两份 24 秒 WAV 由项目原生音频处理器渲染，点击播放后才加载。
