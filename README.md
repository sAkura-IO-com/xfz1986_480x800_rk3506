周末让 cursor 基于xfz1986大佬的驱动适配的，开发板是万象奥科 rk3506，太感谢xfz1986大佬无私开源的驱动和万象奥科的便宜好用的优质开发板了。

适配代码在commit提交记录里

# 驱动安装方法：


仓库内 `xfz1986-Release/` 是测试签成品（`.inf` / `.cat` / `.dll` / `xfz1986-rk3506.cer`）。用**管理员 PowerShell**按下面做。

> **支持的硬件 ID**：`USB\VID_303A&PID_2986`（RK3506 板）、`USB\VID_303A&PID_2987`（ESP32-S31 sakura-pod 副屏），均含 `&MI_00` 变体。
> 分辨率不是写死的：驱动读取 USB Product 字符串里的 `R<宽>x<高>`，例如 `R480x480_Ejpg6_Fps60_Bl128`。

### 1. 先在UEFI中关闭安全启动、再开启测试签名（只需一次，需重启）

```powershell
bcdedit /set testsigning on
# 重启后再装驱动
```

### 2. 安装测试证书

```powershell
cd xfz1986-Release

certutil -addstore -f Root .\xfz1986-rk3506.cer
certutil -addstore -f TrustedPublisher .\xfz1986-rk3506.cer
```

也可以直接用脚本一次做完「信任证书 + 清理旧驱动 + 安装」：

```powershell
# 在仓库根目录执行
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\install.ps1 -PkgDir .\xfz1986-Release
```

### 3. 安装驱动

```powershell
cd xfz1986-Release
pnputil /add-driver .\xfz1986_usb_graphic.inf /install
```

插上已启动 gadget 的板子后，设备管理器里应能看到对应显示设备；「显示设置」里多一块 480×800 屏。

### 4. 查看 / 卸载（可选）

```powershell
# 列出已发布的驱动包，找到 xfz1986 相关 oemXX.inf
pnputil /enum-drivers | Select-String -Pattern "xfz1986|303A|2986|oem" -Context 0,8

# 卸载（把 oemXX.inf 换成上面看到的名字）
pnputil /delete-driver oemXX.inf /uninstall /force
```

### 5. 打网游前关掉测试签名

```powershell
bcdedit /set testsigning off
# 重启；副屏驱动在关 testsigning 后通常无法加载
```

