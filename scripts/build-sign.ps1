# xfz1986 RK3506 USB Display - 驱动打包与签名脚本
#
# 用途：对已有 DLL 重新生成 CAT 并签名，产出可安装的测试驱动包。
#       INF 的硬件 ID 改动不需要重新编译 DLL（HWID 只存在于 INF 中）。
#
# 前置条件：
#   - Windows SDK 10.0.28000.0（Inf2Cat / signtool）
#   - 管理员 PowerShell（需要写入本地计算机证书存储）
#
# 用法：
#   1. 把 xfz1986_usb_graphic.dll 和 xfz1986_usb_graphic.inf 放到 $PkgDir
#   2. 以管理员身份运行：
#        powershell -NoProfile -ExecutionPolicy Bypass -File .\build-sign.ps1
#
# 产出：
#   $PkgDir\xfz1986_usb_graphic.dll   （已签名）
#   $PkgDir\xfz1986_usb_graphic.cat   （已签名）
#   $PkgDir\xfz1986-rk3506.cer        （测试证书公钥，供目标机导入信任）

[CmdletBinding()]
param(
    [string]$PkgDir   = 'C:\xfzwork\package',
    [string]$WorkDir  = 'C:\xfzwork',
    [string]$PfxPath  = '',
    [string]$PfxPass  = 'rk3506',
    [string]$Subject  = 'CN=RK3506 USB Display Test Only',
    [switch]$NewCert,                                   # 强制新建证书
    [string]$SdkBin   = 'C:\Program Files (x86)\Windows Kits\10\bin\10.0.28000.0'
)

$ErrorActionPreference = 'Stop'

# 某些环境的 PSModulePath 被 PowerShell 7 污染，导致 Security 模块加载失败
$env:PSModulePath = 'C:\Users\' + $env:USERNAME + '\Documents\WindowsPowerShell\Modules;' +
                    'C:\Program Files\WindowsPowerShell\Modules;' +
                    'C:\WINDOWS\system32\WindowsPowerShell\v1.0\Modules'

$signtool = Join-Path $SdkBin 'x64\signtool.exe'
$inf2cat  = Join-Path $SdkBin 'x86\Inf2Cat.exe'
if (-not (Test-Path $signtool)) { throw "找不到 signtool: $signtool" }
if (-not (Test-Path $inf2cat))  { throw "找不到 Inf2Cat: $inf2cat" }

$dll = Join-Path $PkgDir 'xfz1986_usb_graphic.dll'
$inf = Join-Path $PkgDir 'xfz1986_usb_graphic.inf'
$cat = Join-Path $PkgDir 'xfz1986_usb_graphic.cat'
$cer = Join-Path $PkgDir 'xfz1986-rk3506.cer'
foreach ($f in @($dll, $inf)) {
    if (-not (Test-Path $f)) { throw "缺少文件: $f" }
}

New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
if (-not $PfxPath) { $PfxPath = Join-Path $WorkDir 'xfz1986-rk3506.pfx' }

# ---------------------------------------------------------------- 1. 证书
Write-Host '=== 1. 准备代码签名证书 ===' -ForegroundColor Cyan
$cert = $null
if (-not $NewCert -and (Test-Path $PfxPath)) {
    # 注意：不要用 Get-PfxCertificate，它会弹出交互式密码提示导致脚本挂住
    $secure = ConvertTo-SecureString -String $PfxPass -Force -AsPlainText
    $imported = Import-PfxCertificate -FilePath $PfxPath `
        -CertStoreLocation 'Cert:\CurrentUser\My' -Password $secure -Exportable
    $cert = Get-Item ("Cert:\CurrentUser\My\" + $imported.Thumbprint)
    Write-Host ("复用已有 pfx: " + $cert.Thumbprint)
} else {
    Get-ChildItem Cert:\CurrentUser\My |
        Where-Object { $_.Subject -eq $Subject } | Remove-Item -Force -ErrorAction SilentlyContinue
    Write-Host '新建自签名代码签名证书...'
    $cert = New-SelfSignedCertificate `
        -Type CodeSigningCert `
        -Subject $Subject `
        -CertStoreLocation 'Cert:\CurrentUser\My' `
        -KeyAlgorithm RSA -KeyLength 2048 -HashAlgorithm SHA256 `
        -KeyUsage DigitalSignature `
        -NotAfter (Get-Date).AddYears(10)
    $secure = ConvertTo-SecureString -String $PfxPass -Force -AsPlainText
    Export-PfxCertificate -Cert $cert -FilePath $PfxPath -Password $secure | Out-Null
    Write-Host ("新建证书 Thumbprint = " + $cert.Thumbprint)
}

Write-Host '=== 2. 导出公钥 cer ===' -ForegroundColor Cyan
Export-Certificate -Cert $cert -FilePath $cer -Force | Out-Null

Write-Host '=== 3. INF 规范化（无 BOM + CRLF） ===' -ForegroundColor Cyan
# Inf2Cat 对 UTF-16 / LF 换行很敏感，必须写成 ASCII + CRLF
$lines = Get-Content -Path $inf
$text  = ($lines -join "`r`n") + "`r`n"
$ascii = New-Object System.Text.ASCIIEncoding
[System.IO.File]::WriteAllText($inf, $text, $ascii)
$head = [System.IO.File]::ReadAllBytes($inf)[0..3] | ForEach-Object { $_.ToString('x2') }
Write-Host ("INF 头 4 字节: " + ($head -join ' '))
if (($head -join ' ') -ne '3b 0d 0a 3b') {
    Write-Warning 'INF 头不是 ;CRLF;，Inf2Cat 可能会失败'
}

Write-Host '=== 4. 签名 DLL（必须早于 Inf2Cat） ===' -ForegroundColor Cyan
& $signtool sign /f $PfxPath /p $PfxPass /fd SHA256 $dll
if ($LASTEXITCODE -ne 0) { throw 'DLL 签名失败' }

Write-Host '=== 5. 生成 CAT ===' -ForegroundColor Cyan
Remove-Item $cat -Force -ErrorAction SilentlyContinue
& $inf2cat /driver:$PkgDir /os:10_X64
if ($LASTEXITCODE -ne 0) { throw 'Inf2Cat 失败' }

Write-Host '=== 6. 签名 CAT ===' -ForegroundColor Cyan
& $signtool sign /f $PfxPath /p $PfxPass /fd SHA256 $cat
if ($LASTEXITCODE -ne 0) { throw 'CAT 签名失败' }

Write-Host '=== 7. 校验签名 ===' -ForegroundColor Cyan
& $signtool verify /pa /v $dll
& $signtool verify /pa /v $cat
if ($LASTEXITCODE -ne 0) { throw '签名校验失败' }

Write-Host '=== 完成 ===' -ForegroundColor Green
Get-ChildItem $PkgDir | Select-Object Name, Length, LastWriteTime | Format-Table -AutoSize
Write-Host ("签名证书: " + $Subject)
Write-Host ("Thumbprint: " + $cert.Thumbprint)
Write-Host '下一步：以管理员身份运行 install.ps1 安装驱动，'
Write-Host '      或手动执行 README 中的 certutil / pnputil 命令。'
