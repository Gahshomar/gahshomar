using Gahshomar.Core;
using Gahshomar.Kit;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.Storage.Pickers;

namespace Gahshomar.Views;

/// <summary>Add to my calendar: pick events, years ahead and reminders; Gahshomar writes one .ics
/// file (each year's date as its own all-day event), saved with the system's Save As dialog.</summary>
public static class ExportDialog
{
    static readonly int[] YearChoices = [1, 2, 3, 5, 7, 10, 20];

    public static async Task Run(XamlRoot root, AppModel m, Window window)
    {
        var t = m.T; var f = m.Fmt;
        var res = Application.Current.Resources;
        var events = m.Events;
        var checks = new List<(CheckBox Box, string Id)>();
        var list = new StackPanel { Spacing = 2 };
        foreach (var e in events)
        {
            var label = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            label.Children.Add(new Microsoft.UI.Xaml.Shapes.Ellipse { Width = 7, Height = 7, Fill = (Brush)res["EventBrush"], VerticalAlignment = VerticalAlignment.Center });
            label.Children.Add(new TextBlock { Text = f.Title(e) });
            label.Children.Add(new TextBlock { Text = f.Every(e), Style = (Style)res["CaptionTextBlockStyle"], Foreground = (Brush)res["TextFillColorSecondaryBrush"], VerticalAlignment = VerticalAlignment.Center });
            var cb = new CheckBox { Content = label, IsChecked = !e.Sample || events.Length == 1 };
            AutomationProperties.SetAutomationId(cb, "export-" + e.Id);
            AutomationProperties.SetName(cb, f.Title(e) + f.Sep + f.Every(e));
            checks.Add((cb, e.Id));
            list.Children.Add(cb);
        }
        var years = new ComboBox { MinWidth = 140 };
        foreach (var y in YearChoices) years.Items.Add(t.YearsN(f.Num(y)));
        years.SelectedIndex = Array.IndexOf(YearChoices, 20);
        AutomationProperties.SetAutomationId(years, "ExportYears");
        AutomationProperties.SetName(years, t.YearsAhead);
        var yearsRow = new Grid { ColumnSpacing = 12 };
        yearsRow.ColumnDefinitions.Add(new ColumnDefinition());
        yearsRow.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        yearsRow.Children.Add(new TextBlock { Text = t.YearsAhead, VerticalAlignment = VerticalAlignment.Center });
        Grid.SetColumn(years, 1);
        yearsRow.Children.Add(years);
        var reminders = new CheckBox { Content = t.IncludeReminders, IsChecked = true };
        AutomationProperties.SetAutomationId(reminders, "ExportReminders");
        var summary = new TextBlock { FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, TextWrapping = TextWrapping.WrapWholeWords };
        AutomationProperties.SetAutomationId(summary, "ExportSummary");
        var steps = new StackPanel { Spacing = 2 };
        for (var i = 0; i < t.ExportSteps.Length; i++)
        {
            var (label, text) = t.ExportSteps[i];
            var tb = new TextBlock { TextWrapping = TextWrapping.WrapWholeWords, Style = (Style)res["CaptionTextBlockStyle"] };
            tb.Inlines.Add(new Microsoft.UI.Xaml.Documents.Run { Text = f.Num(i + 1) + ". " });
            tb.Inlines.Add(new Microsoft.UI.Xaml.Documents.Run { Text = label + " ", FontWeight = Microsoft.UI.Text.FontWeights.SemiBold });
            tb.Inlines.Add(new Microsoft.UI.Xaml.Documents.Run { Text = text });
            steps.Children.Add(tb);
        }

        var body = new StackPanel { Spacing = 12, MinWidth = 360 };
        body.Children.Add(new TextBlock { Text = t.ExportIntro, TextWrapping = TextWrapping.WrapWholeWords });
        body.Children.Add(new TextBlock { Text = t.Events, Style = (Style)res["BodyStrongTextBlockStyle"] });
        body.Children.Add(list);
        body.Children.Add(yearsRow);
        body.Children.Add(reminders);
        body.Children.Add(summary);
        body.Children.Add(steps);

        var dialog = new ContentDialog
        {
            XamlRoot = root, Title = t.ExportTitle,
            Content = new ScrollViewer { Content = body, VerticalScrollBarVisibility = ScrollBarVisibility.Auto },
            PrimaryButtonText = t.SaveIcs, CloseButtonText = t.Close, DefaultButton = ContentDialogButton.Primary,
            FlowDirection = m.Prefs.Lang.IsRtl() ? FlowDirection.RightToLeft : FlowDirection.LeftToRight,
            Language = m.Prefs.Lang.IsRtl() ? "fa-IR" : "en-US",
        };
        AutomationProperties.SetAutomationId(dialog, "ExportDialog");

        IcsExport? export = null;
        void Update()
        {
            var ids = checks.Where(c => c.Box.IsChecked == true).Select(c => c.Id).ToList();
            if (ids.Count == 0)
            {
                export = null;
                summary.Text = t.PickOne;
                dialog.IsPrimaryButtonEnabled = false;
                return;
            }
            export = m.ExportIcs(ids, YearChoices[Math.Max(0, years.SelectedIndex)], reminders.IsChecked == true);
            var until = f.Long(export.Until, CalendarKind.Persian) + " (" + f.Long(export.Until, CalendarKind.Gregorian) + ")";
            summary.Text = t.ExportSummary(f.Num(export.Events), f.Num(export.Dates), until);
            dialog.IsPrimaryButtonEnabled = true;
        }
        foreach (var (box, _) in checks) { box.Checked += (_, _) => Update(); box.Unchecked += (_, _) => Update(); }
        years.SelectionChanged += (_, _) => Update();
        reminders.Checked += (_, _) => Update();
        reminders.Unchecked += (_, _) => Update();
        Update();

        if (await dialog.ShowAsync() != ContentDialogResult.Primary || export is null) return;
        await SaveText(window, "gahshomar", ".ics", t.IcsFileType, export.Text);
    }

    /// <summary>The system's Save As dialog, then writes the file (UTF-8, no byte order mark).</summary>
    public static async Task<bool> SaveText(Window window, string name, string ext, string typeName, string text)
    {
        var picker = new FileSavePicker { SuggestedFileName = name, SuggestedStartLocation = PickerLocationId.Downloads };
        picker.FileTypeChoices.Add(typeName, [ext]);
        WinRT.Interop.InitializeWithWindow.Initialize(picker, WinRT.Interop.WindowNative.GetWindowHandle(window));
        var file = await picker.PickSaveFileAsync();
        if (file is null) return false;
        await File.WriteAllTextAsync(file.Path, text, new System.Text.UTF8Encoding(false));
        return true;
    }
}
