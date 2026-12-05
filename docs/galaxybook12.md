# Samsung Galaxy Book 12 (SM-W720) 移植与驱动集成记录

本文档记录 `gbos-x86`（`gbOS86`）在 **Samsung Galaxy Book 12 (SM-W720NTKBXAR)** 上的硬件适配、内核/用户态驱动编译集成、实机调试排障与最终产出说明。

## 上游项目、参考来源与版权说明（Credits & Licensing）

- **基础系统工程**：[linuxkid473/gbos-x86](https://github.com/linuxkid473/gbos-x86)（`gbOS86` x86_64 Android Desktop 引导、内核补丁框架与镜像构建工具链）
- **Galaxy Book 12 Linux 原始驱动源码**：[francescomosca/galaxybook12-w720-linux-drivers](https://github.com/francescomosca/galaxybook12-w720-linux-drivers)（GNU GPL v2；修改后的完整对应源码与变更记录见 [galaxybook12-drivers/](../galaxybook12-drivers/)，[linux/](../linux/) 目录保留了原始参考压缩包与速查手册）
- **开源协议与专有文件边界**：
  - [galaxybook12-drivers/](../galaxybook12-drivers/)、[usb/galaxybook12/](../usb/galaxybook12/)、[kernel/ipu3-loopback.c](../kernel/ipu3-loopback.c)、[kernel/isa_emu_patch/btusb_qca_rome_evt.sh](../kernel/isa_emu_patch/btusb_qca_rome_evt.sh)、`usb/kmod/btusb.ko` 及 `usb/out/BOOTX64.EFI` 均遵循 **GNU GPL v2**，对应源码与补丁已完整随仓库公开。
  - [linux/](../linux/) 仅包含上游开源仓库 [francescomosca/galaxybook12-w720-linux-drivers](https://github.com/francescomosca/galaxybook12-w720-linux-drivers) 的 GPL-2.0 驱动源码与脚本，不包含任何三星专有 Windows 驱动或固件。
  - Google 官方 OS 镜像（`dist/*.img`、`lapis/parts/*.img`）已通过 `.gitignore` 严格排除，不会上传至 Git 仓库；上游 `linuxkid473/gbos-x86` 自带且构建必需的 `usb/patched/` 与 `usb/libkm_compat.so` 仍受上游 [README.md](../README.md) 中的 Google 专有条款声明约束，本分支未新增任何 Google 专有文件，亦与 Google 或 Samsung 无官方关联。

---

## 1. 硬件信息（实机提取）

- **DMI 标识**：
  - `sys_vendor`: `SAMSUNG ELECTRONICS CO., LTD.`
  - `product_name`: `Galaxy Book 12`
  - `board_name`: `SM-W720NTKBXAR`
  - `bios_version`: `P04HAC.000.180220.WY.1219`
- **CPU**：Intel Core i5-7200U @ 2.50 GHz（Kaby Lake，支持 `AVX` / `AVX2` / `FMA` / `BMI2`，无 `SHA-NI` / `GFNI` / `AVX-VNNI`）
- **GPU / 显示**：Intel HD Graphics 620（`i915`），2160×1440 AMOLED 面板（亮度通过 eDP DP-AUX 控制）
- **触控 / 手写笔**：
  - 触摸屏：`SYNP1234:00 06CB:5810`（`PNP0C50` I2C-HID，挂在 ACPI 模式 LPSS `I2C4` / `INT3446` 下，I2C 地址 `0x20`）
  - Wacom 手写笔：`WCOM0027:00`（`PNP0C50`，挂在 `I2C1` / `0000:00:15.1` 下，I2C 地址 `0x09`）
- **音频**：Realtek ALC298（`HDA Intel PCH`，卡 ID `PCH`，I2C 智能功放子地址 `0x31` / `0x34` / `0x1b`，扬声器引脚 `0x17`，耳机引脚 `0x21`，VREF `0x1a`）
- **传感器**：
  - 加速度计：`SAM0201`（ST LIS2HH12）
  - 环境光传感器：`SAM0204`（ROHM BH1730/BH1733，I2C 地址 `0x29`，挂在 ACPI 模式 LPSS `I2C5` / `INT3447` 下）
- **摄像头**：Intel IPU3 CIO2（`0000:00:14.3`）+ 后置 `SONY258A`（IMX258）+ 前置 `INT347F`（IMX241）+ 对焦马达 `DW9807` + `INT3472` 供电序列
- **无线**：Qualcomm Atheros QCA6174A（`ath10k_pci` + `btusb` `0cf3:e300`，固件已包含在 `usb/firmware/ath10k/QCA6174/hw3.0/` 与 `usb/firmware/qca/`）

---

## 2. 集成内容与仓库修改清单

### 2.1 内核配置与重编（`kernel/configure_whl.py`、`kernel/build_kernel.sh`）
在 [kernel/configure_whl.py](../kernel/configure_whl.py#L38-L48) 的 `OVERRIDES` 中启用了以下选项，并基于 `gbos-ksrc`（`android17-6.18` + `clang-r584948b`）重编内核（`#68`，`6.18.21-gbos-whl`）及完整模块树（484 个模块）；同时在 [kernel/build_kernel.sh](../kernel/build_kernel.sh) 中集成 [kernel/isa_emu_patch/btusb_qca_rome_evt.sh](../kernel/isa_emu_patch/btusb_qca_rome_evt.sh) 以修复 QCA6174A 蓝牙 `0x0157` 事件截断问题：

- `MFD_INTEL_LPSS_ACPI=y`：启用 ACPI 模式 Intel LPSS I2C 控制器（`INT3446` / `INT3447`），使触摸屏 `SYNP1234` 与光线传感器 `SAM0204` 能够被枚举。
- `DRM_DISPLAY_DP_AUX_CHARDEV=y`：暴露 `/dev/drm_dp_aux0` 字符设备供 AMOLED 调光使用。
- `SND_HDA_HWDEP=y`（及 `SND_HDA_RECONFIG=y`）：暴露 `/dev/snd/hwC0D0` 供 ALC298 智能功放初始化使用。
- `IIO_ST_SENSORS_CORE=m`、`IIO_ST_SENSORS_I2C=m`、`IIO_ST_ACCEL_3AXIS=m`、`IIO_ST_ACCEL_I2C_3AXIS=m`：为 `st_accel_samsung.ko` 提供 `st_sensors*` / `st_accel*` 符号依赖。
- `VIDEO_IPU3_CIO2=m`、`VIDEO_IMX258=m`、`VIDEO_DW9807_VCM=m`、`VIDEO_V4L2_CCI=m`：为摄像头模块提供内核态基础设施与 `v4l2-cci` 符号依赖。

### 2.2 Galaxy Book 12 专属模块（`usb/galaxybook12/kmod/`）
针对 `6.18.21-gbos-whl` 在 `gbos-kbuild` 容器中编译并裁剪调试符号（`llvm-strip --strip-debug`），由 [usb/hwdetect.sh](../usb/hwdetect.sh#L622-L651) 按 DMI（`SAMSUNG` + `Galaxy Book 12` / `SM-W72*`）在冷插拔前加载：

- `st_accel_samsung.ko`（ACPI `SAM0201` 加速度计）
- `bh1730_samsung.ko`（ACPI `SAM0204` 环境光传感器）
- `ipu-bridge.ko`、`intel_skl_int3472_common.ko`、`intel_skl_int3472_discrete.ko`、`ipu3-cio2.ko`、`dw9807-vcm.ko`、`imx258.ko`、`imx241.ko`（IPU3 双摄模块；对 `ipu-bridge.c` 与 `int3472-mod/discrete.c` 做了 6.18 `kzalloc` / `struct_size` 与 `INT3472_GPIO_TYPE_DOVDD` 兼容性适配）

### 2.3 用户态静态工具（`usb/galaxybook12/`）
在 `debian:trixie` 容器中静态编译（零动态库依赖），由 [usb/hook.sh](../usb/hook.sh#L834-L847) 按 DMI 注册并在 Android `init` 中拉起：

1. **[usb/galaxybook12/alc298_init](../usb/galaxybook12/alc298_init)** 与 **[usb/galaxybook12/run-audio.sh](../usb/galaxybook12/run-audio.sh)**：
   - 初始化 ALC298 左右声道智能功放（I2C 子地址 `0x31` / `0x34` / `0x1b`）与引脚控制（`0x1a` VREF、`0x17` 扬声器 EAPD、`0x21` 耳机）。
   - **补充修复与休眠恢复**：显式设置 `Node 0x02`（DAC 输出放大器增益 `0x7f` / 0 dB）并取消 `Node 0x17` 静音，同时在 [usb/audio/gbos-hda-pch/mixer_paths.xml](../usb/audio/gbos-hda-pch/mixer_paths.xml#L12-L21) 的 `Speaker` 与 `Headphone` 路径中补全 `Master Playback Switch` 与 `Master Playback Volume=127`；同时针对 Galaxy Book 12 在 [usb/optimize.sh](../usb/optimize.sh) 中禁用 `snd_hda_intel` `power_save=1`（防止空闲进 D3 清零外置 I2C 智能功放），并由常驻守护脚本 `run-audio.sh` 监听 `/sys/power/suspend_stats/success` 在每次 `s2idle` 唤醒后自动重跑 `alc298_init`。
2. **[usb/galaxybook12/galaxybook-brightness](../usb/galaxybook12/galaxybook-brightness)** 与 **[usb/galaxybook12/run-brightness.sh](../usb/galaxybook12/run-brightness.sh)**：
   - 剥离 `libudev` 依赖。
   - **补充修复与色彩切换**：原 Linux 版依赖 `fcntl(..., F_NOTIFY, ...)`（`dnotify`），在 Android 内核下直接失败退出导致 `init` 每 5 秒重启一次，造成亮度调节 5 秒滞后。已改为亮屏 50 ms / 息屏 200 ms 轮询 `/sys/class/backlight/intel_backlight/brightness`，同时每 ~250 ms（亮屏时）检查色彩配置文件时间戳并实时通过 `/dev/drm_dp_aux0` 下发 `setColorProfile()`（`0`–`6` 档位）；`run-brightness.sh` 支持从 `gbos.cfg` 读取 `GB12_COLOR_PROFILE`（默认 `3`）。
3. **[gb12-color-app/](../gb12-color-app/)、[usb/galaxybook12/gb12-colorprofile.apk](../usb/galaxybook12/gb12-colorprofile.apk) 与 [usb/galaxybook12/install-color-app.sh](../usb/galaxybook12/install-color-app.sh)**：
   - 零依赖原生 Android 快捷设置磁贴（`AMOLED 色彩`）与极简选色弹窗（`org.gbos86.gb12color`，无后台常驻进程），支持在 **标准 (sRGB) / AMOLED 影院 (DCI-P3) / AMOLED 照片 (Adobe RGB) / 自适应 (默认)** 及 4–6 扩展曲线间毫秒级硬件热切换，由 `hook.sh` 在 `sys.boot_completed=1` 自动安装并通过 `cmd statusbar add-tile` 注册磁贴。

### 2.4 早期设备节点补全、型号识别、性能与功耗优化（`usb/hook.sh`、`usb/optimize.sh`）
在 [usb/hook.sh](../usb/hook.sh) 中按 DMI 门控执行：
- 自动遍历 `/sys/class/sound/hwC*` 与 `/sys/class/drm_dp_aux/drm_dp_aux*` 用 `mknod` 补全 `/dev/snd/hwC*` 和 `/dev/drm_dp_aux*`（并在需要时软链 `/dev/drm_dp_aux0`），并执行一次 `alc298_init`。
- 设置 `no_turbo=0`、`hwp_dynamic_boost=1`、`max_perf_pct=90`、开启 PCIe ASPM（`powersave`）、SATA ALPM（`min_power`）及 PCI runtime PM，在保留待机低噪的前提下恢复 i5-7200U 交互单核突发响应。
- 当未在 `gbos.cfg` 手动指定 `DEVICE_MODEL` 时，按 DMI 自动设置设备型号与品牌为 `Samsung Galaxy Book 12` / `samsung` / `Samsung`（保留原 `ro.build.fingerprint` 以确保 Google 服务认证正常）。

在 [usb/optimize.sh](../usb/optimize.sh) 中针对 4 GB 内存及 Galaxy Book 12 流畅度优化：
- 当 `MemTotal <= 4800000` kB 时开启 **2 GB 纯内存 `lz4` `zram0`**（`vm.swappiness=100`、`vm.page-cluster=0`，不启用磁盘 writeback），关闭窗口模糊（`disable_window_blurs=1`），并将 `persist.sys.max_cached_processes` 与 `ro.sys.fw.bg_apps_limit` 限制为 `20`（同时静默 `libperfmgr` 8 核日志刷屏）。
- 仅在软件渲染模式（`ro.gbos.software_rendering=1`）强制 `performance`；对 Galaxy Book 12 设为 `balance_performance` + `no_turbo=0` + `hwp_dynamic_boost=1` + `max_perf_pct=90`、保持 `snd_hda_intel` `power_save=0`（避免 D3 清零 ALC298 智能功放）、关闭窗口/过渡/Animator 动画（`window_animation_scale=0`、`transition_animation_scale=0`、`animator_duration_scale=0`，消除 `DesktopToFullscreenTaskAnimator` 缩放动画卡顿），并在非 `DEBUG_LOGS=1` 时停止每 5 秒触发全局磁盘 FLUSH 的 `gbos_sync` 与 stage0 `sync` 循环；其他电池设备维持 `balance_power` 与 `power_save=1`。

### 2.5 镜像打包与安装同步
- [tools/make_gbos86_image.sh](../tools/make_gbos86_image.sh#L101-L102) 与 [usb/install.sh](../usb/install.sh#L122) 均已加入 `galaxybook12/` 目录打包与内部磁盘安装/更新同步。

---

## 3. 实机调试排查关键发现

1. **触摸屏无响应根因**：旧内核 `#64` 未开启 `MFD_INTEL_LPSS_ACPI`，导致 ACPI 模式 `I2C4`（`INT3446`）与 `I2C5`（`INT3447`）未被创建，`SYNP1234:00` 无法枚举。通过无线 ADB 现场 `insmod intel-lpss-acpi.ko` 验证后，`SYNP1234:00 06CB:5810`（`hid-multitouch`）与 `bh1730_samsung` 立即上线；重编 `#66` 内核内置 `MFD_INTEL_LPSS_ACPI=y` 后触摸屏已正常工作。
2. **亮度调节滞后根因**：`dmesg` 显示 `gbos_gb12_brightness` 每 5 秒以状态 `0` 退出并被 `init` 重启，原因是 `F_NOTIFY` 失败。改为 50 ms 轮询后现场测试进程常驻正常。
3. **无声音根因**：`#64` 缺少 `SND_HDA_HWDEP` 导致缺少 `/dev/snd/hwC0D0`；升级到 `#66` 后，`/proc/asound/card0/codec#0` 显示 `Node 0x02` (`Master Playback Volume`) 为 `[0x00 0x00]`（-63.5 dB 静音）。更新 `alc298_init` 与 `mixer_paths.xml` 后现场实测 `Node 0x02` 变为 `[0x7f 0x7f]`。
4. **蓝牙无法开启根因**：QCA6174A（`0cf3:e300`，`btusb` `BTUSB_QCA_ROME`）固件虽已加载 `qca/rampatch_usb_00000302.bin` 与 `qca/nvm_usb_00000302.bin`，但 Google `android.hardware.bluetooth-service.desktop` 发送厂商指令 `0xfd57` (`64855`) 时，固件在 Command Complete (`0x0e`) 事件中将 opcode 截断返回为 `0x0157` (`343`)（status `0x12`），导致 HAL 报 `Opcode of pending command (not inserted) is Other(64855), but received Other(343)` 并向 Fluoride 发送 `Hardware Error Event with code 0x35` 触发 `SIGABRT`。新增 [kernel/isa_emu_patch/btusb_qca_rome_evt.sh](../kernel/isa_emu_patch/btusb_qca_rome_evt.sh) 并集成进 [kernel/build_kernel.sh](../kernel/build_kernel.sh)（内核 `#68`），在 `btusb_recv_evt_qca_rome()` 中将 `0x0157` 的 Command Complete 高字节由 `0x01` 修正为 `0xfd`；实机通过无线 ADB 热替换 `btusb` 验证后，`dumpsys bluetooth_manager` 恢复为 `State: ON`。

---

## 4. 已知未完事项（Android HAL 层）

以下功能已完成内核态驱动加载，Android HAL 层适配进展如下：
1. **相机（已通过 `v4l2loopback` 桥接完成）**：已新增 [kernel/ipu3-loopback.c](../kernel/ipu3-loopback.c) 与 [usb/galaxybook12/galaxybook12-camera.sh](../usb/galaxybook12/galaxybook12-camera.sh)，将后置 `imx258 2-001a`（`1048x780`）与前置 `imx258 5-0037`（`2592x1944`）通过 IPU3 10-bit 解包与去马赛克转为 `1280x720` YUYV，经 `/dev/video64`、`/dev/video65` 暴露给 Android USB Camera HAL（实机 `dumpsys media.camera` 已识别 `Number of camera devices: 2`，支持 `CID_READERS` 按需启停，并以常驻守护进程防止 `init` `SIGKILL`）。
2. **重力自动旋转与自动亮度（已实现原生 Android Sensors 2.1 sub-HAL，需重编/刷入镜像开机加载）**：扩展 [sensors/trogdor/](../sensors/trogdor/) 新增 `PollingAccelSensor`（适配无硬件 IIO trigger 的 `lis2hh12`，按 `61-sensor-galaxybook12.hwdb` 映射坐标）与 `bh1730_samsung`（`in_illuminance_input`）支持，编出 [usb/galaxybook12/android.hardware.sensors@2.1-trogdor-subhal.so](../usb/galaxybook12/android.hardware.sensors@2.1-trogdor-subhal.so)，并在 [usb/sensor_vendor_overlay.sh](../usb/sensor_vendor_overlay.sh) 与 [usb/hook.sh](../usb/hook.sh) 中按 DMI 自动挂载 sub-HAL 与自动旋转/自动亮度 RRO overlay；实机 `android.hardware.sensors-service.multihal` 已验证成功加载并枚举 `lis2hh12` 与 `bh1730_samsung`（`SensorService` 与 RRO overlay 需刷机重启生效）。

---

## 5. 最新镜像产出

- 镜像文件：`dist/gbOS86-20261205.img`（`6,712,983,552` 字节）
- SHA-256：`ef7224f8ed563e4c23f257f8680494a633833bcb18b499e2032f3b21c383c1ce`
