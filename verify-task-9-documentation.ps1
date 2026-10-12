Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path

function Get-MarkdownSection {
    param(
        [string]$Content,
        [string]$Heading
    )

    $match = [regex]::Match(
        $Content,
        "(?ms)^## " + [regex]::Escape($Heading) + "\r?$.*?(?=^## |\z)")
    return $match.Value
}

function New-Failures {
    return New-Object 'System.Collections.Generic.List[string]'
}

function Test-ReachableDefaultInvokeStep {
    param(
        [string]$ReleaseGate,
        [string]$Probe
    )

    $tokens = $null
    $parseErrors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput(
        $ReleaseGate,
        [ref]$tokens,
        [ref]$parseErrors)
    if ($parseErrors.Count -gt 0) {
        return $false
    }

    $matches = @(
        $ast.FindAll(
            {
                param($node)
                if (-not ($node -is [System.Management.Automation.Language.CommandAst])) {
                    return $false
                }
                if ($node.CommandElements.Count -lt 3 -or
                    $node.CommandElements[0].Extent.Text -ne 'Invoke-Step' -or
                    $node.Extent.Text.IndexOf($Probe, [StringComparison]::OrdinalIgnoreCase) -lt 0) {
                    return $false
                }
                return $true
            },
            $true)
    )
    if ($matches.Count -ne 1) {
        return $false
    }

    $current = $matches[0].Parent
    while ($null -ne $current) {
        if ($current -is [System.Management.Automation.Language.IfStatementAst] -or
            $current -is [System.Management.Automation.Language.ForStatementAst] -or
            $current -is [System.Management.Automation.Language.ForEachStatementAst] -or
            $current -is [System.Management.Automation.Language.WhileStatementAst] -or
            $current -is [System.Management.Automation.Language.DoWhileStatementAst] -or
            $current -is [System.Management.Automation.Language.DoUntilStatementAst] -or
            $current -is [System.Management.Automation.Language.SwitchStatementAst] -or
            $current -is [System.Management.Automation.Language.FunctionDefinitionAst] -or
            $current -is [System.Management.Automation.Language.TrapStatementAst] -or
            $current -is [System.Management.Automation.Language.CatchClauseAst]) {
            return $false
        }
        $current = $current.Parent
    }

    return $true
}

function Test-ReadmeContracts {
    param([string]$Readme)

    $failures = New-Failures
    $behavior = Get-MarkdownSection $Readme "Behavior"
    $notes = Get-MarkdownSection $Readme "Notes"
    $visualRegression = Get-MarkdownSection $Readme "Visual regression"

    if ($behavior -notmatch '(?im)A single left click opens the bottom-right quick controls flyout for quick brightness; right click opens the same flyout with commands\.') {
        $failures.Add("README Behavior must describe the shared left/right flyout routing.")
    }
    if ($behavior -notmatch '(?im)Commands are supplied by `AppCommands` and include full-panel, refresh, settings, and exit actions\.') {
        $failures.Add("README Behavior must describe the AppCommands command menu.")
    }
    if ($behavior -match '(?im)native (Windows |tray )?menu|native tray menu path') {
        $failures.Add("README Behavior must not claim a native tray menu.")
    }
    if ($Readme -match '(?im)TrayMenu\.cs') {
        $failures.Add("README must not reference the removed TrayMenu.cs architecture.")
    }
    if ($notes -notmatch '(?im)verify-source-layout\.ps1.*?AppCommands.*?TrayFlyout\.cs') {
        $failures.Add("README Notes must point source-layout verification at AppCommands and TrayFlyout.cs.")
    }
    if ($visualRegression -notmatch '(?im)verify-tray-menu-invocation\.ps1.*?hidden AppCommands command-registry compatibility probe') {
        $failures.Add("README Visual regression must describe the hidden AppCommands command-registry compatibility probe.")
    }
    if ($Readme -notmatch '(?im)80ms hover fill' -or
        $Readme -notmatch '(?im)140ms page.*?2px' -or
        $Readme -notmatch '(?im)120ms flyout.*?4px.*?no scale') {
        $failures.Add("README must document the exact hover, page, and flyout motion consumers.")
    }
    if ($Readme -notmatch '(?ims)MonitorDiscoveryCoordinator.*?independent.*?WMI.*?DDC/CI' -or
        $Readme -notmatch '(?ims)advanced capabilities.*?disclosure.*?250ms' -or
        $Readme -notmatch '(?ims)replaceable.*?generation.*?two.*?workers' -or
        $Readme -notmatch '(?ims)RoundedWindowController.*?coalesced.*?placement') {
        $failures.Add("README must document the delivered discovery, lazy advanced, bounded generation, rounded HWND, and coalesced placement architecture.")
    }

    return $failures.ToArray()
}

