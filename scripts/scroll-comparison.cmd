@echo off
setlocal
chcp 65001 >nul
pushd "%~dp0" || exit /b 1
if not exist "before\clovecom.exe" goto missing
if not exist "after\clovecom.exe" goto missing
echo 将先后打开两个测试窗口，自动滚动模拟会话。无需串口，请勿移动窗口或操作滚轮。
echo 每轮预热后测量 2 秒空闲和 5 秒滚动，全程约半分钟。
set "CLOVECOM_BENCH_SCROLL=1"
set "CLOVECOM_BENCH_WORKSPACE=1"
set "CLOVECOM_BENCH_LARGE_WINDOW=1"
set "CLOVECOM_BENCH_LIMIT_FRAMES="
set "CLOVECOM_BENCH_WIN10_BORDER="
set "CLOVECOM_BENCH_SLOW_WHEEL="
if /i "%~1"=="slow" set "CLOVECOM_BENCH_SLOW_WHEEL=1"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -Command ^
  "$ErrorActionPreference='Stop';" ^
  "$root=Join-Path $env:TEMP ('CloveCOM-Scroll-'+[Guid]::NewGuid().ToString('N').Substring(0,8));" ^
  "$null=New-Item -ItemType Directory -Path $root; $report=Join-Path $root 'result.txt';" ^
  "function LogLine([string]$line) { Write-Host $line; Add-Content -LiteralPath $report -Value $line -Encoding UTF8 };" ^
  "LogLine ('CloveCOM / Impeller   '+[Environment]::OSVersion.Version+'   '+[Environment]::ProcessorCount+' 逻辑核');" ^
  "  $steps=312; if($env:CLOVECOM_BENCH_SLOW_WHEEL -eq '1') {$steps=50};" ^
  "LogLine ('使用 2400 条模拟数据，每轮滚动 '+$steps+' 步。CPU 占用按整机逻辑核计算。');" ^
  "$runs=@(); foreach ($name in @('before','after')) {" ^
  "  if ($name -eq 'before') {LogLine '---- 优化前 ----'} else {LogLine '---- 优化后 ----'};" ^
  "  $dir=Join-Path $root $name; $null=New-Item -ItemType Directory -Path $dir;" ^
  "  $env:TEMP=$dir; $env:TMP=$dir; $env:CLOVECOM_DATA_DIR=$dir;" ^
  "  $out=Join-Path $dir 'stdout.txt'; $err=Join-Path $dir 'stderr.txt';" ^
  "  $exe=Join-Path (Join-Path $PWD $name) 'clovecom.exe';" ^
  "  $p=Start-Process -FilePath $exe -PassThru -RedirectStandardOutput $out -RedirectStandardError $err;" ^
  "  $null=$p.Handle;" ^
  "  if (!$p.WaitForExit(60000)) {throw '测试超时，请关闭测试窗口后重新运行。'}; $p.WaitForExit();" ^
  "  $lines=Get-Content -LiteralPath $out -Encoding UTF8; $text=$lines -join [Environment]::NewLine;" ^
  "  $adapter=Get-Content -LiteralPath (Join-Path $dir 'clovecom_gpu.txt') -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object {$_ -match '^窗口实际设备'};" ^
  "  if ($adapter) {LogLine $adapter}; foreach($s in $lines) {if($s -match '^(软件适配器|完整工作台|视窗物理尺寸|空闲 CPU|滚动 CPU|每帧进程 CPU|构建 / 光栅化|输入到框架绘制|滚动停止)') {LogLine $s}};" ^
  "  $f=[regex]::Match($text,'每帧进程 CPU (\d+).+?P50/P95/P99 (\d+)/(\d+)');" ^
  "  $m=[regex]::Match($text,'滚动 CPU ([0-9.]+).+?耗时 (\d+) ms.+?/(\d+) 步，帧数 (\d+)');" ^
  "  $inputDelay=[regex]::Match($text,'输入到框架绘制 P50/P95/P99 \d+/(\d+)');" ^
  "  if (!$m.Success -or [int]$m.Groups[3].Value -ne $steps -or !$f.Success -or !$inputDelay.Success -or $text -notmatch '滚动停止后锚点 \d+') {throw ('未完成测试，请检查 '+$err)};" ^
  "  $runs+=[pscustomobject]@{cpu=[double]$m.Groups[1].Value; frames=[int]$m.Groups[4].Value; fps=1000*[double]$m.Groups[4].Value/[double]$m.Groups[2].Value; cost=[int]$f.Groups[1].Value; p95=[double]$f.Groups[3].Value/1000; delay=[double]$inputDelay.Groups[1].Value/1000; size=($lines -match '^视窗物理尺寸') -join ''; device=$adapter};" ^
  "  if ([double]$m.Groups[1].Value -ge 90) {LogLine '本轮 CPU 占用达到 90%% 以上。'}" ^
  "  elseif ($text -notmatch '会话视图基准通过' -or ($null -ne $p.ExitCode -and $p.ExitCode -ne 0)) {throw ('本轮未通过基准检查，详见 '+$err)}" ^
  "}; $a=$runs[0]; $b=$runs[1]; LogLine '---- 本次对比 ----';" ^
  "if ($a.device -ne $b.device -or $a.size -ne $b.size) {LogLine '两轮使用的设备或窗口尺寸不一致，请保持显示环境不变并重试。'} else {" ^
  "  LogLine ('进程 CPU  {0:N1}%%  到  {1:N1}%%' -f $a.cpu,$b.cpu);" ^
  "  LogLine ('5 秒绘制次数  {0}  到  {1}' -f $a.frames,$b.frames);" ^
  "  LogLine ('输入到框架绘制 P95  {0:N1}  到  {1:N1} 毫秒' -f $a.delay,$b.delay);" ^
  "  if ($steps -eq 312) {LogLine ('平均帧率  {0:N1}  到  {1:N1} 帧/秒' -f $a.fps,$b.fps)};" ^
  "  LogLine ('每帧 CPU 时间  {0:N1}  到  {1:N1} 毫秒' -f ($a.cost/1000),($b.cost/1000));" ^
  "  if ($steps -eq 312) {LogLine ('P95 帧间隔  {0:N1}  到  {1:N1} 毫秒' -f $a.p95,$b.p95)};" ^
  "  LogLine '正文和滑块同一帧更新时，绘制次数会减少。输入耗时不含光栅化和云桌面传输。'" ^
  "}; Write-Host ('报告位置：'+$report)"
set "RESULT=%ERRORLEVEL%"
popd
pause
exit /b %RESULT%
:missing
echo 请完整解压对比包，保留 before 和 after 两个子目录。
popd
pause
exit /b 1
