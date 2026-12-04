# 三星 Galaxy Book 12 (SM-W720) Linux 全功能硬件驱动包

[English](README.md) | [Italiano](README_IT.md)

本仓库专为 **三星 Galaxy Book 12 (SM-W720)** 二合一平板电脑打造，提供了在现代 Linux 系统（Ubuntu 24.04、Debian、Arch Linux、CachyOS、Fedora 等，内核版本 6.x / 7.x）下完美驱动全部硬件的完整解决方案。

---

## 💻 硬件支持清单与工作原理

| 硬件模块 | 支持状态 | 驱动架构 | 适用系统 | 说明 |
| :--- | :---: | :--- | :--- | :--- |
| **音频外放与耳机** | ✅ 完美驱动 | C 语言底层寄存器注入 + Systemd 自动激活服务 | 全部发行版 | 彻底解决开机及休眠唤醒后机身扬声器无声问题；无延迟、不卡开机屏 |
| **OLED 屏幕背光** | ✅ 完美驱动 | 用户态守护进程 (DP-AUX 总线直控) | 全部桌面环境 (GNOME/KDE/XFCE) | 真实硬件调光，彻底杜绝 PWM 闪屏与色彩失真 |
| **AMOLED 专业色彩模式** | ✅ 完美驱动 | 独立终端 UI (TUI) / 命令行工具 (`galaxybook-colorprofile`) | 全部发行版 (零外部依赖) | 原生切换 Adobe RGB、DCI-P3、sRGB 及自适应色域 |
| **前后双摄像头** | ✅ 完美驱动 | DKMS 内核模块 (`imx258`, `imx241`, `dw9807`, `int3472`, `cio2`, `bridge`) | 全部内核 (6.x / 7.x) | 后摄 1300 万 (IMX258+自动对焦) + 前摄 500 万 (IMX241)；支持 PipeWire / 浏览器 |
| **重力感应 / 自动旋转** | ✅ 完美驱动 | DKMS 内核模块 (`st_accel_samsung`) + udev `hwdb` 矩阵校准 | systemd 系统 | 屏幕与机身 1:1 精准重力旋转 (Wayland / X11) |
| **环境光感应 / 自动亮度** | ✅ 完美驱动 | DKMS 内核模块 (`bh1730_samsung`) + 平滑调光守护进程 | 全部桌面环境 | 标准 Linux IIO 接口，环境光变化时光滑平顺调节屏幕亮度 |

---

## 🛠️ 安装前准备（依赖环境）

在编译和安装驱动前，需要确保系统已安装构建工具、内核头文件与必要开发库：

### 1. Ubuntu / Debian / Linux Mint 用户（推荐）
```bash
sudo apt update
sudo apt install -y build-essential linux-headers-$(uname -r) dkms libcamera-tools iio-sensor-proxy libudev-dev pkg-config libglib2.0-dev
```

### 2. Arch Linux / CachyOS / Manjaro 用户
```bash
sudo pacman -S base-devel linux-headers dkms libcamera iio-sensor-proxy pkgconf glib2
```

### 3. Fedora 用户
```bash
sudo dnf install -y make gcc kernel-devel kernel-headers dkms libcamera-tools iio-sensor-proxy systemd-devel pkgconf-pkg-config glib2-devel
```

---

## 🚀 极简一键安装与重装步骤

### 步骤 1：解压驱动包
```bash
unzip galaxybook12-w720-linux-drivers-fixed.zip
cd galaxybook12-w720-linux-drivers
```

### 步骤 2：执行一键安装
```bash
sudo ./install.sh
```
*(如提示缺少权限，可使用 `sudo bash install.sh` 运行)*

> [!TIP]
> **可选参数说明**：
> 如果您希望设置自动亮度的最低阈值（例如夜间不低于 15% 亮度），可以在运行时指定参数：
> ```bash
> sudo ./install.sh --min-brightness 15
> ```

安装脚本将全自动完成：
1. **编译 OLED 硬件调光驱动**，配置用户无密码调光 sudoers 规则并启动后台服务。
2. **编译 ALC298 音频芯片激活工具**，配置开机和休眠唤醒自启动服务，并立即激活扬声器供电与音量。
3. **注册并编译重力感应器 DKMS 模块**，配置 1:1 坐标矩阵校准规则。
4. **注册并编译环境光传感器 DKMS 模块**，配置平滑自适应调光服务。
5. **注册并编译前后双摄像头全部 7 个内核模块**，安装 IPU3 传感器 ISP 调校参数及 Firefox 视频流策略。

