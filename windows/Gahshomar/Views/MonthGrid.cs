using Gahshomar.Core;
using Gahshomar.Kit;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Shapes;
using Windows.System;

namespace Gahshomar.Views;

/// <summary>A month from the core: weekday header and one button per day. The selected day is a
/// filled accent circle, today an accent ring; dots under a day mark the user's events (orange)
/// and cultural occasions (purple). Arrow keys move the selection, Page Up/Down change the month.
/// Used by the window and the tray flyout.</summary>
public sealed class MonthGrid : UserControl
{
    readonly Grid grid = new() { ColumnSpacing = 0, RowSpacing = 0 };
    string[] dates = [];
    string selected = "";

    public event Action<string>? DayClicked;
    /// <summary>+1 or -1 when the keyboard leaves the month (the page changes the month).</summary>
    public event Action<int>? MonthStep;

    double rowHeight = 44;
    (Core.MonthGrid, string, Fmt)? last;
    public double RowHeight
    {
        get => rowHeight;
        set
        {
            if (rowHeight == value) return;
            rowHeight = value;
            if (last is { } l) Show(l.Item1, l.Item2, l.Item3);
        }
    }

    /// <summary>Smaller text, for the tray flyout.</summary>
    public bool Compact { get; set; }

    public MonthGrid()
    {
        Content = grid;
        IsTabStop = false;
        for (var i = 0; i < 7; i++) grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star), MinWidth = 32 });
        KeyDown += OnKeyDown;
        grid.SizeChanged += (_, e) => { if (e.PreviousSize.Width != e.NewSize.Width) FitHeaders(); };
    }


    public void Show(Core.MonthGrid data, string selectedIso, Fmt f)
    {
        // Keep keyboard focus on the same day after redrawing (only once the grid is on screen).
        var focused = XamlRoot is { } root && FocusManager.GetFocusedElement(root) is Button { Tag: string fd } fb && grid.Children.Contains(fb) ? fd : null;
        selected = selectedIso;
        last = (data, selectedIso, f);
        grid.Children.Clear();
        headers.Clear();
        grid.RowDefinitions.Clear();
        var rows = data.Days.Length / 7;
        grid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(Compact ? 28 : 32) });
        for (var r = 0; r < rows; r++) grid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(rowHeight) });
        var res = Application.Current.Resources;

        for (var c = 0; c < 7; c++)
        {
            var h = new TextBlock
            {
                Text = f.WeekdayName(data.Weekdays[c], true),
                HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center,
                Style = (Style)res["CaptionTextBlockStyle"], FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
                TextTrimming = TextTrimming.None, MaxLines = 1,
            };
            AutomationProperties.SetAccessibilityView(h, Microsoft.UI.Xaml.Automation.Peers.AccessibilityView.Raw);
            h.Tag = h.Text;
            headers.Add(h);
            Grid.SetColumn(h, c);
            grid.Children.Add(h);
        }

        dates = data.Days.Select(d => d.Date).ToArray();
        for (var i = 0; i < data.Days.Length; i++)
        {
            var d = data.Days[i];
            var isSel = d.Date == selectedIso;
            // The day in a circle near the top of its row, the event dots under it (inside the row).
            var size = Math.Min(rowHeight - 12, Compact ? 26 : 34);
            var cell = new Grid { Width = size, Height = size, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 2, 0, 0) };
            var circle = new Ellipse { Width = size, Height = size };
            if (isSel) circle.Style = (Style)res["AccentShape"];
            else if (d.IsToday) circle.Style = (Style)res["AccentRing"];
            cell.Children.Add(circle);
            cell.Children.Add(new TextBlock
            {
                Text = f.Num(d.DayOfMonth),
                HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center,
                FontSize = Compact ? 12 : 14,
                FontWeight = isSel || d.IsToday ? Microsoft.UI.Text.FontWeights.SemiBold : Microsoft.UI.Text.FontWeights.Normal,
                Style = (Style)res[isSel ? "DayTextSelected" : d.InMonth ? "DayText" : "DayTextOtherMonth"],
            });
            var dots = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 3, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, 0, 3) };
            if (d.HasEvents) dots.Children.Add(new Ellipse { Width = 5, Height = 5, Fill = (Brush)res["EventBrush"] });
            if (d.HasOccasions) dots.Children.Add(new Ellipse { Width = 5, Height = 5, Fill = (Brush)res["OccasionBrush"] });
            var content = new Grid();
            content.Children.Add(cell);
            content.Children.Add(dots);

            var b = new Button
            {
                Content = content, Tag = d.Date, Padding = new Thickness(0),
                HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch,
                HorizontalAlignment = HorizontalAlignment.Stretch, VerticalAlignment = VerticalAlignment.Stretch,
                Background = new SolidColorBrush(Microsoft.UI.Colors.Transparent), BorderThickness = new Thickness(0),
                Style = (Style)res["SubtleButtonStyle"], CornerRadius = new CornerRadius(4),
            };
            AutomationProperties.SetAutomationId(b, "day-" + d.Date);
            AutomationProperties.SetName(b, f.Weekday(d.Date) + f.Sep + f.Long(d.Date, data.Month.Calendar));
            if (isSel) AutomationProperties.SetItemStatus(b, "selected");
            else if (d.IsToday) AutomationProperties.SetItemStatus(b, "today");
            b.Click += (s, _) => DayClicked?.Invoke((string)((Button)s).Tag);
            Grid.SetRow(b, 1 + i / 7);
            Grid.SetColumn(b, i % 7);
            grid.Children.Add(b);
        }
        FitHeaders();
        if (focused is not null) Focus(selectedIso);
    }

    readonly List<TextBlock> headers = [];

    /// <summary>Weekday names over the columns: whole names when they fit, else their first letter
    /// (Persian ش ی د س چ پ ج, English M T W…).</summary>
    void FitHeaders()
    {
        var column = grid.ActualWidth / 7;
        if (column <= 0) return;
        var fits = true;
        foreach (var h in headers)
        {
            h.Text = (string)h.Tag;
            h.Measure(new Windows.Foundation.Size(double.PositiveInfinity, double.PositiveInfinity));
            if (h.DesiredSize.Width > column - 4) fits = false;
        }
        if (!fits) foreach (var h in headers) h.Text = ((string)h.Tag)[..1];
    }

    void Focus(string iso)
    {
        if (grid.Children.OfType<Button>().FirstOrDefault(b => (string)b.Tag == iso) is { } b) b.Focus(FocusState.Keyboard);
    }

    void OnKeyDown(object sender, KeyRoutedEventArgs e)
    {
        var i = Array.IndexOf(dates, selected);
        if (i < 0) return;
        var rtl = FlowDirection == FlowDirection.RightToLeft;
        int? step = e.Key switch
        {
            VirtualKey.Left => rtl ? 1 : -1,
            VirtualKey.Right => rtl ? -1 : 1,
            VirtualKey.Up => -7,
            VirtualKey.Down => 7,
            _ => null,
        };
        if (e.Key is VirtualKey.PageUp or VirtualKey.PageDown)
        {
            MonthStep?.Invoke(e.Key == VirtualKey.PageDown ? 1 : -1);
            Focus(selected);
            e.Handled = true;
            return;
        }
        if (step is null) return;
        // On the first or the last day the core has, a key that would leave its range does nothing.
        string target;
        try { target = GahshomarCore.AddDays(selected, step.Value); }
        catch (CoreException) { e.Handled = true; return; }
        DayClicked?.Invoke(target);
        Focus(target);
        e.Handled = true;
    }
}
