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
/// never leaves half a file. A broken file is copied aside (.unreadable) before anything is saved
/// over it; as long as there is no copy, changes wait in memory. When the file could not be read at
/// start, nothing is saved until <see cref="Reload"/> has read it.</summary>
public sealed class FileStore : IAppStore
{
    readonly string path;
    readonly Lock gate = new();
    /// <summary>What the file held when last read or written, with the changes on top.</summary>
    Dictionary<string, string> values;
    /// <summary>Changes that are not in the file yet (null: remove the key).</summary>
    readonly Dictionary<string, string?> pending = [];
    /// <summary>The file was there but could not be read at start: the app runs without its data.</summary>
    public bool Unread { get { lock (gate) return unread; } }
    bool unread;
    string? written;
    bool external;

    public FileStore(string path)
    {
        this.path = path;
        // Held for a moment (antivirus, a backup): the app must not start as if it were empty.
        var read = Read(attempts: 40, out _);
        unread = read is null;
        values = read ?? [];
    }

    /// <summary>The file's keys; empty when there is no file or it is broken (a copy of it was made);
    /// null when it could not be read, or was broken and could not be copied.</summary>
    Dictionary<string, string>? Read(int attempts, out bool broken)
    {
        broken = false;
        for (var attempt = 1; ; attempt++)
        {
            try
            {
                var text = File.Exists(path) ? File.ReadAllText(path) : "";
                if (text.Length == 0) return [];
                try { if (JsonSerializer.Deserialize<Dictionary<string, string>>(text) is { } read) return read; }
                catch (JsonException) { }
                KeepCopy();
                broken = true;
                return [];
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException)
            {
                if (attempt >= attempts) return null;
                Thread.Sleep(50);
            }
        }
    }

    void KeepCopy() => File.Copy(path, path + ".unreadable", overwrite: true);

    public string? Get(string key)
    {
        lock (gate) return values.TryGetValue(key, out var v) ? v : null;
    }

    public void Set(string key, string? value)
    {
        lock (gate)
        {
            pending[key] = value;
            Save();
        }
    }

    /// <summary>Puts the pending changes into the file. What can't be saved now stays pending, and
    /// is saved with the next change.</summary>
    void Save()
    {
        if (unread) { Apply(values); return; }
        // Another process (an older instance still closing) may have written since: start from
        // what is on disk, so its keys are kept.
        var disk = Read(attempts: 5, out var broken);
        if (disk is null) { Apply(values); return; }
        // Broken while the app runs: the app still has what it held.
        if (broken) disk = new(values);
        if (!SameAs(disk)) external = true;
        values = disk;
        if (!Apply(values) && !broken) { pending.Clear(); return; }
        var text = JsonSerializer.Serialize(values);
        for (var attempt = 1; ; attempt++)
        {
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(path)!);
                var tmp = path + ".tmp";
                File.WriteAllText(tmp, text);
                File.Move(tmp, path, overwrite: true);
                written = text;
                pending.Clear();
                return;
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException)
            {
                if (attempt == 5) return;
                Thread.Sleep(50);
            }
        }
    }

    /// <summary>Makes the pending changes in these values. Returns whether anything changed.</summary>
    bool Apply(Dictionary<string, string> to)
    {
        var changed = false;
        foreach (var (key, value) in pending)
        {
            if (value is null) changed |= to.Remove(key);
            else if (!to.TryGetValue(key, out var old) || old != value) { to[key] = value; changed = true; }
        }
        return changed;
    }

    bool SameAs(Dictionary<string, string> disk) =>
        disk.Count == values.Count && disk.All(kv => values.TryGetValue(kv.Key, out var v) && v == kv.Value);

    /// <summary>Reads the file again (another process may have written it). Returns whether it
    /// held something this store did not write itself, since the last call.</summary>
    public bool Reload()
    {
        lock (gate)
        {
            if (unread)
            {
                if (Read(attempts: 1, out _) is not { } late) return false;
                unread = false;
                // The user's data counts, not what the app began with instead.
                if (late.Count > 0) { pending.Clear(); values = late; return true; }
                // There was none, or it was broken and is copied: go on with what the app has.
                Save();
                return false;
            }
            string text;
            try { text = File.Exists(path) ? File.ReadAllText(path) : ""; }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return false; }
            var changed = external;
            external = false;
            if (text != written && Read(attempts: 1, out var broken) is { } disk && !broken)
            {
                Apply(disk);
                changed |= !SameAs(disk);
                values = disk;
                written = text;
            }
            return changed;
        }
    }
}
