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

    /// <summary>A wrong class id shows nowhere: the board or the palette just stays without the app.</summary>
    [Theory]
    [InlineData("com.microsoft.windows.widgets", "WidgetServer.cs")]
    [InlineData("com.microsoft.commandpalette", "PaletteServer.cs")]
    public void OffersTheClassTheCodeRegisters(string surface, string source)
    {
        var app = Path.Combine(Here(), "..", "Gahshomar");
        var manifest = XDocument.Load(Path.Combine(app, "Package.appxmanifest"));
        var entry = Assert.Single(manifest.Descendants(), e => e.Name.LocalName == "AppExtension" && (string?)e.Attribute("Name") == surface);
        var id = (string?)Assert.Single(entry.Descendants(), e => e.Name.LocalName == "CreateInstance").Attribute("ClassId");
        Assert.Contains($"ClassId = \"{id}\"", File.ReadAllText(Path.Combine(app, "Glance", source)));
        Assert.Single(manifest.Descendants(), e => e.Name.LocalName == "Class" && (string?)e.Attribute("Id") == id);
    }
}
