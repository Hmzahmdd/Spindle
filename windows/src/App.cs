using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Threading;
using Microsoft.Win32;
using WF = System.Windows.Forms;

namespace Spindle;

internal static class Program
{
    [STAThread]
    private static void Main(string[] args)
    {
        using var single = new Mutex(true, @"Local\Spindle.SingleInstance", out var first);
        if (!first)
        {
            // Already running: it lives in the tray. After a restart, wait for the old copy to finish quitting.
            if (Array.IndexOf(args, "--restarted") < 0) return;
            try { if (!single.WaitOne(TimeSpan.FromSeconds(10))) return; }
            catch (AbandonedMutexException) { }
        }

        WF.Application.EnableVisualStyles();
        WF.Application.SetCompatibleTextRenderingDefault(false);
        var app = new System.Windows.Application { ShutdownMode = System.Windows.ShutdownMode.OnExplicitShutdown };
        app.DispatcherUnhandledException += (_, e) =>
        {
            Log.Write($"error: {e.Exception}");
            e.Handled = true;
        };
        app.Startup += async (_, _) =>
        {
            try { await new Controller().StartAsync(); }
            catch (Exception e)
            {
                Log.Write($"couldn't start: {e}");
                WF.MessageBox.Show(
                    e is WebView2Missing
                        ? "Spindle needs the Microsoft Edge WebView2 Runtime. It comes with Windows 11; on Windows 10 you can get it from Microsoft's website (search for \"WebView2 Runtime\")."
                        : $"Spindle couldn't start:\n\n{e.Message}",
                    "Spindle", WF.MessageBoxButtons.OK, WF.MessageBoxIcon.Error);
                app.Shutdown();
            }
        };
        app.Run();
    }
}

internal sealed class WebView2Missing : Exception { }

/// Ties everything together: the scene, the click layer, the tray menu and what's playing.
internal sealed class Controller
{
    public readonly Store Store = new();
    public readonly NowPlaying Player = new();
    private readonly SceneWindow scene = new();
    private readonly ClickLayer clicks = new();
    private Tray? tray;
    private readonly DispatcherTimer keeper = new() { Interval = TimeSpan.FromSeconds(1) };

    private List<LyricLine>? lyrics;
    private string? lyricsFor;
    private double? volume;
    private string? wallpaperUrl;
    private readonly HashSet<string> fetchingCovers = new();

    public async Task StartAsync()
    {
        try { Microsoft.Web.WebView2.Core.CoreWebView2Environment.GetAvailableBrowserVersionString(); }
        catch (Microsoft.Web.WebView2.Core.WebView2RuntimeNotFoundException) { throw new WebView2Missing(); }

        tray = new Tray(this);
        scene.Message += OnMessage;
        scene.Ready += PushAll;
        clicks.Pointer += (phase, x, y, button, alt) =>
            scene.Send(new { type = "pointer", phase, x, y, button, alt });

        scene.Show();
        scene.Place(Store.Settings.BehindIcons);
        clicks.Show();
        KeepInPlace();
        await scene.StartAsync();

        Store.Changed += PushAll;
        Player.Changed += OnTrackChanged;
        Player.SongEnded += t => Store.AddHistory(new HistoryEntry
        {
            Title = t.Title, Artist = t.Artist, Album = t.Album, Source = t.Source,
        }, t.ArtFile);
        await Player.StartAsync();

        keeper.Tick += (_, _) => Tick();
        keeper.Start();
        WF.Application.ApplicationExit += (_, _) => tray?.Dispose();
        var ui = System.Windows.Threading.Dispatcher.CurrentDispatcher;
        Microsoft.Win32.SystemEvents.DisplaySettingsChanged += (_, _) => ui.BeginInvoke(new Action(Replace));
        Log.Write($"started; behind icons: {scene.BehindIcons}");
    }

    public void Quit()
    {
        tray?.Dispose();
        if (!scene.IsDisposed) scene.Close();
        clicks.Close();
        System.Windows.Application.Current.Shutdown();
    }

    /// Put both windows back where they belong (after a screen change or an Explorer restart).
    public void Replace()
    {
        scene.Place(Store.Settings.BehindIcons);
        clicks.Cover();
        KeepInPlace();
    }

