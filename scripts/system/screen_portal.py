#!/usr/bin/env python3
"""Tawaki screen helper.

Makes a live stream of JPEG pictures of the screen or window that the user
picks. It uses the desktop portal and PipeWire, so the desktop shows its own
picker, and GStreamer does the scaling and the encoding. The app reads the
newest picture from frame.jpg.

  --out DIR       write frame.jpg and stamp here; read stop here
  --width 1280    widest picture
  --fps 15        pictures a second
  --quality 8     JPEG quality, 2 is best and 31 is smallest
"""

import argparse
import os
import select
import shutil
import signal
import subprocess
import sys
import time

STOP = False
OUT = ""

PORTAL = "org.freedesktop.portal.Desktop"
PORTAL_PATH = "/org/freedesktop/portal/desktop"
CAST = "org.freedesktop.portal.ScreenCast"
REQUEST = "org.freedesktop.portal.Request"

JPEG_START = bytes([0xFF, 0xD8])
JPEG_END = bytes([0xFF, 0xD9])


def say(text):
    sys.stderr.write("tawaki-screen: " + text + "\n")
    sys.stderr.flush()


def fail(text):
    """Write the reason for the app, and stop."""
    if OUT:
        try:
            with open(os.path.join(OUT, "error"), "w") as f:
                f.write(text)
        except OSError:
            pass
    say(text)
    sys.exit(1)


def write_file(path, data):
    tmp = path + ".new"
    with open(tmp, "wb") as f:
        f.write(data)
    os.replace(tmp, path)


def stop_signal(_signum, _frame):
    global STOP
    STOP = True


def check():
    """Stop with a reason when this system cannot give a screen stream."""
    try:
        import gi
        gi.require_version("Gio", "2.0")
        from gi.repository import Gio, GLib
    except Exception as problem:
        fail("Python cannot talk to the desktop: " + str(problem))
    if not os.environ.get("XDG_RUNTIME_DIR"):
        fail("There is no XDG_RUNTIME_DIR for the screen stream.")
    if not shutil.which("gst-launch-1.0"):
        fail("GStreamer is missing.")
    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    try:
        bus.call_sync(PORTAL, PORTAL_PATH, "org.freedesktop.DBus.Properties", "Get",
                      GLib.Variant("(ss)", ("org.freedesktop.portal.ScreenCast", "version")),
                      None, Gio.DBusCallFlags.NONE, 20000, None)
    except Exception:
        fail("This desktop has no screen share portal.")


class Portal:
    """Talks to the desktop portal and opens one screen cast session."""

    def __init__(self):
        import gi
        gi.require_version("Gio", "2.0")
        from gi.repository import Gio, GLib
        self.Gio = Gio
        self.GLib = GLib
        self.bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        self.loop = GLib.MainContext.default()
        self.answers = {}
        self.count = 0
        self.session = ""
        self.bus.signal_subscribe(PORTAL, REQUEST, "Response", None, None,
                                  Gio.DBusSignalFlags.NONE, self._answer, None)

    def _answer(self, _conn, _sender, path, _iface, _signal, params, _data):
        self.answers[path] = params.unpack()

    def _ask(self, method, args):
        """Call a portal method, and wait for the answer of the user."""
        self.count += 1
        token = "tawaki%d" % self.count
        answer = self.bus.call_sync(PORTAL, PORTAL_PATH, CAST, method,
                                    args(token), None,
                                    self.Gio.DBusCallFlags.NONE, -1, None)
        handle = answer.unpack()[0]
        end = time.time() + 180
        while handle not in self.answers and not STOP:
            if time.time() > end:
                fail("The desktop did not answer.")
            self.loop.iteration(False)
            time.sleep(0.01)
        answer = self.answers.pop(handle, None)
        if answer is None:
            fail("Stopped.")
        code, results = answer
        if code == 1:
            fail("You did not choose a screen.")
        if code != 0:
            fail("The desktop would not share the screen.")
        return results

    def open(self):
        """Make the session, show the picker, and return the PipeWire fd."""
        Gio, GLib = self.Gio, self.GLib
        result = self._ask("CreateSession", lambda token: GLib.Variant("(a{sv})", ({
            "handle_token": GLib.Variant("s", token),
            "session_handle_token": GLib.Variant("s", token),
        },)))
        self.session = str(result["session_handle"])
        self._ask("SelectSources", lambda token: GLib.Variant("(oa{sv})", (self.session, {
            "handle_token": GLib.Variant("s", token),
            "types": GLib.Variant("u", 3),
            "multiple": GLib.Variant("b", False),
            "cursor_mode": GLib.Variant("u", 2),
        })))
        result = self._ask("Start", lambda token: GLib.Variant("(osa{sv})", (self.session, "", {
            "handle_token": GLib.Variant("s", token),
        })))
        if not result.get("streams"):
            fail("The desktop gave no picture.")
        _value, fds = self.bus.call_with_unix_fd_list_sync(
            PORTAL, PORTAL_PATH, CAST, "OpenPipeWireRemote",
            GLib.Variant("(oa{sv})", (self.session, {})), None,
            Gio.DBusCallFlags.NONE, -1, None, None)
        return fds.get(0), result.get("streams")

    def close(self):
        if not self.session:
            return
        try:
            self.bus.call_sync(PORTAL, self.session, "org.freedesktop.portal.Session",
                               "Close", None, None,
                               self.Gio.DBusCallFlags.NONE, 2000, None)
        except Exception:
            pass


