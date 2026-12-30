# s9plus-linux · 三星 S9+（SM-G9650）原生 Linux 移植

[English](README.md) · [本地构建手册](BUILD-RELEASE.md) · [USB 刷机说明](USB-INSTALL.md) · [安装器设计](INSTALLER.md) · [实机测试记录](TWRP-CHECK.md)

把国行/港版骁龙 845 三星 Galaxy S9+（**SM-G9650** / `star2qltechn`）刷成原生 ARM64 Linux 掌机的内核移植与本地构建脚本，目前跑在 Linux 7.4 + Ubuntu 24.04 ARM64 + [Denial](https://github.com/denialwm/denial) Mobile 0.7.14 上。

仓库里只有内核补丁、设备树、音频驱动/UCM 配置、构建脚本和 Recovery 工具，不包含现成刷机包、原厂固件或系统镜像——固件与原厂 `boot.img` 模板需要从自己的机器提取。

> **注意**：只在手头这台 SM-G9650 Rev14 上实测过，Exynos 版、小屏 S9 以及美版/加版均不适用。不要把 GitHub 源码包或裸 `Image` 直接刷进手机；首次完整安装会覆盖 `userdata` 和 `boot`，动手前务必做好离线备份。

## 当前硬件支持情况

基于 [linux-perpetua](https://github.com/denialwm/linux-perpetua/tree/bdc940b883a5bd2cdf11ffcbb0ca7bb5fea84801) 适配 `7.4.0+s9`，实机测试结果如下：

| 模块 | 状态 | 说明 |
| --- | --- | --- |
| 屏幕与触控 | 可用 | 1440×2960 @ 60 Hz、触控、振动、Adreno 630 Vulkan / Mesa |
| 桌面与中文 | 可用 | 开机 `tty1` 自动进入 Denial Mobile 0.7.14，自带简中字库与源码修补的 `fcitx5` 拼音 |
| USB 调试串口 | 可用 | ConfigFS CDC-ACM 串口登录（`115200 8N1`），Windows 免驱识别 COM 口 |
| Wi-Fi | 可用 | 5 GHz Wi-Fi（`brcmfmac` + NetworkManager） |
| 音频 | 可用 | 双扬声器（MAX98512）与 3.5 mm 耳机孔，输出需手动切换 |
| 充电 | 可用 | 有线快充与 Qi 无线充电均正常 |
| 蓝牙 | 已禁用 | 容易触发 UART 死机，目前在系统里屏蔽 |
| 蜂窝 / 相机 / 自动旋转 | 不可用 | 暂不支持通话短信流量、摄像头和重力旋转 |

两个小坑先说在前头：自动息屏目前默认关着（息屏唤醒后会明显掉帧），启动参数里还留着 `nokaslr`。另外我之前在旧系统上同时跑过 Docker 和 Droidloom（安卓容器），能正常共存，但这套干净构建脚本默认只打包基础桌面，不包含额外应用。

## 仓库结构

- `port.patch`、`overlay/`、`kernel.config`、`build.sh` — 内核移植（设备树、MAX98512 功放驱动、Wi-Fi/音频/充电修复）
- `tools/` — Ubuntu 24.04 ARM64 rootfs 构建、`fcitx5` Wayland 补丁编译、boot/initramfs 打包、USB 串口配置与 TWRP 内存盘刷机工具
- `recovery/`、`make_check.py`、`tests/` — 只读分区检查脚本、刷写执行器与离线测试

## 编译内核

在 Linux 原生文件系统下（WSL2 请放在 ext4 目录里，别放在 `/mnt/c`）准备好 Git、Make、Clang/LLVM 与 LLD（实测 Clang 21.1.8）、flex、bison、bc、Perl、Python 3、OpenSSL/libelf 头文件、pahole、kmod、zstd 和 dtc，然后执行：

```sh
JOBS=4 bash build.sh "$HOME/s9plus-build-01"
```

目标目录不能预先存在。脚本会自动拉取固定提交的上游内核、打上 `port.patch`、覆盖 `overlay/` 并按 `kernel.config` 编译，产物在 `build/arch/arm64/boot/` 和 `build/stage/lib/modules/`。

完整的本地根文件系统制作、固件导入与打包刷机步骤，见 [BUILD-RELEASE.md](BUILD-RELEASE.md) 和 [USB-INSTALL.md](USB-INSTALL.md)。

## 只读分区检查包

如果手里有带 TWRP 的 SM-G9650，只想先核对一下分区布局、不动手机里任何数据，可以生成一个只读检查包：

```sh
python3 make_check.py
```

生成的 `star2qltechn-CHECK-ONLY.zip`（脚本见 [recovery/update-binary](recovery/update-binary)）只会打印机型代号、Recovery/Bootloader 版本以及分区扇区数，不会挂载或写入分区。目前已在 TWRP 3.7.0_9-0 上通过 ADB 实测，触屏界面直接刷 ZIP 还没测过，详细记录见 [TWRP-CHECK.md](TWRP-CHECK.md)。

## 致谢与许可

感谢 Linux、linux-msm、[linux-perpetua](https://github.com/denialwm/linux-perpetua)、[Denial](https://github.com/denialwm/denial) 和 TWRP 社区。

本仓库内的内核补丁与原创脚本采用 [GPL-2.0-only](LICENSE) 协议，不含原厂固件、系统备份或任何闭源安装包。
