# The Last Ledger — iOS 原生版 (iOS 18+ / iOS 26+ Liquid Glass)

完全独立的 SwiftUI 原生 iOS 工程（零第三方依赖），遵循纯正 iPhone / Apple HIG 设计规范：

- **iOS 26+**：启用原生液态玻璃（`GlassEffectContainer` / `.glassEffect()` / `glassEffectID`）以及 Icon Composer 分层透明/液态玻璃 `.icon` 动态图标（内置 4 款可切换风格）。
- **iOS 18.x**：优雅降级为系统磨砂玻璃（`.ultraThinMaterial` / `.regularMaterial` + 细高光描边）。
- **完整功能对齐安卓版 v1.2**：内置离线站点与 1,327 条词库、自定义词条（最高优先级）、多引擎翻译与延迟测速、主备源测速切换与更新检测、可取消同步、历史快照、紧凑退出全屏胶囊、与安卓版互通的 JSON 备份导入/导出。

## 使用 GitHub Actions 云端编译 IPA

1. 解压本压缩包，将其中的**所有内容**（包含 `TheLastLedger/`、`project.yml`、`README.md` 与隐藏目录 `.github/`）上传到你新建的 GitHub 仓库根目录。
2. 打开仓库的 **Actions** 页面，选择 **Build iOS Unsigned IPA**，点击 **Run workflow**（或推送到 `main` 分支自动触发）。
3. 流程会在 **`macos-26` (Xcode 26)** 环境自动安装 XcodeGen、生成工程并编译出未签名安装包。
4. 运行完成后，在任务详情底部的 **Artifacts** 下载 `TheLastLedger-iOS-unsigned-ipa`，解压获得 `TheLastLedger-unsigned.ipa`。

## 侧载安装

下载 `.ipa` 后，可通过以下任一工具签名并安装到 iPhone：
- **AltStore / SideStore**（免费 Apple ID 每 7 天自动续签）
- **Sideloadly**（Windows / macOS 桌面端）
- **TrollStore**（支持永久安装的对应系统版本）
- **自备开发者证书 / Xcode 本地打开** `TheLastLedger.xcodeproj` 直接运行真机调试。
