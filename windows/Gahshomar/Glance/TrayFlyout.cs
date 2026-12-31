using System.Runtime.InteropServices;
using Gahshomar.Core;
using Gahshomar.Kit;
using Gahshomar.Views;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Media;
using Windows.Graphics;

namespace Gahshomar.Glance;

/// <summary>The flyout over the notification area: today (or the day clicked) in both calendars,
/// quick controls (Persian | Gregorian, month with a 3×4 month grid, year, ‹ ›, Today), a small
/// month, the next two things coming up (the second only where it is whole under a long name), and
/// Open Gahshomar / New yearly event. It opens on today's Persian month and closes when it loses focus.</summary>
public sealed class TrayFlyout : Window
{
    const int W = 380, H = 620;
    readonly AppHost host;
    readonly Grid root = new() { Padding = new Thickness(16), RowSpacing = 10 };
    readonly TextBlock weekday = new(), date = new(), other = new();
    readonly SelectorBar cal = new();
    readonly SelectorBarItem persian = new(), gregorian = new();
    readonly Button today = new(), prev = new(), next = new(), openApp = new(), newEvent = new();
    readonly DropDownButton month = new() { MinWidth = 110 };
    readonly ComboBox year = new() { MinWidth = 88, MaxDropDownHeight = 280 };
    readonly Views.MonthGrid grid = new() { Compact = true, RowHeight = 36 };
    readonly StackPanel coming = new() { Spacing = 4 };
    readonly ScrollViewer comingRoom = new();
    readonly TextBlock comingTitle = new();
    readonly Grid monthPicker = new() { ColumnSpacing = 4, RowSpacing = 4 };
    readonly Flyout monthFlyout = new();
    WidgetMonth state;
    string selected;
    bool refreshing;
    int firstYear;

    public TrayFlyout(AppHost host)
    {
        this.host = host;
        Title = "Gahshomar";
        state = WidgetMonth.Start(host.Model.Today);
        selected = host.Model.Today;
        SystemBackdrop = new DesktopAcrylicBackdrop();
        ExtendsContentIntoTitleBar = true;
        AppWindow.IsShownInSwitchers = false;
        if (AppWindow.Presenter is OverlappedPresenter p)
        {
            p.IsAlwaysOnTop = true;
            p.IsResizable = false;
            p.IsMaximizable = false;
            p.IsMinimizable = false;
            p.SetBorderAndTitleBar(true, false);
        }
        Build();
        Content = root;
        Activated += (_, e) =>
        {
            if (e.WindowActivationState != WindowActivationState.Deactivated || !AppWindow.IsVisible) return;
            AppWindow.Hide();
            hiddenAt = Environment.TickCount64;
        };
        // Alt+F4 hides it: the tray keeps this one window for the app's life.
        AppWindow.Closing += (_, e) => { if (!exiting) { e.Cancel = true; AppWindow.Hide(); } };
        host.Changed += () => { if (AppWindow.IsVisible) Refresh(); };
    }

