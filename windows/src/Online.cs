using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;

namespace Spindle;

/// The few web services Spindle uses. Nothing about you is sent: only song and album names.
internal static class Web
{
    public static readonly HttpClient Http = Make();

    private static HttpClient Make()
    {
        var c = new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
        c.DefaultRequestHeaders.UserAgent.ParseAdd("Spindle/0.1 (personal desktop app)");
        return c;
    }
}

internal sealed record LyricLine(double T, string Text);

/// Synced lyrics from LRCLIB (lrclib.net), a free open lyrics database.
internal static class Lyrics
{
    private static readonly Dictionary<string, List<LyricLine>?> Cache = new();

    public static async Task<List<LyricLine>?> FindAsync(Track t)
    {
        var key = t.Key;
        if (Cache.TryGetValue(key, out var hit)) return hit;
        List<LyricLine>? result = null;
        try
        {
            var q = $"track_name={E(t.Title)}&artist_name={E(t.Artist)}";
            if (!string.IsNullOrEmpty(t.Album)) q += $"&album_name={E(t.Album)}";
            if (t.Duration > 0) q += $"&duration={Math.Round(t.Duration)}";
            result = await GetAsync($"https://lrclib.net/api/get?{q}");
            if (result == null)
            {
                // fall back to a search, which forgives small differences in the names
                var json = await Web.Http.GetStringAsync($"https://lrclib.net/api/search?track_name={E(t.Title)}&artist_name={E(t.Artist)}");
                using var doc = JsonDocument.Parse(json);
                foreach (var item in doc.RootElement.EnumerateArray())
                {
                    if (item.TryGetProperty("syncedLyrics", out var s) && s.ValueKind == JsonValueKind.String)
                    {
                        var d = item.TryGetProperty("duration", out var dd) && dd.ValueKind == JsonValueKind.Number ? dd.GetDouble() : 0;
                        if (t.Duration > 0 && d > 0 && Math.Abs(d - t.Duration) > 4) continue;
                        result = Parse(s.GetString()!);
                        if (result.Count > 0) break;
                    }
                }
            }
        }
        catch (Exception e) { Log.Write($"lyrics: {e.Message}"); return null; }   // don't cache failures
        if (result is { Count: 0 }) result = null;
        Cache[key] = result;
        return result;
    }

    private static async Task<List<LyricLine>?> GetAsync(string url)
    {
        using var r = await Web.Http.GetAsync(url);
        if (!r.IsSuccessStatusCode) return null;
        using var doc = JsonDocument.Parse(await r.Content.ReadAsStringAsync());
        return doc.RootElement.TryGetProperty("syncedLyrics", out var s) && s.ValueKind == JsonValueKind.String
            ? Parse(s.GetString()!) : null;
    }

    private static readonly Regex Stamp = new(@"\[(\d+):(\d+(?:\.\d+)?)\]");

    public static List<LyricLine> Parse(string lrc)
    {
        var lines = new List<LyricLine>();
        foreach (var raw in lrc.Split('\n'))
        {
            var matches = Stamp.Matches(raw);
            if (matches.Count == 0) continue;
            var text = Stamp.Replace(raw, "").Trim();
            foreach (Match m in matches)
            {
                var t = int.Parse(m.Groups[1].Value) * 60 + double.Parse(m.Groups[2].Value, System.Globalization.CultureInfo.InvariantCulture);
                lines.Add(new LyricLine(t, text));
            }
        }
        return lines.OrderBy(l => l.T).ToList();
    }

    private static string E(string s) => Uri.EscapeDataString(s);
}

/// Real album covers for the wall: Apple's iTunes search first, then MusicBrainz + the Cover Art Archive.
/// Each one is downloaded once and kept in the covers folder.
internal static class Covers
{
    private static readonly SemaphoreSlim OneAtATime = new(1, 1);
    private static DateTime lastMusicBrainz = DateTime.MinValue;

    public static string FileFor(string title, string artist)
    {
        var safe = Regex.Replace($"{artist}-{title}".ToLowerInvariant(), "[^a-z0-9]+", "_").Trim('_');
        if (safe.Length > 80) safe = safe[..80];
        return Path.Combine(Paths.Covers, safe + ".jpg");
    }

