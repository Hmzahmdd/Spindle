using System;
using System.IO;

namespace Spindle;

/// Where Spindle keeps its files: %APPDATA%\Spindle (or %SPINDLE_DATA_DIR% for test runs).
internal static class Paths
{
    public static readonly string Data = Init();
    public static string Web => Path.Combine(AppContext.BaseDirectory, "web");
    public static string WebViewData => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Spindle", "WebView2");

    public static string Settings => Path.Combine(Data, "settings.json");
    public static string Wall => Path.Combine(Data, "wall.json");
    public static string History => Path.Combine(Data, "history.json");
    public static string Covers => Path.Combine(Data, "covers");
    public static string Art => Path.Combine(Data, "art");
    public static string Pictures => Path.Combine(Data, "pictures");
    public static string NowPlaying => Path.Combine(Data, "nowplaying");
    public static string Wallpaper => Path.Combine(Data, "wallpaper");

    /// The scene reads files from the data folder through this made-up address.
    public const string DataHost = "spindle.data";
    public const string AppHost = "spindle.app";

    public static string Url(string fullPath)
    {
        var rel = Path.GetRelativePath(Data, fullPath).Replace('\\', '/');
        return $"https://{DataHost}/{Uri.EscapeDataString(rel).Replace("%2F", "/")}";
    }

    private static string Init()
    {
        var custom = Environment.GetEnvironmentVariable("SPINDLE_DATA_DIR");
        var dir = string.IsNullOrEmpty(custom)
            ? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Spindle")
            : custom;
        foreach (var d in new[] { dir, Path.Combine(dir, "covers"), Path.Combine(dir, "art"), Path.Combine(dir, "pictures"),
                                  Path.Combine(dir, "nowplaying"), Path.Combine(dir, "wallpaper") })
            Directory.CreateDirectory(d);
        return dir;
    }
}

/// A small log file next to the settings, for tracking down problems.
internal static class Log
{
    private static readonly object Gate = new();
    private static string File => Path.Combine(Paths.Data, "spindle.log");

    public static void Write(string message)
    {
        try
        {
            lock (Gate)
            {
                var info = new FileInfo(File);
                if (info.Exists && info.Length > 512 * 1024) info.Delete();
                System.IO.File.AppendAllText(File, $"{DateTime.Now:yyyy-MM-dd HH:mm:ss}  {message}{Environment.NewLine}");
            }
        }
        catch { /* logging must never break the app */ }
    }
}
