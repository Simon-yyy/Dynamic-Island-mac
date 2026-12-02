# 灵动岛 · macOS 版

Windows 版的 macOS 重写版。**不是移植**：Windows 版是 C# / WPF + 49 处 Win32 调用，
在 macOS 上一个字节都用不了，这里全部换成 Swift + AppKit/SwiftUI。

---

## 一、重要前提（务必先读）

**这份工程没有在 Mac 上编译验证过。**

Windows 版每一版都是「编译 → 装 → 截图 → 读日志」实测后才交付的。macOS 版做不到了：
工程是在 Windows 上写的，没有 macOS、没有 Xcode、没有 Swift 工具链，所以：

- 我无法保证 `build.sh` 一次通过，首次编译大概率有需要修的语法/类型错误；
- 我无法截图验证视觉效果；
- 我无法验证 MediaRemote 私有框架在当前系统版本上的行为。

能保证的是：结构、逻辑、算法是从跑通的 Windows 版照着搬过来的（指标计算、天气双源、
让位判定、玻璃分层、尺寸与配色数值一致），不是凭空设计。

**拿到 Mac 后的第一步**：跑 `./build.sh`，把编译报错贴回来，我按报错改到能跑为止。

---

## 二、在 Mac 上怎么跑

```bash
# 1. 安装 Xcode 命令行工具（App Store 装 Xcode 也可以，约 10GB）
xcode-select --install

# 2. 进入目录
cd 灵动岛-macOS

# 3. 编译并运行（会自动组装 .app、ad-hoc 签名、启动）
chmod +x build.sh
./build.sh
```

产物：`build/灵动岛.app`

仅自己用，不需要 Apple Developer 账号，也不需要公证。ad-hoc 签名（`codesign -s -`）足够本机运行。

### 更省事：一键安装

解压后在目录里执行（zip 跨平台传会丢可执行位，所以用 `bash` 拉起来最稳）：

```bash
bash 安装.command
```

它会检查 `swiftc`（没有就帮你打开命令行工具安装窗）、编译、装到 `/Applications`（不可写则装到
`~/Applications`）、去掉隔离标记并启动。

### 出安装包（dmg，给人装的那种）

```bash
bash build.sh --dmg
```

产物在 `build/`：

| 文件 | 用途 |
| --- | --- |
| `island-mac-<版本>-<arch>.dmg` | **安装包**。双击挂载，把「灵动岛」拖进「应用程序」即完成；包里另附「首次打开.command」和「安装说明.txt」 |
| `island-mac-<版本>.zip` | 给自动更新用的包（ditto 打的，保留可执行位），喂给 `publish.ps1 -MacZip` |

### 手上没有 Mac：用 GitHub 的 macOS 机器编

`.github/workflows/build-macos.yml` 已经写好。把 `灵动岛-macOS` 目录作为仓库根目录推上去，
Actions 会用 `macos-14`（Apple Silicon）和 `macos-13`（Intel）各编一份，跑完在 Artifacts 里下：

- `island-mac-arm64-dmg` / `island-mac-x86_64-dmg` ← 安装包，双击拖进「应用程序」
- `island-mac-arm64-zip` / `island-mac-x86_64-zip` ← 更新用，喂给 `publish.ps1`

给仓库打 `v1.4.20` 这种 tag 时，两个 dmg 还会自动挂到 Release 上，别人点链接就能下。

工作流里带了一步结构自检：包内必须有 `Contents/Info.plist` 和 `Contents/MacOS/island`，
还会 `hdiutil verify` 验一遍 dmg，缺一个就失败，避免把坏包发上线。

---

## 三、当前完成度

目标是「与 Windows 版同等完善」，所以功能按 Windows 版的清单逐项对齐：