function Test-ReleaseGateContracts {
    param([string]$ReleaseGate)

    $failures = New-Failures
    $executable = [regex]::Replace($ReleaseGate, '(?m)^\s*#.*$', '')
    $invokeStep = [regex]::Match(
        $executable,
        '(?s)function\s+Invoke-Step\b.*?(?=\r?\nfunction\s+Get-SettingsFingerprint)')

    if (-not $invokeStep.Success -or
        $invokeStep.Value -notmatch '\$global:LASTEXITCODE\s*=\s*0' -or
        $invokeStep.Value -notmatch '&\s*\$Command' -or
        $invokeStep.Value -notmatch '(?s)if\s*\(\s*\$LASTEXITCODE\s*-ne\s*0\s*\).*?exit\s+\$LASTEXITCODE') {
        $failures.Add("verify-release.ps1 must invoke child commands and stop on their failure code.")
    }

    foreach ($probe in @(
        "verify-appearance-settings.ps1",
        "verify-optical-ui-foundation.ps1",
        "verify-tray-command-routing.ps1",
        "verify-product-shell.ps1",
        "verify-quick-brightness-page.ps1",
        "verify-product-settings-pages.ps1",
        "verify-product-shell-runtime.ps1",
        "verify-product-controls.ps1",
        "verify-monitor-snapshot-service.ps1",
        "verify-task-9-documentation.ps1",
        "verify-script-safety.ps1",
        "verify-optical-signal.ps1",
        "verify-product-shell-accessibility.ps1",
        "verify-task-4-visual-system.ps1",
        "verify-luma-aperture-performance.ps1",
        "verify-flyout-surface.ps1",
        "verify-static-ui-render.ps1"
    )) {
        $pattern = '(?s)Invoke-Step\s+"[^"]+"\s*\{\s*(?<command>powershell\s+(?:-NoProfile\s+)?(?:-STA\s+)?-ExecutionPolicy\s+Bypass\s+-File\s+\(Join-Path\s+\$root\s+"' + [regex]::Escape($probe) + '"\))\s*\}'
        $match = [regex]::Match($executable, $pattern)
        if (-not $match.Success) {
            $failures.Add("verify-release.ps1 must execute $probe through a non-interactive Invoke-Step PowerShell call.")
            continue
        }
        if ($match.Groups["command"].Value -match '(?i)-InteractiveGui') {
            $failures.Add("verify-release.ps1 must not pass -InteractiveGui to $probe in the default gate.")
        }
        if (-not (Test-ReachableDefaultInvokeStep $ReleaseGate $probe)) {
            $failures.Add("verify-release.ps1 must execute $probe through a reachable default Invoke-Step PowerShell call.")
        }
    }

    return $failures.ToArray()
}

function Test-SourceContracts {
    param(
        [string]$TrayController,
        [string]$TrayFlyout,
        [string]$ProductShell,
        [string]$UiMotion
    )

    $failures = New-Failures

    if ($TrayController -notmatch '(?s)OnTrayMouseClick.*?MouseButtons\.Left.*?Dispatch\(ToggleStatusFlyoutCore\).*?MouseButtons\.Right.*?ShowStatusFlyoutCore\(true\)') {
        $failures.Add("TrayController must route left and right clicks through the shared flyout state.")
    }
    if ($TrayController -notmatch '(?s)ShowStatusFlyoutCore\(bool openCommands\).*?flyout\.ShowNearWorkAreaCorner\(openCommands\)') {
        $failures.Add("TrayController must carry the right-click command state into TrayFlyout.")
    }
    if ($TrayController -notmatch '(?s)commands\.Register\(AppCommandId\.OpenSettings.*?OpenProductPage\(ProductPage\.Settings\)') {
        $failures.Add("TrayController must route Settings through ProductShellWindow navigation.")
    }
    if ($TrayFlyout -match '\bContextMenu\b|\bMenuItem\b' -or
        $TrayFlyout -notmatch '(?s)internal static Grid BuildCommandPanel.*?AppCommandId\.OpenPanel.*?AppCommandId\.RefreshDisplays.*?AppCommandId\.OpenSettings.*?AppCommandId\.OpenAbout.*?AppCommandId\.Exit.*?BuildCommandButton') {
        $failures.Add("TrayFlyout must build one inline AppCommands panel in panel, refresh, settings, about, exit order.")
    }
    if ($ProductShell -notmatch '(?s)pages\[ProductPage\.Displays\].*?pages\[ProductPage\.QuickBrightness\].*?pages\[ProductPage\.Settings\].*?pages\[ProductPage\.About\]') {
        $failures.Add("ProductShellWindow must own all four product pages.")
    }
    if ($ProductShell -notmatch '(?s)internal bool RequestPage\(ProductPage page\).*?pages\.ContainsKey\(page\)') {
        $failures.Add("ProductShellWindow must provide the single page-navigation path.")
    }
    if ($ProductShell -notmatch '(?s)TryShowPage\(ProductPage page\).*?pageHost\.Content\s*=\s*target\.Element\s*;.*?WpfPageTransitionAdapter\.Apply\s*\(') {
        $failures.Add("ProductShellWindow must consume the shared page transition adapter after mounting content.")
    }

    foreach ($contract in @(
        @{ Pattern = 'internal const int FlyoutMilliseconds = 120;'; Message = 'UiMotion must keep the 120ms flyout timing.' },
        @{ Pattern = 'internal const int PageMilliseconds = 140;'; Message = 'UiMotion must keep the 140ms page timing.' },
        @{ Pattern = 'internal const int PressMilliseconds = 60;'; Message = 'UiMotion must keep the 60ms press timing.' },
        @{ Pattern = 'internal const int HoverMilliseconds = 80;'; Message = 'UiMotion must keep the 80ms hover-fill timing.' },
        @{ Pattern = 'internal const int StatusMilliseconds = 120;'; Message = 'UiMotion must keep the 120ms status timing.' },
        @{ Pattern = 'new TranslateTransform(0, 2)'; Message = 'UiMotion must keep the 2px page vertical correction.' },
        @{ Pattern = 'new TranslateTransform(0, 4)'; Message = 'UiMotion must keep the 4px flyout vertical correction.' }
    )) {
        if ($UiMotion.IndexOf($contract.Pattern, [StringComparison]::Ordinal) -lt 0) {
            $failures.Add($contract.Message)
        }
    }
    if ($UiMotion -notmatch '(?s)class\s+WpfHoverFillAdapter.*?CreateAnimation.*?MotionPolicy\.HoverMilliseconds.*?brush\.BeginAnimation') {
        $failures.Add("UiMotion must connect 80ms hover fill to a real brush animation consumer.")
    }
    if ($UiMotion -notmatch '(?s)ResolveHoverBrush.*?"Primary".*?Theme\.PrimaryHoverBrush\s*\(\s*\)') {
        $failures.Add("UiMotion primary hover must resolve the distinct shared primary-hover brush.")
    }
    if ($TrayFlyout -notmatch '(?s)BuildHeaderButton.*?Theme\.EnablePressMotion\s*\(\s*button\s*\)\s*;.*?WpfHoverFillAdapter\.Bind\s*\(\s*button\s*\)') {
        $failures.Add("TrayFlyout header buttons must bind the shared hover-fill adapter after press motion.")
    }
    if ($UiMotion -notmatch '(?s)class\s+WpfPageTransitionAdapter(?=.*?UIElement\.OpacityProperty)(?=.*?TranslateTransform\.YProperty)(?=.*?MotionPolicy\.PageMilliseconds).*?class\s+WpfFlyoutEntranceAdapter') {
        $failures.Add("UiMotion must connect 140ms opacity and vertical correction to page transitions.")
    }
    $flyoutMotion = [regex]::Match(
        $UiMotion,
        '(?s)class\s+WpfFlyoutEntranceAdapter.*\z').Value
    if ([string]::IsNullOrWhiteSpace($flyoutMotion) -or
        $flyoutMotion -notmatch 'UIElement\.OpacityProperty' -or
        $flyoutMotion -notmatch 'TranslateTransform\.YProperty' -or
        $flyoutMotion -notmatch 'MotionPolicy\.FlyoutMilliseconds' -or
        $flyoutMotion -match 'ScaleTransform') {
        $failures.Add("UiMotion must connect 120ms flyout opacity and vertical correction without scale.")
    }

    return $failures.ToArray()
}

