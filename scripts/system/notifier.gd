class_name Notifier
extends Node

## Shows a message on the desktop, outside the app window.
## Linux talks to the notification service with gdbus, which needs no extra
## library. Old systems may only have notify-send. macOS uses osascript.
## Windows uses a short PowerShell toast.
## The app must stay open. A closed app has no link to the other person.
## A click on the box comes back as the signal `opened` on Linux. The other
## desktops have no way to send a click to a script.

## The user clicked a box. The number is the chat, as the app knows it.
signal opened(contact_id: int)

const ICON_PATH := "res://assets/tray_icon.svg"
const ICON_SAVE := "user://notify_icon.png"
const PS1_SAVE := "user://notify_toast.ps1"
## The notification service writes its signals here, because a script cannot
## read the output of a program it starts.
const ACTION_LOG := "user://notify_actions.log"
## Longer text is cut, so the box on the screen stays small.
const MAX_BODY := 180
const MAX_TITLE := 60
## How long the box stays, in ms. The desktop may ignore this.
const HOLD_MS := "6000"
## Keep only this many old boxes, so a click on an old one still works.
const MAX_PENDING := 30
## How often the app looks for a click, in seconds.
const POLL := 0.25

const TOAST_SCRIPT := """
param([string]$Title, [string]$Body)
$Title = [System.Security.SecurityElement]::Escape($Title)
$Body = [System.Security.SecurityElement]::Escape($Body)
[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null
$xml = "<toast><visual><binding template=`"ToastText02`"><text id=`"1`">$Title</text><text id=`"2`">$Body</text></binding></visual></toast>"
$doc = New-Object Windows.Data.Xml.Dom.XmlDocument
$doc.LoadXml($xml)
$toast = New-Object Windows.UI.Notifications.ToastNotification $doc
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier("__APP__").Show($toast)
"""

## The helper program, or "" when this desktop has none.
var _tool := ""
## A small PNG of the app icon, or "" when it could not be saved.
var _icon := ""
## The id of the program that watches for clicks, or -1.
var _monitor := -1
var _monitor_offset := 0
var _tick := 0.0
## Box id from the desktop -> the chat the box belongs to.
var _pending: Dictionary = {}
var _action_re := RegEx.new()
var _id_re := RegEx.new()


func _ready() -> void:
	_icon = _save_icon()
	_action_re.compile("ActionInvoked \\(uint32 (\\d+)")
	_id_re.compile("uint32\\s+(\\d+)")
	match OS.get_name():
		"Linux":
			_tool = _find("gdbus")
			if _tool == "":
				_tool = _find("notify-send")
			if _tool.get_file() == "gdbus":
				_start_monitor()
		"macOS":
			_tool = _find("osascript")
		"Windows":
			_tool = _find("powershell.exe")
			if _tool == "":
				_tool = _find("powershell")
			if _tool != "":
				_write_toast_script()


## True when the app can show a desktop notification here.
func can_notify() -> bool:
	return _tool != ""


## True when a click on the box can come back to the app.
func can_take_click() -> bool:
	return _monitor > 0


## Show one message. The title is the person, the body is the text.
## `contact_id` is the chat the box belongs to. A click opens it.
## Returns 1 when the box was sent, or -1 when it was not.
func notify(title: String, body: String, contact_id: int = 0) -> int:
	if _tool == "":
		return -1
	title = one_line(title, MAX_TITLE)
	body = one_line(body, MAX_BODY)
	if body == "":
		return -1
	match OS.get_name():
		"Linux":
			return _notify_linux(title, body, contact_id)
		"macOS":
			return _notify_mac(title, body)
		"Windows":
			return _notify_windows(title, body)
	return -1


## One line of text for the box. New lines become spaces, long text is cut.
func one_line(text: String, limit: int) -> String:
	var clean := text.replace("\r", " ").replace("\n", " ").strip_edges()
	while clean.contains("  "):
		clean = clean.replace("  ", " ")
	if clean.length() > limit:
		clean = clean.substr(0, limit - 1).strip_edges() + "…"
	return clean