| 模块 | 文件 | 说明 |
|---|---|---|
| 悬浮面板 | `UI/IslandPanel.swift` | NSPanel，`.statusBar` 层级，全空间可见 |
| 圆角命中 | `UI/IslandPanel.swift` | 重写 `hitTest`，圆角外返回 nil |
| 液态玻璃 | `UI/Glass.swift` | NSVisualEffectView(.hudWindow) + 顶部高光 + 描边 + 底色纱，四层 |
| 收起态胶囊 | `UI/CollapsedView.swift` | 198×42，时钟 / 日期 / 电量 / 天气 / 播放律动 |
| 展开面板 | `UI/ExpandedView.swift` | 420×500，大字时钟、标签切换、四张指标卡、媒体卡、蓝牙卡、天气条 |
| 系统指标 | `Core/Metrics.swift` | CPU / 内存 / 电池 / 开机时长（host_statistics + IOKit） |
| 天气取数 | `Core/Weather.swift` | open-meteo 主 + wttr.in 备，13 种天气分类 |
| **13 种天气动效** | `UI/WeatherFX.swift` | 晴（旋转光芒）/ 多云 / 阴 / 雾 / 小雨 / 中雨 / 大雨 / 暴雨（闪光）/ 雷雨（折线闪电）/ 小雪 / 中雪 / 大雪 / 台风（螺旋臂+风眼），Canvas 逐帧 |
| **蓝牙电量卡** | `Core/Bluetooth.swift`、`UI/BluetoothCard.swift` | `system_profiler SPBluetoothDataType -json` 解析，60 秒缓存；没设备就不出现 |
| **宠物系统** | `Core/Pet.swift`、`UI/PetWindow.swift`、`UI/PetPage.swift` | 4 预设 + 自定义真透明 PNG 校验 + 小中大 + 拖动 + 呼吸 + 点击弹跳 + 放歌飘音符 + `pet.txt` 持久化 + 开机恢复 |
| **完整性自检** | `Core/Guard.swift` | `codesign --verify` + bundle id 核对 + 二进制 SHA-256 基线 + `DYLD_INSERT_LIBRARIES` 注入检测；未签名只标灰、被改动才标红 |
| 浏览器让位 | `App/DockAvoid.swift` | 前台是最大化浏览器时下移 30pt，全屏时不动 |
| **更新链路** | `Core/Updater.swift` | 读同一份 `update.json` 的 `macos` 段，RSA 验签 + 哈希校验 + ditto 解压 + 退出后替换重启 |
| **验签公钥** | `Core/FeedKey.swift` | 与 Windows 同一对 RSA-2048；公钥在运行时拼成 PKCS#1 DER 交给 Security 框架 |
| 设置页 | `UI/SettingsPage.swift` | 版本、检查更新/下载安装、开机自启、天气开关、打开日志、复制诊断、完整性一行 |
| 日志 | `Core/Log.swift` | `~/Library/Application Support/DynamicIsland/logs/` |
| 单实例 | `Core/SingleInstance.swift` | flock 文件锁 |
| 媒体信息 | `Core/Media.swift` | MediaRemote 动态加载，失败回退 AppleScript |

### 仍未做

1. 歌词逐行滚动（Windows 版的 LYRIC 那条链路）
2. Tab 键全局监听（macOS 需要辅助功能授权，体验代价大于收益，暂不做）
3. macOS 侧没有 Windows 的「扩展屏吸附」（单屏逻辑已够用）

---

## 四、目录结构

```
灵动岛-macOS/
├── build.sh                  # 编译 + 组装 .app + 签名 + 启动；--pack 打发布 zip
├── Resources/
│   ├── Info.plist            # LSUIElement=true（无 Dock 图标）
│   └── cat.png / shiba.png / penguin.png / dino.png   # 宠物四预设（打进 app 包）
└── Sources/
    ├── main.swift            # 入口
    ├── App/
    │   ├── AppDelegate.swift
    │   ├── IslandController.swift   # 状态机：尺寸、位置、展开收起
    │   ├── IslandRootView.swift     # 根视图（收起/展开切换）
    │   └── DockAvoid.swift          # 浏览器最大化让位
    ├── Core/
    │   ├── Log.swift
    │   ├── SingleInstance.swift
    │   ├── Metrics.swift
    │   ├── Weather.swift
    │   ├── Media.swift
    │   ├── Bluetooth.swift          # 蓝牙设备电量（system_profiler + 缓存）
    │   ├── Pet.swift                # 宠物状态、预设图、透明 PNG 校验
    │   ├── Guard.swift              # 完整性自检
    │   ├── FeedKey.swift            # 验签公钥（与 Windows 同一对）
    │   └── Updater.swift            # 检查更新 / 下载 / 校验 / 替换重启
    └── UI/
        ├── IslandModel.swift        # 可观察状态 + 更新状态机 + 自检状态
        ├── IslandPanel.swift        # NSPanel 子类
        ├── Glass.swift              # 玻璃样式
        ├── Layout.swift             # 尺寸与配色常量
        ├── CollapsedView.swift
        ├── ExpandedView.swift
        ├── WeatherStrip.swift       # 天气条（文字层）
        ├── WeatherFX.swift          # 13 种天气动效
        ├── MediaCard.swift
        ├── BluetoothCard.swift
        ├── PetWindow.swift          # 宠物窗口 + 自绘视图 + 控制器
        ├── PetPage.swift            # 宠物页
        └── SettingsPage.swift
```

> 宠物图必须是**真透明 PNG**（透明像素 ≥2%、不透明 ≥5%），否则贴到桌面上就是一块白方块，
> 导入自定义图时会直接拒绝并说明原因 —— 判据与 Windows 版 `Pet.cs` 完全一致。

