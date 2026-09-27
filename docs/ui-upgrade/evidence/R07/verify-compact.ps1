param([ValidateSet("before", "after")][string]$Phase)
$evidenceRoot = $PSScriptRoot
# Reuse the production static verifier's fixture/render helpers, without editing it.
$root = (Resolve-Path (Join-Path $PSScriptRoot "../../../..")).Path
$source = Get-Content -Raw (Join-Path $root 'verify-static-ui-render.ps1')
$match = [regex]::Match($source, 'try \{\r?\n    foreach \(\$language in \$languages\)')
if (-not $match.Success) { throw 'Static verifier helper boundary changed' }
$prefix = $source.Substring(0, $match.Index)
$prefix = $prefix.Replace('param()', '').Replace('$root = Split-Path -Parent $MyInvocation.MyCommand.Path', '')
$prefix = $prefix.Replace('$matrixDirectory = Join-Path $diagnostics "static-matrix"', '$matrixDirectory = Join-Path $evidenceRoot $Phase')
$prefix = $prefix.Replace('Get-ChildItem -LiteralPath $matrixDirectory -Filter "*.png" -File |', 'Get-ChildItem -LiteralPath $matrixDirectory -Filter "page-displays-write-failure-*-compact-100.png" -File |')
$prefix = $prefix.Replace('Remove-Item -LiteralPath $manifestPath -Force -ErrorAction SilentlyContinue', '')
. ([scriptblock]::Create($prefix))
try {
    foreach ($language in $languages) {
        [Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo($language.Culture)
        [Threading.Thread]::CurrentThread.CurrentUICulture = [Globalization.CultureInfo]::GetCultureInfo($language.Culture)
        $localizerLanguage.SetValue($null, [Enum]::Parse($appLanguageType, $language.Value), $null)
        foreach ($theme in $themes) {
            [void]$setTheme.Invoke($null, @([bool]$theme.Dark))
            [void]$notifyTheme.Invoke($null, @())
            $context = New-PanelCase -StateName "write-failure" -MonitorName $language.Monitor
            try {
                $panel = $context.Panel
                [void]$requestPage.Invoke($panel, @([Enum]::Parse($productPageType, "Displays")))
                $page = $panelType.GetField("displaysPage", $instanceFlags).GetValue($panel)
                Apply-DisplaysState -Context $context -DisplaysPage $page -StateName "write-failure"
                [void]$updateNavigationLayout.Invoke($panel, @(700.0))
                $content = [System.Windows.FrameworkElement]$panel.Content
                $name = "page-displays-write-failure-$($language.Code)-$($theme.Code)-compact-100"
                Render-Case -Content $content -Width 700 -Height 460 -Scale 100 -Name $name -GeometryKey $name
                $buttons = @(Get-VisualDescendants $content | Where-Object { $_ -is [System.Windows.Controls.Button] -and [System.Windows.Input.KeyboardNavigation]::GetTabIndex($_) -in @(6,7) -and $_.Visibility -eq 'Visible' -and [string]$_.Content -match '(25|72)%' })
                if ($buttons.Count -ne 2) { throw "Expected two recovery buttons" }
                foreach ($button in $buttons) {
                    $bounds = $button.TransformToAncestor($content).TransformBounds([System.Windows.Rect]::new(0,0,$button.ActualWidth,$button.ActualHeight))
                    $reachable = $button.Focusable -and $button.IsTabStop -and $button.IsEnabled -and $null -ne $button.FocusVisualStyle
                    Write-Output "$name button=$($button.Content) tab=$([System.Windows.Input.KeyboardNavigation]::GetTabIndex($button)) reachable=$reachable bounds=$bounds"
                    if (-not $reachable) { throw 'Recovery button is not keyboard reachable' }
                    if ($Phase -eq 'after') {
                        $node = [System.Windows.Media.VisualTreeHelper]::GetParent($button)
                        while ($null -ne $node -and $node -ne $content) {
                            if ($node -is [System.Windows.FrameworkElement] -and ($node.ClipToBounds -or $node -is [System.Windows.Controls.ScrollContentPresenter])) {
                                $b = $button.TransformToAncestor($node).TransformBounds([System.Windows.Rect]::new(-2,-2,$button.ActualWidth+4,$button.ActualHeight+4))
                                if ($b.Left -lt 0 -or $b.Top -lt 0 -or $b.Right -gt $node.ActualWidth -or $b.Bottom -gt $node.ActualHeight) { throw "Focus outline outside clipping ancestor: $b" }
                            }
                            $node = [System.Windows.Media.VisualTreeHelper]::GetParent($node)
                        }
                    }
                }
            } finally {
                if ($null -ne $context.Gate) { $context.Gate.Set() }
                if ($null -ne $context.WriterProxy) { $context.WriterProxy.Controller.Release.Set() }
                $context.Panel.Close()
                $context.Scheduler.Dispose()
            }
        }
    }
} finally { foreach ($item in $disposables) { $item.Dispose() } }
Write-Output "PASS compact recovery fixtures (4 cases); keyboard properties checked; after phase also checks focus-outline clipping geometry; no input injected."
