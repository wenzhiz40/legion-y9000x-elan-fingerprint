#!/usr/bin/env bash
# Install the ELAN TOD plugin validated for the Lenovo Legion Y9000X (82TF).
#
# The proprietary ELAN plugin is not redistributed in this repository. The
# script downloads the exact Ubuntu PPA package after confirmation, verifies
# its SHA256, backs up /var/lib/fprint, and installs only that package.
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: install-tod-system.sh [--deb PATH] [--check]

  --deb PATH   Use a previously downloaded PPA .deb instead of downloading it.
  --check      Download/verify the package and check prerequisites, but do not
               install anything or call sudo.
EOF
}

root=$(cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"

if (( EUID == 0 )); then
    echo '请以普通用户运行；脚本会在需要时调用 sudo。' >&2
    exit 2
fi

deb=${DEB_PATH:-}
check_only=0
while (( $# )); do
    case $1 in
        --deb)
            [[ $# -ge 2 ]] || { usage >&2; exit 2; }
            deb=$2
            shift 2
            ;;
        --check)
            check_only=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            usage >&2
            exit 2
            ;;
    esac
done

package='libfprint-2-tod1-elan'
want_version='0.1.0+2404-0ubuntu1'
deb_name="libfprint-2-tod1-elan_${want_version}_amd64.deb"
deb_url="https://ppa.launchpadcontent.net/libfprint-tod1-group/ppa/ubuntu/pool/main/libf/libfprint-2-tod1-elan/${deb_name}"
deb_sha='afe73627b6bc30bcd9a69bd6bb036a59760f539fa03f5f72b382d997d6790292'
plugin_path='/usr/lib/x86_64-linux-gnu/libfprint-2/tod-1/libfprint-2-tod1-elan-0c4b-0.1.0.so'
plugin_sha='9f8e118a16f6e6ffbd28a4561a2fb47b1794e70eefc603853362c8a2e3042d13'

dependency_error=0
for pkg in libfprint-2-2 libfprint-2-tod1 fprintd libpam-fprintd; do
    if ! dpkg -s "$pkg" >/dev/null 2>&1; then
        echo "缺少依赖包：$pkg" >&2
        dependency_error=1
    fi
done
if (( dependency_error )); then
    echo '请先安装 Ubuntu 的指纹栈：' >&2
    echo '  sudo apt-get install libfprint-2-tod1 fprintd libpam-fprintd' >&2
    exit 2
fi
libfprint_version=$(dpkg-query -W -f='${Version}' libfprint-2-2 2>/dev/null || true)
if [[ $libfprint_version != *+tod1* ]]; then
    echo '当前 libfprint-2-2 不是带 TOD 支持的 +tod1 版本，拒绝安装。' >&2
    exit 2
fi
if [[ "$(dpkg --print-architecture)" != amd64 ]]; then
    echo '此包仅提供 amd64 插件。' >&2
    exit 2
fi
if ! command -v fprintd-list >/dev/null 2>&1; then
    echo '找不到 fprintd-list，请先安装 fprintd。' >&2
    exit 2
fi
if ! command -v lsusb >/dev/null 2>&1; then
    echo '找不到 lsusb，请先安装 usbutils。' >&2
    exit 2
fi
if ! lsusb -d 04f3:0c4b >/dev/null 2>&1; then
    echo '未检测到 ELAN 04f3:0c4b；请确认读头已连接。' >&2
    exit 2
fi
if dpkg -s "$package" >/dev/null 2>&1; then
    echo "$package 已经安装；不会重复安装。" >&2
    exit 2
fi

if [[ -z $deb && -f "$root/vendor/$deb_name" ]]; then
    deb="$root/vendor/$deb_name"
fi
if [[ -z $deb ]]; then
    cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/legion-y9000x-elan-fingerprint"
    deb="$cache_dir/$deb_name"
    if [[ ! -f $deb ]]; then
        command -v curl >/dev/null 2>&1 || {
            echo '需要 curl 下载 PPA 安装包；也可以使用 --deb PATH。' >&2
            exit 2
        }
        echo 'ELAN TOD 插件是 ELAN 的私有二进制软件，本仓库不包含它。'
        echo '将从 Ubuntu PPA 下载下面这个固定版本的软件包：'
        echo "  $deb_url"
        read -r -p '输入 yes 同意下载并继续：' answer
        [[ $answer == yes ]] || { echo '已取消。'; exit 1; }
        mkdir -p "$cache_dir"
        curl -fL --retry 3 --max-time 180 -o "$deb.part" "$deb_url"
        mv "$deb.part" "$deb"
    fi
fi
if [[ ! -f $deb ]]; then
    echo "找不到安装包：$deb" >&2
    echo '请下载上述 PPA 包后通过 --deb PATH 指定。' >&2
    exit 2
fi
if [[ "$(sha256sum "$deb" | awk '{print $1}')" != "$deb_sha" ]]; then
    echo '安装包 SHA256 与已验证值不一致，拒绝安装。' >&2
    exit 2
fi

if (( check_only )); then
    echo '检查通过：依赖、TOD 版本、设备、安装包 SHA256 均符合要求。'
    echo '未安装任何东西（--check）。'
    exit 0
fi

echo '即将安装 libfprint-2-tod1-elan 0.1.0+2404-0ubuntu1。'
echo '安装前会停止 fprintd，并把 /var/lib/fprint 备份到 root-only 的 /var/backups。'
echo '不会修改 PAM、GNOME 配置或系统 libfprint 包。'
read -r -p '确认安装请输入 yes：' answer
[[ $answer == yes ]] || { echo '已取消。'; exit 1; }

sudo -v
sudo mkdir -p /var/backups
timestamp=$(date +%Y%m%d-%H%M%S)
backup="/var/backups/fprint-before-tod-$timestamp.tar"
finished=0
cleanup() {
    if (( finished == 0 )); then
        sudo systemctl start fprintd.service >/dev/null 2>&1 || true
    fi
}
trap cleanup EXIT

sudo systemctl stop fprintd.service || true
if [[ ! -d /var/lib/fprint ]]; then
    sudo mkdir -p /var/lib/fprint
fi
sudo tar -C /var/lib -cf "$backup" fprint
sudo chmod 600 "$backup"
if ! sudo tar -tf "$backup" | grep '^fprint/' >/dev/null; then
    echo '指纹数据库备份校验失败，拒绝继续安装。' >&2
    exit 3
fi
mkdir -p "$root/backups"
chmod 700 "$root/backups"
printf '%s\n' "$backup" > "$root/backups/last-pre-tod-backup"
chmod 600 "$root/backups/last-pre-tod-backup"
echo "已备份指纹数据库到 $backup"

sudo apt-get install -y --no-install-recommends "$deb"
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=usb --attr-match=idVendor=04f3 --attr-match=idProduct=0c4b || true
sudo systemctl start fprintd.service
finished=1
trap - EXIT

echo '安装完成。当前包版本：'
dpkg-query -W -f='${Package} ${Version}\n' libfprint-2-2 libfprint-2-tod1 libfprint-2-tod1-elan
if [[ ! -f $plugin_path ]]; then
    echo '插件文件不存在；先不要录入。' >&2
    exit 4
fi
if [[ "$(sha256sum "$plugin_path" | awk '{print $1}')" != "$plugin_sha" ]]; then
    echo '系统插件与已验证的 0.1.0 插件二进制不一致；先不要录入。' >&2
    exit 4
fi

echo 'fprintd 当前设备/记录：'
listing=$(fprintd-list "$USER" 2>&1 || true)
printf '%s\n' "$listing"
if ! grep -q 'ELAN Fingerprint Sensor' <<<"$listing"; then
    echo 'TOD 驱动没有接管读头；先不要录入。请把以上输出发给维护者，必要时使用回滚脚本。' >&2
    exit 4
fi

echo '下一步：'
echo "  $root/scripts/enroll-tod-system.sh"
echo "  $root/scripts/verify-system-tod.sh"
echo "回滚：$root/scripts/rollback-tod-system.sh $backup"