def picture_size(source, widest):
    """The size of the pictures we send. The desktop gives the source size,
    so GStreamer never has to guess the height."""
    if not source:
        return maxi_size(widest, 720)
    src_w, src_h = int(source[0]), int(source[1])
    if src_w <= 0 or src_h <= 0:
        return maxi_size(widest, 720)
    width = min(src_w, int(widest))
    height = int(round(src_h * width / src_w))
    return maxi_size(width, height)


def maxi_size(width, height):
    """Even numbers only, and never zero."""
    width -= width % 2
    height -= height % 2
    return max(width, 2), max(height, 2)


def pipeline(fd, args, variant, target, width, height):
    """The GStreamer command. Three shapes, because systems differ."""
    size = "video/x-raw,width=%d,height=%d,pixel-aspect-ratio=1/1" % (width, height)
    tail = ["videoconvert", "!", "videorate", "!",
            "video/x-raw,framerate=%d/1" % args.fps, "!", "videoscale", "!", size]
    if variant == 1:
        tail = ["videorate", "!", "video/x-raw,framerate=%d/1" % args.fps, "!",
                "videoconvert", "!", "videoscale", "!", size]
    # The desktop names its stream. Without the name PipeWire takes nothing.
    source = ["pipewiresrc", "fd=%d" % fd, "target-object=%s" % target]
    if variant == 2:
        source.append("always-copy=true")
    return (["gst-launch-1.0", "-q"] + source + ["!"] + tail
            + ["!", "avenc_mjpeg", "qmin=2", "qmax=%d" % args.quality, "!", "fdsink"])


def collect(process, picture, stamp, stop):
    """Write every complete picture of one pipeline. Returns how many came."""
    read_fd = process.stdout.fileno()
    os.set_blocking(read_fd, False)
    buffer = b""
    count = 0
    while not STOP and not os.path.exists(stop):
        ready, _w, _x = select.select([read_fd], [], [], 0.1)
        if not ready:
            continue
        try:
            chunk = os.read(read_fd, 262144)
        except BlockingIOError:
            continue
        if not chunk:
            break
        buffer += chunk
        while True:
            start = buffer.find(JPEG_START)
            end = buffer.find(JPEG_END, start + 2) if start >= 0 else -1
            if start < 0 or end < 0:
                break
            write_file(picture, buffer[start:end + 2])
            # The app reads the stamp at the same time. A rename never shows
            # a half written file.
            write_file(stamp, str(count + 1).encode())
            count += 1
            buffer = buffer[end + 2:]
    return count


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="")
    parser.add_argument("--width", type=int, default=1280)
    parser.add_argument("--fps", type=int, default=15)
    parser.add_argument("--quality", type=int, default=8)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()

    global OUT
    OUT = args.out
    if args.check:
        check()
        print("ok")
        return
    if OUT == "":
        fail("No output folder.")
    os.makedirs(OUT, exist_ok=True)
    signal.signal(signal.SIGTERM, stop_signal)
    signal.signal(signal.SIGINT, stop_signal)

    portal = Portal()
    stream, streams = portal.open()
    # The serial of the stream stays the same, also when node ids change.
    target = streams[0][1].get("pipewire-serial", streams[0][0])
    width, height = picture_size(streams[0][1].get("size"), args.width)
    picture = os.path.join(OUT, "frame.jpg")
    stamp = os.path.join(OUT, "stamp")
    stop = os.path.join(OUT, "stop")
    errors = open(os.path.join(OUT, "gst.log"), "ab", buffering=0)
    total = 0

    try:
        for variant in range(3):
            if STOP or os.path.exists(stop):
                break
            errors.write(("### pipeline %d\n" % variant).encode())
            errors.flush()
            process = subprocess.Popen(pipeline(stream, args, variant, target, width, height),
                                       stdout=subprocess.PIPE, stderr=errors,
                                       pass_fds=(stream,))
            total += collect(process, picture, stamp, stop)
            process.kill()
            process.wait()
            if total > 0:
                break
            if STOP or os.path.exists(stop):
                break
        if total == 0 and not STOP and not os.path.exists(stop):
            fail("The desktop sent no picture. Try again.")
    finally:
        errors.close()
        portal.close()


if __name__ == "__main__":
    main()
