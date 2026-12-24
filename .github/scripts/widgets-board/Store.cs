using Windows.ApplicationModel.Store.Preview.InstallControl;

/// <summary>Installs free Microsoft Store products with Windows' own Store client, as winget does:
/// first the free entitlement, then the install.</summary>
static class Store
{
    public static async Task<bool> Install(string product)
    {
        var store = new AppInstallManager();
        try
        {
            var right = await store.GetFreeDeviceEntitlementAsync(product, "", "");
            Console.WriteLine($"{product}: entitlement {right.Status}");
        }
        catch (Exception e) { Console.WriteLine($"{product}: entitlement 0x{e.HResult:X8} {e.Message}"); }
        IReadOnlyList<AppInstallItem> items;
        try { items = await store.StartProductInstallAsync(product, "", "", "", false, false, "", null); }
        catch (Exception e) { Console.WriteLine($"{product}: start 0x{e.HResult:X8} {e.Message}"); return false; }
        Console.WriteLine($"{product}: {items.Count} to install");
        var end = DateTime.Now.AddMinutes(6);
        var last = "";
        while (true)
        {
            var states = items.Select(i => (Item: i, Now: i.GetCurrentStatus())).ToList();
            var line = string.Join("; ", states.Select(s => $"{s.Item.PackageFamilyName} {s.Now.InstallState} {s.Now.PercentComplete:0}%{(s.Now.ErrorCode is { } x ? $" 0x{x.HResult:X8} {x.Message}" : "")}"));
            if (line != last) Console.WriteLine($"{DateTime.Now:HH:mm:ss} {last = line}");
            if (states.All(s => s.Now.InstallState == AppInstallState.Completed)) return true;
            if (states.Any(s => s.Now.InstallState is AppInstallState.Error or AppInstallState.Canceled) || DateTime.Now > end) return false;
            await Task.Delay(2000);
        }
    }
}
