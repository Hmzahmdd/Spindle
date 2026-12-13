using System;
using System.Collections.Generic;
using System.Text.Json;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Shapes;

namespace Spindle;

/// An invisible window over the desktop icons. It's only "solid" where the scene has something to click
/// (the record, buttons, lamp…), so clicks everywhere else go straight through to the icons.
/// Presses on the solid parts are passed on to the scene.
internal sealed class ClickLayer : Window
{
    private readonly Canvas canvas = new() { Background = Brushes.Transparent };
    // Almost transparent: invisible, but Windows still delivers clicks to it.
    private static readonly Brush Solid = new SolidColorBrush(Color.FromArgb(1, 0, 0, 0));
    private double scale = 1;       // click-layer units per scene (CSS) pixel
    private bool pressed;

    public IntPtr Handle { get; private set; }

    /// phase (down/move/up), x, y in scene pixels, button (0 left, 2 right), alt held
    public event Action<string, double, double, int, bool>? Pointer;

    public ClickLayer()
    {
        WindowStyle = WindowStyle.None;
        AllowsTransparency = true;
        Background = Brushes.Transparent;
        ShowInTaskbar = false;
        ShowActivated = false;
        ResizeMode = ResizeMode.NoResize;
        Title = "Spindle";
        Content = canvas;
        Solid.Freeze();
        Cover();

        SourceInitialized += (_, _) =>
        {
            Handle = new WindowInteropHelper(this).Handle;
            Native.AddExStyle(Handle, Native.WS_EX_NOACTIVATE | Native.WS_EX_TOOLWINDOW, Native.WS_EX_APPWINDOW);
        };

        PreviewMouseDown += (_, e) =>
        {
            if (e.ChangedButton != MouseButton.Left && e.ChangedButton != MouseButton.Right) return;
            var p = e.GetPosition(canvas);
            var button = e.ChangedButton == MouseButton.Right ? 2 : 0;
            Pointer?.Invoke("down", p.X / scale, p.Y / scale, button, Native.AltDown);
            if (button == 0) { pressed = true; canvas.CaptureMouse(); }
            e.Handled = true;
        };
        PreviewMouseMove += (_, e) =>
        {
            if (!pressed) return;
            var p = e.GetPosition(canvas);
            Pointer?.Invoke("move", p.X / scale, p.Y / scale, 0, Native.AltDown);
        };
        PreviewMouseUp += (_, e) =>
        {
            if (e.ChangedButton != MouseButton.Left || !pressed) return;
            pressed = false;
            canvas.ReleaseMouseCapture();
            var p = e.GetPosition(canvas);
            Pointer?.Invoke("up", p.X / scale, p.Y / scale, 0, Native.AltDown);
            e.Handled = true;
        };
        LostMouseCapture += (_, _) =>
        {
            if (!pressed) return;
            pressed = false;
            var p = Mouse.GetPosition(canvas);
            Pointer?.Invoke("up", p.X / scale, p.Y / scale, 0, false);
        };
    }

    /// Cover the main screen (it always starts at 0,0).
    public void Cover()
    {
        Left = 0;
        Top = 0;
        Width = SystemParameters.PrimaryScreenWidth;
        Height = SystemParameters.PrimaryScreenHeight;
    }

    /// Regions from the scene: {regions:[{x,y,w,h,round}], width, height} in CSS pixels.
    public void SetRegions(JsonElement msg)
    {
        if (pressed) return;   // don't move the target under a drag in progress
        var cssWidth = msg.TryGetProperty("width", out var w) ? w.GetDouble() : 0;
        scale = cssWidth > 0 ? ActualWidthOr(Width) / cssWidth : 1;
        canvas.Children.Clear();
        foreach (var r in msg.GetProperty("regions").EnumerateArray())
        {
            double x = r.GetProperty("x").GetDouble() * scale, y = r.GetProperty("y").GetDouble() * scale;
            double rw = r.GetProperty("w").GetDouble() * scale, rh = r.GetProperty("h").GetDouble() * scale;
            Shape shape = r.TryGetProperty("round", out var round) && round.GetBoolean() ? new Ellipse() : new Rectangle();
            shape.Width = Math.Max(rw, 1);
            shape.Height = Math.Max(rh, 1);
            shape.Fill = Solid;
            shape.Cursor = Cursors.Hand;
            Canvas.SetLeft(shape, x);
            Canvas.SetTop(shape, y);
            canvas.Children.Add(shape);
        }
    }

    private double ActualWidthOr(double fallback) => ActualWidth > 0 ? ActualWidth : fallback;
}
