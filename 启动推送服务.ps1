# 客服来电 · 推送服务启动器
# 双击运行：检查配置 -> 启动 Node 服务 -> 显示本机地址

$ErrorActionPreference = 'Continue'
$server = Join-Path $PSScriptRoot 'server'
Set-Location $server

$node = "C:\Program Files\nodejs\node.exe"
if (-not (Test-Path $node)) {
    Write-Host "找不到 Node.js：$node" -ForegroundColor Red
    Write-Host "请先安装 Node.js（nodejs.org 下载 LTS 版）" -ForegroundColor Yellow
    Read-Host "按回车关闭"
    exit 1
}

if (-not (Test-Path ".\config.json")) {
    Copy-Item ".\config.example.json" ".\config.json"
    Write-Host "已生成 config.json，请按下面 4 项填写后重新双击本脚本：" -ForegroundColor Yellow
    Write-Host "  keyFile  = 你的 AuthKey_XXXX.p8 文件名（放到本目录）"
    Write-Host "  keyId    = 开发者后台 Keys 页面里的 10 位 Key ID"
    Write-Host "  teamId   = 开发者后台右上角账号信息里的 10 位 Team ID"
    Write-Host "  bundleId = 你申请的 Bundle ID，必须和 App 里一致"
    Start-Process notepad.exe ".\config.json"
    Read-Host "填好保存后按回车继续"
}

$cfg = Get-Content ".\config.json" -Raw | ConvertFrom-Json
if (-not (Test-Path (Join-Path $server $cfg.keyFile))) {
    Write-Host "config.json 里写的 keyFile（$($cfg.keyFile)）在本目录找不到" -ForegroundColor Red
    Write-Host "把从苹果后台下载的 .p8 文件复制到：$server"
    Read-Host "按回车关闭"
    exit 1
}

Write-Host ""
Write-Host "正在启动推送服务..." -ForegroundColor Green
Write-Host "保持这个窗口开着，关掉窗口就收不到来电了" -ForegroundColor Yellow
Write-Host ""
& $node server.js

Write-Host ""
Write-Host "服务已退出。看上面最后几行报错内容。" -ForegroundColor Yellow
Read-Host "按回车关闭"
