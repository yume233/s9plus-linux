# SM-G9650 Rev14 实机只读检查

2026-12-30，通过 ADB 将检查 ZIP 内的 update-binary 从标准输入交给 TWRP 的 /sbin/sh 执行。未执行 TWRP 图形界面的 ZIP 安装流程。未挂载、卸载、写入分区或重启。

| 项目 | 实测 |
|---|---|
| 机型 | SM-G9650 / star2qltechn，SDM845，内核命令行型号一致 |
| Recovery | TWRP 3.7.0_9-0，BusyBox 1.22.1，e2fsck 和 resize2fs 1.43.3 |
| Bootloader | G9650ZHU9FZB1 |
| 分区链接目录 | /dev/block/platform/soc/1d84000.ufshc/by-name |
| boot | sda20，131072 个 512 字节扇区，64 MiB。SHA-256 与参考版 #11 一致。 |
| userdata | sda29，487059128 个 512 字节扇区，ext4，已读写挂载至 /data |
| 系统 | Ubuntu 24.04.5，卷标 denial-root，denial-boot-ready 是空文件。已有 7.4.0+ 和 7.4.0+s9 模块目录。 |
| 外置存储 | 未发现 mmc 块设备，/external_sd 未挂载 |

## 结论

检查脚本已识别本机的两层 platform 链接目录。布局通过不代表允许写入。现有安装器要求分区未挂载、外置介质可用和单独的确认。不得将安装包放在待覆盖的分区上。

旧系统缺少 s9linux 卷标及 s9linux-v1 标记，还存在同名模块。UPDATE 不适用。不要改卷标、伪造标记或覆盖原模块来通过检查。应另做保留原系统的迁移测试，使用新的内核版本后缀。首次安装会清除 userdata。

本地 RC1 镜像包含 orphan_file 和 metadata_csum_seed。考虑到 Recovery 的旧版工具，后续构建禁用这两项，带设备配置的打包也会拒绝旧镜像。已在主机小型 ext4 样本上验证配置和文件系统，随后在真机完成了检查和扩容，详见下文。旧实验包保持锁定。

## RC3 真机全新安装记录

SM-G9650 Rev14 同一台设备。先在 TWRP 将原系统只读备份到电脑，离机检查 boot、归档哈希和 105,639 个条目。通过 [USB 内存安装工具](USB-INSTALL.md) 从 TWRP 执行私有 ZIP 的 update-binary。未使用图形界面刷包或 adb sideload。

- 完整安装 ZIP（333 MiB）已通过传输哈希检查。手机内存中的 ext4 样本扩容与完整镜像只读检查通过。
- 48 个 64 MiB 分块写入并回读。实际文件系统从 3 GiB 扩至 60,882,391 个 4096 字节块。两轮 e2fsck 均通过。boot 最终单独回读匹配。
- 重启后 Windows 未枚举 USB ACM，尚未确认桌面和登录。不能据此认定系统可用。请勿对外发布为稳定 ROM。
- 后续版本排查出两处根因：其一，旧版 `usb-login` 未设置完整的 USB 2.0 IAD 描述符（`bcdUSB=0x0200`、`bDeviceClass=0xEF`、`bDeviceSubClass=0x02`、`bDeviceProtocol=0x01`），导致 Windows `usbccgp.sys` 未枚举子接口；其二，`s9-desktop.service` 未启用且 `etc/shadow` 强制首次改密导致 PAM 拒绝自动启动会话。

## RC5 真机全新安装与首启验收记录

2026-12-30，同一台 SM-G9650 Rev14 实机。在保留原始离线备份（`.local/rollback`）的前提下，通过 [USB 内存安装工具](USB-INSTALL.md) 刷入包含 USB IAD 修复、`s9-desktop` 自启动与完整中文环境的 RC5 私有包（`527,920,624` 字节）。

- 刷写与校验：48 个 64 MiB 分块逐块写入与回读通过，ext4 从 3 GiB 扩至 60,882,391 个 4096 字节块（约 229 GiB 可用），两轮 `e2fsck` 通过，64 MiB `boot.img` 回读匹配。
- Windows USB 串口：重启后 Windows 免驱枚举 `USB Composite Device`（`USB\VID_1D6B&PID_0104\S9LINUX-ACM`）及 `USB 串行设备 (COMx)`，串口登录提示为中文（`用户名：` / `密码：`），使用默认账号 `mobile` 直接登录成功，无强制改密阻塞。
- 系统与桌面服务：`Linux 7.4.0+s9` 正常启动，`s9-desktop`、`s9-usb`、`seatd`、`NetworkManager` 全部 `active`，`systemctl --failed` 为 0；`deniald`、`denial-polkit-agent`、`denial-portal` 自动在 `/dev/dri/card1` 与 `renderD128` 上运行；`wlp1s0` Wi-Fi 接口与 `card 0: S9` 音频设备均在线。
- 中文与拼音输入法：`locale` 为 `zh_CN.UTF-8`，时区 `Asia/Shanghai`；`sans-serif` / `serif` / `monospace` 均优先匹配 `Noto Sans/Serif/Mono CJK SC`；用户级 `fcitx5.service` 处于 `active`，D-Bus 上 `org.fcitx.Fcitx5`、`org.fcitx.Fcitx5.VirtualKeyboard`（归属 `deniald`）与 `org.fcitx.Fcitx5.VirtualKeyboardBackend` 均正常注册，默认输入法组包含 `keyboard-us` 与 `pinyin`，日志无虚拟键盘协议限制报错。
- 已知待测项：本机安装链路仍通过 TWRP ADB 内存盘执行，尚未测试 TWRP 图形界面直接刷包、跨设备硬件差异与完整升级/回滚演练，仍定位为开发预览。
