#!/usr/bin/env bash
# Remove the ELAN TOD package and restore the pre-install fprint database.
set -euo pipefail

root=$(cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
if (( EUID == 0 )); then
    echo '请以普通用户运行；脚本会在需要时调用 sudo。' >&2
    exit 2
fi

backup=${1:-}
if [[ -z $backup && -f "$root/backups/last-pre-tod-backup" ]]; then
    backup=$(cat "$root/backups/last-pre-tod-backup")
fi
if [[ -z $backup ]]; then
    backup=$(ls -1t /var/backups/fprint-before-tod-*.tar 2>/dev/null | head -1 || true)
fi
if [[ -z $backup || ! -f $backup ]]; then
    echo '找不到安装前的 /var/lib/fprint 备份，拒绝回滚。' >&2
    echo '请传入安装脚本输出的 /var/backups/fprint-before-tod-*.tar。' >&2
    exit 1
fi
case $backup in
    /var/backups/fprint-before-tod-*.tar) ;;
    *)
        echo "拒绝使用非安装前备份路径：$backup" >&2
        exit 2
        ;;
esac
if ! sudo tar -tf "$backup" | grep '^fprint/' >/dev/null; then
    echo "备份内容不包含 fprint/：$backup" >&2
    exit 2
fi

sudo -v
timestamp=$(date +%Y%m%d-%H%M%S)
current_backup="/var/backups/fprint-before-rollback-$timestamp.tar"
sudo mkdir -p /var/backups
sudo systemctl stop fprintd.service || true
if [[ -d /var/lib/fprint ]]; then
    sudo tar -C /var/lib -cf "$current_backup" fprint
    sudo chmod 600 "$current_backup"
    echo "已保存当前指纹数据库到 $current_backup"
fi
if dpkg -s libfprint-2-tod1-elan >/dev/null 2>&1; then
    sudo apt-get remove -y libfprint-2-tod1-elan
fi
# Replace the database as a whole; extracting over it would leave new TOD
# driver directories behind and would not be an exact rollback.
sudo rm -rf -- /var/lib/fprint
sudo tar -C /var/lib -xf "$backup"
echo "已恢复安装前指纹数据库：$backup"
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=usb --attr-match=idVendor=04f3 --attr-match=idProduct=0c4b || true
sudo systemctl start fprintd.service
echo '回滚完成。当前包版本：'
dpkg-query -W -f='${Package} ${Version}\n' libfprint-2-2 libfprint-2-tod1 2>/dev/null || true
if dpkg -s libfprint-2-tod1-elan >/dev/null 2>&1; then
    echo '警告：libfprint-2-tod1-elan 仍然存在。' >&2
fi
fprintd-list "$USER" || true
echo '注意：通用 elan 驱动在这些 04f3:0c4b 设备上并不可靠；回滚用于恢复系统原状。'
