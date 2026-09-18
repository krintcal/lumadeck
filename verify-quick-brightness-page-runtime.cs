using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Threading;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Threading;

namespace LumaDeckApp
{
    internal static class QuickBrightnessPageProbe
    {
        private static int failures;

        [STAThread]
        private static int Main()
        {
            Thread.CurrentThread.CurrentCulture =
                CultureInfo.GetCultureInfo("en-US");
            Thread.CurrentThread.CurrentUICulture =
                CultureInfo.GetCultureInfo("en-US");
            Localizer.CurrentLanguage = AppLanguage.English;
            SystemTheme.SetVisualModeOverride(false);

            VerifyEditorRoleAndValidationContract();
            VerifyValidationDirtyAndPersistence();
            VerifyLiveValidationSynchronization();
            VerifyAsciiDigitContract();
            VerifyPersistenceFailureProtection();
            VerifyShellRegistrationAndLivePropagation();
            VerifyTrayRowUpdatesInPlace();
            VerifyTrayBrightnessWriteRecoveryAndSnapshotGating();
            VerifyTrayInteractiveInputEvents();
            VerifyBlockedWriterResetOrdering();
            VerifyRealControllerPropagationAndQuickWrites();
            VerifyLocalizedLayoutAndAutomation(AppLanguage.English);
            VerifyLocalizedLayoutAndAutomation(AppLanguage.Chinese);

            if (failures != 0)
            {
                Console.WriteLine(
                    "FAIL quick brightness runtime probe found " +
                    failures + " issue(s).");
                return 1;
            }

            Console.WriteLine(
                "PASS quick brightness validation, persistence, shell routing, " +
                "cloned events, and in-place propagation.");
            return 0;
        }

        private static void VerifyEditorRoleAndValidationContract()
        {
            var page = new QuickBrightnessPage(
                Settings(25, 50, 75, 100),
                delegate(AppSettings value) { });
            page.Measure(new Size(640, 420));
            page.Arrange(new Rect(0, 0, 640, 420));
            page.UpdateLayout();

            var descendants = VisualDescendants(page).ToArray();
            var editors = descendants.OfType<TextBox>().ToArray();
            var labels = descendants.OfType<TextBlock>().Where(
                delegate(TextBlock text)
                {
                    return Convert.ToString(text.Tag) ==
                        "QuickValueLabel";
                }).ToArray();
            var suffixes = descendants.OfType<TextBlock>().Where(
                delegate(TextBlock text)
                {
                    return Convert.ToString(text.Tag) ==
                        "PercentSuffix";
                }).ToArray();
            var errors = descendants.OfType<TextBlock>().Where(
                delegate(TextBlock text)
                {
                    return Convert.ToString(text.Tag) ==
                        "QuickValueError";
                }).ToArray();

            Expect(
                editors.Length == 4 &&
                editors.All(delegate(TextBox input)
                {
                    return !input.IsReadOnly && input.Focusable;
                }),
                "the page must expose exactly four editable quick-value fields");
            Expect(
                labels.Length == 0,
                "quick-value ordinal labels must not be visible in the page");
            Expect(
                suffixes.Length == 4 &&
                suffixes.All(delegate(TextBlock suffix)
                {
                    return suffix.Text == "%";
                }),
                "each quick-value field must have a stable percent suffix");
            Expect(
                errors.Length == 4 &&
                errors.All(delegate(TextBlock error)
                {
                    return error.Visibility == Visibility.Collapsed &&
                        AutomationProperties.GetLiveSetting(error) ==
                            AutomationLiveSetting.Polite;
                }),
                "each quick-value field must own one collapsed live error");

            Expect(
                OptionalField(page, "previewRoot") == null,
                "the page must not retain a duplicate noninteractive preset preview");

            var editorType = typeof(QuickBrightnessPage).Assembly.GetType(
                "LumaDeckApp.QuickValueEditor", false);
            Expect(
                editorType != null,
                "QuickValueEditor must exist as the editor and validation owner");
            if (editorType != null)
            {
                var editor = Field(page, "valueEditor");
                var getValidation = editorType.GetMethod(
                    "GetValidation",
                    System.Reflection.BindingFlags.Instance |
                    System.Reflection.BindingFlags.NonPublic |
                    System.Reflection.BindingFlags.Public);

                SetTexts(Inputs(page), "75", "25", "100", "50");
                var unsorted = getValidation.Invoke(editor, null);
                Expect(
                    (bool)Property(unsorted, "IsValid") &&
                    (bool)Property(unsorted, "OrderChanged") &&
                    ((IEnumerable<int>)Property(
                        unsorted, "NormalizedValues")).SequenceEqual(
                            new[] { 25, 50, 75, 100 }),
                    "valid unsorted input must normalize ascending and report its order change");

                SetTexts(Inputs(page), "10", "20", "101", "40");
                var range = getValidation.Invoke(editor, null);
                var rangeErrors =
                    (IDictionary<int, string>)Property(
                        range, "FieldErrors");
                Expect(
                    !(bool)Property(range, "IsValid") &&
                    rangeErrors.Count == 1 &&
                    rangeErrors.ContainsKey(2),
                    "a range error must attach only to the affected field");
                var rangeMessage = Localizer.Get("quick_value_range_error");
                Expect(
                    AutomationProperties.GetItemStatus(Inputs(page)[2]) ==
                        Localizer.Get("invalid_status") &&
                    AutomationProperties.GetName(errors[2]) ==
                        "Quick value 3: " + rangeMessage &&
                    AutomationProperties.GetHelpText(errors[2]) ==
                        rangeMessage &&
                    AutomationProperties.GetItemStatus(errors[2]) ==
                        rangeMessage,
                    "an invalid field must expose invalid state while its live error announces the detail");

                SetTexts(Inputs(page), "10", "20", "20", "40");
                var duplicate = getValidation.Invoke(editor, null);
                var duplicateErrors =
                    (IDictionary<int, string>)Property(
                        duplicate, "FieldErrors");
                Expect(
                    !(bool)Property(duplicate, "IsValid") &&
                    duplicateErrors.Count == 2 &&
                    duplicateErrors.ContainsKey(1) &&
                    duplicateErrors.ContainsKey(2),
                    "duplicate errors must attach to every duplicated field");
                var duplicateMessage =
                    Localizer.Get("quick_value_duplicate_error");
                Expect(
                    AutomationProperties.GetItemStatus(Inputs(page)[1]) ==
                        Localizer.Get("invalid_status") &&
                    AutomationProperties.GetItemStatus(Inputs(page)[2]) ==
                        Localizer.Get("invalid_status") &&
                    AutomationProperties.GetItemStatus(errors[1]) ==
                        duplicateMessage &&
                    AutomationProperties.GetItemStatus(errors[2]) ==
                        duplicateMessage,
                    "duplicate fields must expose invalid state and both local live announcements");
            }

            var editorIdentity = OptionalField(page, "valueEditor");
            page.ApplyTheme();
            Expect(
                editorIdentity != null &&
                object.ReferenceEquals(
                    editorIdentity, OptionalField(page, "valueEditor")),
                "theme changes must retain editor identity");

            page.Discard();
            var discard = (Button)Field(page, "discardButton");
            var save = (Button)Field(page, "saveButton");
            Expect(
                discard.Visibility == Visibility.Collapsed &&
                save.Visibility == Visibility.Collapsed,
                "Save and Discard must be hidden while the page is clean");
            SetTexts(Inputs(page), "10", "20", "30", "40");
            Expect(
                discard.Visibility == Visibility.Visible &&
                discard.IsEnabled && save.Visibility == Visibility.Visible &&
                save.IsEnabled,
                "Save and Discard must become visible and enabled while valid and dirty");
            SetTexts(Inputs(page), "10", "20", "20", "40");
            Expect(
                discard.IsEnabled && !save.IsEnabled,
                "invalid dirty input must remain discardable but cannot save");
            page.Dispose();
        }

