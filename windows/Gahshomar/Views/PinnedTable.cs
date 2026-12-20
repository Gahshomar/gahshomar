using Gahshomar.Core;
using Gahshomar.Kit;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Shapes;

namespace Gahshomar.Views;

/// <summary>The pinned dates as a table: always both calendars on every row (the shown calendar
/// first), the events of each day and the days from the row before. Rows drag to reorder (grip or
/// the whole row), × removes one, a click selects that day. Under 640 epx the two dates share one
/// column whose header names both calendars.</summary>
public sealed class PinnedTable : UserControl
{
    readonly Grid header = new() { Padding = new Thickness(0, 8, 0, 8) };
    readonly ListView list = new()
    {
        SelectionMode = ListViewSelectionMode.None, CanReorderItems = true, CanDragItems = true, AllowDrop = true,
        IsItemClickEnabled = true,
    };
    readonly TextBlock empty = new() { TextWrapping = TextWrapping.WrapWholeWords, Margin = new Thickness(16, 12, 16, 16) };
    List<PinnedRow> rows = [];
    string selected = "";
    CalendarKind cal;
    Fmt? fmt;
    bool wide;

    public event Action<string>? RowClicked;
    public event Action<string>? Remove;
    public event Action<IEnumerable<string>>? Reordered;

    public PinnedTable()
    {
        var res = Application.Current.Resources;
        var g = new Grid();
        g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        g.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        var line = new Border { BorderBrush = (Brush)res["CardStrokeColorDefaultBrush"], BorderThickness = new Thickness(0, 0, 0, 1), Child = header };
        g.Children.Add(line);
        Grid.SetRow(list, 1);
        Grid.SetRow(empty, 1);
        g.Children.Add(list);
        g.Children.Add(empty);
        Content = new Border
        {
            Child = g, Background = (Brush)res["CardBackgroundFillColorDefaultBrush"], BorderBrush = (Brush)res["CardStrokeColorDefaultBrush"],
            BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(8),
        };
        list.ItemClick += (_, e) => { if (e.ClickedItem is ListViewItem { Tag: string d }) RowClicked?.Invoke(d); else if (e.ClickedItem is FrameworkElement { Tag: string d2 }) RowClicked?.Invoke(d2); };
        list.DragItemsCompleted += (_, _) =>
            Reordered?.Invoke(list.Items.OfType<FrameworkElement>().Select(i => (string)i.Tag));
        list.ItemContainerStyle = ContainerStyle();
        AutomationProperties.SetAutomationId(list, "PinnedList");
        SizeChanged += (_, e) =>
        {
            var w = e.NewSize.Width >= 640;
            if (w != wide) { wide = w; Build(); }
        };
    }

    static Style ContainerStyle()
    {
        var s = new Style(typeof(ListViewItem));
        s.Setters.Add(new Setter(ListViewItem.PaddingProperty, new Thickness(0)));
        s.Setters.Add(new Setter(ListViewItem.MarginProperty, new Thickness(4, 1, 4, 1)));
        s.Setters.Add(new Setter(ListViewItem.HorizontalContentAlignmentProperty, HorizontalAlignment.Stretch));
        s.Setters.Add(new Setter(ListViewItem.MinHeightProperty, 40.0));
        return s;
    }

    /// <summary>In one-column windows the page scrolls, not the table.</summary>
    public bool Scrolls
    {
        set
        {
            ScrollViewer.SetVerticalScrollMode(list, value ? ScrollMode.Enabled : ScrollMode.Disabled);
            ScrollViewer.SetVerticalScrollBarVisibility(list, value ? ScrollBarVisibility.Auto : ScrollBarVisibility.Disabled);
        }
    }

    public void Layout(bool tall) { }

    public void Show(List<PinnedRow> r, string selectedIso, CalendarKind c, Fmt f)
    {
        rows = r; selected = selectedIso; cal = c; fmt = f;
        Build();
    }

