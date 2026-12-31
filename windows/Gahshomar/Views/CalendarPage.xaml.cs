using Gahshomar.Core;
using Gahshomar.Kit;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Media;

namespace Gahshomar.Views;

public sealed partial class CalendarPage : UserControl
{
    AppHost host = null!;
    MainWindow window = null!;
    AppModel M => host.Model;

    public enum Mode { One, Two, Three }
    public Mode Current { get; private set; } = (Mode)(-1);

    /// <summary>The page's widths where the layout changes: windows of 720 and of 1360 epx, less the
    /// navigation bar and its lines. <see cref="PaneFit"/> has the least widths that fit them.</summary>
    public const double TwoPaneWidth = 720 - 50, ThreePaneWidth = 1360 - 50;

    public CalendarPage()
    {
        InitializeComponent();
        Month.DayClicked += iso => M.Select(iso);
        Month.MonthStep += d => { if (d > 0) M.NextMonth(); else M.PreviousMonth(); };
        Pinned.RowClicked += iso => M.Select(iso);
        Pinned.Remove += iso => M.Unpin(iso);
        Pinned.Reordered += order => M.SetPinOrder(order);
        DayPart.SizeChanged += (_, _) => { FitButtons(); FitDay(); };
    }

    public void Attach(AppHost h, MainWindow w)
    {
        host = h;
        window = w;
        BuildMonthPicker();
    }

    // layout

    void Host_SizeChanged(object sender, SizeChangedEventArgs e)
    {
        Layout(e.NewSize.Width);
        FitPanes();
        ArrangeControls();
        FitClearAll();
        FitButtons();
        FitDay();
    }

    /// <summary>The big date gets smaller in a narrow window or column, so that a whole date fits on one
    /// line; in a narrow column Pin goes under the dates.</summary>
    void FitDay()
    {
        var narrow = Current switch { Mode.Two => Col1.ActualWidth, Mode.Three => Col2.ActualWidth, _ => double.PositiveInfinity } < 360;
        DayTitle.FontSize = narrow || Host.ActualWidth < 520 ? 22 : 28;
        Grid.SetRow(PinButton, narrow ? 1 : 0);
        Grid.SetColumn(PinButton, narrow ? 0 : 1);
    }

    void Layout(double width)
    {
        var mode = width >= ThreePaneWidth ? Mode.Three : width >= TwoPaneWidth ? Mode.Two : Mode.One;
        if (mode == Current) return;
        Current = mode;
        // Take the parts out of wherever they are (Parts at the start), so they can be placed again.
        Parts.Children.Clear();
        LeftStack.Children.Clear();
        SingleStack.Children.Clear();
        SingleTop.Child = null;
        CalendarPart.Children.Remove(Controls);
        Panes.Children.Remove(DayPart);
        Panes.Children.Remove(PinnedPart);

        Single.Visibility = mode == Mode.One ? Visibility.Visible : Visibility.Collapsed;
        Panes.Visibility = mode == Mode.One ? Visibility.Collapsed : Visibility.Visible;
        switch (mode)
        {
            case Mode.One:
                // The quick controls stay visible while the rest scrolls (a date converter).
                SingleTop.Child = Controls;
                SingleStack.Children.Add(CalendarPart);
                SingleStack.Children.Add(DayPart);
                SingleStack.Children.Add(PinnedPart);
                DayPart.Height = double.NaN;
                ComingScroll.MaxHeight = 420;
                Pinned.Scrolls = false;
                break;
            case Mode.Two:
                LeftStack.Children.Add(CalendarPart);
                Grid.SetRow(PinnedPart, 1);
                LeftStack.Children.Add(PinnedPart);
                Grid.SetColumn(DayPart, 2);
                Panes.Children.Add(DayPart);
                Col0.Width = new GridLength(1, GridUnitType.Star); Col0.MinWidth = PaneFit.Left2; Col0.MaxWidth = double.PositiveInfinity;
                ColSplit0.Width = new GridLength(16);
                Col1.MinWidth = PaneFit.Day2;
                ColSplit1.Width = new GridLength(0); Col2.Width = new GridLength(0); Col2.MinWidth = 0;
                Split1.Visibility = Visibility.Collapsed;
                ComingScroll.MaxHeight = double.PositiveInfinity;
                Pinned.Scrolls = true;
                break;
            case Mode.Three:
                LeftStack.Children.Add(CalendarPart);
                Grid.SetColumn(PinnedPart, 2);
                Grid.SetRow(PinnedPart, 0);
                Panes.Children.Add(PinnedPart);
                Grid.SetColumn(DayPart, 4);
                Panes.Children.Add(DayPart);
                Col0.MinWidth = PaneFit.Cal3;
                ColSplit0.Width = new GridLength(16);
                Col1.Width = new GridLength(1, GridUnitType.Star); Col1.MinWidth = PaneFit.Pins3; Col1.MaxWidth = double.PositiveInfinity;
                ColSplit1.Width = new GridLength(16);
                Col2.MinWidth = PaneFit.Day3;
                Split1.Visibility = Visibility.Visible;
                ComingScroll.MaxHeight = double.PositiveInfinity;
                Pinned.Scrolls = true;
                break;
        }
        if (mode != Mode.One) CalendarPart.Children.Insert(0, Controls);
        ArrangeControls();
        Month.RowHeight = mode == Mode.Three ? 52 : 44;
        Pinned.Layout(mode == Mode.Three);
        FitButtons();
    }