        private static void VerifyValidationDirtyAndPersistence()
        {
            var saveCount = 0;
            AppSettings persisted = null;
            AppSettings eventPayload = null;
            using (var fixture = new PersistenceFixture())
            {
                var page = new QuickBrightnessPage(
                    Settings(25, 50, 75, 100),
                    delegate(AppSettings value)
                    {
                        saveCount += 1;
                        SettingsService.Save(value, fixture.SettingsPath);
                        persisted = value.Clone();
                    });
                page.SettingsSaved += delegate(AppSettings value)
                {
                    eventPayload = value;
                };

                var inputs = Inputs(page);
                Expect(inputs.Length == 4, "the editor must own exactly four fields");
                Expect(
                    inputs.All(delegate(TextBox input)
                    {
                        return double.IsNaN(input.Width) &&
                            input.MinWidth >= 64 &&
                            Math.Abs(input.Height - 32) < 0.1 &&
                            input.MaxLength == 3;
                    }),
                    "all equal-track fields must be at least 64x32 with MaxLength 3");
                Expect(!page.IsDirty, "a new page must start clean");

                SetTexts(inputs, "75", "25", "100", "50");
                List<int> values;
                Expect(
                    page.TryReadValues(out values) &&
                    values.SequenceEqual(new[] { 25, 50, 75, 100 }),
                    "valid values must be accepted and sorted");
                Expect(page.IsDirty, "editing must make the page dirty");
                page.Save();
                Expect(
                    saveCount == 1 &&
                    File.Exists(fixture.SettingsPath) &&
                    persisted.QuickBrightnessPresets.SequenceEqual(
                        new[] { 25, 50, 75, 100 }),
                    "Save must use isolated SettingsService persistence exactly once");
                Expect(!page.IsDirty, "successful Save must clear dirty state");
                Expect(
                    Inputs(page).Select(delegate(TextBox input) { return input.Text; })
                        .SequenceEqual(new[] { "25", "50", "75", "100" }),
                    "successful Save must normalize fields into sorted order");
                Expect(
                    eventPayload != null &&
                    eventPayload.QuickBrightnessPresets.SequenceEqual(
                        new[] { 25, 50, 75, 100 }) &&
                    !object.ReferenceEquals(eventPayload, persisted),
                    "SettingsSaved must publish a cloned sorted payload");
                eventPayload.QuickBrightnessPresets[0] = 99;
                Expect(
                    ((AppSettings)Field(page, "originalSettings"))
                        .QuickBrightnessPresets[0] == 25,
                    "event consumers must not mutate page state");

                SetTexts(inputs, "10", "20", "20", "40");
                page.Save();
                Expect(
                    saveCount == 1 && page.IsDirty,
                    "duplicate Save must stay dirty and avoid persistence");
                Expect(
                    Convert.ToString(inputs[1].Tag) == "Error" &&
                    Convert.ToString(inputs[2].Tag) == "Error",
                    "duplicate fields must expose per-field errors");

                SetTexts(inputs, "10", "20", "101", "40");
                page.Save();
                Expect(
                    saveCount == 1 && page.IsDirty &&
                    Convert.ToString(inputs[2].Tag) == "Error",
                    "out-of-range Save must stay dirty and mark the field");

                page.Discard();
                Expect(
                    !page.IsDirty &&
                    Inputs(page).Select(delegate(TextBox input) { return input.Text; })
                        .SequenceEqual(new[] { "25", "50", "75", "100" }),
                    "Discard must restore the last saved values");

                page.RestoreDefaults();
                Expect(
                    page.IsDirty,
                    "Restore defaults must remain dirty until Save");
                page.Discard();
                SetTexts(inputs, "1", "2", "3", "4");
                page.RestoreDefaults();
                Expect(
                    page.IsDirty &&
                    Inputs(page).Select(delegate(TextBox input) { return input.Text; })
                        .SequenceEqual(new[] { "25", "50", "75", "100" }),
                    "Restore defaults must write canonical values and stay dirty");
                page.Dispose();
            }

            var nonDefault = new QuickBrightnessPage(
                Settings(5, 15, 35, 65),
                delegate(AppSettings value) { });
            nonDefault.RestoreDefaults();
            Expect(
                nonDefault.IsDirty,
                "Restore defaults must stay dirty until saved when values changed");
            nonDefault.Dispose();
        }

        private static void VerifyPersistenceFailureProtection()
        {
            var eventCount = 0;
            using (var fixture = new PersistenceFixture())
            {
                Directory.CreateDirectory(fixture.SettingsPath);
                var page = new QuickBrightnessPage(
                    Settings(10, 20, 30, 40),
                    delegate(AppSettings value)
                    {
                        SettingsService.Save(value, fixture.SettingsPath);
                    });
                page.SettingsSaved += delegate(AppSettings value)
                {
                    eventCount += 1;
                };
                SetTexts(Inputs(page), "15", "25", "35", "45");

                page.Save();

                Expect(
                    page.IsDirty && eventCount == 0,
                    "failed production persistence must preserve dirty state and suppress events");
                Expect(
                    Convert.ToString(((TextBlock)Field(page, "statusText")).Text)
                        == Localizer.Get("settings_save_failed"),
                    "failed persistence must show an inline failure status");
                Expect(
                    ((AppSettings)Field(page, "originalSettings"))
                        .QuickBrightnessPresets.SequenceEqual(
                            new[] { 10, 20, 30, 40 }),
                    "failed persistence must preserve the last saved snapshot");
                page.Dispose();
            }
        }

