# CRYSTAL Liquid Glass 完整设计规范与豆包工作交接包

> 本目录是专为 **豆包工作（Doubao Work）** 准备的完整交接包，目标是将本次已通过实机编译与 WebGL2 渲染验证的 **新 Logo + 全套 Apple/Liquid Glass 界面视觉**，1:1 应用到用户真正的原生 macOS SwiftUI 软件中。

---

## 一、核心路径索引

1. **真正需要修改和构建的目标软件工程**：
   - 源码工程：`/Users/clarence.shi/Downloads/MELT-Antigravity`
   - 系统安装目标：`/Applications/CRYSTAL.app`（Bundle ID：`com.melt.music`，版本：`0.1.0`）
2. **本次准备好的设计成品与光学参考工程**：
   - 全量 React 19 + Tailwind CSS v4 + `bilalgursen/liquid-glass`（WebGL2）可运行参考工程：
     `/Users/clarence.shi/.gemini/antigravity/scratch/crystal-liquid-glass`
   - 已构建好的前端产物（可直接打开 `index.html` 或用 `vite preview` 预览）：
     `/Users/clarence.shi/.gemini/antigravity/scratch/crystal-liquid-glass/dist`
   - 6 张 `1440×900` 实机效果截图（必须打开参考）：
     `/Users/clarence.shi/.gemini/antigravity/scratch/crystal-liquid-glass/DOUBAO-HANDOFF/screenshots/`
     - `01-home.png`：主页（Cover Flow + `播放此曲` 融合水滴按钮 + `详情` 浮层 + 底部悬浮播放条）
     - `02-library.png`：资料库（`GlassTabs` 分类 + `GlassCard` 曲库概览 + 专辑网格）
     - `03-vinyl.png`：晶盘展台（磨砂封套 + 半透光水晶光学圆盘 + 转速 Tabs + 三路 WebGL2 滑块）
     - `04-services.png`：音乐服务（四张分色光晕 `GlassCard` + `GlassBadge` + `Switch` + `GlassAccordion`）
     - `05-settings.png`：设置（外观与光场色系切换 + `GlassSelect` + `RangeSlider` + `Checkbox` + `GlassDialog`）
     - `06-theater.png`：沉浸展厅（大尺寸封面光场 + 同步视图 + 悬浮播控）
   - 已打包好的图标资产：
     - macOS 多分辨率图标集：`/Users/clarence.shi/.gemini/antigravity/scratch/crystal-liquid-glass/DOUBAO-HANDOFF/assets/AppIcon.icns`（`1.5 MB`）
     - 1024×1024 透明品牌图标（紫晶靛蓝主版）：`/Users/clarence.shi/.gemini/antigravity/scratch/crystal-liquid-glass/DOUBAO-HANDOFF/assets/BrandIcon.png`
     - 备选配色（曜石钴蓝版）：`/Users/clarence.shi/.gemini/antigravity/scratch/crystal-liquid-glass/DOUBAO-HANDOFF/assets/BrandIcon-sapphire.png`

---

## 二、视觉与光学设计规范（必须严格还原，做到“一模一样”）

### 1. 色彩与光场体系（与新 Logo 紫晶靛蓝同源）
- **深色基底**：
  - 主画布底色：`#080912`
  - 左侧边栏纯暗色面板：`#0b0d17`（`88%` 不透明 + `8%` 白色细分割线，**侧边栏不要做整块高反光玻璃，保持克制纯面板**）
  - 底部悬浮播放舱：`#0e101c`（`75%` 不透明 + `12%` 白色描边）
- **三组核心光学光晕（真实多层径向渐变，供前景透明控件折射）**：
  - 主光晕（紫晶靛蓝）：`#5d45db` → `#341d84` → `#120636`（主高亮 `#8b5cf6`）
  - 副光晕（冰青高光）：`#38bdf8`（低饱和度散射）
  - 可切换色系：紫晶靛蓝 `#8b5cf6` / 曜石钴蓝 `#0ea5e9` / 极光青紫 `#a855f7`
- **背景折射微网格（Refraction Grid）**：
  - 在顶部工具栏、主操作按钮下方与底部播放舱后方铺设极微弱的建筑网格线（`44×36pt` 间距，`1px` 白色 `10%–12%` 透明度并向边缘渐隐），让前景的液态玻璃圆角边缘（Rim）有明确的线条与色彩可以发生弯曲折射。

### 2. 液态玻璃质感法则（参考 `bilalgursen/liquid-glass` WebGL2 光学参数）
请参考以下 WebGL2 原生实现文件中的光学常数与动画弹簧参数：
- 光学核心与引擎：
  - `/Users/clarence.shi/.gemini/antigravity/scratch/crystal-liquid-glass/src/components/liquid-glass/engine.ts`
  - `/Users/clarence.shi/.gemini/antigravity/scratch/crystal-liquid-glass/src/components/liquid-glass/glass-layer.tsx`
  - `/Users/clarence.shi/.gemini/antigravity/scratch/crystal-liquid-glass/src/components/liquid-glass/controls/glass/physics.ts`
