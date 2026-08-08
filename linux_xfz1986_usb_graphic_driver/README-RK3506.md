# RK3506：xfz Linux 上位机驱动（未在本机实测）

目录：`linux_xfz1986_usb_graphic_driver/`  
这是上游 xfz 的 **Linux DRM USB 主机驱动**（内核模块），已按本板对齐：

| 项 | 值 |
|----|-----|
| VID:PID | `303A:2986`（仍兼容旧 `1986`） |
| 默认分辨率 | 480×800（优先解析 USB 产品串 `R480x800`） |
| 编码 | JPEG `Ejpg`（默认 quality 6） |
| JPEG 上限 | 300 KiB（对齐 `Bl300`） |
| 能力串回退 | `rk3506udisp0_R480x800_Ejpg6_Fps60_Bl300` |

## 编译（在 Ubuntu 主机上）

需要：`build-essential`、当前内核的 `linux-headers-$(uname -r)`。

```bash
cd linux_xfz1986_usb_graphic_driver
make
# 得到 xfz1986_udisp.ko
```

内核 API 偏新（`devm_drm_dev_alloc` 等，约 5.15+）。若头文件/符号对不上，需按本机内核版本改 DRM 初始化代码。

## 加载

```bash
sudo modprobe drm
sudo insmod ./xfz1986_udisp.ko
# 可选：sudo insmod ./xfz1986_udisp.ko debug_level=1
```

插上已启动 gadget 的 RK3506（`SKIP_HID=1` 亦可）。  
`dmesg` 里应看到解析到的 `w480 h800 enc3 quality6` 一类日志，并出现 DRM 连接器。

卸载：`sudo rmmod xfz1986_udisp`

## 注意

- **不是** Windows IddCx；桌面合成走 Linux DRM，体验/帧率需你自己测。
- 发送路径有约 10ms 节流，理论可超过 60fps，实际取决于编码与 USB。
- 与板端协议同 Windows 版：16 字节头 + JPEG type=3。
- 本适配只改配置/缓冲/产品串回退；未在目标 Ubuntu 上完成编译验证。
