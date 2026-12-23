using Gahshomar.Kit;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Documents;
using Windows.ApplicationModel;
using Windows.Storage.Pickers;

namespace Gahshomar.Views;

public sealed partial class SettingsPage : UserControl
{
    AppHost host = null!;
    MainWindow window = null!;
    AppModel M => host.Model;
    bool refreshing;
    static readonly int[] WeekStarts = [6, 0, 1];

    public SettingsPage() => InitializeComponent();

    public void Attach(AppHost h, MainWindow w) { host = h; window = w; }

    public async void Refresh()
    {
        if (host is null) return;
        refreshing = true;
        var t = M.T;
        LanguageCard.Header = t.Language;
        LanguageBox.ItemsSource = AppLangs.All.Select(l => l.Name()).ToList();
        LanguageBox.SelectedIndex = Array.IndexOf(AppLangs.All, M.Prefs.Lang);
        WeekCard.Header = t.WeekStartsOn;
        WeekBox.ItemsSource = WeekStarts.Select(w => t.Weekdays[w]).ToList();
        WeekBox.SelectedIndex = Math.Max(0, Array.IndexOf(WeekStarts, M.Prefs.Week));
        NamesCard.Header = t.MonthNames;
        NamesBox.ItemsSource = new List<string> { t.NamesIranian, t.NamesAfghan };
        NamesBox.SelectedIndex = M.Prefs.AfghanNames ? 1 : 0;
        ShowHeader.Text = t.Show;
        OccasionsCard.Header = t.Occasions;
        OccasionsSwitch.IsOn = M.Prefs.Occasions;
        // The switches' On/Off in the app's language (WinUI's own follow the Windows language).
        OccasionsSwitch.OnContent = StartupSwitch.OnContent = t.On;
        OccasionsSwitch.OffContent = StartupSwitch.OffContent = t.Off;
        StartupCard.Header = t.StartWithWindows;
        StartupCard.Description = t.StartWithWindowsNote;
        EventsHeader.Text = t.YourEvents;
        BackupCard.Header = t.YourEvents;
        BackupCard.Description = t.BackupNote;
        BackupButton.Content = t.DownloadBackup;
        RestoreButton.Content = t.Restore;
        HelpHeader.Text = t.Help;
        TourCard.Header = t.TourAgain;
        ShowIconCredit(t.IconCredit);
        try
        {
            var task = await StartupTask.GetAsync("GahshomarStartup");
            StartupSwitch.IsOn = task.State is StartupTaskState.Enabled or StartupTaskState.EnabledByPolicy;
            StartupSwitch.IsEnabled = task.State is not (StartupTaskState.DisabledByPolicy or StartupTaskState.EnabledByPolicy or StartupTaskState.DisabledByUser);
        }
        catch (Exception) { StartupCard.Visibility = Visibility.Collapsed; }
        refreshing = false;
    }

    static readonly (string Text, string Link)[] CreditLinks =
        [("Moka Icons", "https://snwh.org/moka"), ("CC BY-SA 4.0", "https://creativecommons.org/licenses/by-sa/4.0/")];

    void ShowIconCredit(string credit)
    {
        IconCredit.Inlines.Clear();
        var at = 0;
        foreach (var (text, link) in CreditLinks)
        {
            var i = credit.IndexOf(text, at, StringComparison.Ordinal);
            IconCredit.Inlines.Add(new Run { Text = credit[at..i] });
            var name = new Hyperlink { NavigateUri = new Uri(link) };
            name.Inlines.Add(new Run { Text = text });
            IconCredit.Inlines.Add(name);
            at = i + text.Length;
        }
    }

    void Language_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (!refreshing && LanguageBox.SelectedIndex >= 0) M.SetLanguage(AppLangs.All[LanguageBox.SelectedIndex]);
    }

    void Week_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (!refreshing && WeekBox.SelectedIndex >= 0) M.SetWeekStart(WeekStarts[WeekBox.SelectedIndex]);
    }

    void Names_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (!refreshing && NamesBox.SelectedIndex >= 0) M.SetAfghanNames(NamesBox.SelectedIndex == 1);
    }

    void Occasions_Toggled(object sender, RoutedEventArgs e)
    {
        if (!refreshing) M.SetOccasions(OccasionsSwitch.IsOn);
    }

    async void Startup_Toggled(object sender, RoutedEventArgs e)
    {
        if (refreshing) return;
        try
        {
            var task = await StartupTask.GetAsync("GahshomarStartup");
            if (StartupSwitch.IsOn) await task.RequestEnableAsync(); else task.Disable();
        }
        catch (Exception) { }
        Refresh();
    }

    async void Backup_Click(object sender, RoutedEventArgs e) =>
        await ExportDialog.SaveText(window, "gahshomar-backup", ".json", M.T.BackupFileType, M.BackupJson());

    async void Restore_Click(object sender, RoutedEventArgs e)
    {
        var picker = new FileOpenPicker { SuggestedStartLocation = PickerLocationId.Downloads };
        picker.FileTypeFilter.Add(".json");
        WinRT.Interop.InitializeWithWindow.Initialize(picker, WinRT.Interop.WindowNative.GetWindowHandle(window));
        var file = await picker.PickSingleFileAsync();
        if (file is null) return;
        var n = M.Restore(await File.ReadAllTextAsync(file.Path));
        RestoreInfo.Severity = n is null ? InfoBarSeverity.Error : InfoBarSeverity.Success;
        RestoreInfo.Message = n is { } k ? M.T.Restored(M.Fmt.Num(k)) : M.T.NotBackup;
        RestoreInfo.IsOpen = true;
    }

    void Tour_Click(object sender, RoutedEventArgs e) => window.StartTour();
}
