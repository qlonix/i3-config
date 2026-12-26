#!/bin/bash

# ==========================================
# i3wm バッテリー充電上限設定ツール (ncurses / dialog)
# 標準の充電上限と Sony / VAIO のいたわり充電に対応
# ==========================================

CONF_DIR="$HOME/.config/i3"
BATTERY_CONF="$CONF_DIR/battery.conf"
SYS_ROOT="${I3_BATTERY_SYSFS_ROOT:-/sys}"
SUPPLY="$SYS_ROOT/class/power_supply"
SONY_FILE="$SYS_ROOT/devices/platform/sony-laptop/battery_care_limiter"
VAIO_DEST="/usr/local/lib/i3-battery-setup/vaio-charge"
HELPER="${I3_BATTERY_VAIO_HELPER:-$VAIO_DEST}"
SUDOERS_FILE="/etc/sudoers.d/i3-battery-setup"

# ==========================================
# 設定の保存・読み込み
# ==========================================
quote_conf_value() {
    local v="$1"
    printf "'%s'" "${v//\'/\'\\\'\'}"
}

save_config() {
    mkdir -p "$CONF_DIR" || return 1
    printf 'CHARGE_LIMIT=%s\nCHARGE_INTERFACE=%s\n' \
        "$(quote_conf_value "$1")" "$(quote_conf_value "$interface")" > "$BATTERY_CONF"
}

load_config() {
    local key value
    CHARGE_LIMIT=""
    CHARGE_INTERFACE=""
    [ -f "$BATTERY_CONF" ] || return 1
    # 起動時に設定ファイルをシェルとして実行しない
    while IFS='=' read -r key value || [ -n "$key" ]; do
        if [[ "$value" == \'*\' ]]; then
            value="${value:1:-1}"
        fi
        case "$key" in
            CHARGE_LIMIT) CHARGE_LIMIT="$value" ;;
            CHARGE_INTERFACE) CHARGE_INTERFACE="$value" ;;
        esac
    done < "$BATTERY_CONF"
    valid_limit "$CHARGE_INTERFACE" "$CHARGE_LIMIT"
}

valid_limit() {
    case "$1" in
        standard) [[ "$2" =~ ^([5-9][0-9]|100)$ ]] ;;
        sony|vaio) [[ "$2" =~ ^(0|50|80)$ ]] ;;
        *) return 1 ;;
    esac
}

# ==========================================
# インターフェースの検出・適用
# ==========================================
has_vaio() {
    local device
    for device in "$SYS_ROOT"/bus/acpi/devices/VAI0001*; do
        [ -e "$device" ] && return 0
    done
    return 1
}

detect_interface() {
    local file
    standard_file=""
    for file in "$SUPPLY"/BAT*/charge_control_end_threshold; do
        [ -f "$file" ] || continue
        standard_file="$file"
        break
    done

    interface=""
    limit_file=""
    if [ -n "$standard_file" ] && { [ "$1" != sony ] || [ ! -f "$SONY_FILE" ]; }; then
        interface=standard
        limit_file="$standard_file"
    elif [ -f "$SONY_FILE" ]; then
        interface=sony
        limit_file="$SONY_FILE"
    elif has_vaio; then
        interface=vaio
        limit_file="$HELPER"
    fi
}

format_limit() {
    if [[ "$1" = sony || "$1" = vaio ]] && [ "$2" = 0 ]; then
        echo "0 (無制限)"
    else
        echo "$2%"
    fi
}

show_status() {
    local current
    if [ -z "$interface" ]; then
        echo "インターフェース: 未検出"
        return
    fi
    echo "インターフェース: $interface (${limit_file##*/})"
    if [ "$interface" = vaio ]; then
        if [ ! -x "$HELPER" ]; then
            echo "ヘルパー: 未設置"
            return
        fi
        echo "ヘルパー: 設置済み"
        if ! current=$(sudo -n "$HELPER" status 2>/dev/null); then
            if [ "$1" != status ]; then
                echo "現在値: 不明 (パスワード未入力)"
                return
            fi
            current=$(sudo "$HELPER" status) || current=
        fi
        if valid_limit vaio "$current"; then
            echo "現在値: $(format_limit vaio "$current")"
        else
            echo "現在値: 読み取り失敗"
        fi
    elif current=$(cat "$limit_file" 2>/dev/null); then
        echo "現在値: $(format_limit "$interface" "$current")"
    else
        echo "現在値: 読み取り失敗"
    fi
}

