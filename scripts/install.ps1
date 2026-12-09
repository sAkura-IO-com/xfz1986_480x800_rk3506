# xfz1986 RK3506 USB Display - 驱动安装脚本
#
# 用途：信任测试证书、清理旧版驱动包、安装新版驱动。
#
# 前置条件：
#   - 管理员 PowerShell
#   - 驱动包已由 build-sign.ps1 生成（同目录下有 .inf / .dll / .cat / .cer）
#
# 用法：
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
#
# 说明：
#   - 本脚本使用 pnputil，适用于 Windows 10 / 11。
#   - Secure Boot 开启时，自签名 UMDF 驱动通常需要同时开启测试签名
#     （bcdedit /set testsigning on 后重启）。部分机器在 developersigning
#     状态下也能加载。

[CmdletBinding()]
param(
    [string]$PkgDir = $PSScriptRoot,
    [string]$CerName = 'xfz1986-rk3506.cer',
    [string]$InfName = 'xfz1986_usb_graphic.inf',
    [switch]$KeepOldDriver
)

$ErrorActionPreference = 'Stop'

# 某些环境的 PSModulePath 被 PowerShell 7 污染，导致 Security 模块加载失败
$env:PSModulePath = 'C:\Users\' + $env:USERNAME + '\Documents\WindowsPowerShell\Modules;' +
                    'C:\Program Files\WindowsPowerShell\Modules;' +
                    'C:\WINDOWS\system32\WindowsPowerShell\v1.0\Modules'

$cer = Join-Path $PkgDir $CerName
$inf = Join-Path $PkgDir $InfName
if (-not (Test-Path $cer)) { throw "缺少证书: $cer" }
if (-not (Test-Path $inf)) { throw "缺少 INF: $inf" }

# 提前检查管理员权限，避免执行到一半失败
$principal = New-Object Security.Principal.WindowsPrincipal(
    [Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw '请以管理员身份运行此脚本（右键 PowerShell -> 以管理员身份运行）'
}

Write-Host '=== 1. 信任测试证书 ===' -ForegroundColor Cyan
Import-Certificate -FilePath $cer -CertStoreLocation 'Cert:\LocalMachine\Root' | Out-Null
Import-Certificate -FilePath $cer -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' | Out-Null
Write-Host '证书已导入 Root + TrustedPublisher'

Write-Host '=== 2. 检查测试签名状态 ===' -ForegroundColor Cyan
$bcd = bcdedit /enum '{current}' | Out-String
if ($bcd -match 'testsigning\s+Yes') {
    Write-Host '测试签名已开启'
} else {
    Write-Warning '测试签名未开启。若驱动加载失败，请执行：bcdedit /set testsigning on 并重启'
}

if (-not $KeepOldDriver) {
    Write-Host '=== 3. 清理旧版 xfz1986 驱动包 ===' -ForegroundColor Cyan
    $cur = $null
    $target = $null
    pnputil /enum-drivers | ForEach-Object {
        if ($_ -match '(oem\d+\.inf)') { $script:cur = $matches[1] }
        if ($_ -match 'xfz1986_usb_graphic\.inf' -and $script:cur) { $script:target = $script:cur }
    }
    if ($target) {
        Write-Host "删除旧驱动包: $target"
        pnputil /delete-driver $target /uninstall /force
    } else {
        Write-Host '未发现已安装的 xfz1986 驱动包'
    }
} else {
    Write-Host '=== 3. 跳过清理旧驱动（-KeepOldDriver） ===' -ForegroundColor Yellow
}

Write-Host '=== 4. 安装新驱动 ===' -ForegroundColor Cyan
pnputil /add-driver $inf /install
if ($LASTEXITCODE -ne 0) { throw 'pnputil 安装失败' }

Write-Host '=== 5. 重新扫描设备 ===' -ForegroundColor Cyan
pnputil /scan-devices

Write-Host '=== 6. 当前设备状态 ===' -ForegroundColor Cyan
$devs = Get-PnpDevice | Where-Object {
    $_.InstanceId -like '*VID_303A*PID_2986*' -or $_.InstanceId -like '*VID_303A*PID_2987*'
}
if ($devs) {
    $devs | Select-Object Status, Class, FriendlyName, InstanceId, Problem | Format-List
    $bad = $devs | Where-Object { $_.Status -eq 'Error' -or $_.Problem -ne 'CM_PROB_NONE' }
    if ($bad) {
        Write-Warning '有设备未正常加载，请检查：'
        Write-Warning '  - 设备是否插好、板上 gadget 是否已启动'
        Write-Warning '  - 测试签名是否开启（bcdedit /set testsigning on 后重启）'
        Write-Warning '  - 设备管理器中的错误码'
    }
} else {
    Write-Warning '未发现 VID_303A 设备。请插上板子并确认 gadget 已启动。'
}

Write-Host '=== 完成 ===' -ForegroundColor Green
Write-Host '若首次安装后屏幕没有出现，拔插一次 USB 线缆让设备重新枚举。'
