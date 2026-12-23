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
    /// <summary>The file was there but held by someone else at start: the app runs without its data.</summary>
    bool unread;

    public FileStore(string path)
    {
        this.path = path;
        var read = Read(path);
        // Held for a moment (antivirus, a backup): the app must not start as if it were empty.
        for (var attempt = 0; read is null && attempt < 40; attempt++)
        {
            Thread.Sleep(50);
            read = Read(path);
        }
        unread = read is null;
        values = read ?? [];
    }

    /// <summary>Copies the file aside. Returns whether it worked: nothing is saved over data that
    /// has no copy.</summary>
    static bool KeepCopy(string path)
    {
        try { File.Copy(path, path + ".unreadable", overwrite: true); return true; }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return false; }
    }

    /// <summary>The file's keys; empty when there is no file or it is not JSON (a copy of it is
    /// kept); null when it could not be read, or copied, now (antivirus, another process mid-write).</summary>
    static Dictionary<string, string>? Read(string path)
    {
        string text;
        try { text = File.Exists(path) ? File.ReadAllText(path) : ""; }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return null; }
        if (text.Length == 0) return [];
        try { return JsonSerializer.Deserialize<Dictionary<string, string>>(text) ?? []; }
        catch (JsonException)
        {
            // Never lose what could not be read: keep a copy before the app saves over it.
            return KeepCopy(path) ? [] : null;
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
            // Another process (an older instance still closing) may have written since: start from
            // what is on disk, so its keys are kept. If the file can't be read now, keep ours.
            var disk = Read(path);
            // The data that could not be read at start is about to be saved over: copy it first. As
            // long as that fails, the change stays in memory.
            if (unread && (disk is null || disk.Count > 0 && !KeepCopy(path)))
            {
                if (value is null) values.Remove(key); else values[key] = value;
                return;
            }
            unread = false;
            if (disk is not null)
            {
                if (!SameAs(disk)) external = true;
                values = disk;
            }
            if (value is null) { if (!values.Remove(key)) return; }
            else if (values.TryGetValue(key, out var old) && old == value) return;
            else values[key] = value;
            var text = JsonSerializer.Serialize(values);
            for (var attempt = 0; ; attempt++)
            {
                try
                {
                    Directory.CreateDirectory(Path.GetDirectoryName(path)!);
                    var tmp = path + ".tmp";
                    File.WriteAllText(tmp, text);
                    File.Move(tmp, path, overwrite: true);
                    written = text;
                    return;
                }
                catch (Exception e) when (e is IOException or UnauthorizedAccessException)
                {
                    // The file is briefly held (antivirus, a reader): try again, then keep the
                    // change in memory; the next write saves it.
                    if (attempt == 4) return;
                    Thread.Sleep(50);
                }
            }
        }
    }

    bool SameAs(Dictionary<string, string> disk) =>
        disk.Count == values.Count && disk.All(kv => values.TryGetValue(kv.Key, out var v) && v == kv.Value);

    string? written;
    bool external;

    /// <summary>Reads the file again (another process may have written it). Returns whether it
    /// held something this store did not write itself, since the last call.</summary>
    public bool Reload()
    {
        lock (gate)
        {
            string text;
            try { text = File.Exists(path) ? File.ReadAllText(path) : ""; }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return false; }
            var changed = external;
            external = false;
            if (text != written && Read(path) is { } disk)
            {
                changed |= !SameAs(disk);
                values = disk;
                unread = false;
                written = text;
            }
            return changed;
        }
    }
}
