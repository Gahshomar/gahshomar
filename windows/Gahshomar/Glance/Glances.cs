using System.Drawing;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Runtime.InteropServices;
using Gahshomar.Kit;
using Windows.UI.StartScreen;

namespace Gahshomar.Glance;

/// <summary>The taskbar button's Jump List (tasks Today and New yearly event; the pinned dates as
/// Persian dates) and its overlay icon (today's Persian day). Updated after every change and at
/// midnight. When the app ends, the Jump List's Today gets the app's icon, without a number: Windows
/// keeps the list, and nothing would turn the number to the next day (<see cref="End"/>).</summary>
public static class Glances
{
    static AppHost host = null!;
    static string jumpKey = "";
    static bool busy, again;

    /// <summary>An item of the Jump List; the logo is a file in <see cref="Dir"/>.</summary>
    sealed record Entry(string Args, string Name, string Logo, string Group);
    /// <summary>The list as it has to be now, also while an earlier one is still being saved.</summary>
    static volatile Entry[]? wanted;
    const string GoToday = "--go-today", Plain = "today-plain.png";

    public static void Start(AppHost h)
    {
        host = h;
        host.Changed += Update;
        Update();
        // Windows signs out, shuts down, or closes the app for an update: it may end the process as soon as this
        // returns. From another thread, because there is then no context that .NET would call back through (the UI
        // thread's refuses such a call), and so that the UI thread stays free to finish a save under way.
        _ = Task.Run(() => Microsoft.Win32.SystemEvents.SessionEnded += (_, _) => End().Wait());
    }

    static volatile bool ended;
    /// <summary>Held while the Jump List is saved, and for good by the last save.</summary>
    static readonly SemaphoreSlim saving = new(1, 1);
    static readonly Lazy<Task> last = new(() => Task.Run(SavePlain));
    /// <summary>Windows gives an app five seconds when it signs out.</summary>
    static readonly TimeSpan Limit = TimeSpan.FromSeconds(3);

    /// <summary>The app ends: saves the Jump List with the plain icon for Today. The task ends when that is saved, or
    /// after three seconds, so that Windows cannot keep the app from ending. From now on no number is written: a save
    /// under way is waited for, and none begins after it. May be called from any thread, and twice.</summary>
    public static Task End()
    {
        ended = true;
        return Task.WhenAny(last.Value, Task.Delay(Limit));
    }

    static async Task SavePlain()
    {
        await saving.WaitAsync();
        try
        {
            if (wanted is not { } items) return;
            // The app's icon is the same picture for a light and a dark taskbar.
            Directory.CreateDirectory(Dir);
            var plain = Path.Combine(Dir, Plain);
            // Copied each time: one that is there may be an older version's, or cut off.
            try { File.Copy(Path.Combine(AppContext.BaseDirectory, "Assets", "Square44x44Logo.targetsize-32_altform-unplated.png"), plain, true); }
            catch (IOException) when (File.Exists(plain)) { } // Windows is reading it: better that one than a number
            await Save([.. items.Select(i => i.Args == GoToday ? i with { Logo = Plain } : i)]);
            KeepOnly(Plain);
        }
        catch (Exception e) { Crash.Log(e); }
    }

    /// <summary>A closed (hidden) window has no taskbar button, and Microsoft's documentation wants the button there
    /// before its overlay is set: what was set meanwhile, such as the new day's at midnight, is set again.
    /// MidnightTests looks at it on the opened window.</summary>
    public static void WindowShown()
    {
        overlayKey = "";
        Update();
    }

    static string Dir => Path.Combine(Windows.Storage.ApplicationData.Current.LocalFolder.Path, "jump");

    public static async void Update()
    {
        if (ended) return;
        UpdateOverlay();
        var m = host.Model;
        var g = host.Glance();
        var t = m.T;
        var light = DateIcon.TaskbarIsLight();
        var key = string.Join("|", m.Today, m.Prefs.LangCode, m.Prefs.AfghanNames, light, string.Join(",", m.Pins));
        if (key == jumpKey || !JumpList.IsSupported()) return;
        var (today, pin, add) = ($"today-{m.Today}-{(light ? "l" : "d")}.png", $"pin-{(light ? "l" : "d")}.png", $"new-{(light ? "l" : "d")}.png");
        // Today and New yearly event in a group of our own, so its heading is in the app's language, not Windows'.
        Entry[] items = [.. m.Pins.Take(10).Select(p => new Entry($"--select={p}", f(g, p), pin, t.PinnedJump)),
            new(GoToday, t.Today, today, t.Tasks), new("--new-event", t.NewEvent, add, t.Tasks)];
        wanted = items;
        // One save at a time; a change meanwhile runs again when it is done.
        if (busy) { again = true; return; }
        busy = true;
        await saving.WaitAsync();
        try
        {
            if (ended) return;
            using (var b = DateIcon.Page(DayGlyph.For(m.Today, m.Prefs.Lang), 32, DateIcon.Ink(light))) DateIcon.SavePng(b, Path.Combine(Dir, today));
            SaveGlyph("\uE710", add, light);
            SaveGlyph("\uE718", pin, light);
            await Save(items);
            jumpKey = key;
            KeepOnly(today);
        }
        catch (Exception e) { Crash.Log(e); }
        finally
        {
            saving.Release();
            busy = false;
            if (again) { again = false; Update(); }
        }

        // "Friday 27 Azar 1405": the pinned dates as Persian dates (glance surfaces).
        static string f(GlanceData g, string iso) => g.Fmt.Weekday(iso) + " " + g.PersianDate(iso);
    }

