# xfz 上位机驱动：编译与打包踩坑记录

基于本机适配 RK3506（`VID_303A&PID_2986`，480×800）时的实际经历整理。  
源码目录：`C:\Users\mchao\win10_idd_xfz1986\`（上游 [chuanjinpang/win10_idd_xfz1986…](https://github.com/chuanjinpang/win10_idd_xfz1986_usb_graphic_driver_display)）。

---

## 0. 推荐的成功编译命令（先给结论）

```powershell
# 必须用带 WDK UMDF 工具集的 MSBuild（本机是 VS 2026 Insiders；Community 可能没有）
$msbuild = "C:\Program Files\Microsoft Visual Studio\18\Insiders\MSBuild\Current\Bin\MSBuild.exe"
$proj = "C:\Users\mchao\win10_idd_xfz1986\win10_idd_xfz1986_usb_graphic_driver\idd_xfz1986_usb_graphic\idd_xfz1986_usb_graphic.vcxproj"
$wdk = "10.0.28000.0"   # 对应 “Program Files (x86)\Windows Kits\10\build\*” 下的版本目录名

& $msbuild $proj /t:Rebuild /p:Configuration=Release /p:Platform=x64 `
  /p:Driver_SpectreMitigation=false /p:SpectreMitigation=false `
  /p:WDKBuildFolder=$wdk /p:WindowsTargetPlatformVersion=$wdk `
  /p:SignMode=Off /p:EnableInf2cat=false /p:SkipPackageVerification=true
```

工程旁放 `Directory.Build.props`，把 `WDKContentRoot` 指到 **Program Files (x86)** 的 Kits（见坑 2）。

产物：`...\idd_xfz1986_usb_graphic\x64\Release\xfz1986_usb_graphic.dll`  
然后**自己** Inf2Cat + 测试证书签名，不要依赖工程内置的 TestCertificate。

---

## 1. 找不到 Windows SDK 10.0.19041.0

**现象：** `MSB8036: 找不到 Windows SDK 版本 10.0.19041.0`

**原因：** 上游 `.vcxproj` 写死旧 SDK；本机只有较新版本（如 `10.0.26100.0` / `10.0.28000.0`）。

**解决：** 把 `WindowsTargetPlatformVersion` 改成本机已装版本，并在 MSBuild 上传同一版本：

```xml
<WindowsTargetPlatformVersion>10.0.28000.0</WindowsTargetPlatformVersion>
```

---

## 2. 找不到头文件 `wudfwdm.h` / `wdf.h`（最关键的坑）

**现象：** `error C1083: 无法打开包括文件: “wudfwdm.h”`

**原因（两层）：**

1. 注册表 `KitsRoot10` 可能指向 `C:\Program Files\Windows Kits\10\`，那里**没有**完整的 `Include\wdf` / `build\…\WindowsUserModeDriver`。真正的 WDK 内容在：
   `C:\Program Files (x86)\Windows Kits\10\`
2. 即便 ContentRoot 对了，还必须设置 **`WDKBuildFolder`**（例如 `10.0.28000.0`）。为空时不会导入 UMDF/IddCx 的 props，Include 里就没有 `umdf\2.xx`。

**解决：**

- `Directory.Build.props`：

```xml
<Project>
  <PropertyGroup>
    <_XfzWdkCandidate>$(MSBuildProgramFiles32)\Windows Kits\10\</_XfzWdkCandidate>
    <WDKContentRoot Condition="'$(WDKContentRoot)' == '' and Exists('$(_XfzWdkCandidate)Include\wdf')">$(_XfzWdkCandidate)</WDKContentRoot>
  </PropertyGroup>
