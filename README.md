# ELAN 04f3:0c4b 指纹修复（Lenovo Legion Y9000X 82TF）

> 声明：这个方案是为这里描述的问题提出并实施的，并且已经在该机器上成功应用。

## 问题

在 Lenovo Legion Y9000X IAH7（机型 `82TF`）上，Ubuntu 24.04 会把 ELAN
`04f3:0c4b` 指纹传感器交给 libfprint 的通用 `elan` 驱动，并把它当作 swipe
传感器处理。设置中录入有时能完成，但 `fprintd` 验证和 GNOME 锁屏指纹解锁
无法可靠匹配，指纹登录基本不可用。同一硬件在 Windows 下工作正常，说明不是
硬件故障。

设备信息：

- USB：`04f3:0c4b`
- 固件：`0x2511`
- 传感器：`80×80`
- 系统：Ubuntu 24.04

## 方案

改用 ELAN 的 TOD 按压式驱动路径：

- `libfprint-tod`
- `libfprint-2-tod1-elan 0.1.0+2404-0ubuntu1`

Ubuntu 24.04 的 `libfprint` 软件包已经带 TOD 支持。安装这个 ELAN 插件后，
系统会把 `04f3:0c4b` 交给 ELAN 的 press 驱动处理，不再走通用的 swipe/NBIS
路径。系统 `libfprint`、`fprintd` 和 PAM 都没有被替换或修改。

## 应用结果

该方案已在本机安装并成功使用：

- `fprintd-list` 显示 `ELAN Fingerprint Sensor (press)`；
- 重新录入右食指后，`fprintd` 验证通过，GNOME 锁屏可以用右食指解锁；
- 未录入的手指被拒绝；
- PAM 未修改，Unix 密码登录路径保留。

## 使用

要求：Ubuntu 24.04、amd64，已安装 `libfprint-2-tod1`、`fprintd` 和
`libpam-fprintd`，系统 `libfprint-2-2` 为 `+tod1` 版本。

```bash
git clone https://github.com/wenzhiz40/legion-y9000x-elan-fingerprint.git
cd legion-y9000x-elan-fingerprint

# 检查依赖、设备和安装包哈希，不安装
./scripts/install-tod-system.sh --check

# 安装（会提示输入 yes，并询问 sudo 密码）
./scripts/install-tod-system.sh

# 重新录入右食指
./scripts/enroll-tod-system.sh
```

安装脚本会提示并下载固定版本的 ELAN 私有插件包（Ubuntu PPA），核对
SHA256 后安装，并把安装前的 `/var/lib/fprint` 备份到 `/var/backups`。
它不会修改 PAM、GNOME 配置或系统 `libfprint` 包。

## 回退

```bash
./scripts/rollback-tod-system.sh /var/backups/fprint-before-tod-YYYYmmdd-HHMMSS.tar
```

回退脚本会停止 `fprintd`、保存当前指纹数据库、卸载 ELAN TOD 包，并完整
恢复安装前的 `/var/lib/fprint`。

## 仓库内容

- [安装脚本](scripts/install-tod-system.sh)
- [录入脚本](scripts/enroll-tod-system.sh)
- [回退脚本](scripts/rollback-tod-system.sh)

## 注意

- 私有 ELAN 插件不在仓库中。`scripts/install-tod-system.sh` 会提示后从
  Ubuntu PPA 下载固定版本并校验哈希；也可以使用 `--deb PATH` 指定本地包。
- 只在这台 `04f3:0c4b`、固件 `0x2511`、Ubuntu 24.04 的机器上验证和使用过。
  其他机器即使使用相同 PID，也可能有不同的固件或传感器布局，请先备份并
  自行评估风险。
- 仓库不包含原始指纹图像、指纹模板或实验记录。
- 指纹解锁通常不会自动解锁 GNOME login keyring；应用要求解锁 keyring 时，
  使用登录密码即可。
