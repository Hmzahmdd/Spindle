using System;
using System.IO;
using System.Reflection;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using WF = System.Windows.Forms;

namespace Spindle;

/// The borderless window that shows the scene. It's tucked behind the desktop icons when it can be
/// (into the same window wallpaper apps use); otherwise it sits just above the desktop.
internal sealed class SceneWindow : WF.Form
{
    private readonly WebView2 view = new() { Dock = WF.DockStyle.Fill, DefaultBackgroundColor = System.Drawing.Color.Black };
    private IntPtr wallpaperWindow;
    private bool ready;
    public bool BehindIcons { get; private set; }

    public event Action<JsonElement>? Message;
    public event Action? Ready;

    public SceneWindow()
    {
        FormBorderStyle = WF.FormBorderStyle.None;
        ShowInTaskbar = false;
        StartPosition = WF.FormStartPosition.Manual;
        AutoScaleMode = WF.AutoScaleMode.None;
        BackColor = System.Drawing.Color.Black;
        Text = "Spindle";
        Controls.Add(view);
    }

    protected override WF.CreateParams CreateParams
    {
        get
        {
            var cp = base.CreateParams;
            cp.ExStyle |= (int)(Native.WS_EX_TOOLWINDOW | Native.WS_EX_NOACTIVATE);   // no taskbar button, never takes focus
            return cp;
        }
    }

    protected override bool ShowWithoutActivation => true;

    public async Task StartAsync()
    {
        var web = ExtractWeb();
        var env = await CoreWebView2Environment.CreateAsync(null, Paths.WebViewData,
            new CoreWebView2EnvironmentOptions("--autoplay-policy=no-user-gesture-required"));
        await view.EnsureCoreWebView2Async(env);
        var core = view.CoreWebView2;
        core.Settings.AreDefaultContextMenusEnabled = false;
        core.Settings.AreDevToolsEnabled = Environment.GetEnvironmentVariable("SPINDLE_DEVTOOLS") == "1";
        core.Settings.IsZoomControlEnabled = false;
        core.Settings.IsStatusBarEnabled = false;
        core.Settings.AreBrowserAcceleratorKeysEnabled = false;
        core.SetVirtualHostNameToFolderMapping(Paths.AppHost, web, CoreWebView2HostResourceAccessKind.Allow);
        core.SetVirtualHostNameToFolderMapping(Paths.DataHost, Paths.Data, CoreWebView2HostResourceAccessKind.Allow);
        core.NewWindowRequested += (_, e) => e.Handled = true;
        core.NavigationStarting += (_, e) =>
        {
            if (!e.Uri.StartsWith($"https://{Paths.AppHost}/")) e.Cancel = true;   // the scene never leaves its own page
        };
        core.WebMessageReceived += (_, e) =>
        {
            try
            {
                using var doc = JsonDocument.Parse(e.WebMessageAsJson);
                var msg = doc.RootElement.Clone();
                if (msg.TryGetProperty("type", out var t) && t.GetString() == "ready")
                {
                    ready = true;
                    Ready?.Invoke();
                }
                Message?.Invoke(msg);
            }
            catch (Exception ex) { Log.Write($"scene message: {ex.Message}"); }
        };
        core.ProcessFailed += (_, e) =>
        {
            Log.Write($"scene process failed: {e.ProcessFailedKind}; reloading");
            ready = false;
            try { core.Reload(); } catch { }
        };
        core.Navigate($"https://{Paths.AppHost}/index.html");
    }

    public void Send(object message)
    {
        if (!ready || view.CoreWebView2 == null) return;
        try { view.CoreWebView2.PostWebMessageAsJson(JsonSerializer.Serialize(message, Json.Options)); }
        catch (Exception e) { Log.Write($"send to scene: {e.Message}"); }
    }

    /// Puts the window where it belongs: behind the icons if asked and possible, covering the main screen.
    public void Place(bool behindIcons)
    {
        var screen = WF.Screen.PrimaryScreen!.Bounds;
        if (behindIcons)
        {
            var target = Desktop.WallpaperWindow();
            if (target != IntPtr.Zero)
            {
                if (Native.GetParent(Handle) != target)
                {
                    var style = Native.GetWindowLongPtr(Handle, Native.GWL_STYLE).ToInt64();
                    Native.SetWindowLongPtr(Handle, Native.GWL_STYLE, new IntPtr((style | Native.WS_CHILD) & ~Native.WS_POPUP));
                    Native.SetParent(Handle, target);
                }
                wallpaperWindow = target;
                var p = new Native.POINT { X = screen.Left, Y = screen.Top };
                Native.ScreenToClient(target, ref p);
                Native.SetWindowPos(Handle, IntPtr.Zero, p.X, p.Y, screen.Width, screen.Height,
                    Native.SWP_NOZORDER | Native.SWP_NOACTIVATE | Native.SWP_SHOWWINDOW);
                BehindIcons = true;
                return;
            }
            Log.Write("couldn't find the window behind the desktop icons; drawing over them instead");
        }
        if (Native.GetParent(Handle) != IntPtr.Zero)
        {
            Native.SetParent(Handle, IntPtr.Zero);
            var style = Native.GetWindowLongPtr(Handle, Native.GWL_STYLE).ToInt64();
            Native.SetWindowLongPtr(Handle, Native.GWL_STYLE, new IntPtr((style & ~Native.WS_CHILD) | Native.WS_POPUP));
        }
        wallpaperWindow = IntPtr.Zero;
        Native.SetWindowPos(Handle, Native.HWND_BOTTOM, screen.Left, screen.Top, screen.Width, screen.Height,
            Native.SWP_NOACTIVATE | Native.SWP_SHOWWINDOW);
        BehindIcons = false;
    }

    /// True if Explorer restarted or the desktop window went away, so Place must run again.
    public bool Gone => IsDisposed || !Native.IsWindow(hwnd);
    private IntPtr hwnd;
    protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); hwnd = Handle; }

    public bool LostItsPlace =>
        BehindIcons && (!Native.IsWindow(wallpaperWindow) || Native.GetParent(Handle) != wallpaperWindow);

    /// The scene's files are built into Spindle.exe; copy them out where WebView2 can read them.
    private static string ExtractWeb()
    {
        var dir = Path.Combine(Path.GetDirectoryName(Paths.WebViewData)!, "web");
        Directory.CreateDirectory(dir);
        var asm = Assembly.GetExecutingAssembly();
        foreach (var name in asm.GetManifestResourceNames())
        {
            var clean = name.Replace('\\', '/');
            if (!clean.StartsWith("web/")) continue;
            var path = Path.Combine(dir, clean["web/".Length..].Replace('/', Path.DirectorySeparatorChar));
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            using var input = asm.GetManifestResourceStream(name)!;
            using var output = File.Create(path);
            input.CopyTo(output);
        }
        return dir;
    }
}
