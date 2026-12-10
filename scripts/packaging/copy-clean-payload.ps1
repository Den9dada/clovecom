#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$ReleaseDirectory,
    [Parameter(Mandatory = $true)][string]$DestinationDirectory,
    [string]$CliBundleDirectory
)
$ErrorActionPreference = 'Stop'
[void][IO.Directory]::CreateDirectory($DestinationDirectory)
# 仅交付程序与 Flutter 必需资源，不复制本地配置、导入文件或历史记录。
Get-ChildItem -LiteralPath $ReleaseDirectory -File |
    Where-Object { $_.Name -eq 'clovecom.exe' -or $_.Extension -eq '.dll' } |
    Copy-Item -Destination $DestinationDirectory
$payloadData = Join-Path $DestinationDirectory 'data'
[void][IO.Directory]::CreateDirectory($payloadData)
foreach ($resource in @('app.so', 'icudtl.dat', 'flutter_assets')) {
    Copy-Item -LiteralPath (Join-Path $ReleaseDirectory "data\$resource") -Destination $payloadData -Recurse
}
# Lua 是应用必需运行资源；仅复制固定文件，避免带入用户脚本或日志。
$payloadLua = Join-Path $DestinationDirectory 'lua'
[void][IO.Directory]::CreateDirectory($payloadLua)
foreach ($resource in @('clovecom_lua_runner.exe', 'host_sdk.lua', 'README', 'LICENSE')) {
    Copy-Item -LiteralPath (Join-Path $ReleaseDirectory "lua\$resource") -Destination $payloadLua
}
# 无头 CLI 采用 bin/clovecom.exe 目录隔离布局，随附 lib/ 原生共享资产（如 clovecom_serial_loop.dll）。
$cliSourceRoot = if ($CliBundleDirectory) { $CliBundleDirectory } else { $ReleaseDirectory }
$cliExe = Join-Path $cliSourceRoot 'bin\clovecom.exe'
if (Test-Path -LiteralPath $cliExe) {
    $payloadBin = Join-Path $DestinationDirectory 'bin'
    [void][IO.Directory]::CreateDirectory($payloadBin)
    Copy-Item -LiteralPath $cliExe -Destination (Join-Path $payloadBin 'clovecom.exe')
    $cliLibDir = Join-Path $cliSourceRoot 'lib'
    if (Test-Path -LiteralPath $cliLibDir) {
        $payloadLib = Join-Path $DestinationDirectory 'lib'
        [void][IO.Directory]::CreateDirectory($payloadLib)
        Get-ChildItem -LiteralPath $cliLibDir -Filter '*.dll' -File |
            Copy-Item -Destination $payloadLib
    }
} elseif ($CliBundleDirectory) {
    throw "CLI 构建产物缺失：$cliExe"
}