    private void Tick()
    {
        if (scene.Gone)
        {
            // Explorer restarted and took the scene's window with it: start afresh.
            Log.Write("the desktop was restarted; restarting Spindle");
            keeper.Stop();
            try { Process.Start(new ProcessStartInfo(Environment.ProcessPath!, "--restarted") { UseShellExecute = false }); }
            catch (Exception e) { Log.Write($"restart: {e.Message}"); }
            Quit();
            return;
        }
        if (scene.LostItsPlace) { Log.Write("desktop changed; putting the scene back"); Replace(); }
        else KeepInPlace();
        var v = Volume.Get();
        if (v != volume) { volume = v; scene.Send(new { type = "state", state = new { volume = v ?? 50 } }); }
        var wp = WallpaperUrl();
        if (wp != wallpaperUrl && Store.Settings.Background == "wallpaper") PushAll();
    }

    /// The click layer sits just above the desktop (and the scene, when that isn't behind the icons).
    private void KeepInPlace()
    {
        var desk = Desktop.IconsWindow();
        if (scene.BehindIcons) Desktop.KeepJustAbove(clicks.Handle, desk);
        else
        {
            Desktop.KeepJustAbove(scene.Handle, desk);
            Desktop.KeepJustAbove(clicks.Handle, scene.Handle);
        }
    }

    // ---- Messages from the scene ----

    private void OnMessage(JsonElement m)
    {
        var type = m.GetProperty("type").GetString();
        switch (type)
        {
            case "hits":
                clicks.SetRegions(m);
                break;
            case "command":
                Command(m.GetProperty("name").GetString() ?? "", m);
                break;
            case "move":
            {
                var what = m.GetProperty("what").GetString();
                double x = m.GetProperty("x").GetDouble(), y = m.GetProperty("y").GetDouble();
                Store.Update(s =>
                {
                    if (what == "lamp")
                    {
                        s.LampX = x; s.LampY = y;
                        if (m.TryGetProperty("scale", out var sc)) s.LampScale = Settings.ClampLampScale(sc.GetDouble());
                    }
                    else if (what == "cover") { s.CoverX = x; s.CoverY = y; }
                    else if (what == "pile") { s.PileX = x; s.PileY = y; }
                });
                break;
            }
            case "wallMove":
                Store.MoveWallItem(m.GetProperty("id").GetString() ?? "", m.GetProperty("x").GetDouble(), m.GetProperty("y").GetDouble());
                break;
            case "wallMenu":
                tray?.ShowWallItemMenu(m.GetProperty("id").GetString() ?? "");
                break;
            case "menu":
                tray?.ShowMenuAtCursor();
                break;
        }
    }

    private void Command(string name, JsonElement m)
    {
        switch (name)
        {
            case "playPause": Player.PlayPause(); break;
            case "next": Player.Next(); break;
            case "prev": Player.Previous(); break;
            case "seek": Player.Seek(m.GetProperty("value").GetDouble()); break;
            case "volume":
                volume = m.GetProperty("value").GetDouble();
                Volume.Set(volume.Value);
                break;
            case "replay":
                var e = Store.History.FirstOrDefault(h => h.Id == m.GetProperty("id").GetString());
                if (e != null) Replay(e);
                break;
        }
    }

