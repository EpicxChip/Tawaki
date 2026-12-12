extends RefCounted

## The screen capture of Windows: a helper process takes a picture of one
## screen area or one window many times a second and writes it as a small
## JPEG. The app only reads the newest picture, so the window of the app stays
## smooth.
##
## The helper is a PowerShell script with C# code inside it (screen_windows.ps1).
## Windows runs it without a console window. The helper stops when the app
## writes the stop file or when the app is gone.

const SCRIPT_PATH := "res://scripts/system/screen_windows.ps1"
const SCRIPT_NAME := "screen.ps1"

## -1 is unknown, 0 is no, 1 is yes. The answer does not change in one run.
static var _known := -1


## True when this computer is Windows.
static func available() -> bool:
	return OS.get_name() == "Windows"


## The folder of this run, the same one the Linux helper uses.
static func dir() -> String:
	var base := OS.get_environment("XDG_RUNTIME_DIR")
	if base == "":
		base = OS.get_temp_dir()
	return base.path_join("tawaki-screen-%d" % OS.get_process_id())


## Write the helper script into that folder. "" when that fails.
static func write_script(dir: String) -> String:
	if _known == 0:
		return ""
	var code := FileAccess.get_file_as_string(SCRIPT_PATH)
	if code == "":
		_known = 0
		return ""
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(SCRIPT_NAME)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_known = 0
		return ""
	file.store_string(code)
	file.close()
	_known = 1
	return path


## The open windows of this computer, as a list of {handle, title, process}.
## The handle of this app is left out. Empty when the helper cannot list them.
static func list_windows(own_handle: int) -> Array:
	var out: Array = []
	if not available():
		return out
	var folder := dir()
	var script := write_script(folder)
	if script == "":
		return out
	var file := folder.path_join("windows.txt")
	DirAccess.remove_absolute(file)
	OS.execute("powershell.exe", [
		"-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass",
		"-WindowStyle", "Hidden", "-File", script, "-List", file,
	], [], true)
	var text := FileAccess.get_file_as_string(file)
	DirAccess.remove_absolute(file)
	for line in text.split("\n", false):
		var parts := line.split("\t", true)
		if parts.size() < 4 or parts[0] != "window":
			continue
		if parts[1].to_int() == own_handle:
			continue
		out.append({"handle": parts[1].strip_edges(), "title": parts[2].strip_edges(), "process": parts[3].strip_edges()})
	return out