    // column sets: grip, weekday, first date, second date, events, from previous, remove
    ColumnDefinition[] Columns() => wide
        ? [Px(32), Px(104), Star(1.1, 150), Star(1, 140), Star(1.2, 110), Px(116), Px(40)]
        : [Px(28), Star(1, 100), Px(96), Px(36)];

    static ColumnDefinition Px(double w) => new() { Width = new GridLength(w) };
    static ColumnDefinition Star(double s, double min) => new() { Width = new GridLength(s, GridUnitType.Star), MinWidth = min };

    void Build()
    {
        if (fmt is null) return;
        var f = fmt; var t = f.T;
        var res = Application.Current.Resources;
        var first = cal == CalendarKind.Persian ? t.Persian : t.Gregorian;
        var second = cal == CalendarKind.Persian ? t.Gregorian : t.Persian;

        header.Children.Clear();
        header.ColumnDefinitions.Clear();
        foreach (var c in Columns()) header.ColumnDefinitions.Add(c);
        string[] titles = wide
            ? ["", t.WeekdayColumn, first, second, t.Events, t.FromPrevious, ""]
            : ["", first + " / " + second, t.FromPrevious, ""];
        for (var i = 0; i < titles.Length; i++)
        {
            if (titles[i].Length == 0) continue;
            var h = new TextBlock
            {
                Text = titles[i], Style = (Style)res["CaptionTextBlockStyle"], Foreground = (Brush)res["TextFillColorSecondaryBrush"],
                Margin = new Thickness(0, 0, 8, 0),
            };
            // Wide columns have room for their titles; narrow ones wrap them, never cut them.
            if (wide) h.TextTrimming = TextTrimming.CharacterEllipsis;
            else h.TextWrapping = TextWrapping.WrapWholeWords;
            AutomationProperties.SetAutomationId(h, "PinHead" + i);
            Grid.SetColumn(h, i);
            header.Children.Add(h);
        }

        list.Items.Clear();
        empty.Text = t.NoPins;
        empty.Visibility = rows.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
        empty.Style = (Style)res["BodyTextBlockStyle"];
        empty.Foreground = (Brush)res["TextFillColorSecondaryBrush"];
        foreach (var r in rows) list.Items.Add(Row(r, f));
    }

    FrameworkElement Row(PinnedRow r, Fmt f)
    {
        var res = Application.Current.Resources;
        var isSel = r.Date == selected;
        var g = new Grid { Tag = r.Date, MinHeight = 38, Background = isSel ? (Brush)res["SubtleFillColorSecondaryBrush"] : new SolidColorBrush(Microsoft.UI.Colors.Transparent), CornerRadius = new CornerRadius(4) };
        foreach (var c in Columns()) g.ColumnDefinitions.Add(c);
        var firstDate = cal == CalendarKind.Persian ? r.Persian : r.Gregorian;
        var secondDate = cal == CalendarKind.Persian ? r.Gregorian : r.Persian;

        // selection bar + grip
        var start = new Grid();
        if (isSel) start.Children.Add(new Rectangle { Width = 3, Height = 16, RadiusX = 1.5, RadiusY = 1.5, Fill = (Brush)res["AccentFillColorDefaultBrush"], HorizontalAlignment = HorizontalAlignment.Left });
        start.Children.Add(new FontIcon { Glyph = "\uE76F", FontSize = 14, Foreground = (Brush)res["TextFillColorSecondaryBrush"], HorizontalAlignment = HorizontalAlignment.Center });
        g.Children.Add(start);

        TextBlock Cell(string s, int col, bool strong = false, bool secondary = false)
        {
            var tb = new TextBlock
            {
                Text = s, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 8, 0),
                TextTrimming = TextTrimming.CharacterEllipsis, MaxLines = 1,
                FontWeight = strong ? Microsoft.UI.Text.FontWeights.SemiBold : Microsoft.UI.Text.FontWeights.Normal,
            };
            if (secondary) tb.Foreground = (Brush)res["TextFillColorSecondaryBrush"];
            Grid.SetColumn(tb, col);
            g.Children.Add(tb);
            return tb;
        }