function Test-CorrectiveSourceContracts {
    param([hashtable]$Sources)

    $failures = New-Failures
    $program = $Sources["Program"]
    $trayController = $Sources["TrayController"]
    $parser = $Sources["Parser"]
    $monitorServices = $Sources["MonitorServices"]
    $snapshotService = $Sources["SnapshotService"]
    $models = $Sources["Models"]
    $displaysPage = $Sources["DisplaysPage"]
    $theme = $Sources["Theme"]
    $uiMotion = $Sources["UiMotion"]
    $trayFlyout = $Sources["TrayFlyout"]
    $coordinator = $Sources["Coordinator"]
    $windowChrome = $Sources["WindowChrome"]
    $segmentedRail = $Sources["SegmentedRail"]

    if ($program -notmatch '(?s)class\s+ExitSignalListener.*?WaitHandle\.WaitAny.*?CreateExitSignal\(.*?requestExit' -or
        $program -notmatch '(?s)using\s*\(var\s+exitSignal\s*=\s*CreateExitSignal\(.*?tray\.RequestExit') {
        $failures.Add("Program must keep a process-lifetime ExitSignalListener wired to TrayController.RequestExit.")
    }
    if ($program -notmatch '(?s)new\s+Application.*?WpfFirstFrameWarmup\.Prepare\s*\(\s*\).*?new\s+TrayController') {
        $failures.Add("Program must warm WPF text layout before constructing the tray controller.")
    }
    if ($trayController -notmatch '(?s)internal\s+void\s+RequestExit\(\).*?Exit\(\)' -or
        $trayController -notmatch '(?s)private\s+void\s+Exit\(\).*?productWindow\.RequestExit\(CompleteExit\)') {
        $failures.Add("TrayController must preserve the guarded RequestExit dispatch path.")
    }
    if ($parser -notmatch '(?s)class\s+MccsCapabilitiesParser.*?\bParseInputSourceValues\b') {
        $failures.Add("MccsCapabilitiesParser must provide the production capabilities parser.")
    }
    if ($monitorServices -notmatch '(?s)CapabilitiesRequestAndCapabilitiesReply.*?MccsCapabilitiesParser\s*\.\s*ParseInputSourceValues') {
        $failures.Add("MonitorServices must derive input sources from MCCS capabilities while the physical handle is valid.")
    }
    if ($models -notmatch '(?s)0x0F,\s*"DisplayPort-1".*?0x10,\s*"DisplayPort-2".*?0x11,\s*"HDMI-1".*?0x12,\s*"HDMI-2"') {
        $failures.Add("InputSourceNames must retain the standard MCCS DisplayPort and HDMI labels.")
    }
    if ($models -notmatch '(?s)input_source_fallback.*?"0x"\s*\+\s*value\.ToString\(\s*"X2"' -or
        $models -match '(?i)USB-C') {
        $failures.Add("InputSourceNames must retain the unknown Input 0xNN fallback and must not invent USB-C.")
    }
    if ($snapshotService -notmatch '(?s)SupportedInputSources\s*=\s*CopyInputSources') {
        $failures.Add("MonitorSnapshotService must copy capabilities into an immutable snapshot boundary.")
    }
    if ($displaysPage -notmatch '(?s)new\s+InputSourceControl\(.*?monitor\.SupportedInputSources.*?InputSourceNames\.GetSelectableValues') {
        $failures.Add("DisplaysPage must mount InputSourceControl from snapshot capabilities.")
    }
    if ($uiMotion -notmatch '(?s)class\s+WpfHoverFillAdapter.*?MotionPolicy\.HoverMilliseconds.*?ResolveHoverBrush.*?Theme\.CloseHoverBrush\(\).*?Theme\.PrimaryHoverBrush\(\)') {
        $failures.Add("WpfHoverFillAdapter must apply the shared 80ms hover role colors.")
    }
    if ($theme -notmatch '(?s)BuildCaptionButton.*?WpfHoverFillAdapter\.Bind\(btn\)' -or
        $theme -notmatch '(?s)ActionButton.*?WpfHoverFillAdapter\.Bind\(button\)') {
        $failures.Add("Theme must mount hover consumers for caption-close, primary, and secondary buttons.")
    }
    if ($trayFlyout -notmatch '(?s)BuildHeaderButton.*?WpfHoverFillAdapter\.Bind\(button\)') {
        $failures.Add("TrayFlyout must mount hover consumers for overflow, settings, and close buttons.")
    }
    if ($uiMotion -notmatch 'PressMilliseconds\s*=\s*60' -or
        $uiMotion -notmatch 'HoverMilliseconds\s*=\s*80') {
        $failures.Add("UiMotion must keep separate 60ms press and 80ms hover timings.")
    }
    if ($coordinator -notmatch '(?s)new\s+PrimaryDiscoverySession\s*\(\s*generation\s*,\s*StartLane\(\s*"External"\s*,\s*readExternal\s*,\s*externalSlots\s*,\s*false\s*\)\s*,\s*StartLane\(\s*"Internal"\s*,\s*readInternal\s*,\s*internalSlots\s*,\s*true\s*\)') {
        $failures.Add("MonitorDiscoveryCoordinator must start independent external and internal primary lanes.")
    }
    $primaryFactory = [regex]::Match(
        $monitorServices,
        '(?s)internal\s+static\s+MonitorInfo\s+CreateExternalMonitorInfo\s*\(.*?(?=private\s+static\s+IList<int>\s+CopyInputSources)')
    if (-not $primaryFactory.Success -or
        $primaryFactory.Value -match 'ReadAdvancedControls|CapabilitiesRequestAndCapabilitiesReply|ReadInputSourceValues') {
        $failures.Add("Primary external discovery must not perform advanced capability reads.")
    }
    if ($windowChrome -notmatch '(?s)internal\s+void\s+Apply\s*\(.*?regionAdapter\.SetWindowRegion\s*\(') {
        $failures.Add("RoundedWindowController.Apply must submit the rounded HWND region.")
    }
    if ($trayFlyout -match '\bUpdateLayout\s*\(') {
        $failures.Add("TrayFlyout placement must not reintroduce synchronous UpdateLayout calls.")
    }
    if ($segmentedRail -notmatch '(?s)for\s*\(var\s+index\s*=\s*0;\s*index\s*<\s*7.*?new\s+GridLength\(6\)' -or
        $segmentedRail -notmatch '(?s)Element\s*=\s*new\s+Border.*?BorderBrush\s*=\s*Brushes\.Transparent\s*,\s*BorderThickness\s*=\s*new\s+Thickness\(0\)') {
        $failures.Add("SegmentedBrightnessRail must keep four separated presets without a connected outer border.")
    }

    return $failures.ToArray()
}

