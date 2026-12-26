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

echo "🚀 Starting i3wm Ultimate Setup..."

# ==========================================
# 1. パッケージマネージャーの判別とインストール
# ==========================================
if command -v apt &> /dev/null; then
    echo "📦 Detected Debian/Ubuntu (apt). Installing packages..."
    sudo apt update
    sudo apt install -y i3 rofi picom feh brightnessctl pavucontrol pulseaudio-utils curl x11-xserver-utils libnotify-bin dunst xsettingsd i3lock xss-lock dialog python3-pil
elif command -v pacman &> /dev/null; then
    echo "📦 Detected Arch Linux (pacman). Installing packages..."
    sudo pacman -Syu --noconfirm i3-wm rofi picom feh brightnessctl pavucontrol pulseaudio curl xorg-setxkbmap libnotify dunst xsettingsd i3lock xss-lock dialog python-pillow
elif command -v dnf &> /dev/null; then
    echo "📦 Detected Fedora/RHEL (dnf). Installing packages..."
    sudo dnf install -y i3 rofi picom feh brightnessctl pavucontrol pulseaudio-utils curl setxkbmap libnotify dunst xsettingsd i3lock xss-lock dialog python3-pillow
else
    echo "⚠️ Unsupported package manager. Please install dependencies manually."
fi

# ==========================================
# 2. i3 ディレクトリの準備とバックアップ
# ==========================================
I3_DIR="$HOME/.config/i3"
mkdir -p "$I3_DIR"

if [ -f "$I3_DIR/config" ]; then
    BACKUP_NAME="config.backup.$(date +%Y%m%d_%H%M%S)"
    echo "💾 Backing up existing i3 config to ${BACKUP_NAME}..."
    mv "$I3_DIR/config" "$I3_DIR/${BACKUP_NAME}"
fi

# ==========================================
# 2.5. 実行時状態ファイルの保護
# 各設定ツールが保存する状態ファイルは配布物と分離し、
# アーカイブ展開で上書きされないよう退避 -> 復元する
# ==========================================
PRESERVE_FILES=(
    "autostart.conf" "terminal.conf" "keyboard.conf" "wallpaper.conf"
    "power.conf" "display.conf" "current_theme" "lockscreen.png"
    "battery.conf"
    ".lock_meta" ".brightness_boost" ".brightness_val" "i3status-active.conf"
)
PRESERVE_DIR=$(mktemp -d)
for f in "${PRESERVE_FILES[@]}"; do
    if [ -e "$I3_DIR/$f" ] || [ -L "$I3_DIR/$f" ]; then
        cp -a "$I3_DIR/$f" "$PRESERVE_DIR/$f"
    fi
done

# ==========================================
# 3. GitHubから最新の設定ファイルをダウンロード (アーカイブ一括取得)
# ==========================================
ARCHIVE_URL="https://github.com/${GITHUB_USER}/${REPO_NAME}/archive/refs/heads/${BRANCH}.tar.gz"
echo "⬇️ Downloading latest repository archive from GitHub..."

TEMP_TAR=$(mktemp 2>/dev/null || echo "/tmp/i3_archive.tar.gz")
curl -fsSL "$ARCHIVE_URL" -o "$TEMP_TAR"
tar -xzf "$TEMP_TAR" --strip-components=1 -C "$I3_DIR"
rm -f "$TEMP_TAR"

# 退避した実行時状態ファイルを復元 (既存の設定を優先する)
for f in "${PRESERVE_FILES[@]}"; do
    if [ -e "$PRESERVE_DIR/$f" ] || [ -L "$PRESERVE_DIR/$f" ]; then
        cp -a "$PRESERVE_DIR/$f" "$I3_DIR/$f"
    fi
done
rm -rf "$PRESERVE_DIR"

chmod +x "$I3_DIR"/*.sh 2>/dev/null || true

# i3status-active.conf が無い場合はデフォルト(通常版)へのリンクを作成
if [ ! -e "$I3_DIR/i3status-active.conf" ]; then
    ln -sf "$I3_DIR/i3status.conf" "$I3_DIR/i3status-active.conf"
fi

# コマンドとしてどこからでも呼び出せるように ~/.local/bin にシンボリックリンクを作成
# ※単体配布 (curl | bash) のため共通化できない。リンク一覧と PRESERVE_FILES は
#   update.sh 側と同一に保つこと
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

# ==========================================
# 4. 完了処理
# ==========================================
echo "✅ Setup Complete!"
echo "💡 今後、設定を最新にアップデートしたい場合は以下の方法が使えます:"
echo "   ・ショートカット: Super + Shift + u"
echo "   ・コマンド: i3-config-update または ~/.config/i3/update.sh"
echo "   ・ワンライナー: curl -fsSL ${RAW_URL}/update.sh | bash"

# i3が既に起動している場合は、設定を適用するため再起動する
if command -v i3-msg &> /dev/null && pgrep -x i3 > /dev/null; then
    echo "🔄 Restarting i3 to apply changes..."
    i3-msg restart
else
    echo "🎉 Please log out and log back in, selecting i3 as your window manager."
fi