- **关键视觉原则**：
  1. **玻璃用在控件上，面板保持克制**：按钮、胶囊工具组、分段 Tabs、滑块、开关、弹出层使用真实液态玻璃折射与高光边缘；侧边栏与背景容器保持沉稳暗色底板。
  2. **边缘折射与顶部高光**：控件四周采用连续超椭圆（`.continuous`）圆角；`0.3pt–1pt` 极细顶部镜面高光 + 弯曲边缘折射（边缘折射比中心更强，产生镜头感，绝不能做成生硬的粗镀铬白框或彩虹 RGB 边框）。
  3. **弹性与水滴交互**：
     - 主动作按钮（如 `播放此曲`）采用紫晶色 tinted 液态玻璃主体 + 右侧独立悬浮水滴箭头，按下时融合为一个整体并在完成后弹出轻量玻璃通知。
     - 相关图标按钮（如 `语音 / 视图 / 快捷键`、`随机 / 上一首 / 播放 / 下一首 / 循环`）合并进**同一块胶囊玻璃体**，悬停和按下时整体微微膨胀。
     - 进度条与音量条滑块（`RangeSlider`）静止时为白色小胶囊，按住拖动时膨胀为透明高折射透镜并随速度产生微弱拉伸。
  4. **同行同高规范**：顶部栏主控件统一 `48pt` 高度（下拉框、搜索框、图标组）；底部播控与二级工具行统一 `40pt` 高度；相邻独立玻璃按钮间距 `≥ 8pt`（防止误融合成一体）。

---

## 三、一对一映射到 `/Users/clarence.shi/Downloads/MELT-Antigravity` 的文件指南

在修改 Swift 代码前，**务必先阅读目标仓库的 `AGENTS.md`、`START-HERE.md`、`PROMPT-ANTIGRAVITY.md` 与 `README.md`**。

| 视觉模块 | React 19 参考源码 | 目标 Swift 文件（`/Users/clarence.shi/Downloads/MELT-Antigravity/...`） |
| :--- | :--- | :--- |
| **App 图标与品牌徽标** | `DOUBAO-HANDOFF/assets/AppIcon.icns`, `BrandIcon.png` | 直接替换 `Resources/AppIcon.icns` 与 `Resources/BrandIcon.png` |
| **折射数学 / 边缘高光** | `src/components/liquid-glass/glass-layer.tsx`, `engine.ts` | `Sources/MELT/CrystalOptics.swift`, `Sources/MELT/Effects/LiquidDesign.swift` |
| **配色 Token 与圆角间距** | `src/data/albums.ts` (`THEME_ACCENTS`), `src/App.tsx` | `Sources/MELT/DesignSystem.swift`, `Sources/MELT/Design.swift` |
| **动态封面光场** | `src/App.tsx` (Real DOM Radial Auras) + `RefractionGrid.tsx` | `Sources/MELT/AuraField.swift`（加入极克制微网格与紫晶/钴蓝光场联动） |
| **主页 Cover Flow 与主操作区** | `src/components/CoverFlow.tsx`, `src/App.tsx` | `Sources/MELT/ListeningHome.swift`, `Sources/MELT/GlassNavigation.swift` |
| **晶盘展台（取代老套黑胶）** | `src/views/VinylView.tsx` | `Sources/MELT/VinylPage.swift`, `Sources/MELT/VinylScene.swift` |
| **音乐服务卡片与手风琴** | `src/views/ServicesView.tsx` | `Sources/MELT/Services.swift`, `Sources/MELT/ServiceBrowser.swift` |
| **设置面板与清缓存弹窗** | `src/views/SettingsView.tsx` | `Sources/MELT/IgnitionSettings.swift` |
| **沉浸展厅** | `src/views/TheaterView.tsx` | `Sources/MELT/ImmersiveSpace.swift` |

### 绝对不可破坏的工程约束（来自 `AGENTS.md`）
1. **不要改动 Bundle ID 与数据目录**：保持 `com.melt.music` 与 `0.1.0`。
2. **保留原有全部真实功能**：本地音频播放、QQ 音乐本地导入与网页播放、在线曲库、双语（中/英）切换（英文模式下所有界面文案必须为英文）、官方服务图标、语音输入（3 秒静音停止）、可拖拽进度条、自动切歌。
3. **ImmersiveSpace 严格限制**：`Sources/MELT/ImmersiveSpace.swift` 中**不要伪造歌词接口或音频频谱（MELT 无歌词源也无电平 tap）**，只升级其玻璃质感、光场与布局比例（保留 `artwork / atmosphere / minimal` 三种布局与 `MELT_IMMERSIVE=1` 截图钩子）。
4. **构建与门禁要求**：
   - 此 Mac 仅安装 Command Line Tools（无完整 Xcode），`build.sh` 必须保留 `-DMELT_PORTABLE` 和 `MacOSX26.5` SDK。
   - 改动完成后 `./verify.sh` 必须保持 **24/24 全部通过**。

---

## 四、替换图标、构建、验证与安装到 Spotlight 的标准命令

```zsh
# 1. 替换新版 CRYSTAL 紫晶液态玻璃图标
cp /Users/clarence.shi/.gemini/antigravity/scratch/crystal-liquid-glass/DOUBAO-HANDOFF/assets/AppIcon.icns /Users/clarence.shi/Downloads/MELT-Antigravity/Resources/AppIcon.icns
cp /Users/clarence.shi/.gemini/antigravity/scratch/crystal-liquid-glass/DOUBAO-HANDOFF/assets/BrandIcon.png /Users/clarence.shi/Downloads/MELT-Antigravity/Resources/BrandIcon.png

# 2. 进入实际工程目录，执行 Release 构建与 24/24 回归测试
cd /Users/clarence.shi/Downloads/MELT-Antigravity
./build.sh
./verify.sh

# 3. 退出旧进程、覆盖安装到 /Applications/CRYSTAL.app 并启动（Spotlight 即刻生效）
osascript -e 'tell application "CRYSTAL" to quit' || osascript -e 'tell application "MELT" to quit' || true
ditto CRYSTAL.app /Applications/CRYSTAL.app
open -a CRYSTAL
```
