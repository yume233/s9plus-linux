# SM-G9650 USB 安装验证

仅供已备份的开发机。首次安装会覆盖整个 userdata 文件系统及 boot，删除 Android、Linux 用户文件和内置存储内容。新系统不包含原手机的账户、应用和个人数据。不要把本机专用包发给他人。

## 使用条件

- 实机进入受支持的 TWRP，电脑只连接这一部 USB 调试设备，电量至少 60%。接入可稳定供电的 USB 口。
- 电脑使用 Python 3.11 或更高版本、adb 和 zstandard。Recovery 中 /tmp 必须是内存盘，放得下完整 ZIP、校验临时文件和 boot 副本。
- 本地私有包须由可信源码和本机材料组装。核对 bootloader、TWRP、userdata 扇区数及当前 boot 的 SHA-256。保留同目录的 SHA256SUMS。LAB-LOCKED 包只能用于离线测试。
- 先将该机当前完整 boot 备份为 boot.img。对离线且只读的 Linux 根文件系统使用 GNU tar 保留数字 UID/GID、ACL、扩展属性、符号链接、硬链接及稀疏文件，再用 zstd 压缩为 system.tar.zst。备份目录须在电脑上，SHA256SUMS 包含两项，格式为小写 SHA-256、两个空格、文件名。核对设备端与电脑端内容一致。此格式仅适用于已安装 Linux 的机器，不是 Android 加密数据备份方案。
- 使用 tools/verify_backup.py 检查备份的散列和归档完整性。此检查不能代替实际恢复演练。

## 传输与执行

以下示例在仓库根目录运行。将路径替换为本次构建的真实目录。传输命令不会向手机分区写入数据。

```sh
python tools/verify_backup.py .local/rollback
python tools/usb_install.py out/rc3/PRIVATE-INSTALL-WIPES-DATA.zip
```

安装器通过 adb push 把 ZIP 放在 TWRP 的 /tmp/s9-install，核对手机端哈希并检查脚本语法。没有使用需要外置卡的界面刷包或 adb sideload 模式。重启会清空内存盘。

只有明确选择全新安装时，才在第二条命令后添加 --rollback 指向备份目录，并传入 --confirm 参数。确认值为大写 ERASE-SM-G9650- 后跟安装包 SHA-256 的前 12 位小写十六进制字符。确认值只防误操作，不能证明包可信。

程序核验备份，按实际设备号卸载 /sdcard 和 /data，然后通过 TWRP 的 /sbin/sh 执行 ZIP 中的 update-binary。先核验全部载荷，再逐块写入和回读 userdata。通过 ext4 检查、扩容、再次检查、只读挂载验证后才更新 boot。正常结束不自动重启。

## 失败时

停止并保留 Recovery。检查 /tmp/s9-install/install.log、result 和电脑端记录。中断后若数据分区已覆盖，不能只恢复 boot。必须用同一设备配套的备份恢复原文件系统、卷标、权限和模块，再恢复匹配 boot。未经确认不要重复执行首次安装。原始数据备份和初始密码均须离线保管，不能随代码发布。
