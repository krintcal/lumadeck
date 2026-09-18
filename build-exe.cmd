@echo off
set CSC=C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe
if not exist "%CSC%" set CSC=C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe
set WPFDIR=C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF
if not exist "%WPFDIR%\PresentationCore.dll" set WPFDIR=C:\Windows\Microsoft.NET\Framework\v4.0.30319\WPF
set OUT=%~dp0LumaDeck.exe
if not "%~1"=="" set OUT=%~1
for %%I in ("%OUT%") do if not exist "%%~dpI" mkdir "%%~dpI"

"%CSC%" /nologo /codepage:65001 /target:winexe /platform:x64 /win32icon:"%~dp0assets\lumen-tray.ico" /resource:"%~dp0assets\lumen-tray.ico",LumaDeckApp.assets.lumen-tray.ico /resource:"%~dp0assets\lumen-tray-writing.ico",LumaDeckApp.assets.lumen-tray-writing.ico /resource:"%~dp0assets\lumen-tray-unavailable.ico",LumaDeckApp.assets.lumen-tray-unavailable.ico /out:"%OUT%" /reference:"%WPFDIR%\PresentationCore.dll" /reference:"%WPFDIR%\PresentationFramework.dll" /reference:"%WPFDIR%\WindowsBase.dll" /reference:"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\System.Xaml.dll" /reference:"System.dll" /reference:"System.Core.dll" /reference:"System.Xml.dll" /reference:"System.Management.dll" /reference:"System.Windows.Forms.dll" /reference:"System.Drawing.dll" "%~dp0BrightnessControlState.cs" "%~dp0Program.cs" "%~dp0AppCommands.cs" "%~dp0TrayController.cs" "%~dp0TrayFlyout.cs" "%~dp0TrayFlyoutRows.cs" "%~dp0OpticalSignal.cs" "%~dp0SegmentedBrightnessRail.cs" "%~dp0TrayIconStateController.cs" "%~dp0ProductShellWindow.cs" "%~dp0DisplaysPage.cs" "%~dp0QuickValueEditor.cs" "%~dp0QuickBrightnessPage.cs" "%~dp0SettingsPage.cs" "%~dp0AboutPage.cs" "%~dp0MccsCapabilitiesParser.cs" "%~dp0Models.cs" "%~dp0MonitorServices.cs" "%~dp0MonitorCommandScheduler.cs" "%~dp0MonitorDiscoveryCoordinator.cs" "%~dp0MonitorSnapshotService.cs" "%~dp0MonitorAdvancedCapabilitiesService.cs" "%~dp0WindowChromeService.cs" "%~dp0Theme.cs" "%~dp0UiMotion.cs" "%~dp0BackdropService.cs" "%~dp0Services.cs" "%~dp0Icons.cs" "%~dp0Properties\AssemblyInfo.cs"