    void Build()
    {
        var res = Application.Current.Resources;
        AutomationProperties.SetAutomationId(root, "TrayFlyout");
        for (var i = 0; i < 7; i++) root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        root.RowDefinitions[5].Height = new GridLength(1, GridUnitType.Star);

        var head = new StackPanel();
        weekday.Style = (Style)res["SecondaryCaption"];
        date.Style = (Style)res["SubtitleTextBlockStyle"];
        other.Style = (Style)res["SecondaryCaption"];
        AutomationProperties.SetAutomationId(date, "TrayDate");
        AutomationProperties.SetAutomationId(other, "TrayOther");
        head.Children.Add(weekday);
        head.Children.Add(date);
        head.Children.Add(other);
        Put(head, 0);

        cal.Items.Add(persian);
        cal.Items.Add(gregorian);
        AutomationProperties.SetAutomationId(cal, "TrayCalendarSwitch");
        AutomationProperties.SetAutomationId(persian, "TrayPersian");
        AutomationProperties.SetAutomationId(gregorian, "TrayGregorian");
        cal.SelectionChanged += (_, _) =>
        {
            if (refreshing) return;
            state = state.SetCalendar(cal.SelectedItem == persian, selected);
            Refresh();
        };
        today.Content = Icon("\uE8BF", "");
        today.Click += (_, _) => { state = state.GoToday(host.Model.Today); selected = host.Model.Today; Refresh(); };
        AutomationProperties.SetAutomationId(today, "TrayToday");
        var row1 = new Grid();
        row1.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        row1.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        row1.Children.Add(cal);
        Grid.SetColumn(today, 1);
        today.VerticalAlignment = VerticalAlignment.Center;
        row1.Children.Add(today);
        Put(row1, 1);

        for (var i = 0; i < 3; i++) monthPicker.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(100) });
        for (var i = 0; i < 4; i++) monthPicker.RowDefinitions.Add(new RowDefinition { Height = new GridLength(38) });
        for (var i = 0; i < 12; i++)
        {
            var b = new ToggleButton { Tag = i + 1, Padding = new Thickness(6, 5, 6, 6), HorizontalAlignment = HorizontalAlignment.Stretch, VerticalAlignment = VerticalAlignment.Stretch };
            AutomationProperties.SetAutomationId(b, $"TrayMonth{i + 1}");
            b.Click += (s, _) => { monthFlyout.Hide(); state = state.Pick((int)((FrameworkElement)s).Tag); Refresh(); };
            Grid.SetRow(b, i / 3); Grid.SetColumn(b, i % 3);
            monthPicker.Children.Add(b);
        }
        monthFlyout.Content = monthPicker;
        month.Flyout = monthFlyout;
        AutomationProperties.SetAutomationId(month, "TrayMonthButton");
        year.SelectionChanged += (_, _) =>
        {
            if (refreshing || year.SelectedIndex < 0) return;
            try
            {
                var m = GahshomarCore.MonthWithYear(state.Value, firstYear + year.SelectedIndex);
                state = state with { Year = m.Year, Month = m.Number };
            }
            catch (CoreException) { }
            Refresh();
        };
        AutomationProperties.SetAutomationId(year, "TrayYearBox");
        prev.Content = new FontIcon { Glyph = "\uE76B", FontSize = 13, MirroredWhenRightToLeft = true };
        next.Content = new FontIcon { Glyph = "\uE76C", FontSize = 13, MirroredWhenRightToLeft = true };
        prev.Style = next.Style = (Style)res["SubtleButtonStyle"];
        prev.Click += (_, _) => { state = state.Step(-1); Refresh(); };
        next.Click += (_, _) => { state = state.Step(1); Refresh(); };
        AutomationProperties.SetAutomationId(prev, "TrayPrev");
        AutomationProperties.SetAutomationId(next, "TrayNext");
        var row2 = new Grid { ColumnSpacing = 8 };
        row2.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        row2.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        row2.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        row2.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        row2.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        row2.Children.Add(month);
        Grid.SetColumn(year, 1); row2.Children.Add(year);
        Grid.SetColumn(prev, 3); row2.Children.Add(prev);
        Grid.SetColumn(next, 4); row2.Children.Add(next);
        Put(row2, 2);

        grid.DayClicked += iso => { selected = iso; Refresh(); };
        grid.MonthStep += d => { state = state.Step(d); Refresh(); };
        AutomationProperties.SetAutomationId(grid, "TrayGrid");
        Put(grid, 3);

        comingTitle.Style = (Style)res["BodyStrongTextBlockStyle"];
        Put(comingTitle, 4);
        // Long names wrap. An event that is then not whole in the flyout is left out (FitComing).
        comingRoom.Content = coming;
        AutomationProperties.SetAutomationId(comingRoom, "TrayComing");
        comingRoom.SizeChanged += (_, _) => FitComing();
        Put(comingRoom, 5);

        openApp.Style = (Style)res["AccentButtonStyle"];
        openApp.HorizontalAlignment = newEvent.HorizontalAlignment = HorizontalAlignment.Stretch;
        openApp.Click += (_, _) => { AppWindow.Hide(); App.Current!.Show(new Options { Select = selected }); };
        newEvent.Click += (_, _) => { AppWindow.Hide(); App.Current!.Show(new Options { Select = selected, NewEvent = true }); };
        AutomationProperties.SetAutomationId(openApp, "TrayOpen");
        AutomationProperties.SetAutomationId(newEvent, "TrayNewEvent");
        var buttons = new Grid { ColumnSpacing = 8 };
        buttons.ColumnDefinitions.Add(new ColumnDefinition());
        buttons.ColumnDefinitions.Add(new ColumnDefinition());
        buttons.Children.Add(openApp);
        Grid.SetColumn(newEvent, 1);
        buttons.Children.Add(newEvent);
        Put(buttons, 6);
    }

    void Put(FrameworkElement e, int row) { Grid.SetRow(e, row); root.Children.Add(e); }

    /// <summary>Shows the events that are whole in the list's room, soonest first, as the month widget does
    /// (rule windows-tray-coming-up): one that is not whole is left out, also the first. A month of six
    /// weeks leaves less room than one of five. The rows are measured here, as a row that is not shown
    /// has no height.</summary>
    void FitComing()
    {
        var (width, room) = (comingRoom.ActualWidth, comingRoom.ActualHeight);
        // Before the first layout there is no room to compare with: that layout calls this again.
        if (width <= 0 || room <= 0) return;
        var used = 0.0;
        foreach (var row in coming.Children)
        {
            row.Visibility = Visibility.Visible;
            row.Measure(new Windows.Foundation.Size(width, double.PositiveInfinity));
            used += (used == 0 ? 0 : coming.Spacing) + row.DesiredSize.Height;
            if (used > room + 0.5) row.Visibility = Visibility.Collapsed;
        }
    }

    static StackPanel Icon(string glyph, string text)
    {
        var s = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        s.Children.Add(new FontIcon { Glyph = glyph, FontSize = 14 });
        s.Children.Add(new TextBlock { Text = text });
        return s;
    }

    void Refresh()
    {
        refreshing = true;
        try
        {
            var m = host.Model;
            var g = host.Glance();
            var f = g.Fmt; var t = f.T;
            var rtl = f.Lang.IsRtl();
            root.FlowDirection = rtl ? FlowDirection.RightToLeft : FlowDirection.LeftToRight;
            root.Language = rtl ? "fa-IR" : "en-US";
            weekday.Text = f.Weekday(selected);
            date.Text = f.Long(selected, CalendarKind.Persian);
            other.Text = f.Long(selected, CalendarKind.Gregorian);
            persian.Text = t.Persian;
            gregorian.Text = t.Gregorian;
            cal.SelectedItem = state.Persian ? persian : gregorian;
            ((TextBlock)((StackPanel)today.Content).Children[1]).Text = t.Today;
            var mo = state.Value;
            month.Content = f.MonthName(mo.Calendar, mo.Number);
            foreach (var b in monthPicker.Children.OfType<ToggleButton>())
            {
                b.Content = f.MonthName(mo.Calendar, (int)b.Tag);
                b.IsChecked = (int)b.Tag == mo.Number;
            }
            firstYear = mo.Calendar == CalendarKind.Persian ? 1179 : 1800;
            var last = mo.Calendar == CalendarKind.Persian ? 2999 : 3620;
            if (year.Tag as string != $"{firstYear}{f.Lang}")
            {
                year.ItemsSource = Enumerable.Range(firstYear, last - firstYear + 1).Select(y => f.Num(y)).ToList();
                year.Tag = $"{firstYear}{f.Lang}";
            }
            // The first and the last year of the range, reached with the arrows, are not on the
            // list: then no year is chosen, and never an index past the end of the list.
            year.SelectedIndex = mo.Year >= firstYear && mo.Year <= last ? mo.Year - firstYear : -1;
            AutomationProperties.SetName(today, t.Today);
            AutomationProperties.SetName(prev, t.PreviousMonth);
            AutomationProperties.SetName(next, t.NextMonth);
            AutomationProperties.SetName(year, t.YearPicker);
            grid.Show(g.Book.MonthGrid(mo, g.WeekStart, m.Today, g.Prefs.Occasions), selected, f);
            comingTitle.Text = t.ComingUp;
            coming.Children.Clear();
            var res = Application.Current.Resources;
            foreach (var u in g.UpcomingFrom(m.Today, 2))
            {
                var row = new Grid { ColumnSpacing = 10 };
                row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(3) });
                row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                row.Children.Add(new Microsoft.UI.Xaml.Shapes.Rectangle { Fill = (Brush)res[u.Kind == ItemKind.Event ? "EventBrush" : "OccasionBrush"], RadiusX = 1.5, RadiusY = 1.5 });
                var txt = new StackPanel();
                // Between words; a single word wider than the line breaks too, instead of being cut.
                txt.Children.Add(new TextBlock { Text = u.Title, TextWrapping = TextWrapping.Wrap });
                txt.Children.Add(new TextBlock { Text = u.When, Style = (Style)res["SecondaryCaption"] });
                Grid.SetColumn(txt, 1); row.Children.Add(txt);
                var cd = new TextBlock { Text = u.Countdown, Style = (Style)res[u.Days <= 1 ? "AccentCaption" : "SecondaryCaption"], VerticalAlignment = VerticalAlignment.Center };
                Grid.SetColumn(cd, 2); row.Children.Add(cd);
                coming.Children.Add(row);
            }
            FitComing();
            openApp.Content = t.OpenApp;
            newEvent.Content = Icon("\uE710", t.NewEvent);
            AutomationProperties.SetName(newEvent, t.NewEvent);
        }
        finally { refreshing = false; }
    }

    long hiddenAt;
    bool exiting;

    /// <summary>Closes the window when the app quits.</summary>
    public void Exit() { exiting = true; Close(); }

    public void Toggle()
    {
        if (AppWindow.IsVisible) { AppWindow.Hide(); return; }
        // A click on the tray icon first takes focus from the flyout, which hides it: that click
        // meant "close", so don't open it again.
        if (Environment.TickCount64 - hiddenAt < 300) return;
        // Opened in the seconds after midnight or a time-zone change, before the app's timer saw it.
        host.Model.RefreshToday();
        state = WidgetMonth.Start(host.Model.Today);
        selected = host.Model.Today;
        Refresh();
        var scale = GetDpiForSystem() / 96.0;
        var w = (int)(W * scale); var h = (int)(H * scale);
        GetCursorPos(out var pt);
        var area = DisplayArea.GetFromPoint(new PointInt32(pt.X, pt.Y), DisplayAreaFallback.Primary).WorkArea;
        var margin = (int)(12 * scale);
        AppWindow.MoveAndResize(new RectInt32(area.X + area.Width - w - margin, area.Y + area.Height - h - margin, w, h));
        AppWindow.Show();
        Activate();
    }

    [StructLayout(LayoutKind.Sequential)] struct POINT { public int X, Y; }
    [DllImport("user32.dll")] static extern bool GetCursorPos(out POINT p);
    [DllImport("user32.dll")] static extern uint GetDpiForSystem();
}
