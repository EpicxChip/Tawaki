class_name UpdateChecker
extends Node

## Looks at the GitHub releases page for a newer version of the app. It reads
## the whole list of releases, so a small fix that comes after a large one is
## not missed. When the user asks for it, this node downloads the new file and
## starts a small script that swaps the file after the app quits, then opens
## the app again.

signal update_found(version: String, url: String)
signal check_failed(message: String)
signal install_progress(received: int, total: int)
signal install_failed(message: String)
## A message for the update window, when the app cannot install the file itself.
signal install_note(message: String)

const API_URL := "https://api.github.com/repos/" + AppInfo.REPO + "/releases?per_page=30"
const CHECK_EVERY := 1800.0
const FIRST_DELAY := 2.0

## Turn this off to stop the periodic checks, for example in the editor.
var auto := true

var latest_version := ""
## The release text from GitHub, shown in the update window.
var notes := ""
var _url := ""
var _size := 0
var _http: HTTPRequest
var _wait := FIRST_DELAY
var _busy := false
var _installing := false
var _file := ""


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.request_completed.connect(_on_request_done)
	add_child(_http)


func _process(delta: float) -> void:
	if _busy:
		if _installing:
			install_progress.emit(_http.get_downloaded_bytes(), _size)
		return
	if not auto:
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = CHECK_EVERY
		check()


## Ask GitHub for the newest release. Safe to call at any time.
func check() -> void:
	if _busy:
		return
	_busy = true
	_installing = false
	var err := _http.request(API_URL, ["User-Agent: Tawaki", "Accept: application/vnd.github+json"])
	if err != OK:
		_busy = false
		check_failed.emit("Could not reach GitHub.")


## Download the newest release and put it in place of this copy of the app.
func install() -> void:
	if _url == "" or _busy:
		return
	# Android installs an APK with its own screen, so the app opens the file.
	if OS.get_name() == "Android":
		if OS.shell_open(_url) != OK:
			install_failed.emit("Could not open the download page.")
		else:
			install_note.emit("The APK opens in your browser. Tap it to install the new version. Your chats stay.")
		return
	if OS.has_feature("editor"):
		install_failed.emit("Run the app from its own file to update it.")
		return
	var exe := _app_path()
	if exe == "" or not FileAccess.file_exists(exe):
		install_failed.emit("This copy of the app cannot update itself.")
		return
	var dir := ProjectSettings.globalize_path("user://updates")
	DirAccess.make_dir_recursive_absolute(dir)
	_file = dir + "/" + _url.get_file()
	DirAccess.remove_absolute(_file)
	_http.download_file = _file
	_busy = true
	_installing = true
	var err := _http.request(_url, ["User-Agent: Tawaki"])
	if err != OK:
		_busy = false
		_installing = false
		_http.download_file = ""
		install_failed.emit("Could not start the download.")


func _on_request_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if _installing:
		_finish_install(result, code)
		return
	_busy = false
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		check_failed.emit("Could not check for updates.")
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if typeof(data) != TYPE_ARRAY:
		check_failed.emit("GitHub sent a reply the app cannot read.")
		return
	var newest := _newest(data)
	if newest.is_empty():
		return
	notes = String(newest.get("body", ""))
	var version := String(newest.get("tag_name", "")).trim_prefix("v")
	if version == "" or not is_newer(version, AppInfo.VERSION):
		return
	var asset := _platform_asset(newest)
	if asset.is_empty():
		return
	latest_version = version
	_url = String(asset.get("browser_download_url", ""))
	_size = int(asset.get("size", 0))
	if _url == "":
		return
	update_found.emit(version, _url)


func _finish_install(result: int, code: int) -> void:
	_busy = false
	_installing = false
	_http.download_file = ""
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		install_failed.emit("The download failed. Try again later.")
		return
	var got := 0
	if FileAccess.file_exists(_file):
		got = FileAccess.get_file_as_bytes(_file).size()
	if got < 1024 or (_size > 0 and got != _size):
		install_failed.emit("The download is not complete. Try again.")
		return
	var script := _make_script(_app_path())
	if script == "":
		install_failed.emit("This system cannot update the app by itself.")
		return
	if OS.get_name() == "Windows":
		OS.create_process("cmd.exe", ["/c", script])
	else:
		FileAccess.set_unix_permissions(script, 493) # 0755: the owner can run the script.
		OS.create_process("/bin/sh", [script])
	get_tree().quit()


