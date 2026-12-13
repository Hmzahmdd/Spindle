using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;

namespace Spindle;

/// Settings, the wall and the play history, saved as JSON in the data folder.
internal sealed class Store
{
    public Settings Settings { get; private set; } = new();
    public List<WallItem> Wall { get; private set; } = new();
    public List<HistoryEntry> History { get; private set; } = new();

    public event Action? Changed;

    private const int MaxWall = 16;
    private const int MaxHistory = 200;
    private static readonly Random Rng = new();

    public Store()
    {
        Settings = Load<Settings>(Paths.Settings) ?? new Settings();
        History = Load<List<HistoryEntry>>(Paths.History) ?? new List<HistoryEntry>();
        var wall = Load<List<WallItem>>(Paths.Wall);
        if (wall != null) Wall = wall;
        else
        {
            AddAlbum("The Dark Side of the Moon", "Pink Floyd", save: false);
            AddPoster("bowie", save: false);
            AddAlbum("Rumours", "Fleetwood Mac", save: false);
            SaveWall();
        }
    }

    public void Notify() => Changed?.Invoke();

    // ---- Settings ----

    public void Update(Action<Settings> change)
    {
        change(Settings);
        Save(Paths.Settings, Settings);
        Notify();
    }

    // ---- Wall ----

    public void AddPoster(string id, bool save = true) => Add(new WallItem { Kind = "artist", Ref = id }, save);
    public void AddAlbum(string title, string artist, bool save = true) => Add(new WallItem { Kind = "album", Title = title, Artist = artist }, save);
    public void AddPicture(string file) => Add(new WallItem { Kind = "image", Ref = file }, true);

    private void Add(WallItem item, bool save)
    {
        if (Wall.Count >= MaxWall) Wall.RemoveAt(0);
        var spot = FreeSpot();
        item.X = spot.X; item.Y = spot.Y;
        item.Tilt = Rng.NextDouble() * 4 - 2;
        Wall.Add(item);
        if (save) { SaveWall(); Notify(); }
    }

    public void MoveWallItem(string id, double x, double y)
    {
        var i = Wall.FindIndex(w => w.Id == id);
        if (i < 0) return;
        var item = Wall[i];
        Wall.RemoveAt(i);
        Wall.Add(item);                          // the one you moved comes to the front
        item.X = Math.Clamp(x, 0.03, 0.97);
        item.Y = Math.Clamp(y, 0.06, 0.94);
        SaveWall();
        Notify();
    }

    public void RemoveWallItem(string id)
    {
        Wall.RemoveAll(w => w.Id == id);
        SaveWall();
        Notify();
    }

    public void ClearWall()
    {
        Wall.Clear();
        SaveWall();
        Notify();
    }

    private (double X, double Y) FreeSpot()
    {
        (double X, double Y)[] spots =
        {
            (0.1, 0.135), (0.2, 0.142), (0.72, 0.16), (0.3, 0.12), (0.62, 0.13),
            (0.95, 0.14), (0.4, 0.1), (0.85, 0.08),
        };
        foreach (var s in spots)
            if (!Wall.Any(w => Math.Sqrt(Math.Pow(w.X - s.X, 2) + Math.Pow(w.Y - s.Y, 2)) < 0.05)) return s;
        return (0.45 + Rng.NextDouble() * 0.2 - 0.1, 0.15 + Rng.NextDouble() * 0.1 - 0.05);
    }

    private void SaveWall() => Save(Paths.Wall, Wall);

    // ---- History ----

    public void AddHistory(HistoryEntry entry, string? artSource)
    {
        var top = History.FirstOrDefault();
        if (top != null && top.Title == entry.Title && top.Artist == entry.Artist) return;
        if (artSource != null && File.Exists(artSource))
        {
            var name = entry.Id + ".png";
            try { File.Copy(artSource, Path.Combine(Paths.Art, name), true); entry.ArtFile = name; }
            catch (Exception e) { Log.Write($"history art: {e.Message}"); }
        }
        History.Insert(0, entry);
        while (History.Count > MaxHistory)
        {
            RemoveArt(History[^1]);
            History.RemoveAt(History.Count - 1);
        }
        Save(Paths.History, History);
        Notify();
    }

    public void ClearHistory()
    {
        foreach (var e in History) RemoveArt(e);
        History.Clear();
        Save(Paths.History, History);
        Notify();
    }

    private static void RemoveArt(HistoryEntry e)
    {
        if (e.ArtFile == null) return;
        try { File.Delete(Path.Combine(Paths.Art, e.ArtFile)); } catch { }
    }

    // ---- Files ----

    private static T? Load<T>(string path) where T : class
    {
        try
        {
            return File.Exists(path) ? JsonSerializer.Deserialize<T>(File.ReadAllText(path), Json.Options) : null;
        }
        catch (Exception e)
        {
            Log.Write($"couldn't read {Path.GetFileName(path)}: {e.Message}");
            return null;
        }
    }

    private static void Save<T>(string path, T value)
    {
        try
        {
            var tmp = path + ".tmp";
            File.WriteAllText(tmp, JsonSerializer.Serialize(value, Json.Options));
            File.Move(tmp, path, true);
        }
        catch (Exception e) { Log.Write($"couldn't save {Path.GetFileName(path)}: {e.Message}"); }
    }
}
