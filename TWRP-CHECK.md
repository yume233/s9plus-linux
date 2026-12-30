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

本地 RC1 镜像包含 orphan_file 和 metadata_csum_seed。考虑到 Recovery 的旧版工具，后续构建禁用这两项，带设备配置的打包也会拒绝旧镜像。已在主机小型 ext4 样本上验证配置和文件系统，尚未用真机工具执行检查或扩容。旧实验包保持锁定。
