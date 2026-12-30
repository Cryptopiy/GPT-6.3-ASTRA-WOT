param([string]$Folder)
$ErrorActionPreference='Stop'
$homeDir=(Resolve-Path -LiteralPath $Folder).Path
$exe=(Resolve-Path -LiteralPath (Join-Path $homeDir 'IronVale.exe')).Path
$packet=Join-Path $homeDir 'IronVale.pck'
$log=Join-Path (Resolve-Path '..') ('IronVale-Windows-'+[DateTime]::UtcNow.Ticks+'.log')
$pi=[Diagnostics.ProcessStartInfo]::new()
$pi.FileName=$exe
$pi.WorkingDirectory=$homeDir
$pi.UseShellExecute=$false
$pi.CreateNoWindow=$true
$pi.WindowStyle=[Diagnostics.ProcessWindowStyle]::Hidden
$pi.Arguments='--headless --audio-driver Dummy --log-file "'+$log+'" --disable-crash-handler --quit-after 14 -- --iv-check'
$p=[Diagnostics.Process]::Start($pi)
if(-not $p.WaitForExit(75000)) { $p.Kill(); throw 'Test timed out' }
"Win64 headless exit "+$p.ExitCode
$report=Get-Content -LiteralPath $log -Raw
if ($p.ExitCode -ne 0 -or $report -match 'ERROR|WARNING' -or $report -notmatch 'IV_READY') { $report.Substring(0,[math]::Min(1100,$report.Length)); throw 'Packed game failed' }
$report.Trim()
"Packed game resources verified"
