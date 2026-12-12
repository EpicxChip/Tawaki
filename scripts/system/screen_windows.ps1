# Tawaki screen helper for Windows.
# Lists the windows that can be shared, and takes pictures of one screen
# area or one window at a steady rate. The app reads the newest picture.
#
#   -List FILE          write the open windows to FILE, then stop
#   -Dir DIR            write frame.jpg, stamp and error here; read stop here
#   -Width 1280         widest picture
#   -Fps 30             pictures a second
#   -Quality 70         JPEG quality, 0 is smallest and 100 is best
#   -Parent 1234        stop when this process (the app) is gone
#   -Target rect:0,0,1920,1080     share that part of the screen
#   -Target window:123456          share that window

param(
    [string]$Dir = "",
    [int]$Width = 1280,
    [int]$Fps = 30,
    [int]$Quality = 70,
    [int]$Parent = 0,
    [string]$Target = "",
    [string]$List = ""
)

$ErrorActionPreference = "Stop"

$code = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public static class TawakiScreen
{
    private delegate bool EnumProc(IntPtr window, IntPtr data);

    [StructLayout(LayoutKind.Sequential)]
    private struct RECT
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    [DllImport("user32.dll")] private static extern bool EnumWindows(EnumProc callback, IntPtr data);
    [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr window);
    [DllImport("user32.dll")] private static extern bool IsWindow(IntPtr window);
    [DllImport("user32.dll")] private static extern int GetWindowLong(IntPtr window, int index);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetWindowText(IntPtr window, StringBuilder text, int size);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetWindowTextLength(IntPtr window);
    [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr window, out uint id);
    [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr window, out RECT rect);
    [DllImport("user32.dll")] private static extern bool PrintWindow(IntPtr window, IntPtr dc, uint flags);
    [DllImport("dwmapi.dll")] private static extern int DwmGetWindowAttribute(IntPtr window, int attribute, out int value, int size);
    [DllImport("user32.dll")] private static extern IntPtr GetDC(IntPtr hwnd);
    [DllImport("user32.dll")] private static extern int ReleaseDC(IntPtr hwnd, IntPtr dc);
    [DllImport("user32.dll")] private static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] private static extern int GetSystemMetrics(int index);
    [DllImport("gdi32.dll")] private static extern int SetStretchBltMode(IntPtr dc, int mode);
    [DllImport("gdi32.dll")] private static extern bool SetBrushOrgEx(IntPtr dc, int x, int y, IntPtr old);
    [DllImport("gdi32.dll")] private static extern bool StretchBlt(IntPtr dst, int x, int y, int w, int h,
        IntPtr src, int sx, int sy, int sw, int sh, int rop);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool MoveFileEx(string oldPath, string newPath, int flags);

    private const int SRCCOPY = 0x00CC0020;
    private const int HALFTONE = 4;
    private const int MOVEFILE_REPLACE = 1;
    private const int MOVEFILE_WRITE = 8;
    private const int TOOLWINDOW = 0x00000080;

    public static void List(string path)
    {
        try { SetProcessDPIAware(); } catch (Exception) { }
        List<string> lines = new List<string>();
        EnumWindows(delegate(IntPtr window, IntPtr data)
        {
            if (!IsWindowVisible(window)) { return true; }
            if ((GetWindowLong(window, -20) & TOOLWINDOW) != 0) { return true; }
            int hidden = 0;
            try
            {
                if (DwmGetWindowAttribute(window, 14, out hidden, 4) == 0 && hidden != 0) { return true; }
            }
            catch (Exception) { }
            int length = GetWindowTextLength(window);
            if (length <= 0) { return true; }
            StringBuilder title = new StringBuilder(length + 2);
            GetWindowText(window, title, title.Capacity);
            string text = title.ToString().Trim();
            if (text.Length == 0) { return true; }
            uint id;
            GetWindowThreadProcessId(window, out id);
            string name = "";
            try { name = Process.GetProcessById((int)id).ProcessName; } catch (Exception) { }
            lines.Add("window\t" + window.ToInt64().ToString() + "\t" + text + "\t" + name);
            return true;
        }, IntPtr.Zero);
        File.WriteAllLines(path, lines.ToArray());
    }

    public static void Run(string dir, int maxWidth, int fps, int quality, int parent, string target)
    {
        try { SetProcessDPIAware(); } catch (Exception) { }
        string frame = Path.Combine(dir, "frame.jpg");
        string stamp = Path.Combine(dir, "stamp");
        string stop = Path.Combine(dir, "stop");

        // A window handle, or a part of the screen.
        IntPtr chosen = IntPtr.Zero;
        int rectX = 0;
        int rectY = 0;
        int rectW = 0;
        int rectH = 0;
        if (target == null || target.Length == 0) { Fail(dir, "No screen was chosen."); return; }
        if (target.StartsWith("window:"))
        {
            long handle;
            if (!long.TryParse(target.Substring(7), out handle) || handle == 0)
            {
                Fail(dir, "That window is not known.");
                return;
            }
            chosen = new IntPtr(handle);
        }
        else
        {
            string area = target.StartsWith("rect:") ? target.Substring(5) : target;
            string[] parts = area.Split(',');
            if (parts.Length < 4) { Fail(dir, "The screen area is wrong."); return; }
            try
            {
                rectX = int.Parse(parts[0]);
                rectY = int.Parse(parts[1]);
                rectW = int.Parse(parts[2]);
                rectH = int.Parse(parts[3]);
            }
            catch (Exception) { Fail(dir, "The screen area is wrong."); return; }
            if (rectW < 2 || rectH < 2) { Fail(dir, "Windows gave no screen size."); return; }
        }

        ImageCodecInfo jpeg = null;
        ImageCodecInfo[] codecs = ImageCodecInfo.GetImageEncoders();
        for (int i = 0; i < codecs.Length; i++)
        {
            if (codecs[i].FormatID == ImageFormat.Jpeg.Guid) { jpeg = codecs[i]; }
        }
        if (jpeg == null) { Fail(dir, "Windows has no JPEG encoder."); return; }
        EncoderParameters options = new EncoderParameters(1);
        options.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, (long)quality);
        int wait = Math.Max(1, 1000 / Math.Max(1, fps));
        int count = 0;
        int lost = 0;
        Stopwatch clock = new Stopwatch();
        while (!File.Exists(stop))
        {
            clock.Restart();
            if (parent > 0 && (count % 60) == 0)
            {
                try { Process.GetProcessById(parent); }
                catch (Exception) { return; }
            }
            try
            {
                byte[] data;
                if (chosen != IntPtr.Zero)
                {
                    if (!IsWindow(chosen)) { Fail(dir, "The window is gone."); return; }
                    data = CaptureWindow(chosen, maxWidth, jpeg, options);
                }
                else
                {
                    data = CaptureRect(rectX, rectY, rectW, rectH, maxWidth, jpeg, options);
                }
                if (Replace(frame, data))
                {
                    count++;
                    lost = 0;
                    Replace(stamp, Encoding.UTF8.GetBytes(count.ToString()));
                }
                else
                {
                    // The app was reading the file. The next picture tries again.
                    lost++;
                    if (lost > 120) { Fail(dir, "The app did not read the pictures."); return; }
                }
            }
            catch (Exception problem)
            {
                Fail(dir, "The screen could not be captured. " + problem.Message);
                return;
            }
            int rest = wait - (int)clock.ElapsedMilliseconds;
            if (rest > 0) { Thread.Sleep(rest); }
        }
    }

    private static byte[] CaptureRect(int x, int y, int width, int height, int maxWidth,
        ImageCodecInfo jpeg, EncoderParameters options)
    {
        int smallWidth = Math.Min(width, maxWidth);
        int smallHeight = Math.Max(2, (int)Math.Round((double)height * smallWidth / width));
        IntPtr screen = GetDC(IntPtr.Zero);
        if (screen == IntPtr.Zero) { throw new Exception("Windows did not give the screen."); }
        try
        {
            using (Bitmap image = new Bitmap(smallWidth, smallHeight, PixelFormat.Format24bppRgb))
            {
                using (Graphics canvas = Graphics.FromImage(image))
                {
                    IntPtr dc = canvas.GetHdc();
                    try
                    {
                        // One copy from the screen, already at the size we send.
                        SetStretchBltMode(dc, HALFTONE);
                        SetBrushOrgEx(dc, 0, 0, IntPtr.Zero);
                        if (!StretchBlt(dc, 0, 0, smallWidth, smallHeight, screen, x, y, width, height, SRCCOPY))
                        {
                            throw new Exception("Windows did not copy the screen.");
                        }
                    }
                    finally { canvas.ReleaseHdc(dc); }
                }
                return ToJpeg(image, jpeg, options);
            }
        }
        finally { ReleaseDC(IntPtr.Zero, screen); }
    }

    private static byte[] CaptureWindow(IntPtr window, int maxWidth, ImageCodecInfo jpeg, EncoderParameters options)
    {
        RECT area;
        if (!GetWindowRect(window, out area)) { throw new Exception("Windows did not give the window size."); }
        int width = Math.Max(2, area.Right - area.Left);
        int height = Math.Max(2, area.Bottom - area.Top);
        int smallWidth = Math.Min(width, maxWidth);
        int smallHeight = Math.Max(2, (int)Math.Round((double)height * smallWidth / width));
        using (Bitmap full = new Bitmap(width, height, PixelFormat.Format24bppRgb))
        {
            bool printed;
            using (Graphics canvas = Graphics.FromImage(full))
            {
                IntPtr dc = canvas.GetHdc();
                try { printed = PrintWindow(window, dc, 2); }
                finally { canvas.ReleaseHdc(dc); }
            }
            using (Bitmap small = new Bitmap(smallWidth, smallHeight, PixelFormat.Format24bppRgb))
            {
                using (Graphics canvas = Graphics.FromImage(small))
                {
                    if (printed)
                    {
                        canvas.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBilinear;
                        canvas.DrawImage(full, 0, 0, smallWidth, smallHeight);
                    }
                    else
                    {
                        // Some windows do not draw themselves for a copy.
                        // Take what is on the screen at their place.
                        IntPtr screen = GetDC(IntPtr.Zero);
                        if (screen == IntPtr.Zero) { throw new Exception("Windows did not give the screen."); }
                        try
                        {
                            IntPtr dc = canvas.GetHdc();
                            try
                            {
                                SetStretchBltMode(dc, HALFTONE);
                                SetBrushOrgEx(dc, 0, 0, IntPtr.Zero);
                                if (!StretchBlt(dc, 0, 0, smallWidth, smallHeight, screen,
                                    area.Left, area.Top, width, height, SRCCOPY))
                                {
                                    throw new Exception("Windows did not copy the window.");
                                }
                            }
                            finally { canvas.ReleaseHdc(dc); }
                        }
                        finally { ReleaseDC(IntPtr.Zero, screen); }
                    }
                }
                return ToJpeg(small, jpeg, options);
            }
        }
    }

    private static byte[] ToJpeg(Bitmap image, ImageCodecInfo jpeg, EncoderParameters options)
    {
        using (MemoryStream buffer = new MemoryStream())
        {
            image.Save(buffer, jpeg, options);
            return buffer.ToArray();
        }
    }

    private static bool Replace(string path, byte[] data)
    {
        string part = path + ".new";
        File.WriteAllBytes(part, data);
        if (MoveFileEx(part, path, MOVEFILE_REPLACE | MOVEFILE_WRITE)) { return true; }
        try { File.Delete(part); } catch (Exception) { }
        return false;
    }

    private static void Fail(string dir, string text)
    {
        try { File.WriteAllText(Path.Combine(dir, "error"), text); } catch (Exception) { }
    }
}
'@

if ($List -ne "") {
    try {
        Add-Type -TypeDefinition $code -ReferencedAssemblies 'System', 'System.Drawing'
        [TawakiScreen]::List($List)
        exit 0
    }
    catch {
        try { [System.IO.File]::WriteAllText($List, "") } catch { }
        exit 1
    }
}

if ($Dir -eq "") { exit 2 }

try
{
    Add-Type -TypeDefinition $code -ReferencedAssemblies 'System', 'System.Drawing'
}
catch
{
    $reason = "The screen helper failed: " + $_.Exception.Message
    try { [System.IO.File]::WriteAllText((Join-Path $Dir "error"), $reason) } catch { }
    exit 1
}

try
{
    [TawakiScreen]::Run($Dir, $Width, $Fps, $Quality, $Parent, $Target)
}
catch
{
    $reason = "The screen helper failed: " + $_.Exception.Message
    try { [System.IO.File]::WriteAllText((Join-Path $Dir "error"), $reason) } catch { }
    exit 1
}