</Project>
```

- 命令行务必带：`/p:WDKBuildFolder=10.0.28000.0`（与 `build` 下目录名一致）
- 参考本仓库 `windows/scripts/Build-Driver.ps1` 的同一套路

头文件实际位置示例：

`C:\Program Files (x86)\Windows Kits\10\Include\wdf\umdf\2.25\wudfwdm.h`

---

## 3. 找不到工具集 `WindowsUserModeDriver10.0`

**现象：** `MSB8020: 无法找到 WindowsUserModeDriver10.0 的生成工具`

**原因：** 装了 VS 2022 Community，但 **WDK 的 VS 集成**挂在另一套 VS 上（本机是 VS 2026 Insiders）。

**解决：** 用 `vswhere -prerelease` 找到带  
`...\PlatformToolsets\WindowsUserModeDriver10.0` 的那套 MSBuild，不要想当然用最新/稳定版 VS。

---

## 4. Spectre 缓解库导致链接/配置失败

**现象：** 与 Spectre 相关的库缺失或驱动默认强制 Spectre。

**解决：** 显式关闭：

`/p:Driver_SpectreMitigation=false /p:SpectreMitigation=false`

（开发机调试可以关；量产再按需打开。）

---

## 5. 编译“成功”但没有 DLL / 签名阶段炸掉

**现象：** 日志里出现 `-> xfz1986_usb_graphic.dll`，随后：

`Invalid argument ... WDKTestCert ... for property <TestCertificate>`

目录里只剩 `.lib`/`.exp`，**DLL 不见了**。

**原因：** `idd_xfz1986_usb_graphic.vcxproj.user` 里残留了别人机器上的 `TestCertificate=CN="WDKTestCert …"`，本机证书库没有对应项，驱动签名步骤失败并清掉输出。

**解决：**

- 清空或删掉 `.vcxproj.user` 里的 `TestCertificate`
- 编译用 `/p:SignMode=Off`，**打包阶段再**用自己的测试证 `signtool sign`

---

## 6. Inf2Cat：找不到 INF / INF 无效

**现象：** `No installation INF found` 或 InfVerif `must contain [Version] section`

**原因：**

- StampInf / 编辑器把 INF 写成了 **UTF-16**
- 或 PowerShell `Set-Content` 带了 BOM / 混入异常字符

**解决：** 打包前用 **无 BOM 的 ASCII/UTF-8** 重写 INF，确认前几个字节是 `3B 0D 0A`（`;` + CRLF），不是 `3B 00`。

---

## 7. Inf2Cat：DriverVer 日期在“未来”

**现象：** `DriverVer set to a date in the future`

**原因：** StampInf 写成当天日期（例如 `08/09/2026`）；Inf2Cat 对“今天/时区”很挑剔。用正则改 `DriverVer` 时若文件是 UTF-16，**替换可能根本没生效**。

**解决：** 固定成 Inf2Cat 友好日期，并**按行**改写，例如：

`DriverVer = 01/01/2024,1.2.Mdd.Hmmss`

改完再用 `Select-String` 确认文件里真的是 `01/01/2024`。

---

## 8. 装上后设备 Code 31（无法加载驱动）

**现象：** `CM_PROB_FAILED_ADD` / 代码 31；`ProblemStatus=0xC0000001`

**原因：** 我们曾把 INF 写成 `UmdfExtensions=IddCx0104`，与上游及本机可用扩展不一致。上游能用的是 **`IddCx0102`**。另外 INF 宜用现代写法：

```inf
Include=WUDFRD.inf
Needs=WUDFRD.NT
```

而不是手写一整段过时的 `WUDFRD_ServiceInstall`（可参考本仓库 `RkUsbDisplay.inf`）。

**解决：** `UmdfExtensions=IddCx0102`，对齐 WUDFRD Include，重新打包安装。编译宏可用：

`IDDCX_VERSION_MINOR=4` + `IDDCX_MINIMUM_VERSION_REQUIRED=4`  
（与 1.4 头文件一致；INF 扩展名仍用上游的 `IddCx0102`。）

---

## 9. 不要从 `\\wsl$\...` 路径编驱动

**现象：** 链接/Inf2Cat/路径怪异，或 SARIF 解析失败。

**解决：** 源码放在盘符路径（如 `C:\Users\...`）。本仓库自研驱动也是镜像到 `%LOCALAPPDATA%\RK3506UsbDisplay\windows` 再编。

---

## 10. 上游自带 bin 也是测试签名

仓库 `bin/` 里的 DLL/CAT 签名主体是 `WDKTestCert ...`，**不是** WHQL。  
和我们自签测试证一样，目标机通常需要：

```text
bcdedit /set testsigning on
```

并信任对应测试证书。

---

## 11. 我们相对上游改了什么（提醒）

| 项 | 内容 |
|----|------|
| 模式表 | 增加 `480x800@60` |
| INF HWID | `USB\VID_303A&PID_2986` 与 `&MI_00` |
| INF 扩展 | `IddCx0102` + `Include=WUDFRD.inf` |
| 工程 | SDK 10.0.28000.0、关闭 Spectre、Directory.Build.props |

流水线（Acquire → Map → JPEG → 异步 USB → 最后 FinishedProcessingFrame）保持上游思路，这是能到 ~60fps 的关键。

---

## 相关文档

- 总安装说明：`docs/编译与安装.md`
- xfz clone 内短说明：`win10_idd_xfz1986/RK3506.md`