function Test-CorrectiveDocumentation {
    param(
        [string]$Readme,
        [string]$Product,
        [string]$Design,
        [string]$CompletionAudit,
        [string]$SelfAudit
    )

    $failures = New-Failures
    if ($Readme -notmatch '(?im)process-lifetime.*?--exit.*?Cancel.*?failed Save.*?guarded exit') {
        $failures.Add("README must document repeated guarded external Exit after Cancel or failed Save.")
    }
    if ($Readme -notmatch '(?im)capabilities-derived.*?0x0F.*?0x10.*?0x11.*?0x12.*?Input 0xNN.*?no universal USB-C') {
        $failures.Add("README must document MCCS-derived standard, unknown, and no-USB-C input-source behavior.")
    }
    if ($Product -notmatch '(?im)guarded exit.*?Cancel.*?save failure' -or
        $Product -notmatch '(?im)MCCS capabilities.*?DisplayPort-1.*?HDMI-2.*?Input 0xNN') {
        $failures.Add("PRODUCT must state the guarded Exit and capabilities-derived input-source contract.")
    }
    if ($Design -notmatch '(?im)primary.*?secondary.*?caption-close.*?tray-overflow.*?tray-settings.*?tray-close.*?80ms.*?60ms') {
        $failures.Add("DESIGN must assign every hover-capable role to 80ms fill and keep press at 60ms.")
    }
    if ($CompletionAudit -notmatch '(?im)ExitSignalListener.*?MccsCapabilitiesParser.*?immutable.*?WpfHoverFillAdapter') {
        $failures.Add("COMPLETION_AUDIT must record the real listener, parser, immutable snapshot, and hover consumers.")
    }
    if ($SelfAudit -notmatch '(?ims)Input 0xNN.*?no universal USB-C.*?80ms hover.*?60ms press') {
        $failures.Add("SELF_AUDIT_AND_PLAN must record MCCS fallback and the distinct hover and press contract.")
    }
    foreach ($document in @($Product, $Design, $CompletionAudit, $SelfAudit)) {
        if ($document -notmatch '(?im)12/8/6' -or
            $document -notmatch '(?im)120ms' -or
            $document -notmatch '(?im)140ms' -or
            $document -notmatch '(?im)80ms' -or
            $document -notmatch '(?im)60ms') {
            $failures.Add("Product, design, and audit documentation must record the 12/8/6 geometry and 120/140/80/60 motion contract.")
            break
        }
    }
    if ($CompletionAudit -notmatch '(?ims)MonitorDiscoveryCoordinator.*?MonitorAdvancedCapabilitiesService.*?250ms.*?RoundedWindowController.*?coalesced placement.*?verify-luma-aperture-performance\.ps1') {
        $failures.Add("COMPLETION_AUDIT must record the delivered performance architecture and performance gate.")
    }
    if ($SelfAudit -notmatch '(?ims)first useful.*?250ms.*?two.*?workers.*?manual.*?hardware') {
        $failures.Add("SELF_AUDIT_AND_PLAN must record performance budgets and the permission-gated manual hardware boundary.")
    }

    return $failures.ToArray()
}

