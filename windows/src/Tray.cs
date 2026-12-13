using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using Microsoft.Win32;
using WF = System.Windows.Forms;

namespace Spindle;

/// The icon in the notification area and its menu, which matches the Mac app's menu.
internal sealed class Tray : IDisposable
{
    private readonly Controller app;
    private readonly WF.NotifyIcon icon;
    private readonly WF.ContextMenuStrip menu = new();

    public Tray(Controller app)
    {
        this.app = app;
        icon = new WF.NotifyIcon
        {
            Icon = AppIcon(),
            Text = "Spindle",
            Visible = true,
            ContextMenuStrip = menu,
        };
        menu.Opening += (_, e) => { Build(); e.Cancel = false; };
        icon.MouseClick += (_, e) =>
        {
            if (e.Button == WF.MouseButtons.Left) ShowMenuAtCursor();
        };
        Build();
    }

    private static Icon AppIcon()
    {
        try { return Icon.ExtractAssociatedIcon(Environment.ProcessPath!) ?? SystemIcons.Application; }
        catch { return SystemIcons.Application; }
    }

    public void Dispose()
    {
        icon.Visible = false;
        icon.Dispose();
        menu.Dispose();
    }

    public void ShowMenuAtCursor()
    {
        // NotifyIcon's own way of showing its menu also makes it close when you click elsewhere.
        var show = typeof(WF.NotifyIcon).GetMethod("ShowContextMenu",
            System.Reflection.BindingFlags.Instance | System.Reflection.BindingFlags.NonPublic);
        if (show != null) show.Invoke(icon, null);
        else { Build(); menu.Show(WF.Cursor.Position); Focus(menu); }
    }

    [System.Runtime.InteropServices.DllImport("user32.dll")]
    private static extern bool SetForegroundWindow(IntPtr hwnd);
    private static void Focus(WF.Control c) => SetForegroundWindow(c.Handle);

    /// Right-click on something hanging on the wall.
    public void ShowWallItemMenu(string id)
    {
        var item = app.Store.Wall.FirstOrDefault(w => w.Id == id);
        if (item == null) return;
        var m = new WF.ContextMenuStrip();
        m.Items.Add(new WF.ToolStripMenuItem(item.Label) { Enabled = false });
        m.Items.Add(new WF.ToolStripSeparator());
        m.Items.Add("Take It Down", null, (_, _) => app.Store.RemoveWallItem(id));
        m.Closed += (_, _) => m.BeginInvoke(new Action(m.Dispose));
        m.Show(WF.Cursor.Position);
        Focus(m);
    }

    // ---- Building the menu ----