    static async Task Save(Entry[] items)
    {
        var list = await JumpList.LoadCurrentAsync();
        list.SystemGroupKind = JumpListSystemGroupKind.None;
        list.Items.Clear();
        foreach (var e in items)
        {
            var i = JumpListItem.CreateWithArguments(e.Args, e.Name);
            i.Logo = new Uri($"ms-appdata:///local/jump/{e.Logo}");
            i.GroupName = e.Group;
            list.Items.Add(i);
        }
        await list.SaveAsync();
    }

    /// <summary>After a save: no picture for Today but the one in the saved list. The tests know the list by it.</summary>
    static void KeepOnly(string today)
    {
        foreach (var old in Directory.GetFiles(Dir, "today-*.png")) if (Path.GetFileName(old) != today) File.Delete(old);
    }

    static void SaveGlyph(string glyph, string name, bool light)
    {
        var path = Path.Combine(Dir, name);
        if (File.Exists(path)) return;
        using var bmp = new Bitmap(32, 32, PixelFormat.Format32bppArgb);
        using (var gr = Graphics.FromImage(bmp))
        {
            gr.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
            using var font = new Font("Segoe Fluent Icons", 20, GraphicsUnit.Pixel);
            using var brush = new SolidBrush(light ? Color.FromArgb(26, 26, 26) : Color.White);
            var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };
            gr.DrawString(glyph, font, brush, new RectangleF(0, 0, 32, 32), sf);
        }
        DateIcon.SavePng(bmp, path);
    }

    // taskbar overlay

    static ITaskbarList3? taskbar;
    static IntPtr overlay;
    static string overlayKey = "";

    static void UpdateOverlay()
    {
        if (App.Current?.Window is not { } w) { overlayKey = ""; return; }
        var m = host.Model;
        var glyph = DayGlyph.For(m.Today, m.Prefs.Lang);
        var light = DateIcon.TaskbarIsLight();
        var hwnd = WinRT.Interop.WindowNative.GetWindowHandle(w);
        var key = $"{hwnd}|{glyph}|{light}";
        if (key == overlayKey) return;
        try
        {
            taskbar ??= (ITaskbarList3)new TaskbarList();
            taskbar.HrInit();
            using var b = DateIcon.Badge(glyph, DateIcon.TraySize());
            var h = b.GetHicon();
            taskbar.SetOverlayIcon(hwnd, h, host.Glance().PersianDate(m.Today));
            if (overlay != IntPtr.Zero) DestroyIcon(overlay);
            overlay = h;
            overlayKey = key;
        }
        catch (Exception e) { Crash.Log(e); }
    }

    [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);

    [ComImport, Guid("56FDF344-FD6D-11d0-958A-006097C9A090"), ClassInterface(ClassInterfaceType.None)]
    class TaskbarList { }

    [ComImport, Guid("ea1afb91-9e28-4b86-90e9-9e9f8a5eefaf"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface ITaskbarList3
    {
        // ITaskbarList
        void HrInit();
        void AddTab(IntPtr hwnd);
        void DeleteTab(IntPtr hwnd);
        void ActivateTab(IntPtr hwnd);
        void SetActiveAlt(IntPtr hwnd);
        // ITaskbarList2
        void MarkFullscreenWindow(IntPtr hwnd, [MarshalAs(UnmanagedType.Bool)] bool fullscreen);
        // ITaskbarList3
        void SetProgressValue(IntPtr hwnd, ulong done, ulong total);
        void SetProgressState(IntPtr hwnd, int flags);
        void RegisterTab(IntPtr tab, IntPtr main);
        void UnregisterTab(IntPtr tab);
        void SetTabOrder(IntPtr tab, IntPtr before);
        void SetTabActive(IntPtr tab, IntPtr main, uint reserved);
        void ThumbBarAddButtons(IntPtr hwnd, uint count, IntPtr buttons);
        void ThumbBarUpdateButtons(IntPtr hwnd, uint count, IntPtr buttons);
        void ThumbBarSetImageList(IntPtr hwnd, IntPtr imageList);
        void SetOverlayIcon(IntPtr hwnd, IntPtr icon, [MarshalAs(UnmanagedType.LPWStr)] string description);
        void SetThumbnailTooltip(IntPtr hwnd, [MarshalAs(UnmanagedType.LPWStr)] string tip);
        void SetThumbnailClip(IntPtr hwnd, IntPtr clip);
    }
}
