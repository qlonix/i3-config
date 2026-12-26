#!/bin/bash

# エラーが発生したらスクリプトを停止する
set -e

# ==========================================
# ユーザー設定 (ここをご自身のGitHubに合わせて変更してください)
# ==========================================
GITHUB_USER="qlonix"
REPO_NAME="i3-config"
BRANCH="main"
RAW_URL="https://raw.githubusercontent.com/${GITHUB_USER}/${REPO_NAME}/${BRANCH}"
ARCHIVE_URL="https://github.com/${GITHUB_USER}/${REPO_NAME}/archive/refs/heads/${BRANCH}.tar.gz"
I3_DIR="$HOME/.config/i3"

echo "🔄 Updating i3wm configuration..."

# 実行元のディレクトリ
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)"

# ==========================================
# 0. 実行時状態ファイルの保護
# 各設定ツールが保存する状態ファイルは配布物と分離し、
# 同期 (pull / アーカイブ展開 / コピー) で上書きされないよう退避する
# セルフアップデートで再実行された場合は退避済みのものを引き継ぐ
# ==========================================
PRESERVE_FILES=(
    "autostart.conf" "terminal.conf" "keyboard.conf" "wallpaper.conf"
    "power.conf" "display.conf" "current_theme" "lockscreen.png"
    "battery.conf"
    ".lock_meta" ".brightness_boost" ".brightness_val" "i3status-active.conf"
)
if [ -n "$I3_PRESERVE_DIR" ] && [ -d "$I3_PRESERVE_DIR" ]; then
    : # 再実行時: 退避済みの状態ファイルを引き継ぐ (再退避しない)
else
    I3_PRESERVE_DIR=$(mktemp -d)
    export I3_PRESERVE_DIR
    for f in "${PRESERVE_FILES[@]}"; do
        if [ -e "$I3_DIR/$f" ] || [ -L "$I3_DIR/$f" ]; then
            cp -a "$I3_DIR/$f" "$I3_PRESERVE_DIR/$f"
        fi
    done
fi

# ==========================================
# 1. セルフアップデート機構
# 古い update.sh が実行された場合でも、まず自身をGitHubから最新化して再実行します
# ==========================================
if [ "$UPDATER_REEXEC" != "1" ]; then
    export UPDATER_REEXEC=1
    
    if [ -d "$SCRIPT_DIR/.git" ]; then
        echo "📦 Git repository detected at ${SCRIPT_DIR}. Pulling latest changes..."
        git -C "$SCRIPT_DIR" pull origin "$BRANCH"
        exec bash "$SCRIPT_DIR/update.sh" "$@"
    elif [ -d "$I3_DIR/.git" ]; then
        echo "📦 Git repository detected at ${I3_DIR}. Pulling latest changes..."
        git -C "$I3_DIR" pull origin "$BRANCH"
        exec bash "$I3_DIR/update.sh" "$@"
    else
        echo "⬇️ Self-updating update.sh from GitHub..."
        mkdir -p "$I3_DIR"
        TEMP_UPDATER=$(mktemp)
        if curl -fsSL "${RAW_URL}/update.sh" -o "$TEMP_UPDATER"; then
            chmod +x "$TEMP_UPDATER"
            cp "$TEMP_UPDATER" "$I3_DIR/update.sh"
            rm -f "$TEMP_UPDATER"
            echo "🚀 Re-executing updated updater script..."
            exec bash "$I3_DIR/update.sh" "$@"
        fi
    fi
fi

# ==========================================
# 2. リポジトリ全体のアーカイブ同期
# 個別ファイル名指定ではなく、GitHubの全ファイルアーカイブ(tar.gz)を展開して完全同期します
# ==========================================
if [ ! -d "$SCRIPT_DIR/.git" ] && [ ! -d "$I3_DIR/.git" ]; then
    echo "📦 Downloading latest repository archive from GitHub..."
    mkdir -p "$I3_DIR"
    
    if [ -f "$I3_DIR/config" ]; then
        BACKUP_NAME="config.backup.$(date +%Y%m%d_%H%M%S)"
        echo "💾 Backing up current i3 config to ${BACKUP_NAME}..."
        cp "$I3_DIR/config" "$I3_DIR/${BACKUP_NAME}"
    fi

    TEMP_TAR=$(mktemp 2>/dev/null || echo "/tmp/i3_archive.tar.gz")
    curl -fsSL "$ARCHIVE_URL" -o "$TEMP_TAR"
    tar -xzf "$TEMP_TAR" --strip-components=1 -C "$I3_DIR"
    rm -f "$TEMP_TAR"
