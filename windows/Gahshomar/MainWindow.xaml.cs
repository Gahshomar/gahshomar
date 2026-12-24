using System.Runtime.InteropServices;
using Gahshomar.Kit;
using Gahshomar.Views;
using Microsoft.UI;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Windows.Graphics;

namespace Gahshomar;

public sealed partial class MainWindow : Window
{
    readonly AppHost host;
    AppModel M => host.Model;
    int tourIndex = -1;
    static readonly TourStep[] TourSteps = Enum.GetValues<TourStep>();

    public MainWindow(AppHost host, Options o)
    {
        this.host = host;
        InitializeComponent();
        // A resize moves the controls: place the open tour step (tip and spotlight) again.
        Root.SizeChanged += (_, _) => { if (tourIndex >= 0) ShowTourStep(); };
        ExtendsContentIntoTitleBar = true;
        SetTitleBar(AppTitleBar);
        // Windows draws the minimise, maximise and close buttons: light on a dark title bar.
        Root.ActualThemeChanged += (_, _) => TitleBarButtons();
        Root.Loaded += (_, _) => TitleBarButtons();
        AppWindow.SetIcon(Path.Combine(AppContext.BaseDirectory, "Assets", "AppIcon.ico"));
        if (AppWindow.Presenter is OverlappedPresenter p)
        {
            // Room for the quick controls in two rows with Windows' text size at 130 %.
            p.PreferredMinimumWidth = 400;
            p.PreferredMinimumHeight = 480;
        }
        var size = o.Size ?? LoadSize() ?? (1240, 760);
        var scale = DpiScale();
        AppWindow.Resize(new SizeInt32((int)(size.Item1 * scale), (int)(size.Item2 * scale)));
        CalendarView.Attach(host, this);
        SettingsView.Attach(host, this);
        Nav.SelectedItem = NavCalendar;
        // The Settings item comes from the NavigationView's template: name it once it exists.
        Nav.Loaded += (_, _) =>
        {
            if (Nav.SettingsItem is NavigationViewItem s) Microsoft.UI.Xaml.Automation.AutomationProperties.SetAutomationId(s, "NavSettings");
        };
        host.Changed += Refresh;
        AppWindow.Closing += (_, e) =>
        {
            SaveSize();
            // Closing hides the window; the app stays in the notification area until Quit.
            if (!quitting)
            {
                e.Cancel = true;
                AppWindow.Hide();
            }
        };
        Closed += (_, _) => host.Changed -= Refresh;
        Activated += (_, e) =>
        {
            if (e.WindowActivationState != WindowActivationState.Deactivated && M.RefreshToday()) { }
        };
        Refresh();
    }

    void TitleBarButtons() =>
        AppWindow.TitleBar.PreferredTheme = Root.ActualTheme == ElementTheme.Dark ? TitleBarTheme.Dark : TitleBarTheme.Light;

    bool quitting;
    public new void Close() { quitting = true; base.Close(); }

    double DpiScale()
    {
        var dpi = GetDpiForWindow(WinRT.Interop.WindowNative.GetWindowHandle(this));
        return dpi > 0 ? dpi / 96.0 : 1;
    }

    (int, int)? LoadSize() =>
        M.Get("window.v1")?.Split('x') is [var w, var h] && int.TryParse(w, out var wi) && int.TryParse(h, out var hi) ? (wi, hi) : null;

    void SaveSize()
    {
        var s = DpiScale();
        if (AppWindow.Presenter is OverlappedPresenter { State: OverlappedPresenterState.Restored })
            M.Set("window.v1", $"{(int)(AppWindow.Size.Width / s)}x{(int)(AppWindow.Size.Height / s)}");
    }

    /// <summary>Shows the window and brings it to the front.</summary>
    public void Present()
    {
        AppWindow.Show();
        if (AppWindow.Presenter is OverlappedPresenter { State: OverlappedPresenterState.Minimized } p) p.Restore();
        Activate();
        SetForegroundWindow(WinRT.Interop.WindowNative.GetWindowHandle(this));
    }

