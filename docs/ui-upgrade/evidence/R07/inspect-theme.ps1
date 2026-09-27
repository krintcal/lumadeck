param()
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework
$root = (Resolve-Path (Join-Path $PSScriptRoot '../../../..')).Path
$assembly = [Reflection.Assembly]::LoadFile((Join-Path $root 'LumaDeck.exe'))
$theme = $assembly.GetType('LumaDeckApp.Theme', $true)
$systemTheme = $assembly.GetType('LumaDeckApp.SystemTheme', $true)
$flags = [Reflection.BindingFlags]'Static,Public,NonPublic'
[void]$systemTheme.GetMethod('Initialize',$flags).Invoke($null,@())
function Luminance($color) {
    $c = @($color.R,$color.G,$color.B) | ForEach-Object {
        $v = $_ / 255.0
        if ($v -le 0.04045) { $v / 12.92 } else { [Math]::Pow(($v + 0.055) / 1.055, 2.4) }
    }
    return 0.2126*$c[0] + 0.7152*$c[1] + 0.0722*$c[2]
}
foreach ($dark in @($false,$true)) {
    [void]$systemTheme.GetMethod('SetVisualModeOverride',$flags).Invoke($null,@($dark))
    [void]$theme.GetMethod('NotifyThemeChanged',$flags).Invoke($null,@())
    $foreground = $theme.GetMethod('ErrorBrush',$flags).Invoke($null,@()).Color
    foreach ($role in @('Bg','Surface','Card')) {
        $background = $theme.GetProperty($role,$flags).GetValue($null,$null)
        $a = Luminance $foreground
        $b = Luminance $background
        $ratio = ([Math]::Max($a,$b)+0.05)/([Math]::Min($a,$b)+0.05)
        Write-Output ('dark={0} foreground={1} background={2}:{3} contrast={4:F3}:1' -f $dark,$foreground,$role,$background,$ratio)
        if ($ratio -lt 4.5) { throw 'Error text contrast below 4.5:1' }
    }
}
Write-Output 'PASS actual production error brush contrast, including accent-tinted backgrounds.'
[void]$systemTheme.GetMethod('SetVisualModeOverride',$flags).Invoke($null,@($null))
$preference = $assembly.GetType('LumaDeckApp.AppThemePreference',$true)
$apply = $systemTheme.GetMethod('ApplyPreference',$flags)
[void]$apply.Invoke($null,@([Enum]::Parse($preference,'Light')))
$background = $theme.GetMethod('BgBrush',$flags).Invoke($null,@())
$text = $theme.GetMethod('TextBrush',$flags).Invoke($null,@())
$oldBackground = $background.Color
$oldText = $text.Color
[void]$apply.Invoke($null,@([Enum]::Parse($preference,'Dark')))
$accent = $theme.GetMethod('AccentBrush',$flags).Invoke($null,@()).Color
$rawAccent = $systemTheme.GetProperty('AccentColor',$flags).GetValue($null,$null)
Write-Output ('Diagnostic: background changed={0}; text changed={1}; accent differs from system={2}; role={3}; raw={4}' -f ($background.Color -ne $oldBackground),($text.Color -ne $oldText),($accent -ne $rawAccent),$accent,$rawAccent)
Write-Output ('Diagnostic: background same brush={0}; text same brush={1}' -f [object]::ReferenceEquals($background,$theme.GetMethod('BgBrush',$flags).Invoke($null,@())),[object]::ReferenceEquals($text,$theme.GetMethod('TextBrush',$flags).Invoke($null,@())))
Write-Output 'Diagnostic decomposes the existing conjunctive assertion; it does not replace its FAIL result.'
