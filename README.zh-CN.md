# S9+ Linux · 国行骁龙版 SM-G9650

[English](README.md) · [安装包设计](INSTALLER.md) · [内核基线](https://github.com/denialwm/linux-perpetua/tree/bdc940b883a5bd2cdf11ffcbb0ca7bb5fea84801)

**当前为源码和本地构建工具开发预览。没有可直接刷入的系统包。** GitHub 的源码 ZIP 不能刷机，CHECK-ONLY 包仅检查布局。

这套移植让三星 Galaxy S9+ 直接运行 ARM64 Linux。参考机为 SM-G9650 Rev14（骁龙 845，设备代号 `star2qltechn`），运行 Ubuntu 24.04 和 Denial Mobile 0.7.12。Android 应用通过独立的 Droidloom 容器运行。

仅覆盖 SM-G9650。小屏 S9、Exynos、美版、加拿大版及其他型号均不支持。请核对完整型号。

## 参考机体验

| 功能 | Linux 7.4.0+s9 第 11 版实机记录 |
| --- | --- |
| 屏幕与输入 | 1440 × 2960、60 Hz、触控、振动、Adreno 630 Vulkan |
| 网络 | 5 GHz Wi-Fi、SSH。未提供蜂窝数据、短信或通话。 |
| 音频 | 双扬声器和 3.5 mm 耳机可用，需手动切换。 |
| 电源 | 有线与 Qi 无线充电。电量阈值依赖另行部署的服务。 |
| 软件 | 移动版 Firefox、中文拼音、手动旋转。参考机可同时运行 Docker 和 Droidloom。 |

蓝牙曾引起整机冻结，现已禁用。相机、自动旋转不可用。自动息屏已关闭以规避唤醒卡顿。参考启动参数关闭了 KASLR。请使用备用机，保留独立通话设备。

## 构建

在 Linux 文件系统下准备 Git、Make、Bash、Clang/LLVM 与 LLD（参考版本 21.1.8）、宿主 C 工具链、flex、bison、bc、Perl、Python 3、OpenSSL 与 ELF 开发头文件、pahole、kmod、zstd 和 dtc。从仓库根目录运行，目标目录必须尚未创建。

```sh
JOBS=4 bash build.sh "$HOME/s9plus-build-01"
```

脚本固定上游提交，应用 [补丁](port.patch)，复制 [新增源码](overlay/)，使用 [完整配置](kernel.config) 构建。输出位于目标目录的 `build/arch/arm64/boot/` 与 `build/stage/lib/modules/`。请核对模块目录与内核版本。设备配置片段仅供参考。

**禁止把 Image、DTB 或源码压缩包直接刷进手机。** 还需要启动封装、initramfs、干净根文件系统、本机固件和用户态配置。补丁已回放比对，已从基准源码归档全量重编。另见[本地构建手册](BUILD-RELEASE.md)。新版本地构建集成 Denial 0.7.14 首次开机自启动桌面、Windows 原生免驱 USB 串口控制台、简体中文环境与字库以及构建期源码修补的 `fcitx5` 拼音输入法；[真机全新安装](TWRP-CHECK.md)已在一台 SM-G9650 Rev14 上通过逐块回读、首次开机桌面、USB 串口登录及中文输入法验收，TWRP 界面刷包与跨设备验证仍待开展。

## 只读检查包

执行 `python3 make_check.py` 生成 ZIP 并显示 SHA-256。先阅读[检查脚本](recovery/update-binary)。仅供已经有可用 TWRP 和备份的开发机测试。在 TWRP 的 Install 中选择 CHECK-ONLY 包，无需清除或格式化。脚本依赖 /sbin/sh、getprop、readlink 和 sysfs。

它只比对型号、代号、分区链接和非零容量，另显示 Recovery 及 bootloader 版本，无法证明可以安全安装。部分 Recovery 可能返回通用型号。遇到不匹配请停止并记录，不要绕过检测。检查脚本已通过 ADB 在[实机 TWRP 环境](TWRP-CHECK.md)运行，未验证界面刷包。

## 反馈与许可

请提供完整型号、Recovery 版本、内核版本、复现步骤及首条相关错误。请删去序列号、IMEI、MAC、账号及网络名称，不要上传分区镜像。

感谢 Linux、linux-msm、[linux-perpetua](https://github.com/denialwm/linux-perpetua)、[Denial](https://github.com/denialwm/denial) 与 Team Win。本项目由社区独立维护。内核修改和新增工具采用 [GPL-2.0-only](LICENSE)，保留各文件原有声明和适用例外。仓库不含原厂固件、个人系统、GApps 或上述桌面软件包。