write_limit() {
    local value="$1"
    local -a options=()
    valid_limit "$interface" "$value" || return 1
    [ "$2" = apply ] && options=(-n)
    if [ "$interface" = vaio ]; then
        [ -x "$HELPER" ] || return 1
        sudo "${options[@]}" "$HELPER" "$value"
        return
    fi
    [ -f "$limit_file" ] || return 1
    if [ -w "$limit_file" ]; then
        printf '%s\n' "$value" > "$limit_file" || return 1
    else
        printf '%s\n' "$value" | sudo "${options[@]}" tee "$limit_file" >/dev/null || return 1
    fi
    [ "$(cat "$limit_file")" = "$value" ]
}

apply_settings() {
    load_config || return
    detect_interface "$CHARGE_INTERFACE"
    # 別の方式に切り替わった場合も、書き込み先の許容値を確認する
    write_limit "$CHARGE_LIMIT" apply
}

# ==========================================
# 未検出時の診断
# ==========================================
show_diag() {
    local key bat
    for key in sys_vendor product_name; do
        printf '%s: ' "$key"
        cat "$SYS_ROOT/devices/virtual/dmi/id/$key" 2>/dev/null || echo "不明"
    done
    echo "uname -r: $(uname -r)"
    echo "--- lsmod (sony) ---"
    lsmod 2>/dev/null | grep -i sony || echo "該当なし (または lsmod なし)"
    echo "--- $SYS_ROOT/devices/platform ---"
    ls -1 "$SYS_ROOT/devices/platform" 2>/dev/null || echo "なし"
    echo "--- $SYS_ROOT/bus/acpi/devices (SNY) ---"
    ls -1 "$SYS_ROOT/bus/acpi/devices" 2>/dev/null | grep SNY || echo "なし"
    has_vaio && echo "VAI0001: あり" || echo "VAI0001: なし"
    [ -x "$HELPER" ] && echo "$HELPER: あり" || echo "$HELPER: なし"
    if [ -e /proc/acpi/call ]; then
        echo "/proc/acpi/call: あり"
    else
        echo "/proc/acpi/call: なし"
        if has_vaio; then
            echo "acpi-call-dkms のインストールと sudo modprobe acpi_call が必要です。"
        fi
    fi
    echo "--- $SUPPLY ---"
    ls -1 "$SUPPLY" 2>/dev/null || echo "なし"
    for bat in "$SUPPLY"/BAT*; do
        [ -d "$bat" ] || continue
        echo "${bat##*/} の charge_control_*:"
        ls -1d "$bat"/charge_control_* 2>/dev/null || echo "なし"
    done
    if [ -f "$SONY_FILE" ]; then
        echo "$SONY_FILE: あり"
    else
        echo "$SONY_FILE: なし"
    fi
}

case "$1" in
    apply) apply_settings &>/dev/null; exit 0 ;;
    diag) show_diag; exit 0 ;;
    status) detect_interface; show_status status; exit 0 ;;
    "") ;;
    *) echo "使い方: $0 [apply|diag|status]" >&2; exit 1 ;;
esac

# 端末なしで起動された場合は対話モードだけターミナルで再実行
if [ ! -t 0 ] && [ -n "$DISPLAY" ]; then
    if command -v i3-sensible-terminal &>/dev/null; then
        exec i3-sensible-terminal -e "$0"
    elif command -v x-terminal-emulator &>/dev/null; then
        exec x-terminal-emulator -e "$0"
    fi
fi

