#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# 安装：
#   1. 安装 KWin 脚本（只为“有 KDE 标题栏”的最大化窗口隐藏标题栏）
#   2. 在 ~/.local/share/plasma/plasmoids 里复制一份 Window Buttons 并打补丁
#      （面板按钮只在窗口真的无边框时才显示）
#   3. 关闭内置的“无边框最大化”选项（必须关闭，否则 KWin 会给 CSD 窗口也打上 noBorder）
#
# 参数：
#   --force        覆盖已有的本地 Window Buttons 副本
#   --no-restart   不自动重启 plasmashell

set -euo pipefail

APPID="org.kde.windowbuttons"
SCRIPT_ID="kwin-borderless-maximized-ssd"
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

APPLET_SRC="/usr/share/plasma/plasmoids/$APPID"
APPLET_DST="$HOME/.local/share/plasma/plasmoids/$APPID"
SCRIPT_DST="$HOME/.local/share/kwin/scripts/$SCRIPT_ID"
PATCH_FILE="$HERE/patch/applet-window-buttons-hasnoborder.patch"
BACKUP_FILE="$HOME/.config/$SCRIPT_ID.kwinrc-backup"

FORCE=0
NO_RESTART=0
for arg in "$@"; do
    case "$arg" in
        --force) FORCE=1 ;;
        --no-restart) NO_RESTART=1 ;;
        *)
            echo "未知参数：$arg" >&2
            exit 1
            ;;
    esac
done

die() {
    echo "错误：$*" >&2
    exit 1
}

info() {
    echo "==> $*"
}

[[ $EUID -eq 0 ]] && die "请不要用 root 运行（配置需要写入当前用户）。"

[[ -d "$APPLET_SRC" ]] || die "没有找到 $APPLET_SRC。请先安装 applet-window-buttons，例如：sudo dnf install applet-window-buttons"

command -v patch >/dev/null || command -v git >/dev/null || die "需要 patch 或 git 之一来应用补丁，例如：sudo dnf install patch"
command -v kwriteconfig6 >/dev/null || die "缺少 kwriteconfig6（plasma-workspace 包）"

apply_patch() {
    if command -v patch >/dev/null; then
        patch -p1 -d "$APPLET_DST" < "$PATCH_FILE"
    else
        (cd "$APPLET_DST" && git apply -p1 "$PATCH_FILE")
    fi
}

if [[ -e "$APPLET_DST" && $FORCE -ne 1 ]]; then
    die "已存在本地副本：$APPLET_DST
如果要重新应用补丁，请加 --force（会先删除该目录）。"
fi

# 记录原始设置，卸载时恢复
if [[ ! -f "$BACKUP_FILE" ]]; then
    printf 'BorderlessMaximizedWindows=%s\n' \
        "$(kreadconfig6 --file kwinrc --group Windows --key BorderlessMaximizedWindows --default false)" \
        > "$BACKUP_FILE"
fi

info "安装 KWin 脚本：$SCRIPT_DST"
mkdir -p "$SCRIPT_DST"
rm -rf "${SCRIPT_DST:?}"/*
cp -a "$HERE/kwin-script/." "$SCRIPT_DST/"

info "复制 Window Buttons 并打补丁：$APPLET_DST"
rm -rf "$APPLET_DST"
cp -a "$APPLET_SRC" "$APPLET_DST"
if ! apply_patch; then
    rm -rf "$APPLET_DST"
    die "补丁应用失败。你的 applet-window-buttons 版本可能与本项目测试的版本（0.14.0）不同。"
fi

info "写入 kwinrc"
kwriteconfig6 --file kwinrc --group Plugins --key "${SCRIPT_ID}Enabled" true
kwriteconfig6 --file kwinrc --group Windows --key BorderlessMaximizedWindows false

if command -v gdbus >/dev/null; then
    info "在正在运行的 KWin 中加载脚本"
    if gdbus call --session --dest org.kde.KWin --object-path /Scripting \
        --method org.kde.kwin.Scripting.isScriptLoaded "$SCRIPT_ID" 2>/dev/null | grep -q true; then
        gdbus call --session --dest org.kde.KWin --object-path /Scripting \
            --method org.kde.kwin.Scripting.unloadScript "$SCRIPT_ID" >/dev/null || true
    fi
    SCRIPT_NUM="$(gdbus call --session --dest org.kde.KWin --object-path /Scripting \
        --method org.kde.kwin.Scripting.loadScript "$SCRIPT_DST/contents/code/main.js" "$SCRIPT_ID" 2>/dev/null \
        | tr -dc '0-9')"
    if [[ -n "$SCRIPT_NUM" ]]; then
        gdbus call --session --dest org.kde.KWin --object-path "/Scripting/Script$SCRIPT_NUM" \
            --method org.kde.kwin.Script.run >/dev/null || true
        gdbus call --session --dest org.kde.KWin --object-path /KWin \
            --method org.kde.KWin.reconfigure >/dev/null || true
    else
        echo "警告：运行时加载 KWin 脚本失败，重新登录后仍会通过 kwinrc 自动加载。"
    fi
fi

if [[ $NO_RESTART -eq 0 ]]; then
    info "重启 plasmashell 以加载打过补丁的小部件"
    systemctl --user restart plasma-plasmashell.service || true
fi

info "完成"
echo
echo "提示：不要再次勾选“无边框最大化”（系统设置 → 窗口行为，或小部件设置里的"
echo "      “Borderless Maximized Windows”），否则 CSD 窗口又会被标记成无边框。"
