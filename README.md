# NekoCursor

开源免费的桌面猫猫鼠标，基于纯程序化 2.5D 骨骼与逆向运动学（IK）实时渲染。

![NekoCursor Showcase](docs/showcase.png)

- **在线试玩 & 序列帧工坊**：https://cklxx.github.io/neko-cursor/
- **macOS 原生版下载**：[GitHub Releases](https://github.com/cklxx/neko-cursor/releases/latest)（Apple Silicon + Intel 通用二进制，约 650 KB）

## 核心特性

- **17 套实时骨骼动画**：待机、走路、狂奔、坐下、加载、趴下、打盹、惊醒、左/右/双爪拍、扯毛线、翻滚、呼噜、转晕、伸懒腰、喵叫。
- **9 种宠物全部免费解锁**：黑猫、橘猫、奶牛猫、三花猫、白猫、暹罗猫、柴犬、仓鼠、小兔。
- **自定义头像贴纸**：支持上传任意图片作为面部贴纸，随 3D 头部姿态联动。
- **零外部素材合成音效**：内置 Web Audio 与 macOS 原生 PCM 合成器，支持随时静音。
- **序列帧与骨骼检查器**：网页端支持 8 方向视角切换、慢放、骨骼叠加显示及透明 PNG 序列帧导出。

## 安装运行

### macOS 原生菜单栏版（推荐）

方式一：从 [Releases](https://github.com/cklxx/neko-cursor/releases/latest) 下载 `NekoCursor-macOS-Universal.dmg` 或 `.zip`；若首次打开提示未公证，右键点击“打开”或在终端执行：

```bash
xattr -dr com.apple.quarantine /Applications/NekoCursor.app
```

方式二：零依赖本地一键编译并运行（绕过 Gatekeeper，需安装 Xcode Command Line Tools）：

```bash
git clone https://github.com/cklxx/neko-cursor.git
cd neko-cursor/macos && ./build.sh --run
```

### Windows / Linux (X11) 桌面版

```bash
cd desktop && npm install && npm start
```

### 网页端本地运行

直接双击打开 `web/index.html`，无需构建或启动服务器。

## 项目结构

- `web/`：零依赖网页端 Playground、毛线球物理交互与序列帧/骨骼检查器。
- `macos/`：纯原生 Swift + AppKit + CoreGraphics 桌面菜单栏应用及 Universal 打包脚本。
- `desktop/`：复用 `web/` 渲染内核的 Electron 跨平台透明浮层壳。

## 协议

MIT License — 完全独立从零编写的程序化骨骼引擎、动画状态机、渲染器与音频合成器。
