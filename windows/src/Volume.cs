using System;
using System.Runtime.InteropServices;

namespace Spindle;

/// The speakers' master volume, through Windows' Core Audio.
internal static class Volume
{
    private static IAudioEndpointVolume? endpoint;

    private static IAudioEndpointVolume? Endpoint()
    {
        if (endpoint != null) return endpoint;
        try
        {
            var enumerator = (IMMDeviceEnumerator)new MMDeviceEnumerator();
            Check(enumerator.GetDefaultAudioEndpoint(0 /* render */, 1 /* multimedia */, out var device));
            var iid = typeof(IAudioEndpointVolume).GUID;
            Check(device.Activate(ref iid, 23 /* CLSCTX_ALL */, IntPtr.Zero, out var o));
            endpoint = (IAudioEndpointVolume)o;
        }
        catch (Exception e) { Log.Write($"volume: {e.Message}"); }
        return endpoint;
    }

    /// 0–100, or null if it can't be read.
    public static double? Get()
    {
        try
        {
            var ep = Endpoint();
            if (ep == null) return null;
            Check(ep.GetMasterVolumeLevelScalar(out var level));
            return Math.Round(level * 100);
        }
        catch { endpoint = null; return null; }
    }

    public static void Set(double percent)
    {
        try
        {
            var ep = Endpoint();
            if (ep == null) return;
            var ctx = Guid.Empty;
            Check(ep.SetMasterVolumeLevelScalar((float)Math.Clamp(percent / 100, 0, 1), ref ctx));
        }
        catch (Exception e) { endpoint = null; Log.Write($"set volume: {e.Message}"); }
    }

    private static void Check(int hr) { if (hr != 0) Marshal.ThrowExceptionForHR(hr); }

    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    private class MMDeviceEnumerator { }

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDeviceEnumerator
    {
        [PreserveSig] int EnumAudioEndpoints(int dataFlow, int stateMask, out IntPtr devices);
        [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDevice
    {
        [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object iface);
    }

    [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IAudioEndpointVolume
    {
        [PreserveSig] int RegisterControlChangeNotify(IntPtr notify);
        [PreserveSig] int UnregisterControlChangeNotify(IntPtr notify);
        [PreserveSig] int GetChannelCount(out uint count);
        [PreserveSig] int SetMasterVolumeLevel(float db, ref Guid context);
        [PreserveSig] int SetMasterVolumeLevelScalar(float level, ref Guid context);
        [PreserveSig] int GetMasterVolumeLevel(out float db);
        [PreserveSig] int GetMasterVolumeLevelScalar(out float level);
    }
}
