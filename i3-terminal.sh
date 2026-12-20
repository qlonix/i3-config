#!/bin/bash

# ==========================================
# ターミナル起動ラッパー ($mod+Return 用)
# tmux が使える環境では tmux を起動する
# (既存セッションがあればそちらに接続し、無ければ左右分割の2ペインで新規作成)
# ターミナル自体は terminal.conf の $term (デフォルトアプリ設定) に従う
# ==========================================

TERM_CONF="$HOME/.config/i3/terminal.conf"
TERM_CMD="i3-sensible-terminal"

if [ -f "$TERM_CONF" ]; then
    t=$(sed -n 's/^set[[:space:]][[:space:]]*\$term[[:space:]][[:space:]]*//p' "$TERM_CONF" | head -n 1)
    if [ -n "$t" ]; then
        TERM_CMD="$t"
    fi
fi

# tmux が無ければ通常のターミナルを起動
# (TERM_CMD は引数付きの可能性もあるため、意図的に単語分割して展開する)
if ! command -v tmux >/dev/null 2>&1; then
    exec $TERM_CMD
fi

if tmux has-session 2>/dev/null; then
    # 既存セッションがあればそちらに接続する (直近に使ったセッション)
    TMUX_CMD=(tmux attach-session)
else
    # 無ければ左右分割の2ペインで開始し、フォーカスは左ペインに置く
    TMUX_CMD=(tmux new-session \; split-window -h \; select-pane -L)
fi

# コマンド実行フラグはターミナルごとに異なる
case "$(basename "${TERM_CMD%% *}")" in
    gnome-terminal)
        exec $TERM_CMD -- "${TMUX_CMD[@]}"
        ;;
    wezterm)
        exec $TERM_CMD start -- "${TMUX_CMD[@]}"
        ;;
    foot)
        exec $TERM_CMD "${TMUX_CMD[@]}"
        ;;
    *)
        exec $TERM_CMD -e "${TMUX_CMD[@]}"
        ;;
esac
