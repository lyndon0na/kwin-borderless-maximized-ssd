# KWin：只为 KDE 标题栏窗口无边框最大化

让 KWin 在窗口最大化时隐藏标题栏，但**只对由 KWin 绘制标题栏（服务端装饰，SSD）的窗口生效**。  
GTK/libadwaita、Electron、浏览器等自己画标题栏（客户端装饰，CSD）的窗口保持原样。

同时让面板上的 **Window Buttons** 小部件只在“标题栏真的被隐藏”时出现，避免和 CSD 窗口自带的
最小化/最大化/关闭按钮重复。

> **English**: A KWin script + a small patch for the *Window Buttons* plasmoid. The title bar of a
> maximized window is hidden only when KWin draws it (server-side decoration); client-side decorated
> windows keep their own header bar and the panel buttons stay hidden. Tested on Plasma 6.8.3 (Fedora 45, Wayland).

## 效果

| 窗口类型 | 最大化后标题栏 | 面板按钮 |
| --- | --- | --- |
| Kate / Dolphin / 系统设置等（KDE 标题栏） | 隐藏 | 显示 |
| Chrome / Zen / 自绘标题栏的 Electron、GTK 应用 | 保留应用自己的 | 隐藏 |

## 原理

KWin 自带的「无边框最大化」（`BorderlessMaximizedWindows`）会对**所有**最大化窗口设置
`noBorder = true`，包括根本没有 KDE 标题栏的 CSD 窗口。所以单独用 KWin 的 `noBorder`
或 TaskManager 的 `HasNoBorder` 角色无法区分这两种情况。

本项目的做法：

1. 关闭内置的 `BorderlessMaximizedWindows`；
2. 用 KWin 脚本接管：窗口最大化时比较 `frameGeometry` 与 `clientGeometry`：
   - 有 KWin 标题栏/边框时，frame 比 client 大 → 设置 `noBorder = true`；
   - 两者相等（客户端自绘）→ 完全不动；
3. 给 Window Buttons 打补丁，把可见条件从 `IsMaximized` 改为
   `IsMaximized && HasNoBorder`（`HasNoBorder` 是 Plasma 6.4 起 TaskManager 提供的角色）。

## 环境要求

- Plasma **6.4+**（需要 TaskManager 的 `HasNoBorder` 角色），在 6.8.3 / Wayland 下测试；
- 已安装 [applet-window-buttons](https://github.com/moodyhunter/applet-window-buttons6)
  （Fedora：`sudo dnf install applet-window-buttons`，本项目补丁基于 0.14.0）；
- `kwriteconfig6`（plasma-workspace 自带）；应用补丁需要 `patch` 或 `git`。

## 安装

```bash
git clone https://github.com/lyndon0na/kwin-borderless-maximized-ssd.git
cd kwin-borderless-maximized-ssd
./install.sh
```

脚本会：

- 把 KWin 脚本安装到 `~/.local/share/kwin/scripts/kwin-borderless-maximized-ssd/`；
- 复制系统自带的 Window Buttons 到 `~/.local/share/plasma/plasmoids/org.kde.windowbuttons/`
  并应用补丁；
- 写入 `~/.config/kwinrc`：
  - `[Plugins] kwin-borderless-maximized-ssdEnabled=true`
  - `[Windows] BorderlessMaximizedWindows=false`
- 在正在运行的 KWin 里立即加载脚本，并重启 plasmashell 加载补丁后的小部件。

可选参数：

- `--force`：覆盖已存在的 Window Buttons 本地副本（升级 applet 后重新打补丁时用）；
- `--no-restart`：不自动重启 plasmashell。

### 手动安装

```bash
# 1. KWin 脚本
mkdir -p ~/.local/share/kwin/scripts/kwin-borderless-maximized-ssd
cp -a kwin-script/. ~/.local/share/kwin/scripts/kwin-borderless-maximized-ssd/
kwriteconfig6 --file kwinrc --group Plugins --key kwin-borderless-maximized-ssdEnabled true
kwriteconfig6 --file kwinrc --group Windows --key BorderlessMaximizedWindows false

# 2. Window Buttons（需要先把系统包复制一份到用户目录）
cp -a /usr/share/plasma/plasmoids/org.kde.windowbuttons ~/.local/share/plasma/plasmoids/
# 有 patch 时：
patch -p1 -d ~/.local/share/plasma/plasmoids/org.kde.windowbuttons \
      < patch/applet-window-buttons-hasnoborder.patch
# 没有 patch 时用 git：
# (cd ~/.local/share/plasma/plasmoids/org.kde.windowbuttons && \
#   git apply -p1 /path/to/kwin-borderless-maximized-ssd/patch/applet-window-buttons-hasnoborder.patch)

# 3. 让改动生效
systemctl --user restart plasma-plasmashell
# KWin 脚本也可以直接重新登录生效
```

小部件本身的可见性设置保持为 **「活动窗口最大化」**，隐藏状态按喜好设置（滑出/占位）即可。

## 验证

- 最大化 Kate / Dolphin：标题栏消失，面板右侧出现最小化/最大化/关闭；
- 最大化 Chrome 或其它自绘标题栏的窗口：它保留自己的标题栏，面板按钮不出现。

## 卸载

```bash
./uninstall.sh
```

会停用并卸载 KWin 脚本、删除本地 Window Buttons 副本（恢复使用系统包）、
恢复安装前记录的 `BorderlessMaximizedWindows` 值。

## 注意事项 / 限制

- **不要再次勾选「无边框最大化」**（系统设置 → 窗口行为，或小部件设置里的
  “Borderless Maximized Windows”）。两者写的是同一个 `kwinrc` 键，重新打开后 KWin
  又会让 CSD 窗口也变成 `noBorder`，筛选就失效了。
- 本地 Window Buttons 副本会覆盖 Fedora/KDE 的系统包。applet 升级后升级内容不会生效，
  需要 `./install.sh --force` 重新复制并打补丁；若上游代码变化导致补丁失败，脚本会报错退出。
- 判断 SSD/CSD 依赖 `frameGeometry - clientGeometry`。适用于常见的 Breeze 等带标题栏的装饰；
  如果某个装饰风格本身不占空间（纯阴影），会被当作 CSD。
- 只处理「完全最大化」，不处理平铺 —— 与 KWin 内置行为一致。
- 无边框窗口（如 Yakuake）本来就 `noBorder`，不受影响。

## 目录结构

```
.
├── install.sh                  # 一键安装
├── uninstall.sh                # 一键卸载
├── kwin-script/                # KWin 脚本包
│   ├── metadata.json
│   └── contents/code/main.js
└── patch/
    └── applet-window-buttons-hasnoborder.patch
```

## 相关项目

- [applet-window-buttons6](https://github.com/moodyhunter/applet-window-buttons6)
- [Truely Maximized](https://github.com/fin444/truely-maximized)（另一种“最大化隐藏标题栏”的 KWin 脚本）
- [kwin-hidetitelbar](https://codeberg.org/tobac/kwin-hidetitelbar)

## 许可证

GPL-2.0-or-later。补丁修改自 applet-window-buttons（GPL-2.0-or-later）。
