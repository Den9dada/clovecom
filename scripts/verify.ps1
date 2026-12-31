<#
.SYNOPSIS
  CloveCOM 全工作区统一验收脚本（静态分析 + Flutter 测试 + core/cli 纯 Dart 测试）。
#>
[CmdletBinding()]
param(
  [switch]$SkipAnalyze,
  [switch]$SkipFlutterTest,
  [switch]$BuildWindows
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $repoRoot
try {
  if (-not $SkipAnalyze) {
    Write-Host '==> [1/4] dart analyze (lib, packages, test, tool)' -ForegroundColor Cyan
    flutter analyze --no-pub --no-fatal-infos
    if ($LASTEXITCODE -ne 0) { throw 'Flutter 静态分析失败' }
    dart analyze packages/clovecom_core packages/clovecom_cli
    if ($LASTEXITCODE -ne 0) { throw 'Workspace 子包静态分析失败' }
  }

  if (-not $SkipFlutterTest) {
    Write-Host '==> [2/4] flutter test (root)' -ForegroundColor Cyan
    flutter test --timeout 60s --reporter compact
    if ($LASTEXITCODE -ne 0) { throw 'Flutter 测试失败' }
  }

  Write-Host '==> [3/4] dart test (packages/clovecom_core)' -ForegroundColor Cyan
  dart test --reporter compact packages/clovecom_core/test
  if ($LASTEXITCODE -ne 0) { throw 'clovecom_core 测试失败' }

  Write-Host '==> [4/4] dart test (packages/clovecom_cli)' -ForegroundColor Cyan
  dart test --reporter compact packages/clovecom_cli/test
  if ($LASTEXITCODE -ne 0) { throw 'clovecom_cli 测试失败' }

  if ($BuildWindows) {
    Write-Host '==> [5/5] flutter build windows --debug (C++ Runner 编译守卫)' -ForegroundColor Cyan
    flutter build windows --debug
    if ($LASTEXITCODE -ne 0) { throw 'Windows Debug 构建失败' }
  }

  Write-Host '==> 全工作区验收通过' -ForegroundColor Green
} finally {
  Pop-Location
}