    /// <summary>The side columns at the widths the user chose, or narrower when the window has no
    /// room for them; the dividers can't take more than there is either.</summary>
    void FitPanes()
    {
        var width = Host.ActualWidth - Panes.Margin.Left - Panes.Margin.Right;
        var saved = LoadWidths();
        if (Current == Mode.Two)
        {
            Col1.MaxWidth = PaneFit.MostDay(width);
            Col1.Width = new GridLength(PaneFit.Two(width, saved.Day2), GridUnitType.Pixel);
        }
        else if (Current == Mode.Three)
        {
            var (cal, day) = PaneFit.Three(width, saved.Cal3, saved.Day3);
            var sides = PaneFit.Sides(width);
            Col0.MaxWidth = sides - day;
            Col2.MaxWidth = sides - cal;
            Col0.Width = new GridLength(cal, GridUnitType.Pixel);
            Col2.Width = new GridLength(day, GridUnitType.Pixel);
        }
    }

    /// <summary>Quick controls: one row when they fit (Persian | Gregorian, month, year, ‹ ›,
    /// Today), else the month controls go to a second row; always two rows in the narrow calendar
    /// column of three panes. Measured on every resize, in the controls' own width.</summary>
    void ArrangeControls()
    {
        // The room the controls are given, not their own width: a grid that does not fit keeps
        // its full width and is clipped, so its ActualWidth never says it is too wide.
        var avail = Current == Mode.One ? Host.ActualWidth - SingleTop.Padding.Left - SingleTop.Padding.Right : Col0.ActualWidth;
        if (avail <= 0) return;
        var inf = new Windows.Foundation.Size(double.PositiveInfinity, double.PositiveInfinity);
        CalSwitch.Measure(inf); MonthControls.Measure(inf); TodayButton.Measure(inf);
        var need = CalSwitch.DesiredSize.Width + MonthControls.DesiredSize.Width + TodayButton.DesiredSize.Width + 3 * Controls.ColumnSpacing;
        // Measured without limit only to learn their widths: the next layout pass measures them
        // again in the room they really have.
        CalSwitch.InvalidateMeasure(); MonthControls.InvalidateMeasure(); TodayButton.InvalidateMeasure();
        var twoRows = Current == Mode.Three || need > avail;
        if (Grid.GetRow(MonthControls) == (twoRows ? 1 : 0)) return;
        Grid.SetRow(MonthControls, twoRows ? 1 : 0);
        Grid.SetColumn(MonthControls, twoRows ? 0 : 1);
        Grid.SetColumnSpan(MonthControls, twoRows ? 4 : 1);
    }