# ==========================================
# dialog UI と CLI フォールバック
# ==========================================
use_dialog=false
command -v dialog &>/dev/null && use_dialog=true

message() {
    if $use_dialog; then
        dialog --title "$1" --msgbox "$2" 0 0
    else
        printf '%s\n%s\n' "$1" "$2"
    fi
}

input_limit() {
    local prompt="充電上限を 50〜100 の整数で入力してください。"
    while true; do
        if $use_dialog; then
            value=$(dialog --stdout --title "数値直接入力" --inputbox "$prompt" 8 60) || return 1
        else
            IFS= read -r -p "$prompt " value || return 1
        fi
        valid_limit standard "$value" && return 0
        message "入力エラー" "$prompt"
    done
}

install_vaio_helper() {
    local script source_file notice answer
    if [ "$HELPER" != "$VAIO_DEST" ] || ! script=$(readlink -f -- "$0"); then
        message "エラー" "ヘルパーのパスを安全に確認できません。"
        return
    fi
    source_file="${script%/*}/i3-battery-vaio-helper.sh"
    [ -f "$source_file" ] || { message "エラー" "$source_file がありません。"; return; }
    notice="$source_file を root 所有で $HELPER に設置します。
充電上限の設定時には sudo パスワードの入力が必要です。
設定値は EC に残るため、ログイン時の自動適用は行いません。"
    if [ ! -e /proc/acpi/call ]; then
        notice+=$'\n\nacpi-call-dkms のインストールと sudo modprobe acpi_call が必要です。'
    fi
    if $use_dialog; then
        dialog --defaultno --title "VAIO用ヘルパーの設置" --yesno "$notice

設置しますか？" 0 0 || return
    else
        message "VAIO用ヘルパーの設置" "$notice"
        read -r -p "設置しますか？ [y/N] " answer || return
        [[ "$answer" =~ ^[yY]$ ]] || return
    fi
    if sudo install -D -o root -g root -m 755 "$source_file" "$HELPER"; then
        message "完了" "VAIO用ヘルパーを設置しました。"
    else
        message "エラー" "VAIO用ヘルパーの設置に失敗しました。"
    fi
}

# ==========================================
# 起動時自動適用の sudoers 設定
# ==========================================
install_sudoers() (
    local tmp
    # root 所有の非公開ディレクトリ内で検証し、完成したファイルだけを公開する
    tmp=$(sudo mktemp -d /etc/sudoers.d/.i3-battery.XXXXXXXX) || exit 1
    [[ "$tmp" == /etc/sudoers.d/.i3-battery.???????? ]] || exit 1
    trap 'sudo rm -f "$tmp/rule" "$tmp/ready"; sudo rmdir "$tmp"' EXIT
    printf '%s\n' "$1" | sudo tee "$tmp/rule" >/dev/null || exit 1
    sudo visudo -cf "$tmp/rule" || exit 1
    sudo install -m 440 "$tmp/rule" "$tmp/ready" || exit 1
    sudo mv -fT "$tmp/ready" "$SUDOERS_FILE"
)

