param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$diagnostics = Join-Path $root "runtime\diagnostics"
New-Item -ItemType Directory -Path $diagnostics -Force | Out-Null

$csc = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path -LiteralPath $csc)) {
    $csc = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe"
}
$wpf = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF"
if (-not (Test-Path -LiteralPath (Join-Path $wpf "PresentationCore.dll"))) {
    $wpf = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\WPF"
}

$probeSource = Join-Path $diagnostics "app-command-registry-probe.cs"
$probeExe = Join-Path $diagnostics "app-command-registry-probe.exe"
$probePdb = [IO.Path]::ChangeExtension($probeExe, ".pdb")
$probeConfig = $probeExe + ".config"

try {
@'
using System;

namespace LumaDeckApp
{
    internal static class AppCommandRegistryProbe
    {
        private static int failures;

        private static void Expect<TException>(Action action, string name)
            where TException : Exception
        {
            try
            {
                action();
                Console.WriteLine("FAIL expected " + typeof(TException).Name + ": " + name);
                failures += 1;
            }
            catch (TException ex)
            {
                if (string.IsNullOrWhiteSpace(ex.Message))
                {
                    Console.WriteLine("FAIL exception message is empty: " + name);
                    failures += 1;
                }
            }
            catch (Exception ex)
            {
                Console.WriteLine("FAIL expected " + typeof(TException).Name + " but got " +
                    ex.GetType().Name + ": " + name);
                failures += 1;
            }
        }

        private static int Main()
        {
            var registry = new AppCommandRegistry();
            var executions = 0;
            registry.Register(AppCommandId.OpenPanel, "open_full_panel",
                delegate { executions += 1; });
            registry.Execute(AppCommandId.OpenPanel);
            if (executions != 1 || registry.Get(AppCommandId.OpenPanel).LabelKey != "open_full_panel")
            {
                Console.WriteLine("FAIL a valid command did not round-trip and execute exactly once.");
                failures += 1;
            }

            var settingsAvailable = false;
            var settingsExecutions = 0;
            registry.Register(
                AppCommandId.OpenSettings,
                "settings",
                delegate { settingsExecutions += 1; },
                delegate { return settingsAvailable; });
            if (registry.Get(AppCommandId.OpenSettings).IsEnabled ||
                registry.CanExecute(AppCommandId.OpenSettings) ||
                registry.Execute(AppCommandId.OpenSettings) ||
                settingsExecutions != 0)
            {
                Console.WriteLine("FAIL an unavailable command executed or reported enabled.");
                failures += 1;
            }

            settingsAvailable = true;
            if (!registry.Get(AppCommandId.OpenSettings).IsEnabled ||
                !registry.CanExecute(AppCommandId.OpenSettings) ||
                !registry.Execute(AppCommandId.OpenSettings) ||
                settingsExecutions != 1)
            {
                Console.WriteLine("FAIL dynamic command availability did not enable execution.");
                failures += 1;
            }

            Expect<InvalidOperationException>(
                delegate
                {
                    registry.Register(AppCommandId.OpenPanel, "open_full_panel", delegate { });
                },
                "duplicate command ID");
            Expect<ArgumentException>(
                delegate
                {
                    registry.Register(AppCommandId.RefreshDisplays, "", delegate { });
                },
                "empty label key");
            Expect<ArgumentException>(
                delegate
                {
                    registry.Register(AppCommandId.RefreshDisplays, null, delegate { });
                },
                "null label key");
            Expect<ArgumentException>(
                delegate
                {
                    registry.Register(AppCommandId.RefreshDisplays, "   ", delegate { });
                },
                "whitespace label key");
            Expect<ArgumentNullException>(
                delegate
                {
                    registry.Register(AppCommandId.RefreshDisplays, "refresh", null);
                },
                "null handler");
            Expect<InvalidOperationException>(
                delegate { registry.Get(AppCommandId.CopyDiagnostics); },
                "missing command lookup");
            Exception missingError;
            if (registry.TryExecute(AppCommandId.Exit, out missingError) ||
                !(missingError is InvalidOperationException) ||
                registry.Execute(AppCommandId.Exit))
            {
                Console.WriteLine("FAIL missing command execution did not return a safe error boundary.");
                failures += 1;
            }

            registry.Register(
                AppCommandId.Exit,
                "exit",
                delegate { throw new InvalidOperationException("controlled command failure"); });
            Exception commandError;
            if (registry.TryExecute(AppCommandId.Exit, out commandError) ||
                !(commandError is InvalidOperationException) ||
                registry.Execute(AppCommandId.Exit))
            {
                Console.WriteLine("FAIL throwing command escaped the safe execution boundary.");
                failures += 1;
            }

            if (failures != 0)
            {
                return 1;
            }

            Console.WriteLine("PASS AppCommandRegistry enforces registration and lookup invariants.");
            return 0;
        }
    }
}
'@ | Set-Content -LiteralPath $probeSource -Encoding UTF8

Remove-Item -LiteralPath $probeExe -Force -ErrorAction SilentlyContinue
& $csc /nologo /codepage:65001 /target:exe /platform:x64 /out:$probeExe `
    /reference:"System.dll" `
    /reference:"System.Core.dll" `
    /reference:"$wpf\PresentationCore.dll" `
    /reference:"$wpf\WindowsBase.dll" `
    (Join-Path $root "AppCommands.cs") `
    $probeSource

if ($LASTEXITCODE -ne 0) {
    Write-Host "FAIL AppCommandRegistry invariant probe did not compile."
    exit $LASTEXITCODE
}

& $probeExe
exit $LASTEXITCODE
}
finally {
    Remove-Item -LiteralPath @(
        $probeSource,
        $probeExe,
        $probePdb,
        $probeConfig
    ) -Force -ErrorAction SilentlyContinue
}