    void Controls_SizeChanged(object sender, SizeChangedEventArgs e) => ArrangeControls();

    /// <summary>"Clear all" keeps only its icon (name and tooltip stay) when the pinned dates'
    /// title would not leave room for its words.</summary>
    void FitClearAll()
    {
        // The room the pinned dates are given (see ArrangeControls).
        var avail = Current switch
        {
            Mode.One => Host.ActualWidth - SingleTop.Padding.Left - SingleTop.Padding.Right,
            Mode.Two => Col0.ActualWidth,
            _ => Col1.ActualWidth,
        };
        if (avail <= 0) return;
        var inf = new Windows.Foundation.Size(double.PositiveInfinity, double.PositiveInfinity);
        ClearAllText.Visibility = Visibility.Visible;
        double need = 4 * PinnedHeader.ColumnSpacing;
        foreach (var c in PinnedHeader.Children.OfType<FrameworkElement>())
        {
            if (c.Visibility != Visibility.Visible) continue;
            c.Measure(inf);
            need += c.DesiredSize.Width;
            c.InvalidateMeasure();
        }
        ClearAllText.Visibility = need > avail ? Visibility.Collapsed : Visibility.Visible;
    }

    void PinnedHeader_SizeChanged(object sender, SizeChangedEventArgs e) => FitClearAll();

    void FitButtons()
    {
        if (NewButton.Parent is not Grid g) return;
        NewButton.Measure(new Windows.Foundation.Size(double.PositiveInfinity, double.PositiveInfinity));
        ExportButton.Measure(new Windows.Foundation.Size(double.PositiveInfinity, double.PositiveInfinity));
        // Side by side the two buttons share the width equally, so each needs the wider one's room.
        var need = 2 * Math.Max(NewButton.DesiredSize.Width, ExportButton.DesiredSize.Width) + 8;
        NewButton.InvalidateMeasure(); ExportButton.InvalidateMeasure();
        // The room the day column is given (see ArrangeControls).
        var avail = Current switch
        {
            Mode.One => Host.ActualWidth - SingleTop.Padding.Left - SingleTop.Padding.Right,
            Mode.Two => Col1.ActualWidth,
            _ => Col2.ActualWidth,
        };
        var stacked = avail > 0 && avail < need;
        g.RowDefinitions.Clear();
        g.ColumnDefinitions.Clear();
        if (stacked)
        {
            g.RowDefinitions.Add(new RowDefinition());
            g.RowDefinitions.Add(new RowDefinition());
            g.RowSpacing = 8;
            Grid.SetColumn(ExportButton, 0); Grid.SetRow(ExportButton, 1);
        }
        else
        {
            g.ColumnDefinitions.Add(new ColumnDefinition());
            g.ColumnDefinitions.Add(new ColumnDefinition());
            Grid.SetColumn(ExportButton, 1); Grid.SetRow(ExportButton, 0);
        }
    }

    sealed record Widths(double Cal3, double Day2, double Day3);

    Widths LoadWidths()
    {
        var d = new Widths(400, 400, 400);
        try { return M.Get(AppModel.Keys.Panes) is { } s ? System.Text.Json.JsonSerializer.Deserialize<Widths>(s) ?? d : d; }
        catch (System.Text.Json.JsonException) { return d; }
    }

    void Splitter_Done(object sender, Microsoft.UI.Xaml.Input.ManipulationCompletedRoutedEventArgs e) => Moved(sender);

    // The dividers move with the arrow keys too.
    void Splitter_KeyUp(object sender, Microsoft.UI.Xaml.Input.KeyRoutedEventArgs e)
    {
        if (e.Key is Windows.System.VirtualKey.Left or Windows.System.VirtualKey.Right) Moved(sender);
    }