setup_sudoers() {
    local user tee_path rule answer
    user=$(id -un)
    if [[ ! "$user" =~ ^[a-zA-Z_][a-zA-Z0-9_-]*$ ]]; then
        message "エラー" "ユーザー名を安全に確認できません。"
        return
    fi
    tee_path=$(type -P tee)
    # 差し替え可能なテスト用パスや sudoers の特殊文字を許可しない
    if [ "$SYS_ROOT" != /sys ] ||
        [[ "$tee_path" != /usr/bin/tee && "$tee_path" != /bin/tee ]] ||
        [[ -n "$standard_file" && ! "$standard_file" =~ ^/sys/class/power_supply/BAT[a-zA-Z0-9_-]*/charge_control_end_threshold$ ]]; then
        message "エラー" "ユーザー名またはパスを安全に確認できないため、sudoers を変更しません。"
        return
    fi
    rule="$user ALL=(root) NOPASSWD: $tee_path $limit_file"
    # 両方式が存在する場合は、後で切り替えても自動適用が効くよう両方許可する
    if [ "$interface" = standard ] && [ -f "$SONY_FILE" ]; then
        rule+=", $tee_path $SONY_FILE"
    elif [ "$interface" = sony ] && [ -n "$standard_file" ]; then
        rule+=", $tee_path $standard_file"
    fi
    message "起動時自動適用" "次の設定で $SUDOERS_FILE を作成または上書きします。
対象ファイルへの tee による書き込みをパスワードなしで許可します。

$rule" || return
    if $use_dialog; then
        dialog --defaultno --title "確認" --yesno "sudoers を変更しますか？" 7 48 || return
    else
        read -r -p "sudoers を変更しますか？ [y/N] " answer || return
        [[ "$answer" =~ ^[yY]$ ]] || return
    fi
    if install_sudoers "$rule"; then
        message "完了" "起動時自動適用の sudoers を設定しました。"
    else
        message "エラー" "sudoers の検証または配置に失敗しました。"
    fi
}

# ==========================================
# メインメニュー
# ==========================================
select_action() {
    local title="バッテリー充電上限設定" summary saved="なし"
    local -a items=()
    detect_interface
    if load_config; then
        saved="$(format_limit "$CHARGE_INTERFACE" "$CHARGE_LIMIT") ($CHARGE_INTERFACE)"
    fi
    summary="$(show_status)
保存済み設定値: $saved"
    case "$interface" in
        standard)
            items=(60 "60%" 70 "70%" 80 "80%" 90 "90%" 100 "100%" input "数値直接入力")
            ;;
        vaio)
            if [ -x "$HELPER" ]; then
                items=(50 "50%" 80 "80%" 0 "無制限")
                items+=(helper "VAIO用ヘルパーの再設置 (設置済み)")
            else
                items+=(helper "VAIO用ヘルパーの設置")
            fi
            items+=(diag "診断情報を表示")
            ;;
        sony) items=(50 "50%" 80 "80%" 0 "無制限") ;;
        "") items=(diag "診断情報を表示" load "sony-laptop モジュールの読み込みを試す") ;;
    esac
    if [[ "$interface" = standard || "$interface" = sony ]]; then
        items+=(sudoers "起動時自動適用の sudoers 設定")
    fi
    items+=(q "終了")
    if $use_dialog; then
        choice=$(dialog --clear --stdout --title "$title" --menu "$summary" 19 70 8 "${items[@]}")
    else
        printf '=== %s ===\n%s\n' "$title" "$summary"
        printf '%s) %s\n' "${items[@]}"
        read -r -p "項目を選択: " choice
    fi
}

show_menu() {
    local choice value
    while select_action; do
        case "$choice" in
            q) break ;;
            diag)
                if $use_dialog; then
                    show_diag | dialog --title "診断情報" --programbox 20 72
                else
                    show_diag
                fi
                continue ;;
            load)
                if ! sudo modprobe sony-laptop; then
                    message "エラー" "sony-laptop を読み込めませんでした。"
                else
                    detect_interface
                    message "再検出結果" "$(show_status)"
                fi
                continue ;;
            helper)
                [ "$interface" = vaio ] && install_vaio_helper
                continue ;;
            sudoers)
                [[ "$interface" = standard || "$interface" = sony ]] && setup_sudoers
                continue ;;
            input)
                [ "$interface" = standard ] && input_limit || continue ;;
            *) value="$choice" ;;
        esac
        if ! valid_limit "$interface" "$value"; then
            message "入力エラー" "有効な項目を選択してください。"
        elif ! write_limit "$value"; then
            message "エラー" "充電上限の書き込みまたは読み戻し確認に失敗しました。"
        elif ! save_config "$value"; then
            message "エラー" "充電上限を変更しましたが、設定を保存できませんでした。"
        else
            message "設定完了" "充電上限を $(format_limit "$interface" "$value") に設定し、保存しました。"
        fi
    done
}

show_menu
