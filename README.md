# MetroReloader

一个轻量级的 macOS 原生置顶悬浮控制窗（Apple Liquid Glass / 磨砂玻璃风格），用于一键向 React Native 的 Metro Bundler 发送 **Reload** 或打开 **Dev Menu**。

## 特性

- **置顶不抢焦点**：基于 `NSPanel`（`.nonactivatingPanel`），悬浮在模拟器或编辑器旁，点击按钮不会夺走当前窗口焦点。
- **红屏 / 卡死也能刷新**：直接向 Metro 服务发送 `POST /reload`（必要时回退至 WebSocket `/message`），不依赖 App 内 JS 线程是否存活；真机、iOS 模拟器、Android 模拟器通用。
- **多实例自动识别**：自动扫描本地活跃的 Metro 监听端口（`8081`、`8082` 等）及对应的项目目录名，支持下拉切换与手动添加自定义端口。
- **原生苹果玻璃外观**：macOS 26+ 使用原生 Liquid Glass（支持标准 / 清透模式切换），macOS 14 / 15 自动降级为磨砂玻璃（`NSVisualEffectView`）。
- **菜单栏常驻**：不在 Dock 栏占位；点击右上角 `-` 可收起到顶部菜单栏，再次双击 `.app` 或从菜单栏即可重新唤出。

## 快速安装（推荐）

本机编译安装到 `/Applications/MetroReloader.app`（无下载隔离弹窗，自动适配 Apple Silicon / Intel 芯片与当前 Xcode SDK）：

```bash
git clone https://github.com/yuqianliang345/metro-reloader.git
cd metro-reloader
./install.sh
```

> 如未安装 Swift 编译工具链，先执行 `xcode-select --install`。
> 如 `/Applications` 无写权限，脚本会自动安装到 `~/Applications/MetroReloader.app`。

## 手动打包通用二进制（Universal Binary）

在当前目录生成同时包含 `arm64` 与 `x86_64` 的 `MetroReloader.app` 与 `MetroReloader-macOS-Universal.zip`：

```bash
./build-universal.sh
```

如果通过压缩包分发给他人，对方解压拖入 `/Applications` 后，若遇到首次安全拦截可执行：

```bash
xattr -dr com.apple.quarantine /Applications/MetroReloader.app
```

## 文件说明

- `MetroReloader.swift`：应用主源码（AppKit + SwiftUI）
- `generate_icon.swift`：原生 CoreGraphics 图标生成器（输出 `AppIcon.icns`）
- `install.sh`：一键编译并安装到 `/Applications`
- `build-universal.sh`：构建 `arm64 + x86_64` 通用版 `.app` 与 `.zip`