function Assert-MutationRejected {
    param(
        [string[]]$Failures,
        [string]$ExpectedFailure,
        [string]$Description
    )

    if (@($Failures | Where-Object { $_ -eq $ExpectedFailure }).Count -eq 0) {
        throw "FAIL mutation fixture was accepted: $Description"
    }
}

function Invoke-MutationFixtures {
    $fixtureRoot = Join-Path ([IO.Path]::GetTempPath()) (
        "LumaDeck-Task9-Documentation-" + [Guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $fixtureRoot -Force | Out-Null
    try {
        $nativeReadmePath = Join-Path $fixtureRoot "native-readme.md"
        [IO.File]::WriteAllText($nativeReadmePath, @'
## Behavior

A single left click opens the bottom-right quick controls flyout for quick brightness; right click opens the same flyout with commands.
Commands are supplied by `AppCommands` and include full-panel, refresh, settings, and exit actions.
The tray menu is the native Windows menu.

## Notes

Run `verify-source-layout.ps1` to confirm AppCommands and TrayFlyout.cs.

## Visual regression

Run `verify-tray-menu-invocation.ps1` for the hidden AppCommands command-registry compatibility probe.
'@)
        Assert-MutationRejected `
            -Failures (Test-ReadmeContracts ([IO.File]::ReadAllText($nativeReadmePath))) `
            -ExpectedFailure "README Behavior must not claim a native tray menu." `
            -Description "old native-menu prose"

        $isolatedReadmePath = Join-Path $fixtureRoot "isolated-keywords.md"
        [IO.File]::WriteAllText($isolatedReadmePath, @'
## Behavior

single left click
right click
AppCommands
full-panel refresh settings exit

## Notes

Run `verify-source-layout.ps1` to confirm AppCommands and TrayFlyout.cs.

## Visual regression

Run `verify-tray-menu-invocation.ps1` for the hidden AppCommands command-registry compatibility probe.
'@)
        Assert-MutationRejected `
            -Failures (Test-ReadmeContracts ([IO.File]::ReadAllText($isolatedReadmePath))) `
            -ExpectedFailure "README Behavior must describe the shared left/right flyout routing." `
            -Description "isolated behavior keywords"

        $commentReleasePath = Join-Path $fixtureRoot "comment-only-release.ps1"
        [IO.File]::WriteAllText($commentReleasePath, @'
# verify-appearance-settings.ps1
# verify-optical-ui-foundation.ps1
# verify-tray-command-routing.ps1
# verify-product-shell.ps1
# verify-quick-brightness-page.ps1
# verify-product-settings-pages.ps1
# verify-product-shell-runtime.ps1
# verify-product-controls.ps1
# verify-monitor-snapshot-service.ps1
# verify-task-9-documentation.ps1
# verify-script-safety.ps1
# verify-optical-signal.ps1
# verify-product-shell-accessibility.ps1
# verify-task-4-visual-system.ps1
# verify-luma-aperture-performance.ps1
# verify-flyout-surface.ps1
# verify-static-ui-render.ps1
'@)
        Assert-MutationRejected `
            -Failures (Test-ReleaseGateContracts ([IO.File]::ReadAllText($commentReleasePath))) `
            -ExpectedFailure "verify-release.ps1 must execute verify-appearance-settings.ps1 through a non-interactive Invoke-Step PowerShell call." `
            -Description "probe names in comments only"

        $noProfileReleasePath = Join-Path $fixtureRoot "no-profile-release.ps1"
        [IO.File]::WriteAllText($noProfileReleasePath, @'
function Invoke-Step {
    param([string]$Name, [scriptblock]$Command)
    $global:LASTEXITCODE = 0
    & $Command
    if ($LASTEXITCODE -ne 0) {
        exit $LASTEXITCODE
    }
}
function Get-SettingsFingerprint {}

Invoke-Step "Appearance" {
    powershell -NoProfile -STA -ExecutionPolicy Bypass -File (Join-Path $root "verify-appearance-settings.ps1")
}
Invoke-Step "Optical" {
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "verify-optical-ui-foundation.ps1")
}
Invoke-Step "Tray routing" {
    powershell -STA -ExecutionPolicy Bypass -File (Join-Path $root "verify-tray-command-routing.ps1")
}
Invoke-Step "Product shell" {
    powershell -NoProfile -STA -ExecutionPolicy Bypass -File (Join-Path $root "verify-product-shell.ps1")
}
Invoke-Step "Quick brightness" {
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "verify-quick-brightness-page.ps1")
}
Invoke-Step "Settings" {
    powershell -NoProfile -STA -ExecutionPolicy Bypass -File (Join-Path $root "verify-product-settings-pages.ps1")
}
Invoke-Step "Product shell runtime" {
    powershell -NoProfile -STA -ExecutionPolicy Bypass -File (Join-Path $root "verify-product-shell-runtime.ps1")
}
Invoke-Step "Product controls" {
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "verify-product-controls.ps1")
}
Invoke-Step "Monitor snapshot service" {
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "verify-monitor-snapshot-service.ps1")
}
Invoke-Step "Task 9 documentation" {
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "verify-task-9-documentation.ps1")
}
Invoke-Step "Script safety" {
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "verify-script-safety.ps1")
}
Invoke-Step "Optical signal" {
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "verify-optical-signal.ps1")
}
Invoke-Step "Accessibility" {
    powershell -NoProfile -STA -ExecutionPolicy Bypass -File (Join-Path $root "verify-product-shell-accessibility.ps1")
}
Invoke-Step "Task 4 visual system" {
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "verify-task-4-visual-system.ps1")
}
Invoke-Step "Luma Aperture performance" {
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "verify-luma-aperture-performance.ps1")
}
Invoke-Step "Flyout surface" {
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "verify-flyout-surface.ps1")
}
Invoke-Step "Static UI render" {
    powershell -NoProfile -STA -ExecutionPolicy Bypass -File (Join-Path $root "verify-static-ui-render.ps1")
}
'@)
        $validReleaseFailures = @(
            Test-ReleaseGateContracts ([IO.File]::ReadAllText($noProfileReleasePath))
        )
        if ($validReleaseFailures.Count -gt 0) {
            throw "FAIL valid non-interactive -NoProfile release fixture was rejected: $($validReleaseFailures -join '; ')"
        }

        $unreachableReleasePath = Join-Path $fixtureRoot "unreachable-release.ps1"
        $unreachableRelease = [IO.File]::ReadAllText($noProfileReleasePath)
        $appearancePattern =
            '(?s)Invoke-Step\s+"Appearance"\s*\{.*?verify-appearance-settings\.ps1"\)\s*\}'
        if (-not [regex]::IsMatch($unreachableRelease, $appearancePattern)) {
            throw "FAIL unreachable release mutation could not locate the appearance Invoke-Step."
        }
        $unreachableRelease = [regex]::Replace(
            $unreachableRelease,
            $appearancePattern,
            ('if ($false) {' + [Environment]::NewLine + '$&' + [Environment]::NewLine + '}'),
            1)
        [IO.File]::WriteAllText($unreachableReleasePath, $unreachableRelease)
        Assert-MutationRejected `
            -Failures (Test-ReleaseGateContracts ([IO.File]::ReadAllText($unreachableReleasePath))) `
            -ExpectedFailure "verify-release.ps1 must execute verify-appearance-settings.ps1 through a reachable default Invoke-Step PowerShell call." `
            -Description "required probe hidden behind if false"

        foreach ($unreachableProbe in @(
            @{
                Name = "Flyout surface"
                File = "verify-flyout-surface.ps1"
            },
            @{
                Name = "Static UI render"
                File = "verify-static-ui-render.ps1"
            })) {
            $mutatedRelease = [IO.File]::ReadAllText($noProfileReleasePath)
            $probePattern =
                '(?s)Invoke-Step\s+"' +
                [regex]::Escape($unreachableProbe.Name) +
                '"\s*\{.*?' +
                [regex]::Escape($unreachableProbe.File) +
                '"\)\s*\}'
            if (-not [regex]::IsMatch($mutatedRelease, $probePattern)) {
                throw "FAIL unreachable release mutation could not locate $($unreachableProbe.File)."
            }
            $mutatedRelease = [regex]::Replace(
                $mutatedRelease,
                $probePattern,
                ('if ($false) {' + [Environment]::NewLine + '$&' + [Environment]::NewLine + '}'),
                1)
            Assert-MutationRejected `
                -Failures (Test-ReleaseGateContracts $mutatedRelease) `
                -ExpectedFailure "verify-release.ps1 must execute $($unreachableProbe.File) through a reachable default Invoke-Step PowerShell call." `
                -Description "$($unreachableProbe.File) hidden behind if false"
        }

        $trayController = Get-Content -Raw (Join-Path $root "TrayController.cs")
        $trayFlyout = Get-Content -Raw (Join-Path $root "TrayFlyout.cs")
        $productShell = Get-Content -Raw (Join-Path $root "ProductShellWindow.cs")
        $uiMotion = Get-Content -Raw (Join-Path $root "UiMotion.cs")
        $correctiveSources = @{
            Program = Get-Content -Raw (Join-Path $root "Program.cs")
            TrayController = $trayController
            Parser = Get-Content -Raw (Join-Path $root "MccsCapabilitiesParser.cs")
            MonitorServices = Get-Content -Raw (Join-Path $root "MonitorServices.cs")
            SnapshotService = Get-Content -Raw (Join-Path $root "MonitorSnapshotService.cs")
            Models = Get-Content -Raw (Join-Path $root "Models.cs")
            DisplaysPage = Get-Content -Raw (Join-Path $root "DisplaysPage.cs")
            Theme = Get-Content -Raw (Join-Path $root "Theme.cs")
            UiMotion = $uiMotion
            TrayFlyout = $trayFlyout
            Coordinator = Get-Content -Raw (Join-Path $root "MonitorDiscoveryCoordinator.cs")
            WindowChrome = Get-Content -Raw (Join-Path $root "WindowChromeService.cs")
            SegmentedRail = Get-Content -Raw (Join-Path $root "SegmentedBrightnessRail.cs")
        }
        Assert-MutationRejected `
            -Failures (Test-SourceContracts `
                $trayController `
                $trayFlyout `
                ($productShell.Replace("WpfPageTransitionAdapter.Apply(", "RemovedPageTransition(")) `
                $uiMotion) `
            -ExpectedFailure "ProductShellWindow must consume the shared page transition adapter after mounting content." `
            -Description "removed page-transition consumer"
        Assert-MutationRejected `
            -Failures (Test-SourceContracts `
                $trayController `
                $trayFlyout `
                $productShell `
                ($uiMotion.Replace("new TranslateTransform(0, 4)", "new TranslateTransform(0, 0)"))) `
            -ExpectedFailure "UiMotion must keep the 4px flyout vertical correction." `
            -Description "removed flyout vertical correction"
        Assert-MutationRejected `
            -Failures (Test-SourceContracts `
                $trayController `
                $trayFlyout `
                $productShell `
                ($uiMotion.Replace("MotionPolicy.HoverMilliseconds", "MotionPolicy.PressMilliseconds"))) `
            -ExpectedFailure "UiMotion must connect 80ms hover fill to a real brush animation consumer." `
            -Description "removed hover-fill duration consumer"
        Assert-MutationRejected `
            -Failures (Test-SourceContracts `
                $trayController `
                $trayFlyout `
                $productShell `
                ($uiMotion.Replace("Theme.PrimaryHoverBrush()", "Theme.AccentBrush()"))) `
            -ExpectedFailure "UiMotion primary hover must resolve the distinct shared primary-hover brush." `
            -Description "identical primary normal-hover target"
        Assert-MutationRejected `
            -Failures (Test-SourceContracts `
                $trayController `
                ($trayFlyout.Replace("WpfHoverFillAdapter.Bind(button);", "")) `
                $productShell `
                $uiMotion) `
            -ExpectedFailure "TrayFlyout header buttons must bind the shared hover-fill adapter after press motion." `
            -Description "removed tray-header hover binding"
        $listenerMutation = @{} + $correctiveSources
        $listenerMutation["Program"] =
            $listenerMutation["Program"].Replace("ExitSignalListener", "RemovedExitSignalListener")
        Assert-MutationRejected `
            -Failures (Test-CorrectiveSourceContracts $listenerMutation) `
            -ExpectedFailure "Program must keep a process-lifetime ExitSignalListener wired to TrayController.RequestExit." `
            -Description "removed production external-exit listener"
        $warmupMutation = @{} + $correctiveSources
        $warmupMutation["Program"] =
            $warmupMutation["Program"].Replace(
                "WpfFirstFrameWarmup.Prepare();",
                "RemovedWpfFirstFrameWarmup();")
        Assert-MutationRejected `
            -Failures (Test-CorrectiveSourceContracts $warmupMutation) `
            -ExpectedFailure "Program must warm WPF text layout before constructing the tray controller." `
            -Description "removed production WPF text-layout warmup"
        $parserMutation = @{} + $correctiveSources
        $parserMutation["Parser"] =
            $parserMutation["Parser"].Replace("ParseInputSourceValues", "RemovedParserMethod")
        Assert-MutationRejected `
            -Failures (Test-CorrectiveSourceContracts $parserMutation) `
            -ExpectedFailure "MccsCapabilitiesParser must provide the production capabilities parser." `
            -Description "removed production MCCS parser"
        $selectorMutation = @{} + $correctiveSources
        $selectorMutation["DisplaysPage"] =
            $selectorMutation["DisplaysPage"].Replace("monitor.SupportedInputSources", "removed.SupportedInputSources")
        Assert-MutationRejected `
            -Failures (Test-CorrectiveSourceContracts $selectorMutation) `
            -ExpectedFailure "DisplaysPage must mount InputSourceControl from snapshot capabilities." `
            -Description "removed mounted capabilities selector consumer"
        $hoverMutation = @{} + $correctiveSources
        $hoverMutation["TrayFlyout"] =
            $hoverMutation["TrayFlyout"].Replace("WpfHoverFillAdapter.Bind(button);", "")
        Assert-MutationRejected `
            -Failures (Test-CorrectiveSourceContracts $hoverMutation) `
            -ExpectedFailure "TrayFlyout must mount hover consumers for overflow, settings, and close buttons." `
            -Description "removed mounted tray hover consumer"

        $sequentialDiscoveryMutation = @{} + $correctiveSources
        $sequentialDiscoveryMutation["Coordinator"] =
            $sequentialDiscoveryMutation["Coordinator"].Replace(
                'StartLane("Internal", readInternal, internalSlots, true)',
                'StartLane("Internal", delegate { readExternal(); return readInternal(); }, internalSlots, true)')
        Assert-MutationRejected `
            -Failures (Test-CorrectiveSourceContracts $sequentialDiscoveryMutation) `
            -ExpectedFailure "MonitorDiscoveryCoordinator must start independent external and internal primary lanes." `
            -Description "restored sequential external-before-WMI discovery"

        $advancedPrimaryMutation = @{} + $correctiveSources
        $advancedPrimaryMutation["MonitorServices"] =
            $advancedPrimaryMutation["MonitorServices"].Replace(
                "return new MonitorInfo",
                "MonitorInterop.ReadAdvancedControls(null); return new MonitorInfo")
        Assert-MutationRejected `
            -Failures (Test-CorrectiveSourceContracts $advancedPrimaryMutation) `
            -ExpectedFailure "Primary external discovery must not perform advanced capability reads." `
            -Description "advanced capability read restored inside primary discovery"

        $regionMutation = @{} + $correctiveSources
        $regionMutation["WindowChrome"] =
            $regionMutation["WindowChrome"].Replace(
                "regionAdapter.SetWindowRegion(",
                "regionAdapter.RemovedSetWindowRegion(")
        Assert-MutationRejected `
            -Failures (Test-CorrectiveSourceContracts $regionMutation) `
            -ExpectedFailure "RoundedWindowController.Apply must submit the rounded HWND region." `
            -Description "removed HWND region application"

        $updateLayoutMutation = @{} + $correctiveSources
        $updateLayoutMutation["TrayFlyout"] =
            $updateLayoutMutation["TrayFlyout"] +
            [Environment]::NewLine + "UpdateLayout();"
        Assert-MutationRejected `
            -Failures (Test-CorrectiveSourceContracts $updateLayoutMutation) `
            -ExpectedFailure "TrayFlyout placement must not reintroduce synchronous UpdateLayout calls." `
            -Description "reintroduced synchronous flyout UpdateLayout"

        $connectedPresetMutation = @{} + $correctiveSources
        $connectedPresetMutation["SegmentedRail"] =
            $connectedPresetMutation["SegmentedRail"].Replace(
                "BorderThickness = new Thickness(0),",
                "BorderThickness = new Thickness(1),")
        Assert-MutationRejected `
            -Failures (Test-CorrectiveSourceContracts $connectedPresetMutation) `
            -ExpectedFailure "SegmentedBrightnessRail must keep four separated presets without a connected outer border." `
            -Description "restored connected preset outer border"

        $oldMotionMutation = $uiMotion.Replace(
            "internal const int FlyoutMilliseconds = 120;",
            "internal const int FlyoutMilliseconds = 167;").Replace(
                "internal const int PageMilliseconds = 140;",
                "internal const int PageMilliseconds = 83;")
        Assert-MutationRejected `
            -Failures (Test-SourceContracts `
                $trayController `
                $trayFlyout `
                $productShell `
                $oldMotionMutation) `
            -ExpectedFailure "UiMotion must keep the 120ms flyout timing." `
            -Description "restored legacy motion constants"
    }
    finally {
        if (Test-Path -LiteralPath $fixtureRoot) {
            Remove-Item -LiteralPath $fixtureRoot -Recurse -Force
        }
    }
}

Invoke-MutationFixtures

$readme = Get-Content -Raw (Join-Path $root "README.md")
$design = Get-Content -Raw (Join-Path $root "DESIGN.md")
$product = Get-Content -Raw (Join-Path $root "PRODUCT.md")
$completionAudit = Get-Content -Raw (Join-Path $root "docs\\COMPLETION_AUDIT.md")
$selfAudit = Get-Content -Raw (Join-Path $root "docs\\SELF_AUDIT_AND_PLAN.md")
$releaseGate = Get-Content -Raw (Join-Path $root "verify-release.ps1")
$trayController = Get-Content -Raw (Join-Path $root "TrayController.cs")
$trayFlyout = Get-Content -Raw (Join-Path $root "TrayFlyout.cs")
$productShell = Get-Content -Raw (Join-Path $root "ProductShellWindow.cs")
$uiMotion = Get-Content -Raw (Join-Path $root "UiMotion.cs")
$correctiveSources = @{
    Program = Get-Content -Raw (Join-Path $root "Program.cs")
    TrayController = $trayController
    Parser = Get-Content -Raw (Join-Path $root "MccsCapabilitiesParser.cs")
    MonitorServices = Get-Content -Raw (Join-Path $root "MonitorServices.cs")
    SnapshotService = Get-Content -Raw (Join-Path $root "MonitorSnapshotService.cs")
    Models = Get-Content -Raw (Join-Path $root "Models.cs")
    DisplaysPage = Get-Content -Raw (Join-Path $root "DisplaysPage.cs")
    Theme = Get-Content -Raw (Join-Path $root "Theme.cs")
    UiMotion = $uiMotion
    TrayFlyout = $trayFlyout
    Coordinator = Get-Content -Raw (Join-Path $root "MonitorDiscoveryCoordinator.cs")
    WindowChrome = Get-Content -Raw (Join-Path $root "WindowChromeService.cs")
    SegmentedRail = Get-Content -Raw (Join-Path $root "SegmentedBrightnessRail.cs")
}
$failures = New-Failures

foreach ($failure in Test-ReadmeContracts $readme) { $failures.Add($failure) }
foreach ($failure in Test-ReleaseGateContracts $releaseGate) { $failures.Add($failure) }
foreach ($failure in Test-SourceContracts $trayController $trayFlyout $productShell $uiMotion) { $failures.Add($failure) }
foreach ($failure in Test-CorrectiveSourceContracts $correctiveSources) { $failures.Add($failure) }
foreach ($failure in Test-CorrectiveDocumentation $readme $product $design $completionAudit $selfAudit) { $failures.Add($failure) }

$productShellSection = Get-MarkdownSection $product "Product Shell"
# 2026-10-12: PRODUCT.md now names the shell's brightness preset editor instead of
# "Quick brightness" (the presets live inside Settings; the rail is Displays/Settings/
# About). Accept either phrasing so the assertion keeps describing the real product.
if ($productShellSection -notmatch '(?im)ProductShellWindow.*Displays.*(?:Quick brightness|brightness presets).*Settings.*About') {
    $failures.Add("PRODUCT Product Shell must state ProductShellWindow ownership.")
}
if ($productShellSection -notmatch '(?im)settings no longer open a separate window') {
    $failures.Add("PRODUCT Product Shell must state in-shell Settings navigation.")
}
if ($productShellSection -notmatch '(?im)System, Light, and Dark') {
    $failures.Add("PRODUCT Product Shell must state appearance preferences.")
}
if ($productShellSection -notmatch '(?im)local-only.*no pointer-control default') {
    $failures.Add("PRODUCT Product Shell must state local-only diagnostics and no pointer-control default.")
}

$motionSection = Get-MarkdownSection $design "Motion"
if ($motionSection -notmatch '(?im)flyout.*?120ms.*?4\s*(?:px|DIP).*?no scale' -or
    $motionSection -notmatch '(?im)page.*?140ms.*?2\s*(?:px|DIP)' -or
    $motionSection -notmatch '(?im)60ms press.*?80ms hover fill.*?120ms') {
    $failures.Add("DESIGN Motion must document exact flyout, page, press, hover-fill, and status motion.")
}

foreach ($legacyDocument in @($completionAudit, $selfAudit)) {
    if ($legacyDocument -match 'TrayMenuRenderer|SettingsWindow|(?im)(named profiles|profile strip|default profile)') {
        $failures.Add("Task 9 documentation must not present removed tray, settings-window, or named-profile UI behavior.")
        break
    }
}

if ($failures.Count -gt 0) {
    foreach ($failure in $failures) { Write-Host "FAIL $failure" }
    exit 1
}

Write-Host "PASS Task 9 documentation, source contracts, release execution, and mutation fixtures verified."