---

## 五、发布：一套渠道，两个平台

`update.json` 一份清单，两段内容：

```json
{
  "version": "1.4.19",
  "url": "https://island-c9s.pages.dev/island-1.4.19.zip",
  "sha256": "…", "size": "1196213", "notes": "…", "built": "…", "sig": "…",

  "macos": {
    "version": "2.0.0",
    "url": "https://island-c9s.pages.dev/island-mac-2.0.0.zip",
    "sha256": "…", "size": "…", "notes": "…", "built": "…", "sig": "…"
  }
}
```

- 顶层字段 = Windows 包，**格式与历史版本一模一样**，已装的老客户端（1.4.15～1.4.19）照旧能读。
  这一点用老客户端同一套 `JavaScriptSerializer` 解析路径实跑验证过。
- `macos` = macOS 包，独立版本号。**macOS 客户端只认这一段**：没有 `macos` 段就明确提示
  「这条渠道还没有 macOS 版本」，绝不拿顶层的 Windows 包去替换 .app（那会把程序换成一包 exe）。
- 签名规则两端一致：`版本|url|小写sha256|字节数`，RSA-SHA256，同一把私钥签、同一对公钥验。
- 只发一端时，另一段从上一份清单原样继承，**不会被清空**。

发布命令（都在 Windows 仓库里跑）：

```powershell
# 只发 Windows（auto 版本号 +1）
.\publish.ps1 -Notes "..."

# 只发 macOS（Mac 上先跑 build.sh --pack 拿到 zip）
.\publish.ps1 -Platform mac -MacZip .\island-mac-2.0.0.zip -MacVersion 2.0.0 -MacNotes "..."

# 两端一起发 —— 一次上传，两边都能收到
.\publish.ps1 -Platform both -Version 1.4.20 -Notes "Windows 说明" `
              -MacZip .\island-mac-2.0.1.zip -MacVersion 2.0.1 -MacNotes "macOS 说明"
```

脚本在写完清单后会**自己验一遍**：两段签名、包哈希、体积全部对得上才打印 OK。
产物 `release/site.zip` 里同时有两个平台的包 + 清单，拖到 Cloudflare Pages 一次即两端生效。

> macOS 的 zip 必须在 Mac 上用 `ditto` 打（`build.sh --pack` 已封装）。用 Windows 打包会丢掉
> 可执行位，Mac 上解压出来双击没反应——脚本会直接拒绝接收 `.app` 目录。

---

## 六、与 Windows 版的数值对照

为保证两端看起来是同一个产品，尺寸和配色直接沿用：

| 项 | 数值 |
|---|---|
| 收起尺寸 | 198 × 42，圆角 21 |
| 展开尺寸 | 420 × 500，圆角 34 |
| 玻璃底色 | 深蓝 `#242E46` → `#141B2C` → `#090D18` |
| 主文字 | `#F2F6FF`，次要 `#AEC2D8` 60% |
| 强调绿 | `#2BD96B` |
| CPU 蓝 / 内存青 / 电池紫 / 时长橙 | `#6EA8FF` / `#66E6C8` / `#9F8AFF` / `#FFB46E` |
| 让位位移 | 30pt |

---

## 七、已知平台差异（不是 bug）

- **音乐控制**：macOS 没有公开的系统媒体会话 API。这里用 MediaRemote 私有框架（自己用没问题），
  但它在某些系统版本上可能失效；失效时自动回退到 AppleScript 读 Spotify / Music。
- **位置**：胶囊挂在菜单栏正下方（`visibleFrame.maxY - 6`），不贴屏幕最顶。
  原因是 14/16 寸 MacBook 的刘海就在正中、宽约 200pt，198pt 的胶囊贴顶会被刘海挡住。
  想更贴边就改 `IslandSize.topGap`。
- **全屏应用**：进入全屏（不是最大化）时不参与让位，与 Windows 版 F11 判定一致。
- **开机自启**：用 `SMAppService`，需要 .app 在 `/Applications` 或用户目录下且已签名。
- **完整性自检**：`build.sh` 出来的是 ad-hoc 签名，`codesign --verify` 能过，所以本机看到的是绿字
  「签名有效 · 发布者已锁定」；同一版本内二进制被替换才会标红。真正分发给别人时，
  没有 Apple Developer 证书就无法消除 Gatekeeper 的「无法验证开发者」，这一点和 Windows 的
  SmartScreen 一样，只能靠购买证书解决。
- **蓝牙电量**：靠 `system_profiler` 读，不需要任何权限弹窗，但单次约 0.5～2 秒，
  所以只在状态页展开时读、结果缓存 60 秒；AirPods 这类能拿到「主 / 充电盒」两个数。