        private static void VerifyLiveValidationSynchronization()
        {
            var page = new QuickBrightnessPage(
                Settings(10, 20, 30, 40),
                delegate(AppSettings value) { });
            var inputs = Inputs(page);

            SetTexts(inputs, "10", "20", "101", "40");
            page.Save();
            inputs[2].Text = "102";
            Expect(
                Convert.ToString(inputs[2].Tag) == "Error" &&
                ((TextBlock)Field(page, "statusText")).Text ==
                    Localizer.Get("quick_brightness_invalid"),
                "out-of-range edits must stay invalid in the field and status");

            SetTexts(inputs, "10", "20", "20", "40");
            page.Save();
            inputs[2].Text = "30";
            Expect(
                inputs.All(delegate(TextBox input)
                {
                    return Convert.ToString(input.Tag) != "Error";
                }) &&
                string.IsNullOrEmpty(
                    ((TextBlock)Field(page, "statusText")).Text),
                "resolving a duplicate must clear both fields and shared status");
            page.Dispose();
        }

        private static void VerifyAsciiDigitContract()
        {
            var method = typeof(QuickBrightnessPage).GetMethod(
                "IsDigits",
                System.Reflection.BindingFlags.Static |
                System.Reflection.BindingFlags.NonPublic);
            Expect(
                (bool)method.Invoke(null, new object[] { "0123456789" }) &&
                !(bool)method.Invoke(null, new object[] { "１２" }) &&
                !(bool)method.Invoke(null, new object[] { "١٢" }),
                "typing and paste filters must accept ASCII digits only");
        }

        private static void VerifyShellRegistrationAndLivePropagation()
        {
            var feed = new SnapshotFeed(
                Snapshot(Monitor("DISPLAY-A", "Panel A", 40)));
            var scheduler = new MonitorCommandScheduler();
            AppSettings persisted = null;
            AppSettings published = null;
            var shell = new ProductShellWindow(
                Settings(10, 20, 30, 40),
                new MonitorSnapshotService(
                    feed.Next, TimeSpan.FromSeconds(2)),
                scheduler,
                new AppCommandRegistry(),
                delegate(AppSettings value)
                {
                    persisted = value.Clone();
                });
            shell.SettingsSaved += delegate(AppSettings value)
            {
                published = value;
            };

            var displays = (DisplaysPage)Field(shell, "displaysPage");
            Refresh(displays);
            var rowBefore = FirstDictionaryValue(Field(displays, "monitorRows"));
            var railButtonsBefore =
                ((IEnumerable<Button>)Field(rowBefore, "quickBrightnessButtons"))
                    .ToArray();
            Expect(
                railButtonsBefore.Select(ButtonValue)
                    .SequenceEqual(new[] { 10, 20, 30, 40 }),
                "mounted display rows must show the current quick values");

            var nav = (IDictionary)Field(shell, "navigationButtons");
            var settingsButton = (Button)nav[ProductPage.Settings];
            Expect(
                ProductShellWindow.IsPageImplemented(
                    ProductPage.QuickBrightness) &&
                !nav.Contains(ProductPage.QuickBrightness) &&
                settingsButton.IsEnabled,
                "Brightness presets must remain implemented under Settings");
            settingsButton.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            var settingsPage = (SettingsPage)shell.ActivePageContent;
            var quickButton = (Button)Field(
                settingsPage,
                "quickPresetsButton");
            quickButton.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            Expect(
                shell.ActivePage == ProductPage.QuickBrightness &&
                shell.ActivePageContent is QuickBrightnessPage &&
                Convert.ToString(settingsButton.Tag) == "Selected",
                "the Settings preset command must open the editor while preserving navigation context");

            var page = (QuickBrightnessPage)shell.ActivePageContent;
            SetTexts(Inputs(page), "88", "11", "66", "44");
            page.Save();

            var rowAfter = FirstDictionaryValue(Field(displays, "monitorRows"));
            var railButtonsAfter =
                ((IEnumerable<Button>)Field(rowAfter, "quickBrightnessButtons"))
                    .ToArray();
            Expect(
                persisted != null &&
                persisted.QuickBrightnessPresets.SequenceEqual(
                    new[] { 11, 44, 66, 88 }) &&
                published != null &&
                published.QuickBrightnessPresets.SequenceEqual(
                    new[] { 11, 44, 66, 88 }),
                "shell Save must persist and publish sorted settings");
            Expect(
                object.ReferenceEquals(rowBefore, rowAfter) &&
                railButtonsBefore.Zip(
                    railButtonsAfter,
                    delegate(Button left, Button right)
                    {
                        return object.ReferenceEquals(left, right);
                    }).All(delegate(bool same) { return same; }),
                "settings propagation must not recreate mounted display rows or rails");
            Expect(
                railButtonsAfter.Select(ButtonValue)
                    .SequenceEqual(new[] { 11, 44, 66, 88 }),
                "mounted display rails must update immediately");

            published.QuickBrightnessPresets[0] = 99;
            Expect(
                ((AppSettings)Field(shell, "settings"))
                    .QuickBrightnessPresets[0] == 11,
                "shell settings must be isolated from event payload mutation");

            shell.AllowClose();
            shell.Close();
            scheduler.Dispose();
        }

        private static void VerifyTrayRowUpdatesInPlace()
        {
            var scheduler = new MonitorCommandScheduler();
            var row = new BrightnessRow(
                Monitor("DISPLAY-B", "Panel B", 50),
                WinTheme.Current(),
                scheduler,
                "DISPLAY-B",
                new[] { 10, 20, 30, 40 });
            var before =
                ((IEnumerable<Button>)Field(row, "quickBrightnessButtons"))
                    .ToArray();

            row.UpdateQuickBrightnessPresets(new[] { 15, 35, 55, 75 });

            var after =
                ((IEnumerable<Button>)Field(row, "quickBrightnessButtons"))
                    .ToArray();
            Expect(
                before.Zip(
                    after,
                    delegate(Button left, Button right)
                    {
                        return object.ReferenceEquals(left, right);
                    }).All(delegate(bool same) { return same; }) &&
                after.Select(ButtonValue)
                    .SequenceEqual(new[] { 15, 35, 55, 75 }),
                "active tray rows must update quick values without rebuilding");
            row.Dispose();
            scheduler.Dispose();
        }

