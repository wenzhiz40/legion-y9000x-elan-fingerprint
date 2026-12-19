#!/usr/bin/env bash
# Enroll right-index-finger with the installed ELAN TOD driver.
set -euo pipefail

root=$(cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
if ! dpkg -s libfprint-2-tod1-elan >/dev/null 2>&1; then
    echo '系统尚未安装 libfprint-2-tod1-elan，请先运行 scripts/install-tod-system.sh。' >&2
    exit 1
fi
if ! command -v fprintd-enroll >/dev/null 2>&1; then
    echo '找不到 fprintd-enroll。' >&2
    exit 1
fi
listing=$(fprintd-list "$USER" 2>&1 || true)
if ! grep -q 'ELAN Fingerprint Sensor' <<<"$listing"; then
    echo 'fprintd 当前没有使用 TOD 驱动：' >&2
    printf '%s\n' "$listing" >&2
    exit 1
fi
echo '当前指纹记录：'
printf '%s\n' "$listing"
if grep -q 'right-index-finger' <<<"$listing"; then
    echo '已有 right-index-finger 记录；继续会把该手指的模板替换为本次重新录入的模板。'
fi
read -r -p '确认开始录入右食指，请输入 yes：' answer
[[ $answer == yes ]] || { echo '已取消。'; exit 1; }

timestamp=$(date +%Y%m%d-%H%M%S)
log="$root/logs/system-tod-enroll-$timestamp.log"
mkdir -p "$root/logs"
umask 077
echo '录入期间请按终端提示放置右食指指腹，尽量完整覆盖电源键。'
echo '不要中途离开；长时间等待可能导致读头保护。'
echo "完整日志：$log"
set +e
LC_ALL=C fprintd-enroll -f right-index-finger 2>&1 | tee "$log"
status=${PIPESTATUS[0]}
set -e
if (( status != 0 )); then
    echo "fprintd 录入命令未成功（status=$status）。" >&2
    exit 1
fi
echo
echo '录入后 fprintd-list：'
fprintd-list "$USER" 2>&1 | tee -a "$log"
echo '如果列表中出现 right-index-finger，请运行 scripts/verify-system-tod.sh。'
