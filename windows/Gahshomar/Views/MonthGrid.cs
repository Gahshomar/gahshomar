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

    double rowHeight = 38;
    public double RowHeight
    {
        get => rowHeight;
        set { rowHeight = value; foreach (var r in grid.RowDefinitions.Skip(1)) r.Height = new GridLength(value); }
    }

    /// <summary>Smaller text, for the tray flyout.</summary>
    public bool Compact { get; set; }

    public MonthGrid()
    {
        Content = grid;
        IsTabStop = false;
        for (var i = 0; i < 7; i++) grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star), MinWidth = 32 });
        KeyDown += OnKeyDown;
    }


    public void Show(Core.MonthGrid data, string selectedIso, Fmt f)
    {
        // Keep keyboard focus on the same day after redrawing (only once the grid is on screen).
        var focused = XamlRoot is { } root && FocusManager.GetFocusedElement(root) is Button { Tag: string fd } fb && grid.Children.Contains(fb) ? fd : null;
        selected = selectedIso;
        grid.Children.Clear();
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
            Grid.SetColumn(h, c);
            grid.Children.Add(h);
        }

        dates = data.Days.Select(d => d.Date).ToArray();
        for (var i = 0; i < data.Days.Length; i++)
        {
            var d = data.Days[i];
            var isSel = d.Date == selectedIso;
            var size = Math.Min(rowHeight - 8, Compact ? 28 : 34);
            var cell = new Grid { Width = size, Height = size };
            var circle = new Ellipse { Width = size, Height = size };
            if (isSel) circle.Fill = (Brush)res["AccentFillColorDefaultBrush"];
            else if (d.IsToday) { circle.Stroke = (Brush)res["AccentFillColorDefaultBrush"]; circle.StrokeThickness = 2; }
            cell.Children.Add(circle);
            cell.Children.Add(new TextBlock
            {
                Text = f.Num(d.DayOfMonth),
                HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center,
                FontSize = Compact ? 12 : 14,
                FontWeight = isSel || d.IsToday ? Microsoft.UI.Text.FontWeights.SemiBold : Microsoft.UI.Text.FontWeights.Normal,
                Foreground = (Brush)res[isSel ? "TextOnAccentFillColorPrimaryBrush" : d.InMonth ? "TextFillColorPrimaryBrush" : "TextFillColorTertiaryBrush"],
            });
            var dots = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 3, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, 0, -6) };
            if (d.HasEvents) dots.Children.Add(new Ellipse { Width = 4, Height = 4, Fill = (Brush)res["EventBrush"] });
            if (d.HasOccasions) dots.Children.Add(new Ellipse { Width = 4, Height = 4, Fill = (Brush)res["OccasionBrush"] });
            cell.Children.Add(dots);

            var b = new Button
            {
                Content = cell, Tag = d.Date, Padding = new Thickness(0),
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
        if (focused is not null) Focus(selectedIso);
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
        var target = GahshomarCore.AddDays(selected, step.Value);
        DayClicked?.Invoke(target);
        Focus(target);
        e.Handled = true;
    }
}