        private static void VerifyTrayBrightnessWriteRecoveryAndSnapshotGating()
        {
            var writer = new ControlledMonitorWriter();
            var trayState = new RecordingTrayWriteState();
            var scheduler = new MonitorCommandScheduler();
            var initialMonitor = Monitor(
                "TRAY-RECOVERY", "Tray recovery panel", 41);
            initialMonitor.MinBrightness = 20;
            initialMonitor.MaxBrightness = 80;
            var row = new BrightnessRow(
                initialMonitor,
                WinTheme.Current(),
                scheduler,
                "TRAY-RECOVERY",
                new[] { 41, 55, 70, 80 },
                writer,
                trayState);
            var rowElement = row.Element;
            var slider = (Slider)Field(row, "slider");
            var input = (TextBox)Field(row, "brightnessInput");
            var state = Field(row, "brightnessState");
            var presets =
                ((IEnumerable<Button>)Field(row, "quickBrightnessButtons"))
                    .ToArray();

            Expect(
                (int)Property(state, "ConfirmedValue") == 41 &&
                slider.Value == 41,
                "tray brightness must initialize confirmation from its mounted snapshot");

            writer.FailValue = 55;
            writer.Block(55);
            slider.Value = 55;
            Expect(
                writer.Entered.WaitOne(2000) &&
                slider.Value == 55 && input.Text == "55" &&
                Convert.ToString(FindPreset(presets, 55).Tag) == "Selected",
                "tray requested brightness must update slider, input, and preset before writer completion");

            writer.Release();
            PumpUntil(
                delegate
                {
                    return Convert.ToString(Property(state, "Feedback")) ==
                        "Failed";
                },
                4000,
                "tray brightness failure completion");

            var status = (TextBlock)Field(row, "writeStateText");
            var retry = (Button)Field(row, "retryButton");
            var restore = (Button)Field(row, "restoreButton");
            var recovery = (Panel)Field(row, "recoveryPanel");
            Expect(
                slider.Value == 41 && input.Text == "41" &&
                Convert.ToString(FindPreset(presets, 41).Tag) == "Selected",
                "failed tray brightness must restore slider, input, and preset selection to confirmation");
            Expect(
                HasVisibleAncestors(status) && status.Text.Contains("55") &&
                status.Text.Contains("41") &&
                HasVisibleAncestors(recovery),
                "tray failure output must identify attempted and confirmed values through visible ancestors");
            Expect(
                retry.Visibility == Visibility.Visible && retry.IsEnabled &&
                retry.Focusable && !string.IsNullOrWhiteSpace(
                    AutomationProperties.GetName(retry)) &&
                restore.Visibility == Visibility.Visible && restore.IsEnabled &&
                restore.Focusable && !string.IsNullOrWhiteSpace(
                    AutomationProperties.GetName(restore)),
                "tray Retry and Restore must be visible, enabled, focusable, and named");

            row.UpdateSnapshot(
                Monitor("TRAY-RECOVERY", "Tray recovery panel", 41));
            Expect(
                object.ReferenceEquals(rowElement, row.Element) &&
                (int?)Property(state, "FailedValue") == 55 &&
                retry.Visibility == Visibility.Visible &&
                restore.Visibility == Visibility.Visible &&
                status.Text.Contains("55"),
                "tray refresh must retain row identity and failed recovery output");

            writer.FailValue = -1;
            var retryCount = writer.Values.Count;
            retry.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            PumpUntil(
                delegate
                {
                    return Convert.ToString(Property(state, "Feedback")) ==
                        "Confirmed";
                },
                4000,
                "tray Retry confirmation");
            Expect(
                writer.Values.Count == retryCount + 1 &&
                writer.Values[writer.Values.Count - 1] == 55 &&
                (int)Property(state, "ConfirmedValue") == 55 &&
                recovery.Visibility == Visibility.Collapsed,
                "tray Retry must queue the failed target exactly once and clear recovery after success");

            writer.FailValue = 70;
            slider.Value = 70;
            PumpUntil(
                delegate
                {
                    return Convert.ToString(Property(state, "Feedback")) ==
                        "Failed";
                },
                4000,
                "tray Restore setup failure");
            var restoreCount = writer.Values.Count;
            restore.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            Expect(
                writer.Values.Count == restoreCount && slider.Value == 55 &&
                input.Text == "55" &&
                Convert.ToString(Property(state, "Feedback")) == "Idle" &&
                recovery.Visibility == Visibility.Collapsed,
                "tray Restore must clear recovery and retain confirmation without writing hardware");

            writer.Block(80);
            slider.Value = 80;
            Expect(
                writer.Entered.WaitOne(2000),
                "tray pending snapshot fixture must begin its writer");
            PumpUntil(
                delegate { return trayState.IsPending; },
                1000,
                "tray delayed pending state");
            row.UpdateSnapshot(
                Monitor("TRAY-RECOVERY", "Tray recovery panel", 33));
            Expect(
                slider.Value == 80 && input.Text == "80" &&
                trayState.IsPending && HasVisibleAncestors(status) &&
                status.Text == Localizer.Get("writing_device"),
                "pending tray snapshots must not change controls or hide accepted pending feedback");
            writer.Release();
            PumpUntil(
                delegate
                {
                    return Convert.ToString(Property(state, "Feedback")) ==
                        "Confirmed";
                },
                4000,
                "tray pending write confirmation");

            row.UpdateSnapshot(
                Monitor("TRAY-RECOVERY", "Tray recovery panel", 61));
            Expect(
                slider.Value == 61 && input.Text == "61" &&
                (int)Property(state, "ConfirmedValue") == 61 &&
                (int)Property(state, "Minimum") == 0 &&
                (int)Property(state, "Maximum") == 100 &&
                slider.Minimum == 0 && slider.Maximum == 100,
                "accepted tray snapshots must reconcile brightness and its expanded range atomically");

            FocusManager.SetIsFocusScope(rowElement, true);
            FocusManager.SetFocusedElement(rowElement, input);
            var unavailableWriterCount = writer.Values.Count;
            var lostFocusCount = 0;
            KeyboardFocusChangedEventHandler lostFocus =
                delegate { lostFocusCount += 1; };
            input.LostKeyboardFocus += lostFocus;
            InvokePrivate(row, "BeginInteraction");
            var unavailable = Monitor(
                "TRAY-RECOVERY", "Tray recovery panel", 22);
            unavailable.CanControl = false;
            row.UpdateSnapshot(unavailable);
            Expect(
                slider.IsEnabled && input.IsEnabled && presets.All(
                    delegate(Button button) { return button.IsEnabled; }) &&
                object.ReferenceEquals(
                    input,
                    FocusManager.GetFocusedElement(rowElement)) &&
                row.IsInteracting && lostFocusCount == 0 &&
                writer.Values.Count == unavailableWriterCount,
                "rejected unavailable tray snapshots must preserve focus, interaction, enabled controls, and writer count");
            InvokePrivate(row, "EndInteraction");
            input.LostKeyboardFocus -= lostFocus;

            var sliderBeforeRefresh = slider;
            var presetBeforeRefresh = presets[0];
            InvokePrivate(row, "BeginInteraction");
            row.UpdateSnapshot(
                Monitor("TRAY-RECOVERY", "Tray recovery panel", 22));
            InvokePrivate(row, "EndInteraction");
            Expect(
                object.ReferenceEquals(sliderBeforeRefresh, Field(row, "slider")) &&
                object.ReferenceEquals(presetBeforeRefresh,
                    ((IEnumerable<Button>)Field(
                        row, "quickBrightnessButtons")).First()) &&
                slider.Value == 61 && input.Text == "61" &&
                (int)Property(state, "ConfirmedValue") == 61,
                "active-interaction snapshots must preserve controls, confirmation, and row event owners");

            var pendingBeforeFastWrite = trayState.PendingTrueCount;
            slider.Value = 62;
            PumpUntil(
                delegate
                {
                    return Convert.ToString(Property(state, "Feedback")) ==
                        "Confirmed";
                },
                4000,
                "tray fast write confirmation");
            PumpFor(320);
            Expect(
                trayState.PendingTrueCount == pendingBeforeFastWrite &&
                !trayState.IsPending && HasVisibleAncestors(status) &&
                status.Text == Localizer.Get("device_synced"),
                "sub-250ms tray writes must not flash pending and confirmed feedback must remain visible");

            writer.Block(70);
            slider.Value = 70;
            Expect(
                writer.Entered.WaitOne(2000),
                "tray supersession fixture must enter its writer");
            var supersededGeneration = (long)Property(state, "Generation");
            InvokePrivate(
                row,
                "OnBrightnessWriteCompleted",
                supersededGeneration,
                Field(row, "monitor"),
                70,
                new MonitorCommandSupersededException());
            PumpUntil(
                delegate
                {
                    return Convert.ToString(Property(state, "Feedback")) ==
                        "Idle";
                },
                1000,
                "neutral tray supersession");
            Expect(
                Convert.ToString(Property(state, "Feedback")) == "Idle" &&
                recovery.Visibility == Visibility.Collapsed &&
                !status.Text.Contains(Localizer.Get("control_update_failed")),
                "superseded tray completion must stay neutral without recovery or unavailable output");
            writer.Release();
            writer.WaitForReturn();

            writer.Block(71);
            slider.Value = 71;
            Expect(
                writer.Entered.WaitOne(2000),
                "stale tray failure fixture must enter its first writer");
            var firstGeneration = (long)Property(state, "Generation");
            slider.Value = 80;
            var secondGeneration = (long)Property(state, "Generation");
            slider.Value = 55;
            InvokePrivate(
                row,
                "OnBrightnessWriteCompleted",
                firstGeneration,
                Field(row, "monitor"),
                71,
                new InvalidOperationException("first stale tray failure"));
            InvokePrivate(
                row,
                "OnBrightnessWriteCompleted",
                secondGeneration,
                Field(row, "monitor"),
                80,
                new InvalidOperationException("second stale tray failure"));
            PumpOnce();
            Expect(
                slider.Value == 55 && input.Text == "55" &&
                Convert.ToString(Property(state, "Feedback")) == "Idle" &&
                recovery.Visibility == Visibility.Collapsed,
                "two stale tray failures must not revert the latest target or expose recovery");
            writer.Release();
            PumpUntil(
                delegate
                {
                    return Convert.ToString(Property(state, "Feedback")) ==
                        "Confirmed" &&
                        (int)Property(state, "ConfirmedValue") == 55;
                },
                4000,
                "latest tray target confirmation after stale failures");

            row.Dispose();
            scheduler.Dispose();
        }

