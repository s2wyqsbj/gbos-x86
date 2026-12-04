# 三星 Galaxy Book 12 (SM-W720) 极简重装速查手册

如果您重装了操作系统，或者在其他电脑上备份了本驱动包，只需按照以下两步操作即可恢复全部硬件功能：

---

### 第一步：安装编译依赖（仅需执行一次）

打开终端，复制并运行以下命令安装必需的构建工具与开发库：

```bash
sudo apt update && sudo apt install -y build-essential linux-headers-$(uname -r) dkms libcamera-tools iio-sensor-proxy libudev-dev pkg-config libglib2.0-dev
```

---

### 第二步：一键安装驱动

解压驱动包并进入目录：
```bash
unzip galaxybook12-w720-linux-drivers-fixed.zip
cd galaxybook12-w720-linux-drivers
```

执行主安装程序：
```bash
sudo ./install.sh
```
*(如果提示权限问题，也可以直接执行 `sudo bash install.sh`)*

---

### 第三步：重启电脑

```bash
sudo reboot
```

---

### 驱动功能速查与测试

| 模块 | 测试/使用命令 | 正常表现 |
| :--- | :--- | :--- |
| **声音** | `speaker-test -c 2 -twav` | 左右扬声器清晰发出 "Front Left" / "Front Right" 语音 |
| **屏幕色彩** | `galaxybook-colorprofile` | 弹出菜单，可切换 AdobeRGB / DCI-P3 / sRGB 色彩模式 |
| **重力感应** | `monitor-sensor` | 旋转平板时输出当前朝向 (`normal`, `bottom-up` 等) |
| **摄像头** | `cam -l` 或打开网页摄像头测试 | 列出 `imx258` (后置 1300W) 与 `imx241` (前置 500W) |
| **自动亮度** | `systemctl --user status galaxybook-autobrightness` | 显示 active (running)，遮挡屏幕上方光感时亮度平滑变化 |

---

### 卸载驱动（如需恢复出厂）

```bash
cd galaxybook12-w720-linux-drivers
sudo ./uninstall.sh
```
