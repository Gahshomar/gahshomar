using System.Runtime.InteropServices;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.Windows.AppLifecycle;

namespace Gahshomar;

/// <summary>Starts the app once: a second start (Start menu, Jump List, tray, "gahshomar" in a
/// terminal) is handed to the running one. The Widgets board starts it with
/// -RegisterProcessAsComServer, without a window.</summary>
public static class Program
{
    [STAThread]
    static int Main(string[] args)
    {
        WinRT.ComWrappersSupport.InitializeComWrappers();
        var activation = AppInstance.GetCurrent().GetActivatedEventArgs();
        // Tests run each case in a fresh instance.
        var separate = args.Contains("--separate-instance");
        if (!separate)
        {
            var main = AppInstance.FindOrRegisterForKey("main");
            if (!main.IsCurrent)
            {
                Redirect(main, activation);
                return 0;
            }
            main.Activated += (_, e) => App.Current?.OnRedirected(e);
        }
        Application.Start(p =>
        {
            SynchronizationContext.SetSynchronizationContext(new DispatcherQueueSynchronizationContext(DispatcherQueue.GetForCurrentThread()));
            _ = new App(args);
        });
        return 0;
    }

    /// <summary>Hands the start to the running instance. The wait must keep COM messages flowing
    /// (Windows App SDK docs: "Create a single-instanced WinUI app").</summary>
    static void Redirect(AppInstance main, AppActivationArguments activation)
    {
        var done = CreateEvent(IntPtr.Zero, true, false, null);
        _ = Task.Run(() =>
        {
            main.RedirectActivationToAsync(activation).AsTask().Wait();
            SetEvent(done);
        });
        _ = CoWaitForMultipleObjects(0, 0xFFFFFFFF, 1, [done], out _);
        CloseHandle(done);
        // Lets the running instance bring its window to the front.
        if (System.Diagnostics.Process.GetProcessById((int)main.ProcessId) is { } p) AllowSetForegroundWindow((uint)p.Id);
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateEvent(IntPtr a, bool manual, bool initial, string? name);
    [DllImport("kernel32.dll")] static extern bool SetEvent(IntPtr h);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("ole32.dll")] static extern uint CoWaitForMultipleObjects(uint flags, uint timeout, ulong count, IntPtr[] handles, out uint index);
    [DllImport("user32.dll")] static extern bool AllowSetForegroundWindow(uint pid);
}
