using System.Runtime.CompilerServices;
using System.Xml.Linq;
using Xunit;

namespace Gahshomar.Kit.Tests;

/// <summary>What makeappx and the Store refuse in the app's manifest, found before the Windows
/// build does.</summary>
public class ManifestTests
{
    static string Here([CallerFilePath] string file = "") => Path.GetDirectoryName(file)!;

    [Fact]
    public void OneApplicationThatMayHoldTheConsoleAlias()
    {
        var manifest = XDocument.Load(Path.Combine(Here(), "..", "Gahshomar", "Package.appxmanifest"));
        XNamespace f = "http://schemas.microsoft.com/appx/manifest/foundation/windows10";
        XNamespace desktop4 = "http://schemas.microsoft.com/appx/manifest/desktop/windows10/4";
        // The Store takes no package with two.
        var app = Assert.Single(manifest.Descendants(f + "Application"));
        // makeappx 80080204: a console alias needs an application with several instances.
        Assert.Contains(app.Descendants(), e => (string?)e.Attribute(desktop4 + "Subsystem") == "console");
        Assert.Equal("true", (string?)app.Attribute(desktop4 + "SupportsMultipleInstances"));
    }
}