        var events = string.Join(f.Sep, r.Items.Select(i => i.Title));
        Brush? dot = r.Items.Count == 0 ? null : (Brush)res[r.Items[0].Kind == ItemKind.Event ? "EventBrush" : "OccasionBrush"];
        if (wide)
        {
            Cell(r.Weekday, 1);
            // Dates are never cut: with large text they wrap onto a second line.
            foreach (var d in new[] { Cell(firstDate, 2, strong: true), Cell(secondDate, 3) })
            {
                d.TextTrimming = TextTrimming.None;
                d.TextWrapping = TextWrapping.WrapWholeWords;
                d.MaxLines = 0;
            }
            if (dot is not null)
            {
                // A grid, not a stack: the name gets the column's width and ends in "…" when longer.
                var ev = new Grid { ColumnSpacing = 6, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 8, 0) };
                ev.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                ev.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                ev.Children.Add(new Ellipse { Width = 7, Height = 7, Fill = dot });
                // Wraps rather than ending in "…": the table cuts no text.
                var name = new TextBlock { Text = events, TextWrapping = TextWrapping.WrapWholeWords };
                Grid.SetColumn(name, 1);
                ev.Children.Add(name);
                ToolTipService.SetToolTip(ev, events);
                Grid.SetColumn(ev, 4);
                g.Children.Add(ev);
            }
            Cell(r.FromPrevious, 5);
        }
        else
        {
            var stack = new StackPanel { VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 4, 8, 4) };
            stack.Children.Add(new TextBlock { Text = firstDate, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, TextWrapping = TextWrapping.WrapWholeWords });
            stack.Children.Add(new TextBlock { Text = secondDate + f.Sep + r.Weekday, TextWrapping = TextWrapping.WrapWholeWords, Style = (Style)res["CaptionTextBlockStyle"], Foreground = (Brush)res["TextFillColorSecondaryBrush"] });
            if (dot is not null)
            {
                var ev = new Grid { ColumnSpacing = 6 };
                ev.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                ev.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                ev.Children.Add(new Ellipse { Width = 7, Height = 7, Fill = dot, VerticalAlignment = VerticalAlignment.Center });
                var name = new TextBlock { Text = events, TextWrapping = TextWrapping.WrapWholeWords, Style = (Style)res["CaptionTextBlockStyle"] };
                Grid.SetColumn(name, 1);
                ev.Children.Add(name);
                stack.Children.Add(ev);
            }
            Grid.SetColumn(stack, 1);
            g.Children.Add(stack);
            // "12510 days" wraps onto two lines rather than ending in "…".
            var from = Cell(r.FromPrevious, 2);
            from.TextWrapping = TextWrapping.WrapWholeWords;
            from.TextTrimming = TextTrimming.None;
            from.MaxLines = 0;
        }

        var x = new Button
        {
            Content = new FontIcon { Glyph = "\uE711", FontSize = 11 }, Style = (Style)res["SubtleButtonStyle"],
            Padding = new Thickness(8), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center,
        };
        AutomationProperties.SetName(x, f.T.Unpin + ": " + firstDate);
        AutomationProperties.SetAutomationId(x, "unpin-" + r.Date);
        ToolTipService.SetToolTip(x, f.T.Unpin);
        x.Click += (_, _) => Remove?.Invoke(r.Date);
        Grid.SetColumn(x, wide ? 6 : 3);
        g.Children.Add(x);

        AutomationProperties.SetAutomationId(g, "pin-" + r.Date);
        // Both dates, read out by screen readers.
        AutomationProperties.SetName(g, $"{r.Weekday}{f.Sep}{firstDate}{f.Sep}{secondDate}{(events.Length > 0 ? f.Sep + events : "")}{(r.FromPrevious.Length > 0 ? f.Sep + r.FromPrevious : "")}");
        return g;
    }
}
