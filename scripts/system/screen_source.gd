class_name ScreenSource
extends RefCounted

## Takes pictures of the desktop for a screen share, as JPEG data.
## Linux: the desktop portal gives a live stream of the screen or window that
## the user picks (see ScreenPortal). Without the portal, a small helper asks
## a screenshot tool for one picture at a time: grim, spectacle, maim, scrot,
## import, gnome-screenshot or xfce4-screenshooter. Windows: a helper process
## (see ScreenWindows) takes thirty pictures a second of the primary screen.
## When that helper cannot run, Godot takes the picture itself, and a worker
## thread makes the JPEG.

## Wider pictures are made smaller before they are sent.
const MAX_WIDTH := 1280
## The live stream of the portal. A local network carries this well.
## Thirty looks smooth. A slow network can drop a piece, but only one picture.
const STREAM_FPS := 30
## JPEG quality of the live stream. 2 is best and 31 is smallest.
const STREAM_QUALITY := 8
## JPEG quality of a picture from a screenshot tool, from 0 to 1.
const TOOL_QUALITY := 0.6
## How often the app takes a picture on Windows. The encode runs on a worker
## thread, so twenty a second costs the window almost nothing.
const ENGINE_FPS := 20

const Portal := preload("res://scripts/system/screen_portal.gd")
const WindowsHelper := preload("res://scripts/system/screen_windows.gd")

const TOOL_TEXT := """#!/bin/sh
# Tawaki screen helper: write a fresh picture of the screen.
dir="$1"
list="$2"
mkdir -p "$dir"
tmp="$dir/new.png"
frame="$dir/frame.png"
tool=""
for t in $list; do
  if command -v "$t" >/dev/null 2>&1; then
    tool="$t"
    break
  fi
done
if [ -z "$tool" ]; then
  echo "Tawaki needs a screenshot tool." >&2
  exit 2
fi
while [ ! -f "$dir/stop" ]; do
  case "$tool" in
    grim) grim "$tmp" >/dev/null 2>&1 ;;
    spectacle) spectacle -b -n -f -o "$tmp" >/dev/null 2>&1 ;;
    maim) maim "$tmp" >/dev/null 2>&1 ;;
    scrot) scrot -o "$tmp" >/dev/null 2>&1 ;;
    import) import -window root "$tmp" >/dev/null 2>&1 ;;
    gnome-screenshot) gnome-screenshot -f "$tmp" >/dev/null 2>&1 ;;
    xfce4-screenshooter) xfce4-screenshooter -f -s "$tmp" >/dev/null 2>&1 ;;
  esac
  if [ -s "$tmp" ]; then
    mv -f "$tmp" "$frame"
    date +%s%N > "$dir/stamp.new"
    mv -f "$dir/stamp.new" "$dir/stamp"
  fi
  sleep 0.1
done
rm -f "$dir/stop" "$dir/new.png"
"""

enum Mode { NONE, PORTAL, TOOL, ENGINE, WINDOWS }

var _mode := Mode.NONE
var _pid := -1
var _dir := ""
var _stamp := ""
var _file := ""
var _error := ""

## The engine capture: the app takes a picture of the screen, and a worker
## thread turns it into JPEG data. The worker keeps only the newest picture.
var _thread: Thread = null
var _lock := Mutex.new()
var _wake := Semaphore.new()
var _pending: Image = null
var _made := PackedByteArray()
var _quit := false
var _next_capture := 0

## -1 is unknown, 0 is no, 1 is yes. The answer does not change in one run.
static var _supported := -1
static var _tool := -1


## True when this computer can share a screen.
static func supported() -> bool:
	if _supported >= 0:
		return _supported == 1
	var ok := false
	if not _is_mobile() and OS.get_name() != "macOS":
		ok = Portal.available()
		if not ok and OS.get_name() != "Windows":
			ok = _has_tool()
		ok = ok or DisplayServer.has_feature(DisplayServer.FEATURE_SCREEN_CAPTURE)
	_supported = 1 if ok else 0
	return ok


static func _is_mobile() -> bool:
	return OS.has_feature("android") or OS.has_feature("mobile")


## The tools that can take a picture on this session, best first.
static func _tool_list() -> String:
	if OS.get_environment("WAYLAND_DISPLAY") != "":
		return "grim spectacle"
	return "maim scrot import spectacle gnome-screenshot xfce4-screenshooter"