    void Moved(object divider)
    {
        SaveWidths(divider);
        FitPanes();
        ArrangeControls();
        FitClearAll();
        FitButtons();
    }

    // Only the column that was moved: the other one may be narrower than chosen, for lack of room.
    void SaveWidths(object divider)
    {
        var w = LoadWidths();
        w = Current switch
        {
            Mode.Two => w with { Day2 = Col1.ActualWidth },
            Mode.Three when divider == Split0 => w with { Cal3 = Col0.ActualWidth },
            Mode.Three => w with { Day3 = Col2.ActualWidth },
            _ => w,
        };
        M.Set(AppModel.Keys.Panes, System.Text.Json.JsonSerializer.Serialize(w));
    }

    // content

    bool refreshing;

    public void Refresh()
    {
        if (host is null) return;
        refreshing = true;
        try
        {
            var t = M.T;
            var f = M.Fmt;
            if (Current == (Mode)(-1)) Layout(ActualWidth > 0 ? ActualWidth : 1200);

            PersianItem.Text = t.Persian;
            GregorianItem.Text = t.Gregorian;
            CalSwitch.SelectedItem = M.Cal == CalendarKind.Persian ? PersianItem : GregorianItem;
            MonthButton.Content = f.MonthName(M.Month.Calendar, M.Month.Number);
            AutomationProperties.SetName(MonthButton, t.MonthPicker + ": " + MonthButton.Content);
            FillYears();
            AutomationProperties.SetName(PrevButton, t.PreviousMonth);
            AutomationProperties.SetName(NextButton, t.NextMonth);
            ToolTipService.SetToolTip(PrevButton, t.PreviousMonth);
            ToolTipService.SetToolTip(NextButton, t.NextMonth);
            // The toolkit's own name is the raw id of a text it cannot find.
            AutomationProperties.SetName(Split0, t.Divider);
            AutomationProperties.SetName(Split1, t.Divider);
            TodayText.Text = t.Today;
            Month.Show(M.Grid, M.Selected, f);

            PinnedTitle.Text = t.PinnedTitle;
            PinCount.Value = M.Pins.Count;
            PinCount.Visibility = M.Pins.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
            ClearAllText.Text = t.ClearAll;
            ClearAllButton.IsEnabled = M.Pins.Count > 0;
            Pinned.Show(M.PinnedRows, M.Selected, M.Cal, f);

            DayWeekday.Text = f.Weekday(M.Selected);
            DayTitle.Text = f.Long(M.Selected, M.Cal);
            // Two dates together need no calendar name; a screen reader still says it.
            OtherText.Text = f.Long(M.Selected, M.Cal.Other());
            AutomationProperties.SetName(OtherLink, OtherText.Text + f.Sep + f.CalName(M.Cal.Other()));
            var note = f.DateNote(M.Selected);
            DateNote.Text = note ?? "";
            DateNote.Visibility = note is null ? Visibility.Collapsed : Visibility.Visible;
            PinText.Text = M.IsPinned ? t.Unpin : t.Pin;
            PinIcon.Glyph = M.IsPinned ? "\uE77A" : "\uE718";
            ComingUpTitle.Text = t.ComingUp;
            FillComingUp();
            NewText.Text = t.NewEvent;
            ExportText.Text = t.AddToCalendar;
            ExportButton.IsEnabled = M.Events.Length > 0;
            // A button with an icon beside its words has no name of its own for a screen reader.
            AutomationProperties.SetName(TodayButton, t.Today);
            AutomationProperties.SetName(PinButton, PinText.Text);
            AutomationProperties.SetName(NewButton, t.NewEvent);
            AutomationProperties.SetName(ExportButton, t.AddToCalendar);
            AutomationProperties.SetName(ClearAllButton, t.ClearAll);
            ToolTipService.SetToolTip(ClearAllButton, t.ClearAll);
            FitButtons();
            ArrangeControls();
            FitClearAll();
        }
        finally { refreshing = false; }
    }