    private void Build()
    {
        var s = app.Store.Settings;
        menu.Items.Clear();

        var t = app.Player.Current;
        menu.Items.Add(Label(t == null ? "Nothing playing" : $"{t.Title} — {t.Artist}"));
        if (t == null) menu.Items.Add(Label("Play something in Spotify, a browser or any player"));

        var recent = Sub("Recently Played");
        if (app.Store.History.Count == 0) recent.DropDownItems.Add(Label("Nothing yet"));
        foreach (var h in app.Store.History.Take(15))
            recent.DropDownItems.Add(Item($"{h.Title} — {h.Artist}", () => app.Replay(h)));
        if (app.Store.History.Count > 0)
        {
            recent.DropDownItems.Add(new WF.ToolStripSeparator());
            recent.DropDownItems.Add(Item("Clear History", () => app.Store.ClearHistory()));
        }
        menu.Items.Add(recent);
        menu.Items.Add(new WF.ToolStripSeparator());

        menu.Items.Add(Check("Show Lyrics", s.ShowLyrics, () => app.Store.Update(x => x.ShowLyrics = !x.ShowLyrics)));
        menu.Items.Add(Choices("Scene", Catalog.Scenes, s.Scene, k => app.Store.Update(x => x.Scene = k)));

        var bg = Choices("Background", Catalog.Backgrounds.Where(b => b.Key != "custom" || s.CustomImage != null).ToArray(),
                         s.Background, k => app.Store.Update(x => x.Background = k));
        menu.Items.Add(bg);
        menu.Items.Add(Item("Choose Background Image…", ChooseBackground));
        menu.Items.Add(Choices("Turntable", Catalog.Decks, s.Deck, k => app.Store.Update(x => x.Deck = k)));
        menu.Items.Add(new WF.ToolStripSeparator());

        var desk = s.Scene == "desk";
        var lamp = Choices("Lamp", Catalog.Lamps, s.Lamp, k => app.Store.Update(x => x.Lamp = k));
        lamp.Enabled = desk;
        menu.Items.Add(lamp);
        var size = Sub("Lamp Size");
        foreach (var (name, scale) in Catalog.LampSizes)
            size.DropDownItems.Add(Check(name, Math.Abs(s.LampScale - scale) < 0.02, () => app.Store.Update(x => x.LampScale = scale)));
        size.DropDownItems.Add(new WF.ToolStripSeparator());
        size.DropDownItems.Add(Label("Or hold Alt and drag the lamp up or down"));
        size.Enabled = desk;
        menu.Items.Add(size);
        menu.Items.Add(Item("Put the Lamp Back", () => app.Store.Update(x =>
        {
            var d = new Settings();
            x.LampX = d.LampX; x.LampY = d.LampY; x.LampScale = d.LampScale;
        }), desk));

        var cover = Choices("Album Cover", Catalog.CoverModes, s.CoverMode, k => app.Store.Update(x => x.CoverMode = k));
        cover.Enabled = desk;
        menu.Items.Add(cover);
        menu.Items.Add(Item("Put the Album Cover Back", () => app.Store.Update(x =>
        {
            var d = new Settings();
            x.CoverX = d.CoverX; x.CoverY = d.CoverY;
        }), desk));
        menu.Items.Add(Item("Put the History Pile Back", () => app.Store.Update(x =>
        {
            var d = new Settings();
            x.PileX = d.PileX; x.PileY = d.PileY;
        }), desk));
        var deskColour = Choices("Desk", Catalog.Desks, s.Desk, k => app.Store.Update(x => x.Desk = k));
        deskColour.Enabled = desk;
        menu.Items.Add(deskColour);
        var wall = WallMenu();
        wall.Enabled = desk;
        menu.Items.Add(wall);
        menu.Items.Add(new WF.ToolStripSeparator());

        menu.Items.Add(Check("Behind Desktop Icons", s.BehindIcons, () => app.SetBehindIcons(!s.BehindIcons)));
        menu.Items.Add(Check("Launch at Login", LaunchAtLogin, () => LaunchAtLogin = !LaunchAtLogin));
        menu.Items.Add(new WF.ToolStripSeparator());
        menu.Items.Add(Item("Quit Spindle", app.Quit));
    }

    private WF.ToolStripMenuItem WallMenu()
    {
        var wall = Sub("Wall");
        var albums = Sub("Hang an Album Cover");
        foreach (var (title, artist) in Catalog.Albums)
            albums.DropDownItems.Add(Item($"{title} — {artist}", () => app.Store.AddAlbum(title, artist)));
        albums.DropDownItems.Add(new WF.ToolStripSeparator());
        albums.DropDownItems.Add(Item("Search for an Album…", () =>
        {
            using var dlg = new AlbumSearch();
            if (dlg.ShowDialog() == WF.DialogResult.OK && dlg.Picked is { } p) app.Store.AddAlbum(p.Title, p.Artist);
        }));
        wall.DropDownItems.Add(albums);

        var posters = Sub("Hang a Band Poster");
        foreach (var (id, name) in Catalog.Posters)
            posters.DropDownItems.Add(Item(name, () => app.Store.AddPoster(id)));
        wall.DropDownItems.Add(posters);
        wall.DropDownItems.Add(Item("Hang My Own Picture…", () =>
        {
            var path = PickImage("Choose a picture to hang on the wall");
            if (path != null && Controller.ImportPicture(path) is { } name) app.Store.AddPicture(name);
        }));

        if (app.Store.Wall.Count > 0)
        {
            wall.DropDownItems.Add(new WF.ToolStripSeparator());
            var down = Sub("Take Down");
            foreach (var w in app.Store.Wall.AsEnumerable().Reverse())
            {
                var id = w.Id;
                down.DropDownItems.Add(Item(w.Label, () => app.Store.RemoveWallItem(id)));
            }
            wall.DropDownItems.Add(down);
            wall.DropDownItems.Add(Item("Clear the Wall", () => app.Store.ClearWall()));
        }
        wall.DropDownItems.Add(new WF.ToolStripSeparator());
        wall.DropDownItems.Add(Label("Drag things on the wall to move them"));
        return wall;
    }

