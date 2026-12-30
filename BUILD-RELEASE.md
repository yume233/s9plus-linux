# SM-G9650 本地发行版构建

当前为开发预览。构建脚本只在电脑生成文件，默认输出的两个 LAB-LOCKED 包会在接触手机分区前退出。**不要刷入裸 boot、ext4、源码 ZIP 或实验 ZIP。** 只读脚本已在[真机 TWRP](TWRP-CHECK.md)通过 ADB 执行，尚未验证图形界面刷包。

## 公开与私有文件

Git 只跟踪源代码、文档、音频路由规则和测试。通过 git archive 导出公开源码。不要压缩整个工作目录上传。私有输入放在 .local/inputs，下列均来自同一台设备的已提取材料。

```text
backups/boot.img                     原厂 Android v0 boot 模板，64 MiB
backups/stock_fdt.dtb                该机实测设备树
wsl-assets/dual-initramfs/bin/busybox 已核验的静态 ARM64 BusyBox
firmware/perpetua_fw/audio/          adsp.mbn、adspr.jsn、adspua.jsn、regulatory.db、regulatory.db.p7s
firmware/perpetua_fw/image/          a630_zap、slpi、ipa_fws 的 mdt 和 bXX 分段
firmware/perpetua_fw/vendor_fw/      a630_gmu.bin、a630_sqe.fw
firmware/perpetua_fw/wifi/           bcmdhd_sta.bin_b2、bcmdhd_clm.blob、nvram.txt_murata_r020_b2
```

固件程序自动将已提取的三星文件转换为 Linux 加载布局。目前只覆盖参考机的 Murata B2 r020 组合，未实现 Odin AP、CP 或 super.img 自动解包。使用前应从可信的本机备份核对输入哈希。不要把别人的 boot 模板、无线校准、设备备份或初始密码放进发布附件。

## 运行顺序

1. 在 Windows 仓库根目录运行 `./tools/fetch.ps1`。下载固定版本的 Ubuntu Base 24.04.5 ARM64 与 Denial 0.7.14-1、Flutter 引擎并核验哈希。可将同哈希文件放入 .local 缓存。Ubuntu 依赖来自签名的 noble、updates 和 security 仓库，随时间变化。每次构建保留 packages.tsv。
2. 在 Linux 原生文件系统上按 README 构建内核，使用新的输出目录。也可使用已核验的上游同提交源码归档，按 build.sh 应用补丁和 overlay，保留 linux、build、stage 目录。内核构建参数为 LLVM=1 ARCH=arm64 LOCALVERSION=+s9。
3. 在专用 Linux 或 WSL2 构建环境安装静态 qemu-aarch64、openssl、e2fsprogs、kmod、Python 3、unzip、shadow 用户管理工具、util-linux。以下以 root 运行，工作目录为本仓库。用新的 Linux 临时目录保存用户和文件权限。rootfs.sh 会在需要时临时注册 ARM64 binfmt，退出时注销，使用独立挂载命名空间。只用可信输入。

```bash
set -eu
work=$(mktemp -d)
kernel="$HOME/s9plus-build-01"
bash tools/rootfs.sh "$work/base" .local "$(command -v qemu-aarch64)"
cp -a "$work/base" "$work/system"
bash tools/assemble.sh "$kernel" "$work/system" .local/inputs "$work/release" "$work/initial-password"
(cd "$work/release" && sha256sum -c SHA256SUMS)
python3 tests/test_recovery.py -v
python3 make_check.py
```

组装脚本会修改传入的 system 副本。重试请创建新副本、新输出目录与新密码文件。输出包含带本机附加 DTB 的 boot.img、无免认证救援终端的 initramfs、3 GiB ext4、模块更新 ZIP、完整安装 ZIP 和校验清单。镜像和安装包均为机器专用私有文件。不要公开密码或用同一个镜像部署多台手机。

## 首次使用的设计

设备树设置 USB peripheral。系统在 initramfs 与系统阶段通过 USB 2.0 IAD 复合设备描述符暴露 CDC-ACM 串口登录（`VID 0x1d6b / PID 0x0104`，序列号 `s9linux-acm`，Windows 原生 `usbser.sys` 免驱枚举），波特率 115200 8N1。默认用户为 `mobile`，默认初始密码为 `s9-denial-love`（可在执行 `tools/assemble.sh` 前通过环境变量 `S9_INITIAL_PASSWORD` 覆盖，并同时写入输出密码文件；不再强制首次修改密码，方便首次直接拉起图形会话，联网后建议自行使用 `passwd` 修改）。未默认开启 SSH 或免认证救援终端。

首次开机由 `s9-desktop.service` 在 `tty1` 自动启动 Denial Mobile 0.7.14 触控桌面。根文件系统预配置简体中文区域（`zh_CN.UTF-8`）、`Asia/Shanghai` 时区、`Noto CJK SC` 中文字体族，以及基于 Ubuntu 24.04 官方 `fcitx5` 源码在构建期通过 [tools/patch_fcitx5_waylandim.sh](tools/patch_fcitx5_waylandim.sh) 现场修补编译的 `libwaylandim.so`（保持 Denial 默认 `automation.protocols=false` 限制的同时完成 `fcitx5` 拼音与 Denial 屏幕键盘桥接），由用户级 `fcitx5.service` 随图形会话自动拉起。

本版包含基本桌面、中文环境与拼音输入法、NetworkManager、Mesa、PipeWire、音频配置及内核驱动，未捆绑 Docker、Droidloom、GApps、Firefox 或参考机的充电阈值服务。启动参数仍有 `nokaslr`。请以[实机验证记录](TWRP-CHECK.md)为准，不要把旧参考机的扩展软件范围套用到干净镜像。

## 真机验证前的停止条件

- 先用独立 CHECK-ONLY ZIP 获取 Recovery 报告。记录型号、内核命令行型号匹配结果、TWRP 版本、bootloader、分区扇区数和外置 SD 挂载布局。缺任何一项都不启用写入。
- 内部构建器仅在指定设备配置时才允许生成非实验包。配置字段为 loader、twrp、sectors 和 previous，最后一项为该设备当前完整 boot 分区的 SHA-256。不得猜测或照抄其他设备的值。当前没有批准的硬件配置。校验是本地完整性检查，尚未部署维护者签名验证。
- 首刷需要离机完整数据备份、原厂恢复材料、可恢复的 TWRP、外置 SD 或经过验证的 USB 内存安装路径，以及独立清空确认。系统会覆盖 userdata 和 boot，不能保留 Android 或恢复个人数据。确认文件仅用于防误触，不能替代备份。更新仅支持已标记的 Linux 根和不同的模块版本。同名 7.4.0+s9 不允许覆盖。
- 安装器遇错停在 Recovery，无法自动恢复已覆盖的 userdata。刷回旧 boot 只恢复启动分区。必须先在备用机验证整套恢复、断电恢复和不同容量，再准备有签名的公开包。
- 测试使用普通临时文件，覆盖载荷检查、读回、拒绝损坏载荷和恢复旧 boot。未模拟真实 UFS、分区挂载、TWRP applet 兼容性、断电、显示或调制解调器。