    int[] yearsShown = [];
    void FillYears()
    {
        var (first, last) = M.YearRange;
        var f = M.Fmt;
        if (yearsShown.Length == 0 || yearsShown[0] != first || YearBox.Tag as string != f.Lang.Code())
        {
            yearsShown = Enumerable.Range(first, last - first + 1).ToArray();
            YearBox.ItemsSource = yearsShown.Select(y => f.Num(y)).ToList();
            YearBox.Tag = f.Lang.Code();
        }
        // The list holds the years that have all twelve months. The first and the last year of the
        // range, reached with the arrows, are not on it: then no year is chosen (-1), and never an
        // index past the end of the list.
        YearBox.SelectedIndex = Array.IndexOf(yearsShown, M.Month.Year);
        AutomationProperties.SetName(YearBox, M.T.YearPicker);
    }

    void BuildMonthPicker()
    {
        for (var i = 0; i < 12; i++)
        {
            var b = new ToggleButton
            {
                HorizontalAlignment = HorizontalAlignment.Stretch,
                VerticalAlignment = VerticalAlignment.Stretch,
                Tag = i + 1,
                // Long names (Ordibehesht, September) need the room of the default padding.
                Padding = new Thickness(6, 5, 6, 6),
            };
            AutomationProperties.SetAutomationId(b, $"Month{i + 1}");
            b.Click += (s, _) =>
            {
                MonthFlyout.Hide();
                M.SetMonth((int)((FrameworkElement)s).Tag);
            };
            Grid.SetRow(b, i / 3);
            Grid.SetColumn(b, i % 3);
            MonthPicker.Children.Add(b);
        }
    }

    void MonthFlyout_Opening(object sender, object e)
    {
        var f = M.Fmt;
        foreach (var b in MonthPicker.Children.OfType<ToggleButton>())
        {
            var n = (int)b.Tag;
            b.Content = f.MonthName(M.Month.Calendar, n);
            b.IsChecked = n == M.Month.Number;
        }
    }

    void FillComingUp()
    {
        ComingList.Children.Clear();
        var rows = M.DayRows;
        var t = M.T;
        if (rows.Count == 0)
        {
            ComingList.Children.Add(new TextBlock { Text = t.NoUpcoming, Style = (Style)Application.Current.Resources["SecondaryText"] });
            return;
        }
        var i = 0;
        foreach (var r in rows)
        {
            ComingList.Children.Add(ComingRow(r, i++));
            var ev = r.EventId is { } id ? M.Event(id) : null;
            if (ev is { Sample: true })
            {
                var remove = new Button { Content = t.RemoveSample };
                AutomationProperties.SetAutomationId(remove, "RemoveSample");
                remove.Click += (_, _) => M.RemoveSamples();
                var bar = new InfoBar
                {
                    IsOpen = true, IsClosable = false, Severity = InfoBarSeverity.Informational,
                    Message = t.Sample, ActionButton = remove,
                };
                AutomationProperties.SetAutomationId(bar, "SampleInfo");
                ComingList.Children.Add(bar);
            }
        }
    }

