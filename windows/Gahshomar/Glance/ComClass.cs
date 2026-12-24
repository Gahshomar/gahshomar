using System.Runtime.InteropServices;
using WinRT;

namespace Gahshomar.Glance;

/// <summary>Offers one object of this process to other programs through COM (the class ids are in
/// Package.appxmanifest): the Widgets board and the PowerToys Command Palette.</summary>
static class ComClass
{
    public static uint Register<T>(string classId, T instance) where T : class
    {
        var hr = CoRegisterClassObject(Guid.Parse(classId), new Factory(() => MarshalInspectable<T>.FromManaged(instance)),
            CLSCTX_LOCAL_SERVER, REGCLS_MULTIPLEUSE, out var cookie);
        if (hr < 0) Marshal.ThrowExceptionForHR(hr);
        return cookie;
    }

    public static void Revoke(uint cookie) => CoRevokeClassObject(cookie);

    [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("00000001-0000-0000-C000-000000000046")]
    interface IClassFactory
    {
        [PreserveSig] int CreateInstance(IntPtr outer, ref Guid riid, out IntPtr obj);
        [PreserveSig] int LockServer(bool lockIt);
    }

    [ComVisible(true)]
    sealed class Factory(Func<IntPtr> instance) : IClassFactory
    {
        public int CreateInstance(IntPtr outer, ref Guid riid, out IntPtr obj)
        {
            obj = IntPtr.Zero;
            if (outer != IntPtr.Zero) return CLASS_E_NOAGGREGATION;
            var unk = instance();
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