        private static void VerifyTrayInteractiveInputEvents()
        {
            var writer = new ControlledMonitorWriter();
            var scheduler = new MonitorCommandScheduler();
            var row = new BrightnessRow(
                Monitor("TRAY-INPUTS", "Tray input panel", 41),
                WinTheme.Current(),
                scheduler,
                "TRAY-INPUTS",
                new[] { 40, 45, 50, 60 },
                writer,
                new RecordingTrayWriteState());
            var rowElement = row.Element;
            var slider = (Slider)Field(row, "slider");
            var input = (TextBox)Field(row, "brightnessInput");
            var state = Field(row, "brightnessState");
            var decrease = FindButton(rowElement, "-");
            var increase = FindButton(rowElement, "+");
            var inputSource = new OffscreenPresentationSource
            {
                RootVisual = rowElement as System.Windows.Media.Visual
            };

            InvokePrivate(row, "OnSliderPointerDown", slider, EventArgs.Empty);
            Expect(row.IsInteracting,
                "tray pointer-down fixture must enter drag interaction without global pointer control");
            InvokePrivate(row, "OnSliderPointerUp", slider, EventArgs.Empty);
            Expect(!row.IsInteracting,
                "tray pointer-up fixture must end drag interaction without rebuilding the row");

            writer.Block(42);
            InvokePrivate(
                row,
                "OnSliderMouseWheel",
                slider,
                new MouseWheelEventArgs(
                    Mouse.PrimaryDevice,
                    Environment.TickCount,
                    120)
                {
                    RoutedEvent = UIElement.PreviewMouseWheelEvent
                });
            Expect(writer.Entered.WaitOne(2000) && slider.Value == 42 &&
                input.Text == "42",
                "tray wheel handler must apply one local point before completion");
            writer.Release();
            WaitForTrayConfirmation(state, 42, "tray wheel confirmation");
            writer.WaitForReturn();

            writer.Block(43);
            increase.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            Expect(writer.Entered.WaitOne(2000) && slider.Value == 43 &&
                input.Text == "43",
                "tray plus button must apply one local point before completion");
            writer.Release();
            WaitForTrayConfirmation(state, 43, "tray plus confirmation");
            writer.WaitForReturn();

            writer.Block(42);
            decrease.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            Expect(writer.Entered.WaitOne(2000) && slider.Value == 42 &&
                input.Text == "42",
                "tray minus button must apply one local point before completion");
            writer.Release();
            WaitForTrayConfirmation(state, 42, "tray minus confirmation");
            writer.WaitForReturn();

            writer.Block(45);
            input.Text = "45";
            InvokePrivate(row, "CommitBrightnessInput");
            Expect(writer.Entered.WaitOne(2000) && slider.Value == 45 &&
                input.Text == "45",
                "tray numeric commit must apply the entered value before completion");
            writer.Release();
            WaitForTrayConfirmation(state, 45, "tray numeric confirmation");
            writer.WaitForReturn();

            writer.Block(46);
            InvokePrivate(
                row,
                "OnBrightnessInputKeyDown",
                input,
                new KeyEventArgs(
                    Keyboard.PrimaryDevice,
                    inputSource,
                    Environment.TickCount,
                    Key.Up)
                {
                    RoutedEvent = Keyboard.PreviewKeyDownEvent
                });
            Expect(writer.Entered.WaitOne(2000) && slider.Value == 46 &&
                input.Text == "46",
                "tray keyboard adjustment must apply one local point before completion");
            writer.Release();
            WaitForTrayConfirmation(state, 46, "tray keyboard confirmation");
            writer.WaitForReturn();

            writer.Block(60);
            FindPreset(
                (IEnumerable<Button>)Field(row, "quickBrightnessButtons"),
                60).RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            Expect(writer.Entered.WaitOne(2000) && slider.Value == 60 &&
                input.Text == "60",
                "tray quick value event must apply its local target before completion");
            writer.Release();
            WaitForTrayConfirmation(state, 60, "tray quick value confirmation");
            writer.WaitForReturn();

            Expect(object.ReferenceEquals(rowElement, row.Element) &&
                object.ReferenceEquals(slider, Field(row, "slider")) &&
                object.ReferenceEquals(input, Field(row, "brightnessInput")),
                "tray event input paths must retain row and control identities");
            row.Dispose();
            scheduler.Dispose();
        }