    FrameworkElement ComingRow(DayRow r, int index)
    {
        var res = Application.Current.Resources;
        var g = new Grid { ColumnSpacing = 12, Padding = new Thickness(12, 8, 12, 8) };
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        var dot = new Microsoft.UI.Xaml.Shapes.Ellipse
        {
            Width = 8, Height = 8, VerticalAlignment = VerticalAlignment.Center,
            Fill = (Brush)res[r.Kind == ItemKind.Event ? "EventBrush" : "OccasionBrush"],
        };
        var text = new StackPanel();
        text.Children.Add(new TextBlock { Text = r.Title, TextWrapping = TextWrapping.WrapWholeWords });
        text.Children.Add(new TextBlock
        {
            Text = r.Subtitle, TextWrapping = TextWrapping.WrapWholeWords,
            Style = (Style)res["SecondaryCaption"],
        });
        var count = new TextBlock
        {
            Text = r.Countdown, VerticalAlignment = VerticalAlignment.Center,
            Style = (Style)res[r.Soon ? "AccentCaption" : "SecondaryCaption"],
        };
        Grid.SetColumn(text, 1);
        Grid.SetColumn(count, 2);
        g.Children.Add(dot); g.Children.Add(text); g.Children.Add(count);
        FrameworkElement row;
        if (r.EventId is { } id)
        {
            var b = new Button
            {
                Content = g, HorizontalAlignment = HorizontalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Stretch,
                Padding = new Thickness(0), Style = (Style)res["CardButton"], CornerRadius = new CornerRadius(6),
            };
            b.Click += (_, _) => EditEvent(id);
            row = b;
        }
        else
        {
            row = new Border { Child = g, Style = (Style)res["Card"], CornerRadius = new CornerRadius(6) };
        }
        AutomationProperties.SetAutomationId(row, $"Coming{index}");
        AutomationProperties.SetName(row, $"{r.Title}, {r.Subtitle}, {r.Countdown}");
        return row;
    }

    // actions

    void CalSwitch_Changed(SelectorBar sender, SelectorBarSelectionChangedEventArgs args)
    {
        if (refreshing) return;
        M.SetCalendar(sender.SelectedItem == GregorianItem ? CalendarKind.Gregorian : CalendarKind.Persian);
    }

    void YearBox_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (refreshing || YearBox.SelectedIndex < 0) return;
        M.SetYear(yearsShown[YearBox.SelectedIndex]);
    }

    void Prev_Click(object sender, RoutedEventArgs e) => M.PreviousMonth();
    void Next_Click(object sender, RoutedEventArgs e) => M.NextMonth();
    void Today_Click(object sender, RoutedEventArgs e) => M.GoToday();
    void Pin_Click(object sender, RoutedEventArgs e) => M.TogglePin();
    void Other_Click(object sender, RoutedEventArgs e) => M.SetCalendar(M.Cal.Other());
    void ClearAll_Click(object sender, RoutedEventArgs e) => M.ClearPins();
    void New_Click(object sender, RoutedEventArgs e) => NewEvent();
    void Export_Click(object sender, RoutedEventArgs e) => Export();

    public void NewEvent() => OneDialog(() => EventDialog.Run(XamlRoot ?? window.Content.XamlRoot, M, null));
    void EditEvent(string id) { if (M.Event(id) is { } e) OneDialog(() => EventDialog.Run(XamlRoot, M, e)); }
    public void Export() => OneDialog(() => ExportDialog.Run(XamlRoot ?? window.Content.XamlRoot, M, window));

    // WinUI shows one ContentDialog at a time; a second (from the tray or the Jump List while one
    // is open) would throw.
    static bool dialogOpen;
    static async void OneDialog(Func<Task> show)
    {
        if (dialogOpen) return;
        dialogOpen = true;
        try { await show(); }
        finally { dialogOpen = false; }
    }

    /// <summary>What each tour step points at: exactly the control its text names.</summary>
    public FrameworkElement? TourTarget(TourStep s) => s switch
    {
        TourStep.Calendar => CalSwitch,
        TourStep.Today => TodayButton,
        TourStep.Month => MonthControls,
        TourStep.Grid => GridCard,
        TourStep.Day => DayHeading,
        TourStep.Other => OtherLink,
        TourStep.Events => ComingScroll,
        TourStep.New => NewButton,
        TourStep.Export => ExportButton,
        TourStep.Pin => PinButton,
        // The pinned dates: the table and its heading, which the step describes together.
        TourStep.Pins => PinnedPart,
        _ => null,
    };
}
