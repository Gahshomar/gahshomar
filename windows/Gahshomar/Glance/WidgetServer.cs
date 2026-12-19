using System.Runtime.InteropServices;
using Microsoft.Windows.Widgets.Providers;
using WinRT;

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
            var hr = CoRegisterClassObject(Guid.Parse(ClassId), new Factory(Provider), CLSCTX_LOCAL_SERVER, REGCLS_MULTIPLEUSE, out cookie);
            if (hr < 0) Marshal.ThrowExceptionForHR(hr);
            Provider.Recover();
        }
        // No Widgets board on this system (Windows Server, some editions): nothing to serve.
        catch (COMException e) when (e.HResult == REGDB_E_CLASSNOTREG) { }
        catch (Exception e) { Crash.Log(e); }
    }

    const int REGDB_E_CLASSNOTREG = unchecked((int)0x80040154);

    public static void Stop()
    {
        if (cookie != 0) CoRevokeClassObject(cookie);
        cookie = 0;
    }

    [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("00000001-0000-0000-C000-000000000046")]
    interface IClassFactory
    {
        [PreserveSig] int CreateInstance(IntPtr outer, ref Guid riid, out IntPtr obj);
        [PreserveSig] int LockServer(bool lockIt);
    }

    [ComVisible(true)]
    sealed class Factory(WidgetProvider provider) : IClassFactory
    {
        public int CreateInstance(IntPtr outer, ref Guid riid, out IntPtr obj)
        {
            obj = IntPtr.Zero;
            if (outer != IntPtr.Zero) return CLASS_E_NOAGGREGATION;
            var unk = MarshalInspectable<IWidgetProvider>.FromManaged(provider);
            try { return Marshal.QueryInterface(unk, in riid, out obj); }
            finally { Marshal.Release(unk); }
        }

        public int LockServer(bool lockIt) => 0;
    }

    const int CLASS_E_NOAGGREGATION = unchecked((int)0x80040110);
    const uint CLSCTX_LOCAL_SERVER = 0x4;
    const uint REGCLS_MULTIPLEUSE = 1;
    [DllImport("ole32.dll")]
    static extern int CoRegisterClassObject([MarshalAs(UnmanagedType.LPStruct)] Guid clsid, [MarshalAs(UnmanagedType.IUnknown)] object unk, uint context, uint flags, out uint cookie);
    [DllImport("ole32.dll")] static extern int CoRevokeClassObject(uint cookie);
}