        private static void VerifyRealControllerPropagationAndQuickWrites()
        {
            using (var fixture = new PersistenceFixture())
            {
                var snapshot = Snapshot(
                    Monitor("DISPLAY-C", "Panel C", 50));
                var snapshotService = new MonitorSnapshotService(
                    delegate { return snapshot; },
                    TimeSpan.FromSeconds(2));
                var scheduler = new MonitorCommandScheduler();
                var writer = new ControlledMonitorWriter();
                var controller = new TrayController(
                    new Application(),
                    false,
                    Settings(10, 20, 30, 40),
                    snapshotService,
                    scheduler,
                    delegate(AppSettings value)
                    {
                        SettingsService.Save(value, fixture.SettingsPath);
                    },
                    writer);

                var flyout = controller.EnsureFlyoutWindow();
                flyout.RefreshDisplays();
                PumpUntil(
                    delegate
                    {
                        return ((IDictionary)Field(flyout, "rows")).Count == 1;
                    },
                    4000,
                    "offscreen tray rows");
                var trayRowBefore =
                    FirstDictionaryValue(Field(flyout, "rows"));
                var trayButtonsBefore =
                    ((IEnumerable<Button>)Field(
                        trayRowBefore, "quickBrightnessButtons")).ToArray();

                var shell = controller.EnsureProductWindow();
                var displays = (DisplaysPage)Field(shell, "displaysPage");
                Refresh(displays);
                var displayRowBefore =
                    FirstDictionaryValue(Field(displays, "monitorRows"));
                var displayButtonsBefore =
                    ((IEnumerable<Button>)Field(
                        displayRowBefore, "quickBrightnessButtons")).ToArray();

                shell.TryShowPage(ProductPage.QuickBrightness);
                var quick = (QuickBrightnessPage)shell.ActivePageContent;
                SetTexts(Inputs(quick), "88", "11", "66", "44");
                quick.Save();

                var controllerSettings =
                    (AppSettings)Field(controller, "settings");
                var displayRowAfter =
                    FirstDictionaryValue(Field(displays, "monitorRows"));
                var trayRowAfter =
                    FirstDictionaryValue(Field(flyout, "rows"));
                Expect(
                    controllerSettings.QuickBrightnessPresets.SequenceEqual(
                        new[] { 11, 44, 66, 88 }),
                    "real shell Save must replace controller settings");
                Expect(
                    ((TextBlock)Field(quick, "statusText")).Text ==
                        Localizer.Get("quick_brightness_sorted_saved"),
                    "real propagation must preserve Quick success status");
                Expect(
                    displays.SettingsUpdateCount == 1 &&
                    quick.SettingsUpdateCount == 0 &&
                    controller.SettingsUpdateCount == 1 &&
                    flyout.SettingsUpdateCount == 1,
                    "one Save must update each propagation consumer at most once");
                Expect(
                    object.ReferenceEquals(
                        displayRowBefore, displayRowAfter) &&
                    object.ReferenceEquals(trayRowBefore, trayRowAfter) &&
                    SameButtons(
                        displayButtonsBefore,
                        (IEnumerable<Button>)Field(
                            displayRowAfter, "quickBrightnessButtons")) &&
                    SameButtons(
                        trayButtonsBefore,
                        (IEnumerable<Button>)Field(
                            trayRowAfter, "quickBrightnessButtons")),
                    "real propagation must preserve mounted rows and buttons");

                writer.Block(44);
                displayButtonsBefore[1].RaiseEvent(
                    new RoutedEventArgs(Button.ClickEvent));
                var displayMonitor =
                    (MonitorInfo)Field(displayRowBefore, "monitor");
                Expect(
                    displayMonitor.Brightness == 44 &&
                    writer.Entered.WaitOne(2000),
                    "Displays quick click must update locally before blocked writer");
                Expect(
                    writer.LastValue == 44,
                    "Displays quick click must queue the selected value");
                writer.Release();
                writer.WaitForReturn();

                writer.Block(88);
                trayButtonsBefore[3].RaiseEvent(
                    new RoutedEventArgs(Button.ClickEvent));
                Expect(
                    Math.Abs(
                        ((Slider)Field(trayRowBefore, "slider")).Value -
                        88) < 0.1 &&
                    ((TextBox)Field(
                        trayRowBefore, "brightnessInput")).Text == "88" &&
                    writer.Entered.WaitOne(2000),
                    "tray quick click must update locally before blocked writer");
                Expect(
                    writer.LastValue == 88,
                    "tray quick click must queue the selected value");
                writer.Release();
                writer.WaitForReturn();

                shell.AllowClose();
                shell.Close();
                PumpOnce();
                flyout.Close();
                PumpOnce();

                var reopenedShell = controller.EnsureProductWindow();
                Expect(
                    !object.ReferenceEquals(shell, reopenedShell),
                    "closing and reopening must create one fresh shell");
                reopenedShell.TryShowPage(ProductPage.QuickBrightness);
                var reopenedQuick =
                    (QuickBrightnessPage)reopenedShell.ActivePageContent;
                Expect(
                    Inputs(reopenedQuick)
                        .Select(delegate(TextBox input) { return input.Text; })
                        .SequenceEqual(new[] { "11", "44", "66", "88" }),
                    "reopened shell must use the controller's saved values");

                SetTexts(
                    Inputs(reopenedQuick), "78", "12", "56", "34");
                var updatesBefore = controller.SettingsUpdateCount;
                reopenedQuick.Save();
                Expect(
                    controller.SettingsUpdateCount == updatesBefore + 1,
                    "reopened shell must have one symmetric settings handler");

                var nextFlyout = controller.EnsureFlyoutWindow();
                nextFlyout.RefreshDisplays();
                PumpUntil(
                    delegate
                    {
                        return ((IDictionary)Field(
                            nextFlyout, "rows")).Count == 1;
                    },
                    4000,
                    "next offscreen tray rows");
                var nextTrayRow =
                    FirstDictionaryValue(Field(nextFlyout, "rows"));
                Expect(
                    ((IEnumerable<Button>)Field(
                        nextTrayRow, "quickBrightnessButtons"))
                        .Select(ButtonValue)
                        .SequenceEqual(new[] { 12, 34, 56, 78 }),
                    "the next offscreen flyout must use newly saved values");

                controller.Dispose();
            }
        }

        private static void VerifyBlockedWriterResetOrdering()
        {
            var writer = new ControlledMonitorWriter();
            for (var iteration = 0; iteration < 50; iteration += 1)
            {
                writer.Block(44);
                writer.RearmAfterReturnPublication =
                    delegate { writer.Block(88); };
                var thread = new Thread(new ThreadStart(delegate
                {
                    writer.SetBrightness(
                        Monitor("RACE", "Race Probe", 50), 44);
                }));
                thread.IsBackground = true;
                thread.Start();
                Expect(
                    writer.Entered.WaitOne(2000),
                    "controlled writer race probe must enter");
                writer.Release();
                Expect(
                    thread.Join(2000),
                    "controlled writer race probe must return");
                Expect(
                    writer.BlockedValue == 88,
                    "completed writer must not clear a newly armed block");
                writer.CancelBlock();
            }
        }

