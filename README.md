<div align="center">
  <img src="Assets/icon.png" width="128" height="128" alt="CleanLock Icon" />
  <h1>净键锁 CleanLock</h1>
  <p>一键锁定 Mac 键盘、触控板与电源锁屏键，安心擦拭清洁你的 MacBook / 妙控键盘。</p>
  <p>A lightweight, zero-dependency native macOS utility to lock your keyboard, trackpad, and Touch ID / Power lock key while cleaning.</p>

  <p>
    <img src="https://img.shields.io/badge/Platform-macOS%2013%2B-blue" alt="Platform macOS 13+" />
    <img src="https://img.shields.io/badge/Swift-5.9%2B%20%2F%206-orange" alt="Swift" />
    <img src="https://img.shields.io/badge/Dependencies-Zero-brightgreen" alt="Zero Dependencies" />
    <img src="https://img.shields.io/badge/License-MIT-lightgrey" alt="MIT License" />
  </p>
</div>

---

## 功能特性 / Features

- **全量输入屏蔽**：一键屏蔽所有键盘按键、音量/亮度/媒体功能键、鼠标移动与点击、滚轮以及多指触控板手势（Mission Control / 切换桌面 / 触发角等）。
- **电源键 / Touch ID 防误触锁屏**：锁定期间临时屏蔽短按电源 / 触控 ID 键触发的系统锁屏与中按关机弹窗，防息屏；解锁或退出软件时自动无痕恢复系统原有行为（含异常退出自愈保护）。
  > 注：Apple 主板芯片层连续死按电源键约 10 秒的硬件强制断电无法（也不应）被任何软件屏蔽，日常擦拭不会触发。
- **多键同时按下解锁 + 实时键帽高亮**：
  - 默认同时按下 **`⌃ Control` + `⌥ Option` + `U`** 立即解锁（跨键盘左下角与右上角，抹布擦拭极难误触，双手按压顺手）。
  - 全屏暗色防护遮罩实时显示拦截计数与解锁键帽，按下对应按键时键帽实时亮起绿色。
  - 支持在主界面自定义录制任意 `2 ~ 4` 个同时按下的组合键。
- **双重防锁死安全机制**：
  - **先验通道保护**：严格先验证键盘事件拦截通道建立成功，再冻结触控板与光标，绝不会出现「鼠标被锁但收不到键盘解锁按键」的状态。
  - **超时自动解锁兜底**：支持可选倒计时自动解锁（默认 `5 分钟`，也可设为 `关闭` 或 `1 / 3 / 5 / 10 分钟`）。

---

## 安装与使用 / Installation & Usage

### 方式一：直接下载 Release

1. 前往 [Releases](../../releases) 下载最新的 `CleanLock-macOS.zip`，解压后将 `CleanLock.app` 拖入 `/Applications`（应用程序）文件夹。
2. 由于开源版本未使用付费 Apple Developer ID 公证，首次打开若提示「无法验证开发者」，可在终端执行一次：
   ```bash
   xattr -cr /Applications/CleanLock.app
   ```
3. 打开 **CleanLock**，首次使用点击界面上的 **「去开启」**，在 `系统设置 → 隐私与安全性 → 辅助功能` 中勾选允许 **CleanLock**。
4. 点击 **「开始锁定」** 即可放心擦拭；擦拭完成后同时按下 **`⌃ Control` + `⌥ Option` + `U`**（或你自定义的组合键）即可立即解锁。

### 方式二：从源码一键构建（零第三方依赖）

只需安装了 macOS Command Line Tools（`xcode-select --install`），无需打开 Xcode：

```bash
git clone https://github.com/Maxkun2333/CleanLock.git
cd CleanLock
chmod +x build.sh
./build.sh

# 安装到应用程序目录
cp -R CleanLock.app /Applications/
```

---

## 项目结构 / Project Structure

```text
CleanLock/
├── Sources/
│   ├── CleanLockApp.swift       # 应用入口、生命周期与退出信号安全恢复
│   ├── InputLockManager.swift   # CGEventTap 双通道拦截、HID 键态对账、电源键防锁屏与光标冻结
│   ├── KeyCombo.swift           # 多键组合键模型与虚拟键码映射表
│   ├── MainView.swift           # 主界面（权限检测、开始锁定、组合键预览与超时兜底设置）
│   ├── ComboRecorderSheet.swift # 自定义同时按下组合键录制弹窗
│   └── LockOverlayView.swift    # 全屏多显示器暗色防护遮罩与实时键帽高亮
├── Scripts/
│   └── generate_icon.swift      # CoreGraphics 矢量绘制生成高清 AppIcon.icns
├── Resources/
│   └── Info.plist               # macOS 应用包配置
└── build.sh                     # 一键生成图标、编译与本地签名脚本
```

---

## 开源协议 / License

本项目基于 [MIT License](LICENSE) 开源。
