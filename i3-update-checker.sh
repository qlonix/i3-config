#!/bin/bash

# ==========================================
# システムアップデート確認スクリプト
# 定期的に更新可能パッケージを確認し、通知します。
# 対応: apt (Debian/Ubuntu) / pacman (Arch, checkupdates) / dnf (Fedora)
# ==========================================

# 多重起動防止 (i3の再起動などで exec が再実行されても1つだけ動く)
LOCK_FILE="${XDG_RUNTIME_DIR:-/tmp}/i3-update-checker.lock"
exec 9>"$LOCK_FILE" 2>/dev/null || exit 0
if ! flock -n 9; then
    exit 0
fi

# 更新可能なパッケージ数を返す (未対応環境では空文字)
count_updates() {
    if command -v apt &>/dev/null; then
        # エラーや "Listing..." 行を除外
        apt list --upgradable 2>/dev/null | grep -v 'Listing...' | grep -c '\[upgradable from:'
    elif command -v checkupdates &>/dev/null; then
        checkupdates 2>/dev/null | grep -c .
    elif command -v dnf &>/dev/null; then
        dnf check-update --quiet 2>/dev/null | grep -c .
    else
        echo ""
    fi
}

# システム起動直後の高負荷を避けるため、最初は少し待機
sleep 60

while true; do
    UPDATES=$(count_updates)

    if [ -n "$UPDATES" ] && [ "$UPDATES" -gt 0 ] 2>/dev/null; then
        if command -v notify-send &>/dev/null; then
            notify-send -u normal -t 10000 "📦 システムアップデート" "$UPDATES 個のパッケージが更新可能です。"
        fi
    fi

    # 6時間ごと (21600秒) にチェックを実行
    sleep 21600
done
