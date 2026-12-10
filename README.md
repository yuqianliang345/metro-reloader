<p align="center">
  <img src="docs/icon.png" alt="MetroReloader 图标" width="128">
</p>

<h1 align="center">MetroReloader</h1>

一个轻量级的 macOS 原生置顶悬浮控制窗（Liquid Glass / 磨砂玻璃风格），一键向 React Native 的 Metro Bundler 发送 **Reload** 或打开 **Dev Menu**。

<p align="center">
  <img src="docs/screenshot.png" alt="MetroReloader 截图" width="360">
</p>

## 特性

- **置顶不抢焦点**：基于 `NSPanel`（`.nonactivatingPanel`），悬浮在模拟器或编辑器旁，点击按钮不会夺走当前窗口焦点。
- **红屏 / 卡死也能刷新**：直接向 Metro 发送 `POST /reload`（失败时回退至 WebSocket `/message`），不依赖 App 内 JS 线程是否存活。
- **多实例自动识别**：自动扫描本地监听的 Metro 端口（`8081`、`8082`、`19000` 等）及对应项目目录名，支持下拉切换与手动添加自定义端口。
- **原生玻璃外观**：macOS 26+ 使用 Liquid Glass（支持标准 / 清透切换），macOS 14 / 15 自动降级为磨砂玻璃（`NSVisualEffectView`）。
- **菜单栏常驻**：不占 Dock；可收起到菜单栏，随时唤出。

## 系统要求

- macOS 14 及以上（Apple Silicon / Intel 均支持）
- 本机已运行 Metro（`react-native start` / `expo start` 等）
- 从源码安装需要 Xcode 命令行工具：`xcode-select --install`

## 安装

### 方式一：下载预编译包

前往 [Releases](https://github.com/yuqianliang345/metro-reloader/releases) 下载 `MetroReloader-macOS-Universal.zip`，解压后拖入 `/Applications`。

首次打开若被系统拦截，执行：

```bash
xattr -dr com.apple.quarantine /Applications/MetroReloader.app
```

### 方式二：从源码编译安装

```bash
git clone https://github.com/yuqianliang345/metro-reloader.git
cd metro-reloader
./install.sh
```

自动适配当前芯片与 Xcode SDK，安装到 `/Applications/MetroReloader.app`；无写权限时安装到 `~/Applications/MetroReloader.app`。

## 使用

1. 启动 Metro 后打开 MetroReloader，悬浮窗会自动识别运行中的实例。
2. 左上角下拉框显示 `项目名 :端口`，多个 Metro 同时运行时可在此切换；选择「添加自定义端口...」可添加非常规端口。
3. 点击 **Reload** 重载当前 App，点击 **Menu** 打开 Dev Menu。
4. 点击右上角 `−` 收起到菜单栏；再次双击 `.app` 或通过菜单栏图标即可唤出。菜单栏也提供 Reload、Dev Menu、添加端口与退出。

## 常见问题

- **提示「未运行 :端口」**：该端口上没有 Metro，或 `http://127.0.0.1:<端口>/status` 未返回 `packager-status:running`。
- **真机能用吗？**：可以。命令发给 Mac 上的 Metro，再由 Metro 转发给已连接的设备 / 模拟器，真机需已连接到该 Metro。
- **没有识别到 Metro**：用「添加自定义端口...」手动添加。

## 自行构建通用二进制

生成同时包含 `arm64` 与 `x86_64` 的 `MetroReloader.app` 与 `MetroReloader-macOS-Universal.zip`：

```bash
./build-universal.sh
```

推送 `v*` 格式的 tag 会通过 GitHub Actions 自动构建并发布 Release。

## 卸载

```bash
rm -rf /Applications/MetroReloader.app ~/Applications/MetroReloader.app
defaults delete com.ym.MetroReloader 2>/dev/null
```

## 项目结构

| 文件 | 说明 |
|------|------|
| `MetroReloader.swift` | 应用主源码（AppKit + SwiftUI） |
| `generate_icon.swift` | CoreGraphics 图标生成器（输出 `AppIcon.icns`） |
| `install.sh` | 一键编译并安装 |
| `build-universal.sh` | 构建 `arm64 + x86_64` 通用版 `.app` 与 `.zip` |
| `.github/workflows/release.yml` | 打 tag 自动构建发布 |
| `docs/icon.png` | 应用图标 |
| `docs/screenshot.png` | README 截图 |