## True when one of those tools is on this computer.
static func _has_tool() -> bool:
	if _tool >= 0:
		return _tool == 1
	var check := "for t in %s; do command -v $t >/dev/null 2>&1 && exit 0; done; exit 1" % _tool_list()
	var out: Array = []
	var code := OS.execute("sh", ["-c", check], out, true)
	_tool = 1 if code == 0 else 0
	return code == 0


## The windows the user can share. Windows only, and empty elsewhere.
static func list_windows(own_handle: int) -> Array:
	return WindowsHelper.list_windows(own_handle)


## Start the capture. Returns an error text, or "" on success.
## A portal capture shows the picker of the desktop now. The first picture
## arrives after the user picks a screen. On Windows the target is a part of
## the screen ("rect:x,y,w,h") or a window ("window:<handle>").
func start(target := "") -> String:
	_engine_stop()
	_dir = Portal.dir()
	DirAccess.make_dir_recursive_absolute(_dir)
	_clear()
	if Portal.available():
		return _start_portal()
	if OS.get_name() == "Windows":
		if WindowsHelper.available() and _start_windows(target) == "":
			return ""
		# The helper did not start. Godot can still take the picture.
		_mode = Mode.NONE
	elif OS.get_name() != "macOS" and _has_tool():
		return _start_tool()
	_mode = Mode.ENGINE
	if not DisplayServer.has_feature(DisplayServer.FEATURE_SCREEN_CAPTURE):
		_mode = Mode.NONE
		if OS.get_name() == "Windows":
			return "Windows did not let the app take a picture of the screen."
		return "This desktop does not let the app take a picture. Install grim, spectacle, maim or scrot."
	_next_capture = 0
	return ""


## The newest picture as JPEG data, or empty when there is no new one.
func grab() -> PackedByteArray:
	if _mode == Mode.ENGINE:
		return _engine_grab()
	if _mode == Mode.NONE:
		return PackedByteArray()
	var stamp := _read_text(_dir.path_join("stamp"))
	if stamp == "" or stamp == _stamp:
		return PackedByteArray()
	var path := _dir.path_join(_file)
	if _mode == Mode.PORTAL or _mode == Mode.WINDOWS:
		# The helper already made the JPEG picture the size we send.
		var data := FileAccess.get_file_as_bytes(path)
		if data.is_empty():
			return PackedByteArray()
		_stamp = stamp
		return data
	var img := Image.new()
	if img.load(path) != OK:
		return PackedByteArray()
	_stamp = stamp
	return _make_small(img)


## True while the helper works. A helper that just stopped can still have
## given a last picture, and error_text() then says why it stopped.
## The error file comes first: a stopped child can still count as running
## for the system, and the user should not wait for it.
func alive() -> bool:
	if _mode == Mode.ENGINE:
		# No helper process. The share waits for a picture and stops on its
		# own timeout when none comes.
		return true
	_error = _read_text(_dir.path_join("error"))
	if _error != "":
		return false
	return _pid > 0 and OS.is_process_running(_pid)


## Why the helper stopped, as a text for the user. Empty when it gave no reason.
func error_text() -> String:
	return _error


func stop() -> void:
	_engine_stop()
	if _pid > 0:
		var file := FileAccess.open(_dir.path_join("stop"), FileAccess.WRITE)
		if file != null:
			file.close()
		if _mode == Mode.WINDOWS:
			# The helper stops when it sees the stop file. The kill only
			# covers a helper that is still busy starting.
			OS.kill(_pid)
		else:
			# The helper closes the portal session and its GStreamer process.
			OS.execute("kill", ["-TERM", str(_pid)], [], true)
		_pid = -1
	if _dir != "":
		_clear()
		DirAccess.remove_absolute(_dir)
	_mode = Mode.NONE


func _exit_tree() -> void:
	stop()


func _start_portal() -> String:
	var path := Portal.write_script()
	if path == "":
		return "Could not write the screen helper."
	_mode = Mode.PORTAL
	_file = "frame.jpg"
	_pid = OS.create_process("python3", [
		path,
		"--out", _dir,
		"--width", str(MAX_WIDTH),
		"--fps", str(STREAM_FPS),
		"--quality", str(STREAM_QUALITY),
	])
	if _pid <= 0:
		_pid = -1
		_mode = Mode.NONE
		return "Could not start the screen helper."
	return ""