安装完成后，**重启电脑即可享受完整硬件体验**：
```bash
sudo reboot
```

---

## 🔍 功能验证与测试指南

重启系统后，您可以通过以下命令验证各项硬件工作状态：

### 1. 音频外放与耳机测试
- 播放立体声测试音：
  ```bash
  speaker-test -c 2 -twav
  ```
- 检查音频激活服务状态：
  ```bash
  systemctl status alc298-init.service
  ```

### 2. AMOLED 屏幕色彩模式切换
随时在终端运行色彩配置文件管理器：
```bash
galaxybook-colorprofile
```
可实时在 **Adobe RGB**、**DCI-P3 影院色域**、**sRGB 标准色彩**、**自适应色彩** 之间无缝切换。

### 3. 屏幕自动旋转测试
实时观察平板翻转时的旋转感应数据：
```bash
monitor-sensor
```
旋转平板电脑，终端应实时输出 `normal`、`bottom-up`、`left-up`、`right-up`。

### 4. 前后摄像头测试
- 查看检测到的媒体设备节点：
  ```bash
  media-ctl -p -d /dev/media0
  ```
- 列出可用摄像头（应显示 `imx258` 与 `imx241`）：
  ```bash
  cam -l
  ```
- 使用图形界面测试工具查看实时画面：
  ```bash
  qcam
  ```
  *(也可直接在 Chrome / Firefox 浏览器中打开任意在线摄像头测试网站)*

---

## 🔄 内核升级无缝维护 (DKMS 持久化)

本项目中的核心驱动（双摄像头系统、重力传感器、环境光传感器）均已完整注册到 **DKMS (Dynamic Kernel Module Support)**。

当系统未来执行日常更新（如 `sudo apt upgrade`）升级到新的 Linux 内核时：
- DKMS 会在后台**自动为新内核重新编译并载入所有驱动**。
- **无需手动重新执行安装**，升级重启后所有硬件依然正常运作。

---

## 🧹 卸载与重置说明

若需完全清除本驱动包的所有组件并恢复系统初始状态，只需执行顶层卸载脚本：

```bash
cd galaxybook12-w720-linux-drivers
sudo ./uninstall.sh
```

卸载脚本将安全注销所有 DKMS 模块、停止并移除相关 systemd 服务、清除 udev 与 modprobe 规则文件。

---

## 📖 技术细节与历史排错反思

### 1. 为什么此前某些方案会导致开机卡死（启动卡 Logo 画面）？
- **原因**：部分旧教程推荐在 `/etc/modprobe.d/` 中配置 `options snd-hda-intel model=alc298-samsung-amp`。
- **真相**：Linux 内核自带的 `alc298-samsung-amp` 预设代码是为三星某些传统笔记本设计的，它会在初始化时死板地向 I2C 地址 `0x3a` 和 `0x39` 发送指令以探测 Maxim 功放。然而 Galaxy Book 12 平板并不存在这两个 I2C 芯片，导致内核 I2C 总线长时间挂起、死锁超时，进而阻断图形会话（GDM/LightDM）启动。
- **本方案修复**：彻底摒弃内核内置的不匹配选项，采用标准的原生驱动加载参数，在用户态完成针对性的智能功放激活，开机毫秒级响应，永不卡死。

### 2. 为什么 Galaxy Book 12 的音频此前一直难以解决？
- **硬件拓扑特殊**：W720 采用了极为特殊的独立功放架构——左声道功放位于 I2C `0x31`，右声道功放位于 I2C `0x34`，DSP 滤波位于 `0x1b`。
- **引脚映射差异**：BIOS 默认配置将绝大多数 Pin 置为保留态。机身主扬声器位于物理 Node `0x17`，耳机位于 Node `0x21`，且功放和耳放均依赖 Node `0x1a` 的 `VREF 100% (0xc5)` 供电轨。本驱动包通过 `alc298_init` 在底层一次性注入官方专属全套系数与偏置，彻底打通通道。

### 3. 为什么原版摄像头模块在内核 7.0 下无法编译？
- **文件损坏**：原 GitHub 仓库中的 `int3472-mod/common.h` 实际为网络下载失败保存的 `404: Not Found` 文本错误文件。
- **内核接口升级**：内核 6.x/7.x 重构了 INT3472 LED 注册子系统。本驱动包对代码进行了精确重构，在兼容新内核的同时完整保留了三星专属的 `SONY258A` 与 `INT347F` 摄像头传感器电源引脚调度逻辑。
