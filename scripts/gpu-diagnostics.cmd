@echo off
setlocal
chcp 65001 >nul
pushd "%~dp0" || exit /b 1
if not exist ".\clovecom.exe" (
  echo 请完整解压测试包，并在 clovecom.exe 所在目录运行本脚本。
  pause
  exit /b 1
)
echo 正在检测显卡和驱动。窗口打开后，请连续滚动会话视窗约 10 秒。
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -Command ^
  "$ErrorActionPreference='Stop';" ^
  "$file=Join-Path $env:TEMP 'clovecom_gpu.txt';" ^
  "$app=Start-Process -FilePath '.\clovecom.exe' -ArgumentList '--gpu-diagnostics' -PassThru;" ^
  "$ready=$false; for($i=0;$i -lt 200;$i++) {" ^
  "  Start-Sleep -Milliseconds 100; $text=Get-Content -LiteralPath $file -Raw -Encoding UTF8 -ErrorAction SilentlyContinue;" ^
  "  if($text -match ('PID='+$app.Id+'\b') -and $text -match '检测结论：') { $ready=$true; break };" ^
  "  if($app.HasExited) { break }" ^
  "}; if(!$ready) { throw '未获取本次启动的报告。请检查是否使用了同一压缩包内的新版 clovecom.exe。' };" ^
  "$text; $result=@(); Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | ForEach-Object { $result+=('系统显卡：'+$_.Name+'  驱动：'+$_.DriverVersion+'  设备状态码：'+$_.ConfigManagerErrorCode) };" ^
  "$hardware=$text -match '(?m)^窗口实际设备：.*硬件设备';" ^
  "if(($text -match '(?m)^窗口实际设备：.*软件设备') -and ($result -match 'Sangfor TitanGPU')) { $result+='检测到深信服 TitanGPU。请管理员确认本桌面已分配支持 DirectX 11 的 vGPU 或直通显卡，并检查来宾驱动。' };" ^
  "$result; $app.Refresh(); $cpu=$app.TotalProcessorTime.TotalMilliseconds; $watch=[Diagnostics.Stopwatch]::StartNew();" ^
  "for($i=1;$i -le 10;$i++) {" ^
  "  Start-Sleep -Seconds 1; if($app.HasExited) { break }; $app.Refresh();" ^
  "  $next=$app.TotalProcessorTime.TotalMilliseconds; $load=($next-$cpu)*100/$watch.Elapsed.TotalMilliseconds/[Environment]::ProcessorCount; $watch.Restart(); $cpu=$next;" ^
  "  $line=('{0,2}  进程 CPU {1:N1}%%' -f $i,$load);" ^
  "  if($hardware) {" ^
  "    $gpu=Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine -Filter ('Name LIKE ''pid_'+$app.Id+'_%%''') -ErrorAction SilentlyContinue | Where-Object { $_.Name -like ('pid_'+$app.Id+'_*') } | Measure-Object UtilizationPercentage -Maximum;" ^
  "    $g=if($null -eq $gpu.Maximum) { '无计数器数据' } elseif($gpu.Maximum -gt 100) { '计数器读数异常' } else { [string]$gpu.Maximum+'%%' };" ^
  "    $line+='  最忙 GPU 引擎 '+$g" ^
  "  }; $line; $result+=$line" ^
  "}; if((Get-Content -LiteralPath $file -Raw -Encoding UTF8) -match ('PID='+$app.Id+'\b')) { Add-Content -LiteralPath $file -Encoding UTF8 -Value $result; '报告位置：'+$file }"
popd
pause
