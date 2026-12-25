#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$ReleaseDirectory,
    [Parameter(Mandatory = $true)][string]$DestinationDirectory,
    [string]$CliBundleDirectory,
    [ValidateSet('full', 'portable-exe')][string]$Profile = 'full',
    [string]$VcRuntimeDirectory,
    [string]$ProjectRoot
)
$ErrorActionPreference = 'Stop'

$manifestPath = Join-Path $PSScriptRoot 'payload-manifest.json'
if (-not (Test-Path -LiteralPath $manifestPath)) {
    throw "声明式打包清单缺失：$manifestPath"
}
$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$selectedComponents = @($manifest.profiles.$Profile)
if ($selectedComponents.Count -eq 0) {
    throw "打包清单中未定义 profile：$Profile"
}
if (-not $ProjectRoot) {
    $ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
}

[void][IO.Directory]::CreateDirectory($DestinationDirectory)

# 1. GUI 核心程序与显式白名单原生 DLL / data 资源（消除 *.dll 通配符带入残留旧 DLL 的风险）
if ($selectedComponents -contains 'gui-core') {
    $guiCore = $manifest.components.'gui-core'
    foreach ($file in $guiCore.rootFiles) {
        $src = Join-Path $ReleaseDirectory $file
        if (-not (Test-Path -LiteralPath $src)) {
            throw "GUI 核心分发文件缺失：$src"
        }
        Copy-Item -LiteralPath $src -Destination (Join-Path $DestinationDirectory $file)
    }
    $payloadData = Join-Path $DestinationDirectory 'data'
    [void][IO.Directory]::CreateDirectory($payloadData)
    foreach ($entry in $guiCore.dataEntries) {
        $src = Join-Path $ReleaseDirectory "data\$entry"
        if (-not (Test-Path -LiteralPath $src)) {
            throw "Flutter data 分发资源缺失：$src"
        }
        Copy-Item -LiteralPath $src -Destination $payloadData -Recurse
    }
}

# 2. Lua 侧车运行资源
if ($selectedComponents -contains 'lua-sidecar') {
    $luaSpec = $manifest.components.'lua-sidecar'
    $luaDirName = $luaSpec.directory
    $payloadLua = Join-Path $DestinationDirectory $luaDirName
    [void][IO.Directory]::CreateDirectory($payloadLua)
    foreach ($file in $luaSpec.files) {
        $src = Join-Path $ReleaseDirectory "$luaDirName\$file"
        if (-not (Test-Path -LiteralPath $src)) {
            throw "Lua 侧车分发资源缺失：$src"
        }
        Copy-Item -LiteralPath $src -Destination (Join-Path $payloadLua $file)
    }
}

# 3. 完整版 probe-rs RTT 驱动后端侧车（由 RuntimeArtifactLocator 供 GUI 与 CLI 共享定位）
if ($selectedComponents -contains 'rtt-probe-sidecar') {
    $rttSpec = $manifest.components.'rtt-probe-sidecar'
    $rttName = $rttSpec.executable
    $rttCandidates = @(Join-Path $ReleaseDirectory $rttName)
    foreach ($rel in $rttSpec.fallbackRelativePaths) {
        $rttCandidates += (Join-Path $ProjectRoot $rel)
    }
    $foundRtt = $rttCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if ($foundRtt) {
        Copy-Item -LiteralPath $foundRtt -Destination (Join-Path $DestinationDirectory $rttName)
    } elseif (-not $rttSpec.optional) {
        throw "RTT 侧车分发产物缺失：$rttName"
    }
}

# 4. 无头 CLI（bin/clovecom.exe + lib/ 原生资产）；portable-exe 单 EXE 启动器不包含此组件
if ($selectedComponents -contains 'cli') {
    $cliSpec = $manifest.components.'cli'
    $cliSourceRoot = if ($CliBundleDirectory) { $CliBundleDirectory } else { $ReleaseDirectory }
    $payloadBin = Join-Path $DestinationDirectory 'bin'
    $payloadLib = Join-Path $DestinationDirectory 'lib'
    $cliExe = Join-Path $cliSourceRoot "bin\$($cliSpec.binFiles[0])"
    if (Test-Path -LiteralPath $cliExe) {
        [void][IO.Directory]::CreateDirectory($payloadBin)
        foreach ($file in $cliSpec.binFiles) {
            $src = Join-Path $cliSourceRoot "bin\$file"
            if (-not (Test-Path -LiteralPath $src)) { throw "CLI 二进制缺失：$src" }
            Copy-Item -LiteralPath $src -Destination (Join-Path $payloadBin $file)
        }
        [void][IO.Directory]::CreateDirectory($payloadLib)
        foreach ($file in $cliSpec.libFiles) {
            $src = Join-Path $cliSourceRoot "lib\$file"
            if (-not (Test-Path -LiteralPath $src)) { throw "CLI 原生资产缺失：$src" }
            Copy-Item -LiteralPath $src -Destination (Join-Path $payloadLib $file)
        }
    } elseif ($CliBundleDirectory) {
        throw "CLI 构建产物缺失：$cliExe"
    }
}

# 5. 最小必需 VC++ CRT（仅复制 3 个核心 DLL，淘汰约 1.08 MB 冗余 redist DLL）
if (($selectedComponents -contains 'vc-crt-minimal') -and $VcRuntimeDirectory) {
    $crtSpec = $manifest.components.'vc-crt-minimal'
    foreach ($dll in $crtSpec.dlls) {
        $src = Join-Path $VcRuntimeDirectory $dll
        if (-not (Test-Path -LiteralPath $src)) {
            throw "VC++ 最小运行库缺失：$src"
        }
        Copy-Item -LiteralPath $src -Destination (Join-Path $DestinationDirectory $dll)
    }
}
