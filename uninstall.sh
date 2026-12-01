#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# 卸载本项目：
#   1. 停用并卸载 KWin 脚本
#   2. 删除本地 Window Buttons 副本（恢复使用系统包）
#   3. 恢复安装前记录的“无边框最大化”设置

set -euo pipefail

APPID="org.kde.windowbuttons"
SCRIPT_ID="kwin-borderless-maximized-ssd"
APPLET_DST="$HOME/.local/share/plasma/plasmoids/$APPID"
SCRIPT_DST="$HOME/.local/share/kwin/scripts/$SCRIPT_ID"
BACKUP_FILE="$HOME/.config/$SCRIPT_ID.kwinrc-backup"

info() {
    echo "==> $*"
}

info "停用 KWin 脚本"
kwriteconfig6 --file kwinrc --group Plugins --key "${SCRIPT_ID}Enabled" false

if command -v gdbus >/dev/null; then
    if gdbus call --session --dest org.kde.KWin --object-path /Scripting \
        --method org.kde.kwin.Scripting.isScriptLoaded "$SCRIPT_ID" 2>/dev/null | grep -q true; then
        gdbus call --session --dest org.kde.KWin --object-path /Scripting \
            --method org.kde.kwin.Scripting.unloadScript "$SCRIPT_ID" >/dev/null || true
    fi
fi

info "删除 $SCRIPT_DST"
rm -rf "$SCRIPT_DST"

info "删除本地 Window Buttons 副本 $APPLET_DST"
rm -rf "$APPLET_DST"

if [[ -f "$BACKUP_FILE" ]]; then
    VALUE="$(sed -n 's/^BorderlessMaximizedWindows=//p' "$BACKUP_FILE")"
    info "恢复 BorderlessMaximizedWindows=${VALUE:-false}"
    kwriteconfig6 --file kwinrc --group Windows --key BorderlessMaximizedWindows "${VALUE:-false}"
    rm -f "$BACKUP_FILE"
fi

if command -v gdbus >/dev/null; then
    gdbus call --session --dest org.kde.KWin --object-path /KWin \
        --method org.kde.KWin.reconfigure >/dev/null || true
fi

info "重启 plasmashell"
systemctl --user restart plasma-plasmashell.service || true

info "完成"