    private void ChooseBackground()
    {
        var path = PickImage("Choose a background image");
        if (path == null || Controller.ImportPicture(path) is not { } name) return;
        var old = app.Store.Settings.CustomImage;
        app.Store.Update(x => { x.CustomImage = name; x.Background = "custom"; });
        if (old != null && !app.Store.Wall.Any(w => w.Ref == old))
            try { File.Delete(Path.Combine(Paths.Pictures, old)); } catch { }
    }

    private static string? PickImage(string title)
    {
        using var dlg = new WF.OpenFileDialog
        {
            Title = title,
            Filter = "Pictures|*.jpg;*.jpeg;*.png;*.gif;*.webp;*.bmp|All files|*.*",
        };
        return dlg.ShowDialog() == WF.DialogResult.OK ? dlg.FileName : null;
    }

    private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";

    private static bool LaunchAtLogin
    {
        get
        {
            using var k = Registry.CurrentUser.OpenSubKey(RunKey);
            return k?.GetValue("Spindle") != null;
        }
        set
        {
            using var k = Registry.CurrentUser.CreateSubKey(RunKey);
            if (value) k.SetValue("Spindle", $"\"{Environment.ProcessPath}\"");
            else k.DeleteValue("Spindle", false);
        }
    }

    // ---- Little helpers ----

    private static WF.ToolStripMenuItem Label(string text) => new(text) { Enabled = false };
    private static WF.ToolStripMenuItem Sub(string text) => new(text);

    private static WF.ToolStripMenuItem Item(string text, Action action, bool enabled = true)
    {
        var i = new WF.ToolStripMenuItem(text.Length > 70 ? text[..68] + "…" : text) { Enabled = enabled };
        i.Click += (_, _) => Run(action);
        return i;
    }

    private static WF.ToolStripMenuItem Check(string text, bool on, Action action)
    {
        var i = Item(text, action);
        i.Checked = on;
        return i;
    }

    private static WF.ToolStripMenuItem Choices(string text, (string Key, string Name)[] options, string current, Action<string> pick)
    {
        var sub = Sub(text);
        foreach (var (key, name) in options)
            sub.DropDownItems.Add(Check(name, key == current, () => pick(key)));
        return sub;
    }

    private static void Run(Action action)
    {
        try { action(); }
        catch (Exception e) { Log.Write($"menu: {e}"); }
    }
}

/// "Search for an Album…": type a name, pick from what Apple's catalogue finds.
internal sealed class AlbumSearch : WF.Form
{
    private readonly WF.TextBox box = new() { Dock = WF.DockStyle.Top, PlaceholderText = "Album or artist, then press Enter" };
    private readonly WF.ListBox list = new() { Dock = WF.DockStyle.Fill, IntegralHeight = false };
    private readonly WF.Label status = new() { Dock = WF.DockStyle.Bottom, Height = 22, Text = "" };
    private List<(string Title, string Artist)> found = new();

    public (string Title, string Artist)? Picked { get; private set; }

    public AlbumSearch()
    {
        Text = "Hang an Album Cover";
        Width = 460;
        Height = 380;
        StartPosition = WF.FormStartPosition.CenterScreen;
        FormBorderStyle = WF.FormBorderStyle.FixedDialog;
        MaximizeBox = MinimizeBox = false;
        TopMost = true;
        Padding = new WF.Padding(10);
        var hang = new WF.Button { Text = "Hang It", Dock = WF.DockStyle.Bottom, Height = 32, Enabled = false };
        Controls.Add(list);
        Controls.Add(box);
        Controls.Add(status);
        Controls.Add(hang);

        box.KeyDown += async (_, e) =>
        {
            if (e.KeyCode != WF.Keys.Enter || string.IsNullOrWhiteSpace(box.Text)) return;
            e.SuppressKeyPress = true;
            status.Text = "Searching…";
            found = await Covers.SearchAsync(box.Text.Trim());
            list.Items.Clear();
            foreach (var (t, a) in found) list.Items.Add($"{t} — {a}");
            status.Text = found.Count == 0 ? "Nothing found. Try other words." : "";
            if (found.Count > 0) list.SelectedIndex = 0;
        };
        list.SelectedIndexChanged += (_, _) => hang.Enabled = list.SelectedIndex >= 0;
        void Done()
        {
            if (list.SelectedIndex < 0) return;
            Picked = found[list.SelectedIndex];
            DialogResult = WF.DialogResult.OK;
        }
        hang.Click += (_, _) => Done();
        list.DoubleClick += (_, _) => Done();
    }
}
