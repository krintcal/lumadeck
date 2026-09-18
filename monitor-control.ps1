[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("List", "Set")]
    [string]$Action,

    [string]$MonitorId,

    [ValidateRange(0, 100)]
    [int]$Brightness
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$modulePath = Join-Path $PSScriptRoot "MonitorControl.psm1"
Import-Module $modulePath -Force

if ($Action -eq "List") {
    Get-MonitorSnapshot | ConvertTo-Json -Depth 4
    return
}

if (-not $PSBoundParameters.ContainsKey("MonitorId")) {
    throw "MonitorId is required when Action is Set."
}

if (-not $PSBoundParameters.ContainsKey("Brightness")) {
    throw "Brightness is required when Action is Set."
}

$updatedBrightness = Set-MonitorBrightnessValue -MonitorId $MonitorId -Brightness $Brightness

[pscustomobject]@{
    MonitorId = $MonitorId
    RequestedBrightness = $Brightness
    Brightness = $updatedBrightness
    Updated = $true
} | ConvertTo-Json -Depth 3
