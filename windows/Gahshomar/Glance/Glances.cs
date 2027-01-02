using System.Drawing;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Runtime.InteropServices;
using Gahshomar.Kit;
using Windows.UI.StartScreen;

namespace Gahshomar.Glance;

/// <summary>The taskbar button's Jump List (tasks Today and New yearly event; the pinned dates as
/// Persian dates) and its overlay icon (today's Persian day). Updated after every change and at
/// midnight.</summary>
public static class Glances
{
    static AppHost host = null!;
    static string jumpKey = "";
    static bool busy, again;

    public static void Start(AppHost h)
    {
        host = h;
        host.Changed += Update;
        Update();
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
        UpdateOverlay();
        var m = host.Model;
        var g = host.Glance();
        var t = m.T;
        var light = DateIcon.TaskbarIsLight();
        var key = string.Join("|", m.Today, m.Prefs.LangCode, m.Prefs.AfghanNames, light, string.Join(",", m.Pins));
        if (key == jumpKey || !JumpList.IsSupported()) return;
        // One save at a time; a change meanwhile runs again when it is done.
        if (busy) { again = true; return; }
        busy = true;
        try
        {
            var glyph = DayGlyph.For(m.Today, m.Prefs.Lang);
            var today = $"today-{m.Today}-{(light ? "l" : "d")}.png";
            if (Directory.Exists(Dir)) foreach (var old in Directory.GetFiles(Dir, "today-*.png")) if (Path.GetFileName(old) != today) File.Delete(old);
            using (var b = DateIcon.Page(glyph, 32, DateIcon.Ink(light))) DateIcon.SavePng(b, Path.Combine(Dir, today));
            SaveGlyph("\uE710", $"new-{(light ? "l" : "d")}.png", light);
            SaveGlyph("\uE718", $"pin-{(light ? "l" : "d")}.png", light);

            var list = await JumpList.LoadCurrentAsync();
            list.SystemGroupKind = JumpListSystemGroupKind.None;
            list.Items.Clear();
            JumpListItem Item(string args, string name, string logo, string group = "")
            {
                var i = JumpListItem.CreateWithArguments(args, name);
                i.Logo = new Uri($"ms-appdata:///local/jump/{logo}");
                i.GroupName = group;
                return i;
            }
            foreach (var p in m.Pins.Take(10))
                list.Items.Add(Item($"--select={p}", f(g, p), $"pin-{(light ? "l" : "d")}.png", t.PinnedJump));
            // In a group of our own, so its heading is in the app's language, not Windows'.
            list.Items.Add(Item("--go-today", t.Today, today, t.Tasks));
            list.Items.Add(Item("--new-event", t.NewEvent, $"new-{(light ? "l" : "d")}.png", t.Tasks));
            await list.SaveAsync();
            jumpKey = key;
        }
        catch (Exception e) { Crash.Log(e); }
        finally
        {
            busy = false;
            if (again) { again = false; Update(); }
        }

        // "Friday 27 Azar 1405": the pinned dates as Persian dates (glance surfaces).
        static string f(GlanceData g, string iso) => g.Fmt.Weekday(iso) + " " + g.PersianDate(iso);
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
