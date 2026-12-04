# Galaxy Book 12 (SM-W720) Reference Drivers

本目录保存了用于 **Samsung Galaxy Book 12 (SM-W720)** 硬件适配的原始 Linux 参考驱动压缩包与中文速查手册：

- `三星GalaxyBook12全套驱动源码包.zip`
- `三星GalaxyBook12全套驱动包(修复版).zip`
- `重装驱动速查手册.md`

## 上游来源与版权说明（Attribution & License）

- 原始 Linux 驱动源码与补丁源自 GitHub 开源仓库：**[francescomosca/galaxybook12-w720-linux-drivers](https://github.com/francescomosca/galaxybook12-w720-linux-drivers)**，基于 **GNU General Public License v2 (GPL-2.0)** 发布（不含任何三星专有 Windows 驱动或闭源固件）。
- 本仓库已将上述驱动源码针对 `gbOS86`（`android17-6.18` 内核及无 `libudev` / `F_NOTIFY` 的 Android 用户态环境）进行了适配修改；修改后的完整 GPL-2.0 源码与变更记录位于 [../galaxybook12-drivers/](../galaxybook12-drivers/)（详见其中的 `LICENSE` 与 `CHANGES-gbos86.md`），编译产物位于 [../usb/galaxybook12/](../usb/galaxybook12/)。