func _notify_linux(title: String, body: String, contact_id: int) -> int:
	if _tool.get_file() == "gdbus":
		# The D-Bus call that a notification library makes for you.
		# "default" is the action for a click anywhere on the box.
		var out: Array = []
		var code := OS.execute(_tool, PackedStringArray([
			"call", "--session",
			"--dest", "org.freedesktop.Notifications",
			"--object-path", "/org/freedesktop/Notifications",
			"--method", "org.freedesktop.Notifications.Notify",
			AppInfo.NAME, "0", _icon, title, body,
			"['default', 'Open']", "{}", HOLD_MS,
		]), out)
		if code != 0 or out.is_empty():
			return -1
		var m := _id_re.search(String(out[0]))
		if m == null:
			return -1
		_remember(m.get_string(1), contact_id)
		return 1
	var args := PackedStringArray(["-a", AppInfo.NAME, "-t", HOLD_MS])
	if _icon != "":
		args.append_array(PackedStringArray(["-i", _icon]))
	args.append_array(PackedStringArray([title, body]))
	return 1 if OS.create_process(_tool, args) > 0 else -1


func _notify_mac(title: String, body: String) -> int:
	# The text goes in as arguments, so quotes in a message break nothing.
	var pid := OS.create_process(_tool, PackedStringArray([
		"-e", "on run argv",
		"-e", "display notification (item 2 of argv) with title (item 1 of argv)",
		"-e", "end run",
		title, body,
	]))
	return 1 if pid > 0 else -1


func _notify_windows(title: String, body: String) -> int:
	var pid := OS.create_process(_tool, PackedStringArray([
		"-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden",
		"-File", ProjectSettings.globalize_path(PS1_SAVE),
		"-Title", title, "-Body", body,
	]))
	return 1 if pid > 0 else -1


## Tie a box to its chat, and forget the oldest boxes.
func _remember(box_id: String, contact_id: int) -> void:
	_pending[box_id] = contact_id
	while _pending.size() > MAX_PENDING:
		_pending.erase(_pending.keys()[0])


## Watch the notification service for clicks. gdbus writes the signals to a
## file. A click is a line with ActionInvoked and the id of the box.
func _start_monitor() -> void:
	var shell := _find("sh")
	if shell == "":
		return
	var path := ProjectSettings.globalize_path(ACTION_LOG)
	if FileAccess.file_exists(ACTION_LOG):
		DirAccess.remove_absolute(path)
	_monitor_offset = 0
	var cmd := "%s monitor --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications > %s 2>&1" % [
		_shell_quote(_tool), _shell_quote(path)
	]
	_monitor = OS.create_process(shell, PackedStringArray(["-c", cmd]))


func _process(delta: float) -> void:
	if _monitor <= 0:
		return
	_tick += delta
	if _tick < POLL:
		return
	_tick = 0.0
	if not FileAccess.file_exists(ACTION_LOG):
		return
	var f := FileAccess.open(ACTION_LOG, FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	f = null
	if text.length() < _monitor_offset:
		_monitor_offset = 0
	if text.length() <= _monitor_offset:
		return
	var part := text.substr(_monitor_offset)
	_monitor_offset = text.length()
	for m in _action_re.search_all(part):
		var box_id := m.get_string(1)
		if not _pending.has(box_id):
			continue
		var contact_id := int(_pending[box_id])
		_pending.erase(box_id)
		opened.emit(contact_id)


func _save_icon() -> String:
	var tex := load(ICON_PATH) as Texture2D
	if tex == null:
		return ""
	var img := tex.get_image()
	if img == null:
		return ""
	img.resize(64, 64)
	if img.save_png(ICON_SAVE) != OK:
		return ""
	return ProjectSettings.globalize_path(ICON_SAVE)


func _write_toast_script() -> void:
	var f := FileAccess.open(PS1_SAVE, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(TOAST_SCRIPT.replace("__APP__", AppInfo.NAME))
	f.close()


## Look for a program in the folders of PATH.
func _find(program: String) -> String:
	var sep := ";" if OS.get_name() == "Windows" else ":"
	for folder in OS.get_environment("PATH").split(sep):
		if folder == "":
			continue
		var path := folder.path_join(program)
		if FileAccess.file_exists(path):
			return path
	return ""


## Put a path in quotes for `sh -c`. Spaces and quotes in the path stay safe.
func _shell_quote(text: String) -> String:
	return "'" + text.replace("'", "'\\''") + "'"


func _exit_tree() -> void:
	if _monitor > 0:
		OS.kill(_monitor)
		_monitor = -1