    /// <summary>Does what a start asked for (Jump List tasks, tray buttons, tests).</summary>
    public void Run(Options o)
    {
        // Dialogs and the tour need the window on screen.
        if (Root.XamlRoot is null)
        {
            void Loaded(object sender, RoutedEventArgs e) { Root.Loaded -= Loaded; Run(o); }
            Root.Loaded += Loaded;
            return;
        }
        if (o.Select is { } d) { try { M.Select(d); } catch (Gahshomar.Core.CoreException) { } }
        if (o.GoToday) M.GoToday();
        if (o.Page == "settings") ShowPage(settings: true);
        else if (o.Select is not null || o.GoToday || o.NewEvent || o.Export) ShowPage(settings: false);
        if (o.NewEvent) CalendarView.NewEvent();
        else if (o.Export) CalendarView.Export();
        else if (!M.TourSeen && tourIndex < 0) DispatcherQueue.TryEnqueue(Microsoft.UI.Dispatching.DispatcherQueuePriority.Low, StartTour);
    }

    void Refresh()
    {
        var t = M.T;
        var rtl = M.Prefs.Lang.IsRtl();
        Root.FlowDirection = rtl ? FlowDirection.RightToLeft : FlowDirection.LeftToRight;
        Root.Language = rtl ? "fa-IR" : "en-US";
        SetLayoutRtl(rtl);
        Title = t.App;
        AppTitleBar.Title = t.App;
        NavCalendar.Content = t.Calendar;
        ToolTipService.SetToolTip(NavCalendar, t.Calendar);
        if (Nav.SettingsItem is NavigationViewItem s)
        {
            s.Content = t.Settings;
            ToolTipService.SetToolTip(s, t.Settings);
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetAutomationId(s, "NavSettings");
        }
        Nav.Header = SettingsView.Visibility == Visibility.Visible ? t.Settings : t.Calendar;
        CalendarView.Refresh();
        SettingsView.Refresh();
    }

    void Nav_SelectionChanged(NavigationView sender, NavigationViewSelectionChangedEventArgs args) =>
        ShowPage(args.IsSettingsSelected);

    public void ShowPage(bool settings)
    {
        SettingsView.Visibility = settings ? Visibility.Visible : Visibility.Collapsed;
        CalendarView.Visibility = settings ? Visibility.Collapsed : Visibility.Visible;
        var item = settings ? Nav.SettingsItem : NavCalendar;
        if (!ReferenceEquals(Nav.SelectedItem, item)) Nav.SelectedItem = item;
        Nav.Header = settings ? M.T.Settings : M.T.Calendar;
    }

    // The window's caption buttons sit on the left in Persian, as in every right-to-left Windows app.
    bool? layoutRtl;
    void SetLayoutRtl(bool rtl)
    {
        if (layoutRtl == rtl) return;
        layoutRtl = rtl;
        var hwnd = WinRT.Interop.WindowNative.GetWindowHandle(this);
        var ex = GetWindowLongPtr(hwnd, GWL_EXSTYLE);
        ex = rtl ? ex | WS_EX_LAYOUTRTL : ex & ~WS_EX_LAYOUTRTL;
        SetWindowLongPtr(hwnd, GWL_EXSTYLE, ex);
    }

    // tour

    public void StartTour()
    {
        ShowPage(settings: false);
        tourIndex = 0;
        ShowTourStep();
    }

    DispatcherQueueTimer? tourTimer;