        private static void VerifyLocalizedLayoutAndAutomation(
            AppLanguage language)
        {
            Localizer.CurrentLanguage = language;
            var page = new QuickBrightnessPage(
                Settings(25, 50, 75, 100),
                delegate(AppSettings value) { });
            Inputs(page)[0].Text = "24";
            page.Measure(new Size(640, 420));
            page.Arrange(new Rect(0, 0, 640, 420));
            page.UpdateLayout();

            var actions = new[]
            {
                (Button)Field(page, "restoreDefaultsButton"),
                (Button)Field(page, "discardButton"),
                (Button)Field(page, "saveButton")
            };
            foreach (var button in actions)
            {
                var label = Convert.ToString(button.Content);
                var text = new TextBlock
                {
                    Text = label,
                    FontFamily = button.FontFamily,
                    FontSize = button.FontSize,
                    FontWeight = button.FontWeight
                };
                text.Measure(
                    new Size(
                        double.PositiveInfinity,
                        double.PositiveInfinity));
                Expect(
                    button.ActualWidth + 0.5 >=
                        text.DesiredSize.Width + 24,
                    language + " action text must fit without clipping");
                Expect(
                    !string.IsNullOrWhiteSpace(
                        AutomationProperties.GetName(button)) &&
                    !string.IsNullOrWhiteSpace(
                        Convert.ToString(button.ToolTip)),
                    language +
                    " actions must expose Automation names and tooltips");
            }

            foreach (var input in Inputs(page))
            {
                Expect(
                    !string.IsNullOrWhiteSpace(
                        AutomationProperties.GetName(input)) &&
                    !string.IsNullOrWhiteSpace(
                        Convert.ToString(input.ToolTip)),
                    language +
                    " fields must expose Automation names and tooltips");
            }
            var editorBand = (Border)Field(page, "editorBand");
            Expect(
                editorBand.BorderThickness == new Thickness(0, 0, 0, 1) &&
                object.ReferenceEquals(
                    editorBand.Background,
                    Theme.TransparentBrush()),
                "the editor must use one separator-led content plane without floating card chrome");
            page.Dispose();
            Localizer.CurrentLanguage = AppLanguage.English;
        }

        private static AppSettings Settings(
            int first, int second, int third, int fourth)
        {
            var settings = AppSettings.CreateDefault();
            settings.QuickBrightnessPresets = new List<int>
            {
                first, second, third, fourth
            };
            return settings;
        }

        private static TextBox[] Inputs(QuickBrightnessPage page)
        {
            return (TextBox[])Field(page, "inputs");
        }

        private static void SetTexts(
            TextBox[] inputs,
            string first,
            string second,
            string third,
            string fourth)
        {
            var values = new[] { first, second, third, fourth };
            for (var index = 0; index < inputs.Length; index += 1)
            {
                inputs[index].Text = values[index];
            }
        }

        private static int ButtonValue(Button button)
        {
            return Convert.ToInt32(
                button.Content, CultureInfo.InvariantCulture);
        }

        private static Button FindPreset(
            IEnumerable<Button> buttons,
            int value)
        {
            foreach (var button in buttons)
            {
                if (button.DataContext is int &&
                    (int)button.DataContext == value)
                {
                    return button;
                }
            }

            throw new InvalidOperationException(
                "Missing quick brightness preset " + value + ".");
        }

        private static Button FindButton(
            DependencyObject root,
            string content)
        {
            var button = root as Button;
            if (button != null && Convert.ToString(button.Content) == content)
            {
                return button;
            }

            var count = System.Windows.Media.VisualTreeHelper.GetChildrenCount(root);
            for (var index = 0; index < count; index += 1)
            {
                var found = FindButton(
                    System.Windows.Media.VisualTreeHelper.GetChild(root, index),
                    content);
                if (found != null)
                {
                    return found;
                }
            }

            return null;
        }

        private static void WaitForTrayConfirmation(
            object state,
            int value,
            string name)
        {
            PumpUntil(
                delegate
                {
                    return Convert.ToString(Property(state, "Feedback")) ==
                        "Confirmed" &&
                        (int)Property(state, "ConfirmedValue") == value;
                },
                4000,
                name);
        }

        private static bool HasVisibleAncestors(FrameworkElement element)
        {
            for (var current = element;
                current != null;
                current = System.Windows.Media.VisualTreeHelper.GetParent(
                    current) as FrameworkElement)
            {
                if (current.Visibility != Visibility.Visible)
                {
                    return false;
                }
            }

            return true;
        }

        private static MonitorInfo Monitor(
            string id, string name, int brightness)
        {
            return new MonitorInfo
            {
                Id = id,
                Name = name,
                Source = MonitorSource.External,
                Controller = "DDC/CI",
                CanControl = true,
                Brightness = brightness,
                MinBrightness = 0,
                MaxBrightness = 100
            };
        }

        private static MonitorSnapshot Snapshot(
            params MonitorInfo[] monitors)
        {
            return new MonitorSnapshot(
                new List<MonitorInfo>(monitors),
                new List<MonitorInterop.DisplayInventoryItem>(),
                DateTime.UtcNow);
        }

        private static void Refresh(DisplaysPage page)
        {
            var settled = false;
            EventHandler handler = delegate { settled = true; };
            page.MonitorRefreshSettled += handler;
            page.RefreshDisplays();
            var deadline = DateTime.UtcNow.AddSeconds(4);
            while (!settled && DateTime.UtcNow < deadline)
            {
                PumpOnce();
                Thread.Sleep(1);
            }

            page.MonitorRefreshSettled -= handler;
            Expect(settled, "display refresh must settle");
        }

        private static void PumpOnce()
        {
            var frame = new DispatcherFrame();
            Dispatcher.CurrentDispatcher.BeginInvoke(
                new Action(delegate { frame.Continue = false; }),
                DispatcherPriority.Background);
            Dispatcher.PushFrame(frame);
        }

        private static void PumpFor(int milliseconds)
        {
            var deadline = DateTime.UtcNow.AddMilliseconds(milliseconds);
            while (DateTime.UtcNow < deadline)
            {
                PumpOnce();
                Thread.Sleep(1);
            }
        }

        private static void PumpUntil(
            Func<bool> condition,
            int timeoutMilliseconds,
            string name)
        {
            var deadline = DateTime.UtcNow.AddMilliseconds(
                timeoutMilliseconds);
            while (!condition() && DateTime.UtcNow < deadline)
            {
                PumpOnce();
                Thread.Sleep(1);
            }

            Expect(condition(), "timed out waiting for " + name);
        }

