using System.Text.Json;

namespace Gahshomar.Kit;

/// <summary>Where the app keeps its data: the events (as the core's JSON), settings and pins.</summary>
public interface IAppStore
{
    string? Get(string key);
    void Set(string key, string? value);
}

/// <summary>A store in memory, for tests.</summary>
public sealed class MemoryStore(Dictionary<string, string>? values = null) : IAppStore
{
    public Dictionary<string, string> Values { get; } = values ?? [];
    public string? Get(string key) => Values.TryGetValue(key, out var v) ? v : null;
    public void Set(string key, string? value)
    {
        if (value is null) Values.Remove(key); else Values[key] = value;
    }
}

/// <summary>The app's store on the PC: one JSON file of keys and texts. The app, its tray and its
/// widget provider (all in one process) share it; writes go to a temporary file first, so a crash
/// never leaves half a file.</summary>
public sealed class FileStore : IAppStore
{
    readonly string path;
    readonly Lock gate = new();
    Dictionary<string, string> values;

    public FileStore(string path)
    {
        this.path = path;
        values = Read(path);
    }

    static Dictionary<string, string> Read(string path)
    {
        try
        {
            return File.Exists(path)
                ? JsonSerializer.Deserialize<Dictionary<string, string>>(File.ReadAllText(path)) ?? []
                : [];
        }
        catch (Exception e) when (e is JsonException or IOException)
        {
            // Never lose what could not be read: keep a copy before the app saves over it.
            try { File.Copy(path, path + ".unreadable", overwrite: true); } catch (IOException) { }
            return [];
        }
    }

    public string? Get(string key)
    {
        lock (gate) return values.TryGetValue(key, out var v) ? v : null;
    }

    public void Set(string key, string? value)
    {
        lock (gate)
        {
            // Another process (the widget provider of an older instance) may have written since:
            // start from what is on disk, so its keys are kept.
            values = Read(path);
            if (value is null) { if (!values.Remove(key)) return; }
            else if (values.TryGetValue(key, out var old) && old == value) return;
            else values[key] = value;
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            var tmp = path + ".tmp";
            written = JsonSerializer.Serialize(values);
            File.WriteAllText(tmp, written);
            File.Move(tmp, path, overwrite: true);
        }
    }

    string? written;

    /// <summary>Reads the file again (another process may have written it). Returns whether it
    /// holds something this store did not write itself.</summary>
    public bool Reload()
    {
        lock (gate)
        {
            string text;
            try { text = File.Exists(path) ? File.ReadAllText(path) : ""; } catch (IOException) { return false; }
            if (text == written) return false;
            values = Read(path);
            written = text;
            return true;
        }
    }
}
