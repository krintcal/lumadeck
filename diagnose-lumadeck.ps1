[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$output = [ordered]@{}
$output.Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
$output.IsAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$output.PowerShellVersion = $PSVersionTable.PSVersion.ToString()
$output.DotNet = [System.Runtime.InteropServices.RuntimeInformation]::FrameworkDescription
$output.OSVersion = [System.Environment]::OSVersion.VersionString
$output.ProcessArchitecture = [System.Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString()
$output.Dxva2Exists = Test-Path (Join-Path $env:WINDIR "System32\dxva2.dll")
$output.User32Exists = Test-Path (Join-Path $env:WINDIR "System32\user32.dll")
$output.BuildScriptExists = Test-Path (Join-Path $PSScriptRoot "build-exe.cmd")

$runtimeRoot = Join-Path $PSScriptRoot "runtime"
$logsDir = Join-Path $runtimeRoot "logs"
$diagnosticsDir = Join-Path $runtimeRoot "diagnostics"
New-Item -ItemType Directory -Path $logsDir -Force | Out-Null
New-Item -ItemType Directory -Path $diagnosticsDir -Force | Out-Null

$exePath = Join-Path $PSScriptRoot "LumaDeck.exe"
if (Test-Path $exePath) {
    $exe = Get-Item $exePath
    $output.Executable = [ordered]@{
        Path = $exe.FullName
        Length = $exe.Length
        LastWriteTime = $exe.LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss")
    }
}

try {
    Import-Module (Join-Path $PSScriptRoot "MonitorControl.psm1") -Force
    $output.Monitors = @(Get-MonitorSnapshot)
} catch {
    $output.MonitorsError = $_.Exception.ToString()
}

$logPath = Join-Path $logsDir "LumaDeck.log"
if (-not (Test-Path $logPath)) {
    $legacyLogPath = Join-Path $PSScriptRoot "LumaDeck.log"
    if (Test-Path $legacyLogPath) {
        $logPath = $legacyLogPath
    }
}

if (Test-Path $logPath) {
    $output.LogTail = @((Get-Content $logPath -Tail 40) | ForEach-Object { [string]$_ })
}

$result = $output | ConvertTo-Json -Depth 5
$diagnosticsPath = Join-Path $diagnosticsDir "lumadeck-diagnostics.json"
$result | Set-Content $diagnosticsPath
$result