    /// Windows can't ask a player for a particular song, so open a search for it instead.
    public void Replay(HistoryEntry e)
    {
        var q = $"{e.Title} {e.Artist}";
        var url = e.Source.Contains("Spotify", StringComparison.OrdinalIgnoreCase) || SpotifyInstalled()
            ? $"spotify:search:{Uri.EscapeDataString(q)}"
            : $"https://music.youtube.com/search?q={Uri.EscapeDataString(q)}";
        try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); }
        catch (Exception ex) { Log.Write($"replay: {ex.Message}"); }
    }

    private static bool SpotifyInstalled()
    {
        using var k = Registry.CurrentUser.OpenSubKey(@"Software\Classes\spotify");
        return k != null;
    }

    // ---- State for the scene ----

    private async void OnTrackChanged()
    {
        var t = Player.Current;
        PushTrack();
        if (t == null || t.Key == lyricsFor) return;
        lyricsFor = t.Key;
        lyrics = null;
        scene.Send(new { type = "state", state = new { lyrics = (object?)null } });
        var found = await Lyrics.FindAsync(t);
        if (lyricsFor != t.Key) return;   // the song changed while we were looking
        lyrics = found;
        scene.Send(new { type = "state", state = new { lyrics = LyricsState() } });
    }

    private object? LyricsState() => lyrics?.Select(l => new { t = l.T, text = l.Text }).ToArray();

    private object? TrackState()
    {
        var t = Player.Current;
        if (t == null) return null;
        string? art = null;
        if (t.ArtFile != null) art = Paths.Url(t.ArtFile) + "?v=" + File.GetLastWriteTimeUtc(t.ArtFile).Ticks;
        return new
        {
            title = t.Title, artist = t.Artist, album = t.Album, duration = t.Duration,
            position = t.Position, playing = t.Playing, art, canSeek = t.CanSeek,
        };
    }

    private void PushTrack() => scene.Send(new { type = "state", state = new { track = TrackState() } });

    public void PushAll()
    {
        var s = Store.Settings;
        wallpaperUrl = WallpaperUrl();
        string? custom = s.CustomImage != null && File.Exists(Path.Combine(Paths.Pictures, s.CustomImage))
            ? Paths.Url(Path.Combine(Paths.Pictures, s.CustomImage)) : null;
        var settings = new
        {
            scene = s.Scene, background = s.Background, deck = s.Deck, desk = s.Desk, lamp = s.Lamp,
            lampX = s.LampX, lampY = s.LampY, lampScale = s.LampScale,
            coverMode = s.CoverMode, coverX = s.CoverX, coverY = s.CoverY,
            pileX = s.PileX, pileY = s.PileY, showLyrics = s.ShowLyrics,
            customImageUrl = custom, wallpaperUrl,
        };
        var history = Store.History.Take(7).Select(h => new
        {
            id = h.Id, title = h.Title, artist = h.Artist,
            art = h.ArtFile != null && File.Exists(Path.Combine(Paths.Art, h.ArtFile)) ? Paths.Url(Path.Combine(Paths.Art, h.ArtFile)) : null,
        }).ToArray();
        scene.Send(new
        {
            type = "state",
            state = new { settings, track = TrackState(), volume = volume ?? Volume.Get() ?? 50, lyrics = LyricsState(), history, wall = WallState() },
        });
    }

    private object[] WallState() => Store.Wall.Select(w =>
    {
        string? image = null;
        if (w.Kind == "album" && w.Title != null && w.Artist != null)
        {
            var file = Covers.FileFor(w.Title, w.Artist);
            if (File.Exists(file)) image = Paths.Url(file);
            else FetchCover(w.Title, w.Artist);
        }
        else if (w.Kind == "image" && w.Ref != null && File.Exists(Path.Combine(Paths.Pictures, w.Ref)))
            image = Paths.Url(Path.Combine(Paths.Pictures, w.Ref));
        return (object)new { id = w.Id, kind = w.Kind, @ref = w.Ref, title = w.Title, artist = w.Artist, image, label = w.Label, x = w.X, y = w.Y, tilt = w.Tilt };
    }).ToArray();

    private async void FetchCover(string title, string artist)
    {
        var key = $"{artist}|{title}";
        if (!fetchingCovers.Add(key)) return;
        var file = await Covers.GetAsync(title, artist);
        if (file != null) { fetchingCovers.Remove(key); PushAll(); }
        // on failure the key stays, so we don't keep asking during this run
    }

    /// The desktop wallpaper, copied into Spindle's folder so the scene can show it.
    private static string? WallpaperUrl()
    {
        try
        {
            var sb = new StringBuilder(520);
            if (!Native.SystemParametersInfo(Native.SPI_GETDESKWALLPAPER, sb.Capacity, sb, 0)) return null;
            var src = sb.ToString();
            if (string.IsNullOrEmpty(src) || !File.Exists(src)) return null;
            var stamp = File.GetLastWriteTimeUtc(src).Ticks;
            var name = Convert.ToHexString(SHA1.HashData(Encoding.UTF8.GetBytes(src + stamp)))[..12] + Path.GetExtension(src).ToLowerInvariant();
            var copy = Path.Combine(Paths.Wallpaper, name);
            if (!File.Exists(copy))
            {
                foreach (var old in Directory.GetFiles(Paths.Wallpaper)) File.Delete(old);
                File.Copy(src, copy);
            }
            return Paths.Url(copy);
        }
        catch (Exception e) { Log.Write($"wallpaper: {e.Message}"); return null; }
    }

    /// Copies a picture you picked into Spindle's folder and returns its new name.
    public static string? ImportPicture(string path)
    {
        try
        {
            var name = Guid.NewGuid().ToString("N")[..12] + Path.GetExtension(path).ToLowerInvariant();
            File.Copy(path, Path.Combine(Paths.Pictures, name));
            return name;
        }
        catch (Exception e) { Log.Write($"picture: {e.Message}"); return null; }
    }

    public void SetBehindIcons(bool on)
    {
        Store.Update(s => s.BehindIcons = on);
        Replace();
    }
}
