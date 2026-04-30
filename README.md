# StreamGo — 本地全能流媒体播放器

**StreamGo** 是一款面向 iOS 14.0+ 的全能流媒体播放器，支持 RTMP、RTSP、HLS、MP4 等多种协议。所有高级功能（后台播放、画中画、多窗口、JS 脚本引擎等）均已永久免费解锁。专为 **TrollStore（巨魔商店）** 永久签名安装设计。

---

## 功能一览

| 功能模块 | 详细功能 |
|---------|---------|
| **基础播放** | 播放/暂停、0.5x–2.0x 倍速、清晰度切换、音轨切换、字幕挂载、播放列表（循环/随机/顺序）、深色模式 |
| **流媒体协议** | RTMP、RTSP、HLS (m3u8)、MP4 |
| **解码能力** | 软解 / 硬解主动切换 |
| **后台能力** | 锁屏/切后台持续播放 + 后台录像 |
| **边播边录** | 播放实时流时一键录制为本地视频 |
| **多任务播放** | 多窗口 / 分屏播放 |
| **画中画 (PiP)** | Home 键或切 App 后自动悬浮小窗 |
| **JS 脚本引擎** | 内置 JavaScriptCore，支持导入 JS 脚本扩展播放器 |
| **文件管理** | WiFi 无线传输、iTunes/Finder 文件共享、内置文件浏览器 |

> **全部功能永久免费解锁。代码中不包含任何内购、积分、会员或权限锁逻辑。**

---

## 构建与打包

### 环境要求

- macOS (Ventura 或更高版本)
- Xcode 14.0+
- Xcode Command Line Tools (`xcode-select --install`)

### 快速开始

```bash
# 1. 给脚本添加执行权限
chmod +x build.sh generate_xcodeproj.sh

# 2. 生成 Xcode 工程文件
./build.sh setup

# 3. 构建 IPA（Release 配置）
./build.sh release

# IPA 输出路径: build/StreamGo.ipa
```

### 脚本说明

| 命令 | 说明 |
|------|------|
| `./build.sh` | 构建 Release IPA（默认） |
| `./build.sh release` | 构建 Release 配置 |
| `./build.sh debug` | 构建 Debug 配置 |
| `./build.sh setup` | 生成 Xcode 工程文件 |
| `./build.sh clean` | 清理构建产物 |
| `./build.sh -h` | 显示帮助 |

### 构建产物

运行 `./build.sh` 后会生成：

- **`build/StreamGo.ipa`** — 未签名 IPA，可直接用于 TrollStore 安装
- **`build/Payload/StreamGo.app`** — 未签名的 .app 包

---

## TrollStore 安装方法

**将该 IPA 通过隔空投送 / 文件共享传入 iPhone，在巨魔商店中点击 IPA 安装即可永久免签使用。**

### 详细步骤：

1. **将 `StreamGo.ipa` 传输到 iPhone**
   - 方式一：Mac 上隔空投送到 iPhone
   - 方式二：通过 iTunes/Finder 文件共享拖入 iPhone
   - 方式三：使用 StreamGo 自带的 WiFi 传输功能（先通过其他方式安装一次后使用）
   - 方式四：通过第三方文件管理工具（如 Documents by Readdle）导入

2. **在 iPhone 上打开 TrollStore**
   - 找到存储 IPA 的位置（如「文件」App → 「下载项」或对应路径）

3. **安装 IPA**
   - 点击 IPA 文件 → 选择「用 TrollStore 打开」
   - 或者在 TrollStore 中点击右上角 `+` 按钮，浏览并选择 IPA 文件
   - TrollStore 会自动完成永久签名安装

4. **完成**
   - 安装完成后，StreamGo 将出现在主屏幕
   - 无需担心证书过期或签名失效
   - 重启 iPhone 后 App 仍可正常使用

---

## 项目结构

```
StreamGo/
├── StreamGo.xcodeproj/          # Xcode 工程文件 (由 generate_xcodeproj.sh 生成)
├── StreamGo/                    # Swift 源代码
│   ├── App/
│   │   └── StreamGoApp.swift    # App 入口 + AppDelegate + SceneDelegate
│   ├── Models/
│   │   ├── MediaItem.swift      # 媒体项模型
│   │   └── PlaybackSettings.swift # 播放设置
│   ├── Views/
│   │   ├── MainTabView.swift    # 主 Tab 导航
│   │   ├── MediaLibraryView.swift # 媒体库海报墙
│   │   ├── PlayerView.swift     # 极简播放器界面
│   │   ├── FileManagerView.swift  # 文件管理
│   │   └── SettingsView.swift   # 设置 (全功能已解锁)
│   ├── Services/
│   │   ├── PlaybackService.swift   # 播放引擎 (AVPlayer + VLC 备选)
│   │   ├── RecordingService.swift  # 实时录制服务
│   │   ├── JSEngineService.swift   # JavaScript 脚本引擎
│   │   └── FileTransferService.swift # WiFi HTTP 文件传输
│   └── Resources/
│       └── Info.plist           # App 配置 (后台模式/PiP/文件共享)
├── build.sh                     # 构建 & IPA 打包脚本
├── generate_xcodeproj.sh        # Xcode 工程生成脚本
└── README.md                    # 本文件
```

---

## 技术说明

### 播放器架构

- **AVPlayer** — 主要播放引擎，处理 HLS、MP4 等标准协议
- **MobileVLCKit** — 可选集成，提供 RTMP/RTSP 等高级协议支持
- 播放器自动根据 URL 协议选择合适的解码引擎

### 功能解锁

代码中不包含任何：
- StoreKit 内购逻辑
- 积分/代币系统
- 会员等级判断
- 功能权限检查

所有 `isFeatureAvailable` 等标志位均硬编码为 `true`。

### 后台播放

- 启用 `UIBackgroundModes: audio`
- 使用 `AVAudioSession` 的 `.playback` 类别确保锁屏不中断
- 集成 `MPNowPlayingInfoCenter` 和 `MPRemoteCommandCenter` 实现控制中心和锁屏控制

### 画中画 (PiP)

- 基于 iOS 原生 `AVPictureInPictureController`
- PlayerView 中包含 PiP 启动按钮

### 边播边录

- 基于 `AVAssetWriter` 实时编码
- 支持后台任务模式确保录制不中断
- 录制文件保存到 `Documents/StreamGo_Recordings/`

---

## 许可证与声明

StreamGo 仅供个人学习和研究使用。

---

## App 图标设计说明

AppIcon 设计规格：
- **背景**：深紫色 (#7C3AED) 到深蓝色 (#3B82F6) 的渐变
- **前景**：极简白色三角播放按钮
- **装饰**：流线型弧线环绕，体现流媒体属性
- **风格**：现代、高级感、扁平化
- **建议尺寸**：1024x1024px，使用 Figma / Sketch 等工具绘制后导入 Xcode Assets.xcassets

---

*Built with Swift 5.9 · Target: iOS 14.0+ · For TrollStore*
