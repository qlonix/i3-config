#!/bin/bash

# ==========================================
# i3wm VAIO (VAI0001) 充電上限ヘルパー
# root 所有で設置し、固定の ACPI メソッドだけを呼び出す
# ==========================================

ACPI_CALL_FILE="${I3_BATTERY_ACPI_CALL:-/proc/acpi/call}"
SNCX='\_SB.SNCX'

fail() {
    echo "$1" >&2
    exit 1
}

[ "$#" = 1 ] || fail "使い方: $0 status|50|80|0"
case "$1" in
    status) ;;
    50) param=0x21 ;;
    80) param=0x11 ;;
    0) param=0 ;;
    *) fail "使い方: $0 status|50|80|0" ;;
esac

if [ ! -e "$ACPI_CALL_FILE" ] && [ -z "${I3_BATTERY_ACPI_CALL+x}" ]; then
    modprobe acpi_call
fi
[ -e "$ACPI_CALL_FILE" ] || fail "$ACPI_CALL_FILE がありません。acpi-call-dkms と modprobe acpi_call を確認してください。"

acpi_call() {
    local result
    printf '%s\n' "$1" > "$ACPI_CALL_FILE" || return 1
    result=$(cat "$ACPI_CALL_FILE") || return 1
    [[ "$result" =~ ^0[xX][[:xdigit:]]{1,16}$ ]] || return 1
    echo "$((result))"
}

# FNAV が未初期化なら _INI を一度だけ実行し、再取得して確認する
fnav=$(acpi_call "$SNCX.SN00 0x10") || fail "FNAV の取得に失敗しました。"
if (( fnav == 0 )); then
    acpi_call "$SNCX._INI" >/dev/null || fail "_INI に失敗しました。"
    fnav=$(acpi_call "$SNCX.SN00 0x10") || fail "FNAV の再取得に失敗しました。"
    (( fnav != 0 )) || fail "FNAV が未初期化です。"
fi

# FNNM の位置は機種によって異なるため、利用可能な充電機能を探す
for ((index=0; index<16; index++)); do
    printf -v arg '0x%x' "$((0x20 + index))"
    function_id=$(acpi_call "$SNCX.SN00 $arg") || fail "FNNM の取得に失敗しました。"
    (( function_id == 0x178 && (fnav & (1 << index)) )) && break
done
(( index < 16 )) || fail "充電機能 0x178 が利用できません。"

if [ "$1" != status ]; then
    printf -v arg '0x%x' "$((index | (0x56 << 8) | (param << 16)))"
    acpi_call "$SNCX.SN07 $arg" >/dev/null || fail "充電上限の書き込みに失敗しました。"
fi

# 上位バイトには入力値が残るので、読み戻しには下位バイトだけを使う
printf -v arg '0x%x' "$((index | (0x55 << 8)))"
result=$(acpi_call "$SNCX.SN07 $arg") || fail "充電上限の読み取りに失敗しました。"
value=$((result & 0xff))
if [ "$1" != status ]; then
    (( value == param )) || fail "充電上限の読み戻しが一致しません。"
    exit 0
fi
case "$value" in
    17) echo 80 ;;
    33) echo 50 ;;
    0) echo 0 ;;
    *) printf 'unknown:0x%02X\n' "$value"; exit 1 ;;
esac
