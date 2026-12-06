# Samsung Galaxy Book 12 (SM-W720) 移植与驱动集成记录

本文档记录 `gbos-x86`（`gbOS86`）在 **Samsung Galaxy Book 12 (SM-W720NTKBXAR)** 上的硬件适配、内核/用户态驱动编译集成、实机调试排障与最终产出说明。

## 上游项目、参考来源与版权说明（Credits & Licensing）

- **基础系统工程**：[linuxkid473/gbos-x86](https://github.com/linuxkid473/gbos-x86)（`gbOS86` x86_64 Android Desktop 引导、内核补丁框架与镜像构建工具链）
- **Galaxy Book 12 Linux 原始驱动源码**：[francescomosca/galaxybook12-w720-linux-drivers](https://github.com/francescomosca/galaxybook12-w720-linux-drivers)（GNU GPL v2；修改后的完整对应源码与变更记录见 [galaxybook12-drivers/](../galaxybook12-drivers/)，[linux/](../linux/) 目录保留了原始参考压缩包与速查手册）
- **开源协议与专有文件边界**：
  - [galaxybook12-drivers/](../galaxybook12-drivers/)、[gb12-color-app/](../gb12-color-app/)、[usb/galaxybook12/](../usb/galaxybook12/)、[usb/optimize.sh](../usb/optimize.sh)、[kernel/ipu3-loopback.c](../kernel/ipu3-loopback.c)、[kernel/isa_emu_patch/btusb_qca_rome_evt.sh](../kernel/isa_emu_patch/btusb_qca_rome_evt.sh)、[kernel/isa_emu_patch/intel_vbtn_android_wake.sh](../kernel/isa_emu_patch/intel_vbtn_android_wake.sh)、`usb/kmod/btusb.ko`、`usb/galaxybook12/kmod/intel-vbtn.ko` 及 `usb/out/BOOTX64.EFI` 均遵循 **GNU GPL v2**，对应源码与补丁已完整随仓库公开。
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
在 [kernel/configure_whl.py](../kernel/configure_whl.py#L38-L48) 的 `OVERRIDES` 中启用了以下选项，并基于 `gbos-ksrc`（`android17-6.18` + `clang-r584948b`）重编内核（`#68`，`6.18.21-gbos-whl`）及完整模块树（484 个模块）；同时在 [kernel/build_kernel.sh](../kernel/build_kernel.sh) 中集成 [kernel/isa_emu_patch/btusb_qca_rome_evt.sh](../kernel/isa_emu_patch/btusb_qca_rome_evt.sh) 与 [kernel/isa_emu_patch/intel_vbtn_android_wake.sh](../kernel/isa_emu_patch/intel_vbtn_android_wake.sh)，分别修复 QCA6174A 蓝牙 `0x0157` 事件截断及 `s2idle` 下 `INT33D6` 电源键唤醒吞键问题：

- `MFD_INTEL_LPSS_ACPI=y`：启用 ACPI 模式 Intel LPSS I2C 控制器（`INT3446` / `INT3447`），使触摸屏 `SYNP1234` 与光线传感器 `SAM0204` 能够被枚举。
- `DRM_DISPLAY_DP_AUX_CHARDEV=y`：暴露 `/dev/drm_dp_aux0` 字符设备供 AMOLED 调光使用。
- `SND_HDA_HWDEP=y`（及 `SND_HDA_RECONFIG=y`）：暴露 `/dev/snd/hwC0D0` 供 ALC298 智能功放初始化使用。
- `IIO_ST_SENSORS_CORE=m`、`IIO_ST_SENSORS_I2C=m`、`IIO_ST_ACCEL_3AXIS=m`、`IIO_ST_ACCEL_I2C_3AXIS=m`：为 `st_accel_samsung.ko` 提供 `st_sensors*` / `st_accel*` 符号依赖。
- `VIDEO_IPU3_CIO2=m`、`VIDEO_IMX258=m`、`VIDEO_DW9807_VCM=m`、`VIDEO_V4L2_CCI=m`：为摄像头模块提供内核态基础设施与 `v4l2-cci` 符号依赖。

### 2.2 Galaxy Book 12 专属模块（`usb/galaxybook12/kmod/`）
针对 `6.18.21-gbos-whl` 在 `gbos-kbuild` 容器中编译并裁剪调试符号（`llvm-strip --strip-debug`），由 [usb/hwdetect.sh](../usb/hwdetect.sh#L622-L651) 按 DMI（`SAMSUNG` + `Galaxy Book 12` / `SM-W72*`）在冷插拔前加载：

- `st_accel_samsung.ko`（ACPI `SAM0201` 加速度计）
- `bh1730_samsung.ko`（ACPI `SAM0204` 环境光传感器）
- `intel-vbtn.ko`（`INT33D6` 电源键模块，集成 [intel_vbtn_android_wake.sh](../kernel/isa_emu_patch/intel_vbtn_android_wake.sh) 补丁并在 [usb/hwdetect.sh](../usb/hwdetect.sh#L638-L641) 冷插拔前优先加载）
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
5. **休眠/空闲后 ALC298 无声根因**：`snd_hda_intel` 开启 `power_save=1` 进入 D3 以及 `s2idle` 待机唤醒后，外置 I2C 智能功放（`0x31`/`0x34`）与 `Node 0x02`（恢复 `[0x00 0x00]`）、`Node 0x1a`（恢复 `0x00: VREF_HIZ`）状态丢失，而旧版 `gbos_gb12_audio` 为 `oneshot` 服务不会重初始化。已在 [usb/optimize.sh](../usb/optimize.sh) 中为 Galaxy Book 12 保持 `power_save=0`，并改由常驻守护脚本 [usb/galaxybook12/run-audio.sh](../usb/galaxybook12/run-audio.sh) 监听 `/sys/power/suspend_stats/success` 在每次 `s2idle` 唤醒后自动重跑 `alc298_init`。
6. **AMOLED 硬件色彩切换与 Android 17 快捷设置陷阱**：Android 17 SystemUI 会忽略直接修改 `settings put secure sysui_qs_tiles` 的写法，必须由 [usb/galaxybook12/install-color-app.sh](../usb/galaxybook12/install-color-app.sh) 通过 `cmd statusbar add-tile` 动态注册；点击磁贴弹出 Toast 提示需在 `AndroidManifest.xml` 声明并自动授予 `POST_NOTIFICATIONS`（`pm grant` + `appops set POST_NOTIFICATION allow`）；同时 Android 17 Compose 快捷设置磁贴的悬浮提示读取 `Tile.setLabel()`（v1.4，见 [gb12-color-app/](../gb12-color-app/)）。
7. **YouTube 播放卡顿、5 秒全局 `sync` I/O 瓶颈与 HWP 调优**：实测 Chrome 播放 AV1 视频时使用 4 线程 `dav1d-worker` 软解（CPU 约 `177%`），而 HD 620 对 AVC/VP9/HEVC 的 VA-API 硬解（`c2.cros-codecs.vaapi.*.decoder`）仅约 `4%` CPU（建议在浏览器启用 `enhanced-h264ify` 等插件屏蔽 AV1）；同时排查出 `gbos_sync` 与 stage0 的每 5 秒全局 `sync` 循环会在 3 秒内产生 `8` 次 SSD `CACHE FLUSH`（IO PSI `some 11.08% / full 6.23%`），叠加 `no_turbo=1` + `balance_power` 压低交互响应。在 [usb/optimize.sh](../usb/optimize.sh) 与 [usb/hook.sh](../usb/hook.sh) 中关闭非 `DEBUG_LOGS=1` 下的 5 秒 `sync` 循环并启用 `no_turbo=0` / `hwp_dynamic_boost=1` / `max_perf_pct=90` / `balance_performance` 后，实测 3 秒 `FLUSH` 降为 `2` 次，IO PSI 降至 `6.87%`，`NexusLauncher` 99p 帧时由 `97 ms` 降至 `53 ms`，`SystemUI` 99p 帧时由 `150 ms` 降至 `65 ms`。
8. **YouTube 全屏/退全屏缩放动画卡顿根因**：即便关闭窗口与过渡缩放，从自由窗口切换全屏（`1555x1036 <-> 2160x1440`）仍消耗约 `193–206 ms`。检查 `SystemUITitan.apk`（`classes3.dex`）字节码确认 `DesktopToFullscreenTaskAnimator` 与 `EnterDesktopTaskAnimator` 使用 `android.animation.ValueAnimator` 驱动窗口缩放边界，受 `animator_duration_scale`（默认 `0.5`）而非 `transition_animation_scale` 控制。在 [usb/optimize.sh](../usb/optimize.sh) 为 Galaxy Book 12 持久化设置三项动画缩放均为 `0` 后，实测 `sent -> finished` 由 `206 ms` 降至 `28–29 ms`，Chrome 全屏 99p 帧时由 `300 ms` 降至 `69 ms`。
9. **Wacom 手写笔与键盘盖合盖休眠实机排查**：针对 `WCOM0027:00` 通过 `DSDT`（`\_SB_.PCI0.I2C1.PEN1`）与临时内核诊断模块实测确认，`PEN_PWR`（`GPP_C4`）与 `PEN_RST`（`GPP_D14`）已上电拉高、`I2C1` 时序寄存器配置正常，但 `PEN_IRQ`（`GPP_D23`）始终为低且 `0x09`（含 `0x03..0x77` 全总线扫描）均返回 `-EREMOTEIO`，证实测试机无手写笔硬件；合盖实测 `bh1730` 光感已降至 `0 lux`，但 `/proc/acpi/button/lid/LID0/state` 始终保持 `open` 且 `gpe10=0`，测试机/键盘盖未产生硬件霍尔合盖信号。
10. **`s2idle` 休眠后电源键无法亮屏根因**：Galaxy Book 12 电源键走 `INT33D6`（`intel-vbtn.ko`，`PNP0C0C` `_STA=0`）。锁屏后 1–2 秒内尚未进入 `s2idle` 时可正常亮屏；一旦进入 `s2idle`，`intel-vbtn` 的 `notify_handler` 在 `priv->wakeup_mode` 下仅调用 0 ms 的 `pm_wakeup_hard_event()` 并直接 `if (ke->type == KE_KEY) return;`，将 `KEY_POWER` 吞掉且无唤醒保持窗口，导致内核刚醒来却未送达 Android，随即被 `android.system.suspend-service` 再次压入休眠（而按键盘会正常发按键事件从而唤醒）。新增 [kernel/isa_emu_patch/intel_vbtn_android_wake.sh](../kernel/isa_emu_patch/intel_vbtn_android_wake.sh) 接入 [kernel/build_kernel.sh](../kernel/build_kernel.sh)，当 `wakeup_mode` 收到 `KEY_POWER` 时调用 `pm_wakeup_dev_event(&device->dev, 2000, true)` 并继续通过 `sparse_keymap_report_event()` 上报按键；重编 `usb/galaxybook12/kmod/intel-vbtn.ko` 并在实机约 9 分钟真实 `s2idle` 后热加载验证单击电源键正常唤醒亮屏。

---

## 4. 硬件支持状态总览与已知边界

| 子系统 / 功能 | 状态 | 说明与对应实现 |
|---|---|---|
| 触摸屏（`SYNP1234`） | **已适配并验证** | 内核 `#68` 内置 `MFD_INTEL_LPSS_ACPI=y`（`I2C4` / `INT3446`） |
| `s2idle` 休眠与电源键唤醒 | **已适配并验证** | [intel_vbtn_android_wake.sh](../kernel/isa_emu_patch/intel_vbtn_android_wake.sh) + [usb/galaxybook12/kmod/intel-vbtn.ko](../usb/galaxybook12/kmod/intel-vbtn.ko)（在 [usb/hwdetect.sh](../usb/hwdetect.sh#L638-L641) 优先加载） |
| AMOLED 亮度与硬件色彩切换 | **已适配并验证** | DP-AUX 50 ms 轮询调光（`galaxybook-brightness`）+ `AMOLED 色彩` 快捷设置磁贴（[gb12-color-app/](../gb12-color-app/)） |
| 音频（ALC298 扬声器/耳机）与 `s2idle` 恢复 | **已适配并验证** | `alc298_init` + `mixer_paths.xml` + `run-audio.sh` 常驻与 `power_save=0` |
| Wi-Fi 与蓝牙（QCA6174A） | **已适配并验证** | `ath10k_pci` + `btusb` `0x0157` -> `0xfd57` 修复（[btusb_qca_rome_evt.sh](../kernel/isa_emu_patch/btusb_qca_rome_evt.sh)） |
| 前后双摄（IPU3 + IMX258 / IMX241） | **已适配并验证** | [kernel/ipu3-loopback.c](../kernel/ipu3-loopback.c) + [usb/galaxybook12/galaxybook12-camera.sh](../usb/galaxybook12/galaxybook12-camera.sh)（`/dev/video64`、`/dev/video65`，`CID_READERS` 按需启停） |
| 重力自动旋转与自动亮度 | **已适配并验证** | [sensors/trogdor/](../sensors/trogdor/) `Sensors 2.1` sub-HAL（`lis2hh12` + `bh1730_samsung`）+ RRO overlay（[usb/sensor_vendor_overlay.sh](../usb/sensor_vendor_overlay.sh)）；需刷入新版镜像并在完整开机流程中挂载生效 |
| 4 GB 内存、HWP 与动画流畅度调优 | **已适配并验证** | [usb/optimize.sh](../usb/optimize.sh)：2 GB `lz4` `zram0`、`balance_performance` + `no_turbo=0`、`disable_window_blurs=1`、非调试态停用 5 s `sync`、三项动画缩放 `=0` |
| 浏览器视频硬件解码 | **使用说明** | Intel HD 620 通过 VA-API 硬解 AVC/VP9/HEVC（`c2.cros-codecs.vaapi`）；建议浏览器安装 `enhanced-h264ify` 等扩展禁用 AV1，避免回退 CPU 软解 |
| Wacom 手写笔（`WCOM0027`）与合盖休眠 | **硬件受限** | 已在实机验证 `I2C1` `0x09` 无应答（未装手写笔硬件）及合盖无 `LID0`/GPE10 硬件事件 |
| Trusty / Google 端侧 AI 与密钥认证 | **平台限制** | 无 Google GSC/Trusty 硬件环境，Magic Pointer / AICore 等强依赖硬件密钥证明的服务不可用（`soft_gk` 与 `libkm_compat.so` 替代登录/锁屏） |

---

## 5. 最新镜像产出

- 镜像文件：`dist/gbOS86-20261205.img`（`6,712,983,552` 字节）
- SHA-256：`c875601f308c3e89f8e54b330aa6544ba2c92a2da81e4e06d2013583f057fafd`
- 写入工具：`balenaEtcher`、`Rufus` 或 `sudo dd if=dist/gbOS86-20261205.img of=/dev/rdiskN bs=4m`；已有内置磁盘安装的用户从 U 盘启动后选择 **2 → 1 (Update)** 即可保留应用与数据升级。