    /// The cover's file, downloading it if needed; null if it can't be found.
    public static async Task<string?> GetAsync(string title, string artist)
    {
        var file = FileFor(title, artist);
        if (File.Exists(file)) return file;
        await OneAtATime.WaitAsync();
        try
        {
            if (File.Exists(file)) return file;
            var url = await FromITunesAsync(title, artist) ?? await FromMusicBrainzAsync(title, artist);
            if (url == null) { Log.Write($"no cover for {artist} — {title}"); return null; }
            var bytes = await Web.Http.GetByteArrayAsync(url);
            if (bytes.Length < 1000) return null;
            await File.WriteAllBytesAsync(file, bytes);
            return file;
        }
        catch (Exception e) { Log.Write($"cover {artist} — {title}: {e.Message}"); return null; }
        finally { OneAtATime.Release(); }
    }

    /// Albums for the "Search…" box: (title, artist) pairs.
    public static async Task<List<(string Title, string Artist)>> SearchAsync(string text)
    {
        var list = new List<(string, string)>();
        try
        {
            var json = await Web.Http.GetStringAsync($"https://itunes.apple.com/search?media=music&entity=album&limit=12&term={Uri.EscapeDataString(text)}");
            using var doc = JsonDocument.Parse(json);
            foreach (var r in doc.RootElement.GetProperty("results").EnumerateArray())
            {
                var t = r.TryGetProperty("collectionName", out var c) ? c.GetString() : null;
                var a = r.TryGetProperty("artistName", out var n) ? n.GetString() : null;
                if (t != null && a != null && !list.Contains((t, a))) list.Add((t, a));
            }
        }
        catch (Exception e) { Log.Write($"album search: {e.Message}"); }
        return list;
    }

    private static async Task<string?> FromITunesAsync(string title, string artist)
    {
        try
        {
            var json = await Web.Http.GetStringAsync($"https://itunes.apple.com/search?media=music&entity=album&limit=10&term={Uri.EscapeDataString(artist + " " + title)}");
            using var doc = JsonDocument.Parse(json);
            string? best = null;
            foreach (var r in doc.RootElement.GetProperty("results").EnumerateArray())
            {
                if (!r.TryGetProperty("artworkUrl100", out var art)) continue;
                var name = r.TryGetProperty("collectionName", out var c) ? c.GetString() ?? "" : "";
                var by = r.TryGetProperty("artistName", out var a) ? a.GetString() ?? "" : "";
                var url = art.GetString()!.Replace("100x100bb", "1000x1000bb");
                if (Same(by, artist) && Same(name, title)) return url;
                if (best == null && Same(by, artist)) best = url;
            }
            return best;
        }
        catch (Exception e) { Log.Write($"itunes: {e.Message}"); return null; }
    }

    private static async Task<string?> FromMusicBrainzAsync(string title, string artist)
    {
        try
        {
            // MusicBrainz asks for at most one request a second.
            var wait = lastMusicBrainz.AddSeconds(1.1) - DateTime.Now;
            if (wait > TimeSpan.Zero) await Task.Delay(wait);
            lastMusicBrainz = DateTime.Now;
            var q = Uri.EscapeDataString($"releasegroup:\"{title}\" AND artist:\"{artist}\"");
            var json = await Web.Http.GetStringAsync($"https://musicbrainz.org/ws/2/release-group/?query={q}&limit=3&fmt=json");
            using var doc = JsonDocument.Parse(json);
            foreach (var g in doc.RootElement.GetProperty("release-groups").EnumerateArray())
            {
                var id = g.GetProperty("id").GetString();
                var url = $"https://coverartarchive.org/release-group/{id}/front-1200";
                using var head = await Web.Http.SendAsync(new HttpRequestMessage(HttpMethod.Head, url));
                if (head.IsSuccessStatusCode) return url;
            }
        }
        catch (Exception e) { Log.Write($"musicbrainz: {e.Message}"); }
        return null;
    }

    private static bool Same(string a, string b) => Norm(a) == Norm(b) || Norm(a).StartsWith(Norm(b)) || Norm(b).StartsWith(Norm(a));
    private static string Norm(string s) => Regex.Replace(s.ToLowerInvariant().Replace("&", "and"), "[^a-z0-9]", "");
}
