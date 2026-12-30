param([string]$Sdk = "$PSScriptRoot\..\sdk",[string]$Destination = "$PSScriptRoot\..\Windows")
$ErrorActionPreference='Stop'
$compiler="$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
$lib=Join-Path $Sdk 'lib\net462'
New-Item -ItemType Directory -Force -Path $Destination | Out-Null
foreach($file in @('Microsoft.Web.WebView2.Core.dll','Microsoft.Web.WebView2.WinForms.dll')) {
 Copy-Item -LiteralPath (Join-Path $lib $file) -Destination $Destination -Force
}
Copy-Item -LiteralPath "$Sdk\runtimes\win-x64\native\WebView2Loader.dll" -Destination $Destination -Force
Copy-Item -LiteralPath "$Sdk\LICENSE.txt" -Destination "$Destination\WebView2-LICENSE.txt" -Force
& $compiler /nologo /optimize+ /platform:x64 /target:winexe /utf8output /codepage:65001 /reference:System.dll /reference:System.Drawing.dll /reference:System.Windows.Forms.dll "/reference:$lib\Microsoft.Web.WebView2.Core.dll" "/reference:$lib\Microsoft.Web.WebView2.WinForms.dll" "/resource:$PSScriptRoot\game.html,game.html" "/win32icon:$PSScriptRoot\River.ico" "/out:$Destination\RiverSprint.exe" "$PSScriptRoot\Sprint.cs"
if ($LASTEXITCODE -ne 0){throw 'Sprint build failed'}
Get-Item -LiteralPath "$Destination\RiverSprint.exe" | Select-Object Name,Length