## Start the Windows helper: a PowerShell process with C# code inside.
func _start_windows(target: String) -> String:
	var path := WindowsHelper.write_script(_dir)
	if path == "":
		return "Could not write the screen helper."
	_mode = Mode.WINDOWS
	_file = "frame.jpg"
	var what := target
	if what == "":
		# Nobody chose: share the primary screen.
		var size := DisplayServer.screen_get_size(DisplayServer.SCREEN_PRIMARY)
		what = "rect:0,0,%d,%d" % [size.x, size.y]
	_pid = OS.create_process("powershell.exe", [
		"-NoProfile",
		"-NonInteractive",
		"-ExecutionPolicy", "Bypass",
		"-WindowStyle", "Hidden",
		"-File", path,
		"-Dir", _dir,
		"-Width", str(MAX_WIDTH),
		"-Fps", str(STREAM_FPS),
		"-Quality", "70",
		"-Parent", str(OS.get_process_id()),
		"-Target", what,
	])
	if _pid <= 0:
		_pid = -1
		_mode = Mode.NONE
		return "Could not start the screen helper."
	return ""


## True when the Windows helper runs but Godot could take the picture instead.
func can_fallback() -> bool:
	return _mode == Mode.WINDOWS and DisplayServer.has_feature(DisplayServer.FEATURE_SCREEN_CAPTURE)


## Leave the helper and take the picture with Godot. True when that works.
func fallback() -> bool:
	if not can_fallback():
		return false
	stop()
	_next_capture = 0
	_engine_stop()
	_mode = Mode.ENGINE
	return true


func _start_tool() -> String:
	var helper := _dir.path_join("helper.sh")
	if _write(helper, TOOL_TEXT) != OK:
		return "Could not write the screen helper."
	OS.execute("chmod", ["+x", helper])
	_mode = Mode.TOOL
	_file = "frame.png"
	_pid = OS.create_process("sh", [helper, _dir, _tool_list()])
	if _pid <= 0:
		_pid = -1
		_mode = Mode.NONE
		return "Could not start the screen helper."
	return ""


# --- The engine capture (Windows) -----------------------------------------


## Take a picture now and return the newest JPEG data, if the worker made one.
func _engine_grab() -> PackedByteArray:
	if _thread == null:
		_quit = false
		_thread = Thread.new()
		_thread.start(_engine_loop)
	var now := Time.get_ticks_msec()
	if now >= _next_capture:
		_next_capture = now + int(1000.0 / ENGINE_FPS)
		var shot := DisplayServer.screen_get_image(DisplayServer.SCREEN_PRIMARY)
		if shot != null and not shot.is_empty():
			_engine_offer(shot)
	_lock.lock()
	var data := _made
	_made = PackedByteArray()
	_lock.unlock()
	return data


## Give the worker a picture to make small. It drops the older one.
func _engine_offer(shot: Image) -> void:
	_lock.lock()
	_pending = shot
	_lock.unlock()
	_wake.post()


func _engine_loop() -> void:
	while true:
		_wake.wait()
		_lock.lock()
		var shot := _pending
		_pending = null
		var quit := _quit
		_lock.unlock()
		if quit:
			return
		if shot == null:
			continue
		var data := _make_small(shot)
		_lock.lock()
		_made = data
		_lock.unlock()


## Stop the worker, and wait for it. The app may stop sharing at any time.
func _engine_stop() -> void:
	if _thread == null:
		return
	_lock.lock()
	_quit = true
	_pending = null
	_lock.unlock()
	_wake.post()
	_thread.wait_to_finish()
	_thread = null
	_lock.lock()
	_made = PackedByteArray()
	_lock.unlock()


## Make a picture small enough for the network, and turn it into JPEG data.
func _make_small(img: Image) -> PackedByteArray:
	var pic := Image.new()
	pic.copy_from(img)
	if pic.is_empty():
		return PackedByteArray()
	if pic.get_format() != Image.FORMAT_RGB8:
		pic.convert(Image.FORMAT_RGB8)
	if pic.get_width() > MAX_WIDTH:
		var height := maxi(int(round(float(pic.get_height()) * MAX_WIDTH / float(pic.get_width()))), 1)
		pic.resize(MAX_WIDTH, height, Image.INTERPOLATE_BILINEAR)
	return pic.save_jpg_to_buffer(TOOL_QUALITY)


func _write(path: String, text: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	file.close()
	return OK


func _clear() -> void:
	_stamp = ""
	_error = ""
	for name in ["frame.jpg", "frame.jpg.new", "frame.png", "stamp", "stamp.new", "stop", "error", "gst.log"]:
		DirAccess.remove_absolute(_dir.path_join(name))


func _read_text(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text := file.get_as_text().strip_edges()
	file = null
	return text
