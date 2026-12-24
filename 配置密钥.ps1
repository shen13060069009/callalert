# 一键配置推送凭据
# 用法：把从苹果后台下载的 AuthKey_XXXXXXXXXX.p8 放到本文件的 server 目录里，然后双击本脚本
# 它会自动读出 Key ID、问你要 Team ID、写好 config.json，并且去苹果服务器验证一遍

$ErrorActionPreference = 'Stop'
$serverDir = Join-Path $PSScriptRoot 'server'
$node = "C:\Program Files\nodejs\node.exe"

if (-not (Test-Path $node)) {
    Write-Host "找不到 Node.js，请先安装：https://nodejs.org" -ForegroundColor Red
    Read-Host "按回车关闭"; exit 1
}

Write-Host "==== 客服来电 · 凭据配置 ====" -ForegroundColor Cyan
Write-Host ""

# 1. 找 .p8
$keys = Get-ChildItem -LiteralPath $serverDir -Filter 'AuthKey_*.p8' -ErrorAction SilentlyContinue
if (-not $keys -or $keys.Count -eq 0) {
    Write-Host "在 server 目录里没找到 AuthKey_XXXXXXXXXX.p8" -ForegroundColor Red
    Write-Host ""
    Write-Host "这份文件从哪来："
    Write-Host "  developer.apple.com → Certificates, Identifiers & Profiles → Keys"
    Write-Host "  → 点 + 新建 Key，名字随便写，勾选 Apple Push Notifications service (APNs) → Continue → Register"
    Write-Host "  → 页面上的 Download 只能点一次，下载下来的就是 AuthKey_XXXXXXXXXX.p8"
    Write-Host ""
    Write-Host "把下载到的文件复制到：$serverDir"
    Read-Host "复制好之后按回车重新运行本脚本"
    exit 0
}

if ($keys.Count -gt 1) {
    Write-Host "发现多个 .p8 文件，用哪个？" -ForegroundColor Yellow
    for ($i = 0; $i -lt $keys.Count; $i++) { Write-Host ("  [" + ($i+1) + "] " + $keys[$i].Name) }
    $pick = Read-Host "输入序号"
    $keyFile = $keys[[int]$pick - 1]
} else {
    $keyFile = $keys[0]
}

# 2. 从文件名解析 Key ID
$keyId = ''
if ($keyFile.BaseName -match '^AuthKey_([A-Z0-9]{10})$') {
    $keyId = $Matches[1]
    Write-Host ("Key ID（从文件名自动读出）：" + $keyId) -ForegroundColor Green
} else {
    Write-Host "文件名不是 AuthKey_XXXXXXXXXX.p8 的标准格式，请手动输入 Key ID（10 位）：" -ForegroundColor Yellow
    $keyId = (Read-Host "Key ID").Trim().ToUpper()
}

# 3. Team ID
Write-Host ""
Write-Host "Team ID 在哪看：developer.apple.com 右上角点你的名字 → Membership details → Team ID（10 位，形如 8ABC9DEF12）"
$teamId = ''
while (-not ($teamId -match '^[A-Z0-9]{10}$')) {
    $teamId = (Read-Host "粘贴 Team ID").Trim().ToUpper()
    if (-not ($teamId -match '^[A-Z0-9]{10}$')) { Write-Host "  这不是 10 位字母数字，再试一次" -ForegroundColor Yellow }
}

# 4. Bundle ID
$defaultBundle = 'com.qiangqiang.callalert'
Write-Host ""
Write-Host ("Bundle ID 默认用：" + $defaultBundle)
Write-Host "如果你在苹果后台建的是别的名字，就在这里输入那个（必须完全一致）；直接回车用默认。"
$bundleInput = (Read-Host "Bundle ID").Trim()
if ([string]::IsNullOrWhiteSpace($bundleInput)) { $bundleInput = $defaultBundle }

# 5. 写 config.json
$cfg = [ordered]@{
    keyFile  = $keyFile.Name
    keyId    = $keyId
    teamId   = $teamId
    bundleId = $bundleInput
    port     = 8686
}
$json = $cfg | ConvertTo-Json
[System.IO.File]::WriteAllText((Join-Path $serverDir 'config.json'), $json, (New-Object System.Text.UTF8Encoding($false)))
Write-Host ""
Write-Host "config.json 已写好" -ForegroundColor Green
Get-Content (Join-Path $serverDir 'config.json')
Write-Host ""

# 6. 去苹果验证
Write-Host "正在向苹果服务器验证凭据……" -ForegroundColor Cyan
Write-Host ""
Set-Location $serverDir
& $node verify-creds.js
Write-Host ""
Read-Host "按回车关闭"
