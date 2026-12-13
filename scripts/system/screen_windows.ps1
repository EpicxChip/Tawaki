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
#
# A window in front of the others is copied from the screen, so pictures that
# the graphics card draws (a game, a video) come out right. A window behind
# another is copied by the window itself. The mouse pointer is drawn on the
# picture, so the other person sees what is pointed at.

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

    [StructLayout(LayoutKind.Sequential)]
    private struct POINT
    {
        public int X;
        public int Y;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct CURSORINFO
    {
        public int Size;
        public int Flags;
        public IntPtr Cursor;
        public POINT Position;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct ICONINFO
    {
        public bool Icon;
        public int XHotspot;
        public int YHotspot;
        public IntPtr Mask;
        public IntPtr Color;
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
    [DllImport("dwmapi.dll", EntryPoint = "DwmGetWindowAttribute")]
    private static extern int DwmGetRect(IntPtr window, int attribute, out RECT rect, int size);
    [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] private static extern bool IsIconic(IntPtr window);
    [DllImport("user32.dll")] private static extern bool GetCursorInfo(ref CURSORINFO info);
    [DllImport("user32.dll")] private static extern bool GetIconInfo(IntPtr cursor, out ICONINFO info);
    [DllImport("user32.dll")] private static extern bool DrawIconEx(IntPtr dc, int x, int y, IntPtr icon,
        int width, int height, int step, IntPtr brush, int flags);
    [DllImport("gdi32.dll")] private static extern bool DeleteObject(IntPtr handle);

    private const int SRCCOPY = 0x00CC0020;
    private const int DWMWA_EXTENDED_FRAME_BOUNDS = 9;
    private const int CURSOR_SHOWING = 1;
    private const int DI_NORMAL = 3;
    private const int SM_CXCURSOR = 13;
    private const int SM_CYCURSOR = 14;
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
                DrawPointer(image, x, y, width, height);
                return ToJpeg(image, jpeg, options);
            }
        }
        finally { ReleaseDC(IntPtr.Zero, screen); }
    }

    private static byte[] CaptureWindow(IntPtr window, int maxWidth, ImageCodecInfo jpeg, EncoderParameters options)
    {
        RECT area;
        if (!VisibleRect(window, out area)) { throw new Exception("Windows did not give the window size."); }
        int width = Math.Max(2, area.Right - area.Left);
        int height = Math.Max(2, area.Bottom - area.Top);
        int smallWidth = Math.Min(width, maxWidth);
        int smallHeight = Math.Max(2, (int)Math.Round((double)height * smallWidth / width));
        bool minimized = IsIconic(window);
        // A window in front of the others can be copied from the screen. That
        // copy has the pictures of the graphics card, and the pointer. A copy
        // of the window itself is often black for those windows.
        bool fromScreen = !minimized && GetForegroundWindow() == window;
        bool printed = false;
        using (Bitmap small = new Bitmap(smallWidth, smallHeight, PixelFormat.Format24bppRgb))
        {
            using (Graphics canvas = Graphics.FromImage(small))
            {
                canvas.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBilinear;
                if (!fromScreen)
                {
                    RECT whole;
                    if (!GetWindowRect(window, out whole)) { throw new Exception("Windows did not give the window size."); }
                    int fullWidth = Math.Max(2, whole.Right - whole.Left);
                    int fullHeight = Math.Max(2, whole.Bottom - whole.Top);
                    using (Bitmap full = new Bitmap(fullWidth, fullHeight, PixelFormat.Format24bppRgb))
                    {
                        using (Graphics copy = Graphics.FromImage(full))
                        {
                            IntPtr dc = copy.GetHdc();
                            try { printed = PrintWindow(window, dc, 2); }
                            finally { copy.ReleaseHdc(dc); }
                            if (!printed)
                            {
                                // Some windows only draw for the old call.
                                IntPtr again = copy.GetHdc();
                                try { printed = PrintWindow(window, again, 0); }
                                finally { copy.ReleaseHdc(again); }
                            }
                        }
                        // A window on the graphics card can answer with a black
                        // picture, so look at the picture before using it.
                        if (printed && !IsBlank(full))
                        {
                            canvas.DrawImage(full, 0, 0, smallWidth, smallHeight);
                        }
                        else
                        {
                            printed = false;
                        }
                    }
                }
                if (!printed && !minimized)
                {
                    // The window draws nothing for a copy, or it is covered.
                    // Take what is on the screen at its place.
                    CopyScreen(canvas, area.Left, area.Top, width, height, smallWidth, smallHeight);
                }
            }
            if (!minimized && (fromScreen || !printed))
            {
                // The pointer is part of a screen picture, not of a window copy.
                DrawPointer(small, area.Left, area.Top, width, height);
            }
            return ToJpeg(small, jpeg, options);
        }
    }

    /// The part of the window that the user sees, without the invisible border.
    private static bool VisibleRect(IntPtr window, out RECT rect)
    {
        rect = new RECT();
        try
        {
            if (DwmGetRect(window, DWMWA_EXTENDED_FRAME_BOUNDS, out rect, Marshal.SizeOf(typeof(RECT))) == 0)
            {
                if (rect.Right > rect.Left && rect.Bottom > rect.Top) { return true; }
            }
        }
        catch (Exception) { }
        return GetWindowRect(window, out rect);
    }

    /// True when every tested spot is black, as a graphics-card window gives
    /// when it has nothing to draw for a copy.
    private static bool IsBlank(Bitmap image)
    {
        // The middle of the window. The frame and the title bar can still
        // hold a color when the picture inside is black.
        int left = Math.Min(image.Width - 1, image.Width / 10);
        int top = Math.Min(image.Height - 1, image.Height / 10);
        int right = image.Width - left;
        int bottom = image.Height - top;
        int stepX = Math.Max(1, (right - left) / 14);
        int stepY = Math.Max(1, (bottom - top) / 9);
        for (int y = top; y < bottom; y += stepY)
        {
            for (int x = left; x < right; x += stepX)
            {
                Color spot = image.GetPixel(x, y);
                if (spot.R > 8 || spot.G > 8 || spot.B > 8) { return false; }
            }
        }
        return true;
    }

    /// Copy a part of the screen into the picture.
    private static void CopyScreen(Graphics canvas, int x, int y, int width, int height,
        int smallWidth, int smallHeight)
    {
        IntPtr screen = GetDC(IntPtr.Zero);
        if (screen == IntPtr.Zero) { throw new Exception("Windows did not give the screen."); }
        try
        {
            IntPtr dc = canvas.GetHdc();
            try
            {
                SetStretchBltMode(dc, HALFTONE);
                SetBrushOrgEx(dc, 0, 0, IntPtr.Zero);
                if (!StretchBlt(dc, 0, 0, smallWidth, smallHeight, screen, x, y, width, height, SRCCOPY))
                {
                    throw new Exception("Windows did not copy the screen.");
                }
            }
            finally { canvas.ReleaseHdc(dc); }
        }
        finally { ReleaseDC(IntPtr.Zero, screen); }
    }

    /// Draw the mouse pointer on the picture, when it is over the shared area.
    private static void DrawPointer(Bitmap image, int originX, int originY, int width, int height)
    {
        CURSORINFO info = new CURSORINFO();
        info.Size = Marshal.SizeOf(typeof(CURSORINFO));
        if (!GetCursorInfo(ref info) || info.Cursor == IntPtr.Zero) { return; }
        if ((info.Flags & CURSOR_SHOWING) == 0) { return; }
        int x = info.Position.X - originX;
        int y = info.Position.Y - originY;
        if (x < 0 || y < 0 || x >= width || y >= height) { return; }
        ICONINFO icon;
        if (!GetIconInfo(info.Cursor, out icon)) { return; }
        try
        {
            double scale = (double)image.Width / Math.Max(1, width);
            int baseX = GetSystemMetrics(SM_CXCURSOR);
            int baseY = GetSystemMetrics(SM_CYCURSOR);
            if (baseX <= 0) { baseX = 32; }
            if (baseY <= 0) { baseY = 32; }
            int sizeX = Math.Max(4, (int)Math.Round(baseX * scale));
            int sizeY = Math.Max(4, (int)Math.Round(baseY * scale));
            int atX = (int)Math.Round(x * scale) - (int)Math.Round(icon.XHotspot * scale);
            int atY = (int)Math.Round(y * scale) - (int)Math.Round(icon.YHotspot * scale);
            using (Graphics canvas = Graphics.FromImage(image))
            {
                IntPtr dc = canvas.GetHdc();
                try { DrawIconEx(dc, atX, atY, info.Cursor, sizeX, sizeY, 0, IntPtr.Zero, DI_NORMAL); }
                finally { canvas.ReleaseHdc(dc); }
            }
        }
        finally
        {
            if (icon.Mask != IntPtr.Zero) { DeleteObject(icon.Mask); }
            if (icon.Color != IntPtr.Zero) { DeleteObject(icon.Color); }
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
