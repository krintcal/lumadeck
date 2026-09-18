param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$exe = Join-Path $root "LumaDeck.exe"
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
    Write-Host "FAIL LumaDeck.exe was not found. Build before running monitor row identity verification."
    exit 1
}

$assembly = [Reflection.Assembly]::LoadFrom($exe)
$displaysPageType = $assembly.GetType("LumaDeckApp.DisplaysPage", $true)
$displayRowType = $assembly.GetType(
    "LumaDeckApp.DisplaysPage+MonitorControlRow",
    $true)
$monitorType = $assembly.GetType("LumaDeckApp.MonitorInfo", $true)
$sourceType = $assembly.GetType("LumaDeckApp.MonitorSource", $true)
$rowType = $assembly.GetType("LumaDeckApp.BrightnessRow", $true)
$createKeys = $rowType.GetMethod(
    "CreateReconciliationDeviceKeys",
    [Reflection.BindingFlags]::Static -bor [Reflection.BindingFlags]::NonPublic,
    $null,
    [Type[]]@([Collections.Generic.IList``1].MakeGenericType($monitorType), [long]),
    $null)

if ($null -eq $createKeys) {
    Write-Host "FAIL BrightnessRow.CreateReconciliationDeviceKeys must accept a reconciliation namespace."
    exit 2
}

if ($null -eq $displaysPageType -or $null -eq $displayRowType) {
    Write-Host "FAIL monitor row ownership must be extracted into DisplaysPage."
    exit 7
}

function New-Monitor {
    param([string]$Id, [string]$Name, [string]$Controller)

    $monitor = [Activator]::CreateInstance($monitorType, $true)
    $monitor.Id = $Id
    $monitor.Name = $Name
    $monitor.Controller = $Controller
    $monitor.Source = [Enum]::Parse($sourceType, "External")
    $monitor.CanControl = $true
    return $monitor
}

function New-MonitorList {
    param([object[]]$Items)

    $listType = [Collections.Generic.List``1].MakeGenericType($monitorType)
    $list = [Activator]::CreateInstance($listType)
    foreach ($item in $Items) {
        [void]$list.Add($item)
    }
    return ,$list
}

function Invoke-CreateKeys {
    param($Monitors, [long]$Namespace)

    return @($createKeys.Invoke($null, [object[]]@($Monitors, $Namespace)))
}

$left = New-Monitor -Id "DISPLAY1" -Name "Panel Left" -Controller "DDC/CI"
$right = New-Monitor -Id "DISPLAY1" -Name "Panel Right" -Controller "DDC/CI"
$forwardKeys = Invoke-CreateKeys -Monitors (New-MonitorList @($left, $right)) -Namespace 10
$reverseKeys = Invoke-CreateKeys -Monitors (New-MonitorList @($right, $left)) -Namespace 11

if ($forwardKeys[0] -ne $reverseKeys[1] -or $forwardKeys[1] -ne $reverseKeys[0]) {
    Write-Host "FAIL monitors with distinct stable fields must keep identity when snapshot order changes."
    exit 3
}

foreach ($key in $forwardKeys) {
    if ($key -notmatch 'EXTERNAL' -or $key -notmatch 'ID:DISPLAY1' -or $key -notmatch 'CONTROLLER:DDC/CI' -or $key -notmatch 'NAME:PANEL') {
        Write-Host "FAIL invariant monitor identity must include source, id, controller, and name. Key=$key"
        exit 4
    }
}

$duplicateA = New-Monitor -Id "DISPLAY2" -Name "Same Panel" -Controller "DDC/CI"
$duplicateB = New-Monitor -Id "DISPLAY2" -Name "Same Panel" -Controller "DDC/CI"
$duplicateList = New-MonitorList @($duplicateA, $duplicateB)
$firstGeneration = Invoke-CreateKeys -Monitors $duplicateList -Namespace 21
$secondGeneration = Invoke-CreateKeys -Monitors $duplicateList -Namespace 22

foreach ($key in $firstGeneration) {
    if ($key -notmatch 'AMBIGUOUS@21') {
        Write-Host "FAIL duplicate monitor keys must be marked with their reconciliation namespace. Key=$key"
        exit 5
    }

    if ($secondGeneration -contains $key) {
        Write-Host "FAIL truly ambiguous duplicate keys must not reconcile across snapshots. Key=$key"
        exit 6
    }
}

Write-Host "PASS monitor row identities are order-stable when distinguishable and snapshot-scoped when ambiguous."
