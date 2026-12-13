using System;

namespace Spindle;

/// Finds the windows Explorer uses to draw the desktop, so the scene can sit behind the icons.
internal static class Desktop
{
    /// The top-level window that holds the desktop icons (Progman, or a WorkerW on older Windows).
    public static IntPtr IconsWindow()
    {
        IntPtr found = IntPtr.Zero;
        Native.EnumWindows((top, _) =>
        {
            if (Native.FindWindowEx(top, IntPtr.Zero, "SHELLDLL_DefView", null) != IntPtr.Zero)
            {
                found = top;
                return false;
            }
            return true;
        }, IntPtr.Zero);
        return found != IntPtr.Zero ? found : Native.FindWindow("Progman", null);
    }

    /// The window just behind the icons that wallpaper apps draw into, or zero if there isn't one.
    public static IntPtr WallpaperWindow()
    {
        var progman = Native.FindWindow("Progman", null);
        if (progman == IntPtr.Zero) return IntPtr.Zero;

        // Ask Explorer to make the WorkerW that sits between the wallpaper and the icons.
        Native.SendMessageTimeout(progman, 0x052C, new IntPtr(0xD), new IntPtr(0x1), 0, 1000, out _);
        Native.SendMessageTimeout(progman, 0x052C, IntPtr.Zero, IntPtr.Zero, 0, 1000, out _);

        // Windows 11 24H2 and later: the WorkerW is a child of Progman.
        var child = Native.FindWindowEx(progman, IntPtr.Zero, "WorkerW", null);
        if (child != IntPtr.Zero) return child;

        // Earlier Windows: it's the top-level WorkerW right after the one holding the icons.
        IntPtr worker = IntPtr.Zero;
        Native.EnumWindows((top, _) =>
        {
            if (Native.FindWindowEx(top, IntPtr.Zero, "SHELLDLL_DefView", null) != IntPtr.Zero)
            {
                worker = Native.FindWindowEx(IntPtr.Zero, top, "WorkerW", null);
                return false;
            }
            return true;
        }, IntPtr.Zero);
        return worker;
    }

    private static bool IsTopmost(IntPtr hwnd) =>
        (Native.GetWindowLongPtr(hwnd, Native.GWL_EXSTYLE).ToInt64() & 0x8 /* WS_EX_TOPMOST */) != 0;

    /// Keeps `window` directly above `below` in the stack, under every app window.
    /// Returns true if it had to move it.
    public static bool KeepJustAbove(IntPtr window, IntPtr below)
    {
        if (window == IntPtr.Zero || below == IntPtr.Zero) return false;
        var above = Native.GetWindow(below, Native.GW_HWNDPREV);
        if (above == window) return false;
        // Nothing (or only always-on-top windows like the taskbar) is above it: go to the top of the normal windows.
        var after = above == IntPtr.Zero || IsTopmost(above) ? Native.HWND_TOP : above;
        if (after == Native.HWND_TOP)
        {
            // already right under the always-on-top windows, with `below` next?
            if (Native.GetWindow(window, 2 /* GW_HWNDNEXT */) == below) return false;
        }
        Native.SetWindowPos(window, after, 0, 0, 0, 0,
            Native.SWP_NOMOVE | Native.SWP_NOSIZE | Native.SWP_NOACTIVATE | Native.SWP_NOOWNERZORDER);
        return true;
    }
}