        private static bool SameButtons(
            IEnumerable<Button> expected,
            IEnumerable<Button> actual)
        {
            return expected.Zip(
                actual,
                delegate(Button left, Button right)
                {
                    return object.ReferenceEquals(left, right);
                }).All(delegate(bool same) { return same; });
        }

        private static object FirstDictionaryValue(object dictionary)
        {
            foreach (DictionaryEntry pair in (IDictionary)dictionary)
            {
                return pair.Value;
            }

            return null;
        }

        private static IEnumerable<DependencyObject> VisualDescendants(
            DependencyObject root)
        {
            if (root == null)
            {
                yield break;
            }

            var count = System.Windows.Media.VisualTreeHelper
                .GetChildrenCount(root);
            for (var index = 0; index < count; index += 1)
            {
                var child = System.Windows.Media.VisualTreeHelper.GetChild(
                    root, index);
                yield return child;
                foreach (var descendant in VisualDescendants(child))
                {
                    yield return descendant;
                }
            }
        }

        private static object OptionalField(object target, string name)
        {
            var field = target.GetType().GetField(
                name,
                System.Reflection.BindingFlags.Instance |
                System.Reflection.BindingFlags.NonPublic |
                System.Reflection.BindingFlags.Public);
            return field == null ? null : field.GetValue(target);
        }

        private static object Field(object target, string name)
        {
            var field = target.GetType().GetField(
                name,
                System.Reflection.BindingFlags.Instance |
                System.Reflection.BindingFlags.NonPublic |
                System.Reflection.BindingFlags.Public);
            if (field == null)
            {
                throw new MissingFieldException(
                    target.GetType().FullName, name);
            }

            return field.GetValue(target);
        }

        private static object Property(object target, string name)
        {
            var property = target.GetType().GetProperty(
                name,
                System.Reflection.BindingFlags.Instance |
                System.Reflection.BindingFlags.NonPublic |
                System.Reflection.BindingFlags.Public);
            if (property == null)
            {
                throw new MissingMemberException(
                    target.GetType().FullName,
                    name);
            }

            return property.GetValue(target, null);
        }

        private static void InvokePrivate(
            object target,
            string name,
            params object[] arguments)
        {
            var method = target.GetType().GetMethod(
                name,
                System.Reflection.BindingFlags.Instance |
                System.Reflection.BindingFlags.NonPublic);
            if (method == null)
            {
                throw new MissingMethodException(
                    target.GetType().FullName,
                    name);
            }

            method.Invoke(target, arguments);
        }

        private static void Expect(bool condition, string message)
        {
            if (condition)
            {
                return;
            }

            failures += 1;
            Console.WriteLine("FAIL " + message + ".");
        }

        private sealed class SnapshotFeed
        {
            private readonly MonitorSnapshot snapshot;

            internal SnapshotFeed(MonitorSnapshot snapshot)
            {
                this.snapshot = snapshot;
            }

            internal MonitorSnapshot Next()
            {
                return snapshot;
            }
        }

        private sealed class PersistenceFixture : IDisposable
        {
            private readonly string root;

            internal PersistenceFixture()
            {
                root = Path.Combine(
                    Path.GetTempPath(),
                    "LumaDeck-QuickBrightness-" +
                    Guid.NewGuid().ToString("N"));
                Directory.CreateDirectory(root);
                SettingsPath = Path.Combine(
                    root, "lumadeck-settings.xml");
            }

            internal string SettingsPath { get; private set; }

            public void Dispose()
            {
                if (Directory.Exists(root))
                {
                    Directory.Delete(root, true);
                }
            }
        }

        private sealed class ControlledMonitorWriter :
            IMonitorControlWriter
        {
            private readonly object stateGate = new object();
            private readonly ManualResetEvent release =
                new ManualResetEvent(true);
            internal readonly ManualResetEvent Entered =
                new ManualResetEvent(false);
            private readonly ManualResetEvent returned =
                new ManualResetEvent(false);
            private int blockedValue = -1;
            private int lastValue;
            internal readonly List<int> Values = new List<int>();
            internal int FailValue = -1;
            private Action rearmAfterReturnPublication;

            internal int LastValue
            {
                get
                {
                    lock (stateGate)
                    {
                        return lastValue;
                    }
                }
            }

            internal Action RearmAfterReturnPublication
            {
                set
                {
                    lock (stateGate)
                    {
                        rearmAfterReturnPublication = value;
                    }
                }
            }

            internal int BlockedValue
            {
                get
                {
                    lock (stateGate)
                    {
                        return blockedValue;
                    }
                }
            }

            internal void Block(int value)
            {
                lock (stateGate)
                {
                    blockedValue = value;
                    Entered.Reset();
                    returned.Reset();
                    release.Reset();
                }
            }

            internal void Release()
            {
                release.Set();
            }

            internal void CancelBlock()
            {
                lock (stateGate)
                {
                    blockedValue = -1;
                    rearmAfterReturnPublication = null;
                }

                release.Set();
            }

            internal void WaitForReturn()
            {
                Expect(
                    returned.WaitOne(2000),
                    "controlled writer must return");
            }

            public void SetBrightness(
                MonitorInfo monitor, int value)
            {
                var shouldBlock = false;
                lock (stateGate)
                {
                    lastValue = value;
                    Values.Add(value);
                    shouldBlock = value == blockedValue;
                }

                if (shouldBlock)
                {
                    Entered.Set();
                    release.WaitOne();
                    Action rearm;
                    lock (stateGate)
                    {
                        if (blockedValue == value)
                        {
                            blockedValue = -1;
                        }

                        rearm = rearmAfterReturnPublication;
                        rearmAfterReturnPublication = null;
                        returned.Set();
                    }

                    if (rearm != null)
                    {
                        rearm();
                    }
                }

                if (value == FailValue)
                {
                    throw new InvalidOperationException(
                        "Controlled tray brightness failure.");
                }
            }

            public void SetContrast(
                MonitorInfo monitor, int value)
            {
            }

            public void SetInputSource(
                MonitorInfo monitor, int value)
            {
            }
        }

        private sealed class RecordingTrayWriteState :
            ITrayWriteStateSink
        {
            private readonly HashSet<string> pending =
                new HashSet<string>(StringComparer.OrdinalIgnoreCase);

            internal bool IsPending
            {
                get { return pending.Count > 0; }
            }

            internal int PendingTrueCount { get; private set; }

            public void SetPending(string deviceKey, bool value)
            {
                if (value)
                {
                    PendingTrueCount += 1;
                    pending.Add(deviceKey);
                }
                else
                {
                    pending.Remove(deviceKey);
                }
            }

            public void SetControllableCount(int count) { }
        }

        private sealed class OffscreenPresentationSource :
            PresentationSource
        {
            public override System.Windows.Media.Visual RootVisual
            {
                get;
                set;
            }

            public override bool IsDisposed
            {
                get { return false; }
            }

            protected override System.Windows.Media.CompositionTarget GetCompositionTargetCore()
            {
                return null;
            }
        }
    }
}
