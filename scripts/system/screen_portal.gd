extends RefCounted

## The screen capture of a Linux desktop: the desktop portal gives a live
## PipeWire stream, and GStreamer turns it into JPEG pictures. This is how
## other chat apps share a screen. The desktop shows its own picker, and one
## process keeps the stream open, so the app does not take one screenshot
## for each picture.
##
## The helper script is scripts/system/screen_portal.py. The export must
## include it as a file.

const SCRIPT_PATH := "res://scripts/system/screen_portal.py"
const SCRIPT_NAME := "portal.py"

## -1 is unknown, 0 is no, 1 is yes. The answer does not change in one run.
static var _known := -1


## True when this desktop can give a live screen stream.
## The helper answers this itself, so a missing part gets a clear reason.
static func available() -> bool:
	if OS.get_name() != "Linux" or OS.get_environment("WAYLAND_DISPLAY") == "":
		return false
	if _known >= 0:
		return _known == 1
	_known = 0
	var path := write_script()
	if path != "":
		var out: Array = []
		if OS.execute("python3", [path, "--check"], out, true) == 0:
			_known = 1
	return _known == 1


## The folder that holds the helper files of this run.
## Windows and macOS have no /tmp, so the system temp folder is the base.
static func dir() -> String:
	var base := OS.get_environment("XDG_RUNTIME_DIR")
	if base == "":
		base = OS.get_temp_dir()
	return base.path_join("tawaki-screen-%d" % OS.get_process_id())


## Write the helper script and return its path. "" when that fails.
static func write_script() -> String:
	var code := text()
	if code == "":
		return ""
	var path := dir().path_join(SCRIPT_NAME)
	DirAccess.make_dir_recursive_absolute(dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(code)
	file.close()
	return path


## The text of the helper script, or "" when this build does not have it.
static func text() -> String:
	return FileAccess.get_file_as_string(SCRIPT_PATH)