    void ShowTourStep()
    {
        var step = TourSteps[tourIndex];
        FrameworkElement? target = step == TourStep.Settings ? Nav.SettingsItem as FrameworkElement : CalendarView.TourTarget(step);
        target?.StartBringIntoView(new BringIntoViewOptions { AnimationDesired = false });
        // A teaching tip keeps its old place if it is moved while open: close it, let the scroll
        // and the close finish, then open it at the new target.
        Tour.IsOpen = false;
        SpotlightLayer.Visibility = Visibility.Collapsed;
        tourTimer ??= DispatcherQueue.CreateTimer();
        tourTimer.Interval = TimeSpan.FromMilliseconds(180);
        tourTimer.IsRepeating = false;
        tourTimer.Tick -= OpenTourStep;
        tourTimer.Tick += OpenTourStep;
        tourTimer.Start();
    }

    void OpenTourStep(DispatcherQueueTimer sender, object args)
    {
        if (tourIndex < 0) return;
        var step = TourSteps[tourIndex];
        var t = M.T;
        var target = step == TourStep.Settings ? Nav.SettingsItem as FrameworkElement : CalendarView.TourTarget(step);
        // A narrow window has no room for a tip beside its control: the tip sits at the window's
        // edge away from the control, and the spotlight shows which control it means.
        if (Root.ActualWidth < 600 && target is not null && target.ActualWidth > 0)
        {
            var y = target.TransformToVisual(Root).TransformPoint(new Windows.Foundation.Point(0, target.ActualHeight / 2)).Y;
            Tour.Target = null;
            Tour.PreferredPlacement = y > Root.ActualHeight / 2 ? TeachingTipPlacementMode.Top : TeachingTipPlacementMode.Bottom;
        }
        else
        {
            Tour.Target = target;
            Tour.PreferredPlacement = TeachingTipPlacementMode.Auto;
        }
        Tour.Title = t.Tour[step].Title;
        Tour.Subtitle = t.Tour[step].Body;
        TourCount.Text = t.TourCount(M.Fmt.Num(tourIndex + 1), M.Fmt.Num(TourSteps.Length));
        Tour.ActionButtonContent = tourIndex == TourSteps.Length - 1 ? t.TourDone : t.TourNext;
        Tour.CloseButtonContent = t.TourSkip;
        Tour.Tag = step.ToString();
        Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(Tour, t.Tour[step].Title);
        PlaceSpotlight(target);
        Tour.IsOpen = true;
    }

    /// <summary>Dims the window except the current step's control and rings it.</summary>
    void PlaceSpotlight(FrameworkElement? target)
    {
        if (tourIndex < 0 || target is null || target.ActualWidth <= 0)
        {
            SpotlightLayer.Visibility = Visibility.Collapsed;
            return;
        }
        var r = target.TransformToVisual(Root).TransformBounds(new Windows.Foundation.Rect(0, 0, target.ActualWidth, target.ActualHeight));
        const double pad = 4;
        var hole = new Windows.Foundation.Rect(r.X - pad, r.Y - pad, r.Width + 2 * pad, r.Height + 2 * pad);
        DimAll.Rect = new Windows.Foundation.Rect(0, 0, Root.ActualWidth, Root.ActualHeight);
        DimHole.Rect = hole;
        Canvas.SetLeft(SpotlightRing, hole.X);
        Canvas.SetTop(SpotlightRing, hole.Y);
        SpotlightRing.Width = hole.Width;
        SpotlightRing.Height = hole.Height;
        SpotlightLayer.Visibility = Visibility.Visible;
    }

    void Tour_Next(TeachingTip sender, object args)
    {
        if (tourIndex >= TourSteps.Length - 1) { EndTour(); return; }
        tourIndex++;
        ShowTourStep();
    }

    void Tour_Skip(TeachingTip sender, object args) => EndTour();

    void EndTour()
    {
        Tour.IsOpen = false;
        SpotlightLayer.Visibility = Visibility.Collapsed;
        tourIndex = -1;
        M.TourSeen = true;
    }

    const int GWL_EXSTYLE = -20;
    const nint WS_EX_LAYOUTRTL = 0x00400000;
    [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")] static extern nint GetWindowLongPtr(IntPtr hwnd, int index);
    [DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")] static extern nint SetWindowLongPtr(IntPtr hwnd, int index, nint value);
}
