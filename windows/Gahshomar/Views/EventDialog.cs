using Gahshomar.Core;
using Gahshomar.Kit;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;

namespace Gahshomar.Views;

/// <summary>New or changed yearly event (ContentDialog): title, the Persian day and month it
/// repeats on, an optional start year, the reminder the calendar app will give, a note, and a
/// preview of its next returns. The core checks it as it is typed.</summary>
public static class EventDialog
{
    public static async Task Run(XamlRoot root, AppModel m, YearlyEvent? original)
    {
        var t = m.T; var f = m.Fmt;
        var res = Application.Current.Resources;
        var e = original ?? m.DraftEvent();

        // Spelling is checked in the app's language (Persian text against an English dictionary
        // was all underlined).
        var lang = m.Prefs.LangCode == "fa" ? "fa-IR" : "en-US";
        // Windows without the Persian dictionary underlines every Persian word: no checking then.
        var spell = m.Prefs.LangCode != "fa";
        var title = new TextBox { Header = t.TitleLabel, PlaceholderText = t.TitlePlaceholder, Text = original is null ? "" : f.Title(original), Language = lang, IsSpellCheckEnabled = spell };
        AutomationProperties.SetAutomationId(title, "EventTitle");
        var day = new ComboBox { MinWidth = 76, Header = t.DayLabel };
        for (var d = 1; d <= 31; d++) day.Items.Add(f.Num(d));
        day.SelectedIndex = e.Day - 1;
        AutomationProperties.SetAutomationId(day, "EventDay");
        // Use the event's calendar even when editing an imported Gregorian event.
        var selectedMonth = e.Month;
        var months = new Grid { ColumnSpacing = 4, RowSpacing = 4 };
        for (var i = 0; i < 3; i++) months.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(112) });
        for (var i = 0; i < 4; i++) months.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        var flyout = new Flyout { Content = months };
        var monthButton = new DropDownButton
        {
            Content = f.MonthName(e.Calendar, selectedMonth), HorizontalAlignment = HorizontalAlignment.Stretch,
            Flyout = flyout,
        };
        AutomationProperties.SetAutomationId(monthButton, "EventMonth");
        var month = new StackPanel { Spacing = 4 };
        var monthLabel = new TextBlock { Text = t.MonthLabel };
        AutomationProperties.SetName(monthButton, $"{t.MonthLabel}: {monthButton.Content}");
        month.Children.Add(monthLabel);
        month.Children.Add(monthButton);
        var year = new TextBox { Header = t.YearLabel, PlaceholderText = t.YearLabel, Text = e.Year is { } y ? f.Num(y) : "", MinWidth = 92 };
        year.InputScope = new InputScope { Names = { new InputScopeName(InputScopeNameValue.Number) } };
        AutomationProperties.SetAutomationId(year, "EventYear");
        var when = new Grid { ColumnSpacing = 8 };
        when.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        when.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        when.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        Grid.SetColumn(month, 1); Grid.SetColumn(year, 2);
        when.Children.Add(day); when.Children.Add(month); when.Children.Add(year);

        var alarms = new sbyte[] { -1, 0, 1, 3, 7 };
        var alarm = new ComboBox { Header = t.Reminder, MinWidth = 200 };
        foreach (var a in alarms) alarm.Items.Add(t.Alarms[a]);
        alarm.SelectedIndex = Math.Max(0, Array.IndexOf(alarms, e.Alarm));
        AutomationProperties.SetAutomationId(alarm, "EventAlarm");
        var note = new TextBox { Header = t.Note, Text = e.Note, AcceptsReturn = true, TextWrapping = TextWrapping.Wrap, MinHeight = 64, MaxHeight = 120, Language = lang, IsSpellCheckEnabled = spell };
        AutomationProperties.SetAutomationId(note, "EventNote");

        TextBlock Small(string s = "") => new()
        {
            Text = s, TextWrapping = TextWrapping.WrapWholeWords, Style = (Style)res["CaptionTextBlockStyle"],
            Foreground = (Brush)res["TextFillColorSecondaryBrush"],
        };
        var problem = new TextBlock { TextWrapping = TextWrapping.WrapWholeWords, Foreground = (Brush)res["SystemFillColorCriticalBrush"], Visibility = Visibility.Collapsed };
        AutomationProperties.SetAutomationId(problem, "EventProblem");
        AutomationProperties.SetLiveSetting(problem, Microsoft.UI.Xaml.Automation.Peers.AutomationLiveSetting.Polite);
        var next = new TextBlock { TextWrapping = TextWrapping.WrapWholeWords, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold };
        AutomationProperties.SetAutomationId(next, "EventNext");
        var then = Small();
        var clamp = Small(t.Clamp);

        var body = new StackPanel { Spacing = 12, MinWidth = 340 };
        body.Children.Add(title);
        var repeats = new StackPanel { Spacing = 4 };
        repeats.Children.Add(new TextBlock { Text = t.RepeatsOn });
        repeats.Children.Add(when);
        repeats.Children.Add(Small(t.YearHint));
        body.Children.Add(repeats);
        body.Children.Add(alarm);
        body.Children.Add(note);
        body.Children.Add(problem);
        var preview = new StackPanel { Spacing = 2 };
        preview.Children.Add(next); preview.Children.Add(then); preview.Children.Add(clamp);
        body.Children.Add(preview);

        var dialog = new ContentDialog
        {
            XamlRoot = root,
            Title = original is null ? t.NewEventTitle : t.EditEvent,
            Content = new ScrollViewer { Content = body, VerticalScrollBarVisibility = ScrollBarVisibility.Auto },
            PrimaryButtonText = t.Save,
            CloseButtonText = t.Cancel,
            SecondaryButtonText = original is null ? "" : t.Delete,
            DefaultButton = ContentDialogButton.Primary,
            FlowDirection = m.Prefs.Lang.IsRtl() ? FlowDirection.RightToLeft : FlowDirection.LeftToRight,
            Language = m.Prefs.Lang.IsRtl() ? "fa-IR" : "en-US",
        };
        AutomationProperties.SetAutomationId(dialog, "EventDialog");

        YearlyEvent Current()
        {
            int? yv = int.TryParse(GahshomarCore.NormalizeDigits(year.Text.Trim()), out var yy) ? yy : null;
            return e with
            {
                Title = title.Text, Month = selectedMonth, Day = (byte)(day.SelectedIndex + 1),
                Year = yv, Alarm = alarms[Math.Max(0, alarm.SelectedIndex)], Note = note.Text,
            };
        }

        string Message(EventProblem p) => p switch
        {
            EventProblem.EmptyTitle => t.NeedTitle,
            EventProblem.BadYear => t.BadYear,
            EventProblem.BadDay => t.BadDay,
            _ => t.BadEvent,
        };

        bool touched = original is not null;
        void Update()
        {
            var c = Current();
            var yearBad = year.Text.Trim().Length > 0 && c.Year is null;
            var p = yearBad ? EventProblem.BadYear : m.Validate(c);
            dialog.IsPrimaryButtonEnabled = p is null;
            // Do not scold an empty title before the user has typed anything.
            var show = p is not null && (touched || p != EventProblem.EmptyTitle);
            problem.Text = p is { } pp ? Message(pp) : "";
            problem.Visibility = show ? Visibility.Visible : Visibility.Collapsed;
            clamp.Visibility = c.Month == 12 && c.Day == 30 ? Visibility.Visible : Visibility.Collapsed;
            var occ = p is null || p == EventProblem.EmptyTitle ? m.Preview(c with { Title = c.Title.Length == 0 ? "x" : c.Title }) : [];
            if (occ.Count == 0) { next.Text = ""; then.Text = ""; return; }
            string When(Occurrence o)
            {
                var s = f.Weekday(o.Date, true) + " " + f.Long(o.Date, CalendarKind.Gregorian);
                var years = f.Years(o.Ordinal);
                return years.Length > 0 ? s + f.Sep + years : s;
            }
            var n = GahshomarCore.DaysBetween(m.Today, occ[0].Date);
            var rel = n == 0 ? t.TodayW : n == 1 ? t.Tomorrow : t.InDays(f.Days(n));
            next.Text = $"{t.Next}: {When(occ[0])} ({rel})";
            then.Text = occ.Count > 1 ? $"{t.Then}: " + string.Join(f.Sep, occ.Skip(1).Select(o => f.Weekday(o.Date, true) + " " + f.Long(o.Date, CalendarKind.Gregorian))) : "";
        }
        title.TextChanged += (_, _) => { touched = true; Update(); };
        year.TextChanged += (_, _) =>
        {
            // Digits typed on a Latin keyboard show in the interface's digits (Persian ۱۳۹۸).
            var shown = f.Digits(year.Text);
            if (shown != year.Text)
            {
                var at = year.SelectionStart;
                year.Text = shown;
                year.SelectionStart = Math.Min(at, shown.Length);
                return; // the change above raises TextChanged again
            }
            Update();
        };
        day.SelectionChanged += (_, _) => Update();
        for (var i = 0; i < 12; i++)
        {
            var number = (byte)(i + 1);
            var choice = new ToggleButton
            {
                Content = f.MonthName(e.Calendar, number),
                HorizontalAlignment = HorizontalAlignment.Stretch,
                Padding = new Thickness(6, 5, 6, 6),
            };
            AutomationProperties.SetAutomationId(choice, $"EventMonth{number}");
            Grid.SetRow(choice, i / 3);
            Grid.SetColumn(choice, i % 3);
            months.Children.Add(choice);
            flyout.Opening += (_, _) => choice.IsChecked = selectedMonth == number;
            choice.Click += (_, _) =>
            {
                selectedMonth = number;
                monthButton.Content = choice.Content;
                AutomationProperties.SetName(monthButton, $"{t.MonthLabel}: {monthButton.Content}");
                flyout.Hide();
                Update();
            };
        }
        Update();

        var result = await dialog.ShowAsync();
        if (result == ContentDialogResult.Primary) m.SaveEvent(Current(), original);
        else if (result == ContentDialogResult.Secondary && original is not null) m.DeleteEvent(original.Id);
    }
}