elif [ -d "$SCRIPT_DIR/.git" ] && [ "$SCRIPT_DIR" != "$I3_DIR" ]; then
    mkdir -p "$I3_DIR"
    cp -r "$SCRIPT_DIR"/* "$I3_DIR"/ 2>/dev/null || true
fi

# 退避した実行時状態ファイルを復元 (既存の設定を優先する)
if [ -n "$I3_PRESERVE_DIR" ] && [ -d "$I3_PRESERVE_DIR" ]; then
    for f in "${PRESERVE_FILES[@]}"; do
        if [ -e "$I3_PRESERVE_DIR/$f" ] || [ -L "$I3_PRESERVE_DIR/$f" ]; then
            cp -a "$I3_PRESERVE_DIR/$f" "$I3_DIR/$f"
        fi
    done
    rm -rf "$I3_PRESERVE_DIR"
fi

# ==========================================
# 3. 権限設定およびコマンド（シンボリックリンク）登録
# ==========================================
chmod +x "$I3_DIR"/*.sh 2>/dev/null || true

# i3status-active.conf が無い場合はデフォルト(通常版)へのリンクを作成
if [ ! -e "$I3_DIR/i3status-active.conf" ]; then
    ln -sf "$I3_DIR/i3status.conf" "$I3_DIR/i3status-active.conf"
fi

# ※単体配布 (curl | bash) のため共通化できない。リンク一覧と PRESERVE_FILES は
#   install.sh 側と同一に保つこと
LOCAL_BIN="$HOME/.local/bin"
if [ -d "$LOCAL_BIN" ] || mkdir -p "$LOCAL_BIN" 2>/dev/null; then
    ln -sf "$I3_DIR/update.sh" "$LOCAL_BIN/i3-config-update" 2>/dev/null || true
    ln -sf "$I3_DIR/i3-default-apps.sh" "$LOCAL_BIN/i3-default-apps" 2>/dev/null || true
    ln -sf "$I3_DIR/i3-keyboard-setup.sh" "$LOCAL_BIN/i3-keyboard-setup" 2>/dev/null || true
    ln -sf "$I3_DIR/i3-screenshot.sh" "$LOCAL_BIN/i3-screenshot" 2>/dev/null || true
    ln -sf "$I3_DIR/i3-touchpad-setup.sh" "$LOCAL_BIN/i3-touchpad-setup" 2>/dev/null || true
    ln -sf "$I3_DIR/i3-display-setup.sh" "$LOCAL_BIN/i3-display-setup" 2>/dev/null || true
    ln -sf "$I3_DIR/i3-power-setup.sh" "$LOCAL_BIN/i3-power-setup" 2>/dev/null || true
    ln -sf "$I3_DIR/i3-battery-setup.sh" "$LOCAL_BIN/i3-battery-setup" 2>/dev/null || true
    ln -sf "$I3_DIR/i3-wallpaper-setup.sh" "$LOCAL_BIN/i3-wallpaper-setup" 2>/dev/null || true
    ln -sf "$I3_DIR/i3-autostart.sh" "$LOCAL_BIN/i3-autostart" 2>/dev/null || true
    ln -sf "$I3_DIR/i3-lock.sh" "$LOCAL_BIN/i3-lock" 2>/dev/null || true
    ln -sf "$I3_DIR/xflock4.sh" "$LOCAL_BIN/xflock4" 2>/dev/null || true
    ln -sf "$I3_DIR/cinnamon-screensaver-command.sh" "$LOCAL_BIN/cinnamon-screensaver-command" 2>/dev/null || true
    ln -sf "$I3_DIR/i3-sysmenu.sh" "$LOCAL_BIN/i3-sysmenu" 2>/dev/null || true
    ln -sf "$I3_DIR/i3-theme-setup.sh" "$LOCAL_BIN/i3-theme-setup" 2>/dev/null || true
    ln -sf "$I3_DIR/i3-cheatsheet.sh" "$LOCAL_BIN/i3-cheatsheet" 2>/dev/null || true
    ln -sf "$I3_DIR/i3-terminal.sh" "$LOCAL_BIN/i3-terminal" 2>/dev/null || true
fi

echo "✅ Update Complete!"

# ==========================================
# 4. i3 の再起動 (新しい設定とスクリプトを適用)
# ==========================================
if command -v i3-msg &> /dev/null && pgrep -x i3 > /dev/null; then
    echo "🔄 Restarting i3 to apply changes..."
    i3-msg restart
fi
