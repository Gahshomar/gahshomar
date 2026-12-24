using System.Runtime.InteropServices;
using Microsoft.Windows.Widgets.Providers;

namespace Gahshomar.Glance;

/// <summary>Registers the Widgets board provider with COM (class id in Package.appxmanifest). The
/// app always registers it, so the board talks to the running app; when the app is not running,
/// the board starts it with -RegisterProcessAsComServer and no window.</summary>
public static class WidgetServer
{
    public const string ClassId = "6cbba549-ad80-48b6-865d-f0c7c8895b56";
    static uint cookie;
    public static WidgetProvider? Provider { get; private set; }

    public static void Start(AppHost host)
    {
        Provider = new WidgetProvider(host);
        try
        {
            cookie = ComClass.Register<IWidgetProvider>(ClassId, Provider);
            Provider.Recover();
        }
        // No Widgets board on this system (Windows Server, some editions): nothing to serve.
        catch (COMException e) when (e.HResult == REGDB_E_CLASSNOTREG) { }
        catch (Exception e) { Crash.Log(e); }
    }

    const int REGDB_E_CLASSNOTREG = unchecked((int)0x80040154);

    public static void Stop()
    {
        if (cookie != 0) ComClass.Revoke(cookie);
        cookie = 0;
    }
}