## Write a small script that waits for this app to quit, puts the new file in
## place and opens it again. Returns the script path, or "" on failure.
func _make_script(exe: String, pid: int = -1) -> String:
	var dir := ProjectSettings.globalize_path("user://updates")
	DirAccess.make_dir_recursive_absolute(dir)
	if pid <= 0:
		pid = OS.get_process_id()
	if OS.get_name() == "Windows":
		var bat := dir + "/update.bat"
		return bat if _write(bat, _windows_script()) else ""
	var sh := dir + "/update.sh"
	var text := "\n".join([
		"#!/bin/sh",
		"while kill -0 %d 2>/dev/null; do sleep 0.2; done" % pid,
		"mv -f \"%s\" \"%s\"" % [_file, exe],
		"chmod +x \"%s\"" % exe,
		"setsid \"%s\" >/dev/null 2>&1 &" % exe,
		"rm -f \"$0\"",
		"",
	])
	return sh if _write(sh, text) else ""


## The batch file for Windows. It waits for this app to quit, tries the copy
## many times, and writes what happened to user://updates/update-log.txt.
## The copy can fail while the old file is still in use.
func _windows_script() -> String:
	var dir := ProjectSettings.globalize_path("user://updates")
	var exe := _app_path()
	var folder := exe.get_base_dir()
	var log := dir + "/update-log.txt"
	var pid := OS.get_process_id()
	var lines := [
		"@echo off",
		"setlocal",
		"echo Tawaki update to v%s >> \"%s\"" % [latest_version, log],
		":wait",
		"tasklist /FI \"PID eq %d\" /NH 2>nul | find \"%d\" >nul" % [pid, pid],
		"if not errorlevel 1 (",
		"  ping -n 2 127.0.0.1 >nul",
		"  goto wait",
		")",
		"set tries=0",
		":copy",
		"copy /y \"%s\" \"%s\" >> \"%s\" 2>&1" % [_file, exe, log],
		"if not errorlevel 1 goto done",
		"set /a tries+=1",
		"if %tries% GEQ 30 goto failed",
		"ping -n 2 127.0.0.1 >nul",
		"goto copy",
		":done",
		"start \"\" /d \"%s\" \"%s\"" % [folder, exe],
		"del \"%~f0\"",
		"exit /b",
		":failed",
		"echo Copy failed. The app stays on the old file. >> \"%s\"" % log,
		"start \"\" /d \"%s\" \"%s\"" % [folder, exe],
		"del \"%~f0\"",
		"",
	]
	return "\r\n".join(lines)


func _write(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true


## The open release with the highest version number. The list is sorted by
## date, not by version, so the app compares the numbers itself.
func _newest(list: Array) -> Dictionary:
	var best := {}
	var best_version := ""
	for item in list:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		if bool(item.get("draft", false)) or bool(item.get("prerelease", false)):
			continue
		var version := String(item.get("tag_name", "")).trim_prefix("v")
		if not _is_version(version):
			continue
		if best_version == "" or is_newer(version, best_version):
			best = item
			best_version = version
	return best


## True for a tag such as "0.2.4". A word or a date is not a version.
static func _is_version(text: String) -> bool:
	var parts := text.split(".")
	if parts.size() < 2:
		return false
	for part in parts:
		if not part.is_valid_int():
			return false
	return true


func _platform_asset(data: Dictionary) -> Dictionary:
	var want := ""
	match OS.get_name():
		"Windows":
			want = "chat-app-windows.exe"
		"Linux":
			# Inside an AppImage the app file is the AppImage itself.
			want = "Tawaki-linux-x86_64.AppImage" if OS.get_environment("APPIMAGE") != "" else "chat-app-linux.x86_64"
		"Android":
			want = "Tawaki-android.apk"
	if want == "":
		return {}
	for item in data.get("assets", []):
		if typeof(item) == TYPE_DICTIONARY and String(item.get("name", "")) == want:
			return item
	return {}


## The file to replace. An AppImage runs from a read-only mount, so the real
## file is the one in the APPIMAGE variable.
func _app_path() -> String:
	var image := OS.get_environment("APPIMAGE")
	if image != "":
		return image
	return OS.get_executable_path()


## True when version "a" is later than version "b", such as "0.2.0" and "0.1.9".
static func is_newer(a: String, b: String) -> bool:
	var left := a.trim_prefix("v").split(".")
	var right := b.trim_prefix("v").split(".")
	for i in maxi(left.size(), right.size()):
		var n := int(left[i]) if i < left.size() else 0
		var m := int(right[i]) if i < right.size() else 0
		if n != m:
			return n > m
	return false
