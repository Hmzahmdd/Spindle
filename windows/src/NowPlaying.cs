using System;
using System.IO;
using System.Security.Cryptography;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Threading;
using Windows.Media.Control;

namespace Spindle;

internal sealed class Track
{
    public string Title = "";
    public string Artist = "";
    public string Album = "";
    public double Duration;
    public double Position;          // seconds, when measured
    public bool Playing;
    public bool CanSeek;
    public string Source = "";        // the app that's playing, e.g. Spotify.exe
    public string? ArtFile;           // full path of the cover, if any

    public string Key => $"{Artist}|{Title}|{Album}";
}

/// What's playing, from Windows' media controls (the same ones the volume flyout uses):
/// works with Spotify, Apple Music, browsers and most players.
internal sealed class NowPlaying
{
    public Track? Current { get; private set; }
    public event Action? Changed;
    /// A song you listened to for at least 15 seconds has ended or been skipped.
    public event Action<Track>? SongEnded;

    private GlobalSystemMediaTransportControlsSessionManager? manager;
    private readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromSeconds(1) };
    private bool busy;
    private string? lastKey;
    private Track? listening;          // the song we're timing for the history
    private double listenedSeconds;
    private DateTime lastTick = DateTime.Now;

    public async Task StartAsync()
    {
        try
        {
            manager = await GlobalSystemMediaTransportControlsSessionManager.RequestAsync();
            manager.CurrentSessionChanged += (_, _) => Soon();
            manager.SessionsChanged += (_, _) => Soon();
        }
        catch (Exception e) { Log.Write($"media controls unavailable: {e.Message}"); }
        timer.Tick += async (_, _) => await PollAsync();
        timer.Start();
        await PollAsync();
    }

    /// Check again shortly (after a button press, or when Windows says something changed).
    public void Soon()
    {
        System.Windows.Application.Current?.Dispatcher.BeginInvoke(async () =>
        {
            await Task.Delay(250);
            await PollAsync();
        });
    }

    private GlobalSystemMediaTransportControlsSession? Session => manager?.GetCurrentSession();

    private async Task PollAsync()
    {
        if (busy) return;
        busy = true;
        try
        {
            var s = Session;
            Track? t = null;
            if (s != null)
            {
                var props = await s.TryGetMediaPropertiesAsync();
                var info = s.GetPlaybackInfo();
                var tl = s.GetTimelineProperties();
                if (props != null && !string.IsNullOrWhiteSpace(props.Title))
                {
                    var playing = info.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing;
                    var duration = (tl.EndTime - tl.StartTime).TotalSeconds;
                    var position = (tl.Position - tl.StartTime).TotalSeconds;
                    // Players only report the position now and then; add the time since.
                    if (playing && tl.LastUpdatedTime.Year > 2000)
                        position += (DateTimeOffset.Now - tl.LastUpdatedTime).TotalSeconds;
                    if (duration > 0) position = Math.Clamp(position, 0, duration);
                    t = new Track
                    {
                        Title = props.Title,
                        Artist = string.IsNullOrWhiteSpace(props.Artist) ? props.AlbumArtist : props.Artist,
                        Album = props.AlbumTitle ?? "",
                        Duration = Math.Max(duration, 0),
                        Position = Math.Max(position, 0),
                        Playing = playing,
                        CanSeek = info.Controls.IsPlaybackPositionEnabled,
                        Source = s.SourceAppUserModelId ?? "",
                    };
                    if (t.Key == lastKey && Current != null) t.ArtFile = Current.ArtFile;
                    else t.ArtFile = await SaveThumbnailAsync(props, t);
                }
            }
            TrackListening(t);
            var changed = t?.Key != Current?.Key || t?.Playing != Current?.Playing || t?.ArtFile != Current?.ArtFile
                          || Math.Abs((t?.Position ?? 0) - (Current?.Position ?? 0)) > 2.5;
            Current = t;
            lastKey = t?.Key;
            if (changed) Changed?.Invoke();
        }
        catch (Exception e) { Log.Write($"now playing: {e.Message}"); }
        finally { busy = false; }
    }

    /// Counts how long each song really played, and reports it to the history when it ends.
    private void TrackListening(Track? t)
    {
        var now = DateTime.Now;
        var dt = (now - lastTick).TotalSeconds;
        lastTick = now;
        if (listening != null && t?.Key == listening.Key)
        {
            if (t.Playing) listenedSeconds += Math.Min(dt, 5);
            listening = t;
            return;
        }
        if (listening != null && listenedSeconds >= 15) SongEnded?.Invoke(listening);
        listening = t;
        listenedSeconds = 0;
    }

    private static async Task<string?> SaveThumbnailAsync(GlobalSystemMediaTransportControlsSessionMediaProperties props, Track t)
    {
        if (props.Thumbnail == null) return null;
        try
        {
            using var stream = await props.Thumbnail.OpenReadAsync();
            using var input = stream.AsStreamForRead();
            using var mem = new MemoryStream();
            await input.CopyToAsync(mem);
            if (mem.Length == 0) return null;
            var name = Convert.ToHexString(SHA1.HashData(Encoding.UTF8.GetBytes(t.Key)))[..16] + ".png";
            var path = Path.Combine(Paths.NowPlaying, name);
            await File.WriteAllBytesAsync(path, mem.ToArray());
            // keep the folder small
            foreach (var f in new DirectoryInfo(Paths.NowPlaying).GetFiles())
                if (f.FullName != path && f.LastWriteTime < DateTime.Now.AddDays(-1)) f.Delete();
            return path;
        }
        catch (Exception e)
        {
            Log.Write($"thumbnail: {e.Message}");
            return null;
        }
    }

    // ---- Controls ----

    public async void PlayPause() { await Try(s => s.TryTogglePlayPauseAsync().AsTask()); }
    public async void Next() { await Try(s => s.TrySkipNextAsync().AsTask()); }
    public async void Previous() { await Try(s => s.TrySkipPreviousAsync().AsTask()); }

    public async void Seek(double seconds)
    {
        if (Current != null) { Current.Position = seconds; }
        await Try(s => s.TryChangePlaybackPositionAsync(TimeSpan.FromSeconds(Math.Max(0, seconds)).Ticks).AsTask());
    }

    private async Task Try(Func<GlobalSystemMediaTransportControlsSession, Task<bool>> action)
    {
        var s = Session;
        if (s == null) return;
        try
        {
            if (!await action(s)) Log.Write("the player ignored a control");
        }
        catch (Exception e) { Log.Write($"control: {e.Message}"); }
        Soon();
    }
}
