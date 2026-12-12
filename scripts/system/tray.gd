class_name Tray
extends Node

## Keeps a small icon in the system tray. The helper is a Qt script.
## The helper writes a command to a file; this node reads it and sends a signal.

signal restore_requested
signal quit_requested

const ICON_PATH := "res://assets/tray_icon.svg"

const HELPER := """
import sys, traceback

def main():
    cmd_path, icon_path, ready_path = sys.argv[1], sys.argv[2], sys.argv[3]
    info_path = sys.argv[5]
    from PySide6.QtWidgets import QApplication, QSystemTrayIcon, QMenu
    from PySide6.QtGui import QAction, QIcon
    from PySide6.QtCore import QTimer

    app = QApplication([])
    app.setQuitOnLastWindowClosed(False)

    def send(cmd):
        with open(cmd_path, "w") as f:
            f.write(cmd)

    tray = QSystemTrayIcon(QIcon(icon_path))
    tray.setToolTip("__APP__")
    menu = QMenu()
    restore = QAction("Restore __APP__", menu)
    restore.triggered.connect(lambda: send("restore"))
    menu.addAction(restore)
    quit_action = QAction("Quit", menu)
    quit_action.triggered.connect(lambda: (send("quit"), app.quit()))
    menu.addAction(quit_action)
    tray.setContextMenu(menu)
    tray.activated.connect(lambda reason: send("restore") if reason == QSystemTrayIcon.ActivationReason.Trigger else None)
    tray.show()

    def refresh():
        try:
            with open(info_path) as f:
                tip = f.read().strip()
            if tip:
                tray.setToolTip(tip)
        except Exception:
            pass

    timer = QTimer()
    timer.timeout.connect(refresh)
    timer.start(1000)
    with open(ready_path, "w") as f:
        f.write("ready")
    app.exec()

try:
    main()
except Exception:
    try:
        with open(sys.argv[4], "w") as f:
            f.write(traceback.format_exc())
    except Exception:
        pass
"""

var _pid := -1
var _active := false
var _indicator: StatusIndicator
var _menu: PopupMenu
var _cmd_path := ""
var _ready_path := ""
var _icon_path := ""
var _helper_path := ""
var _log_path := ""
var _info_path := ""
var _tick := 0.0


func _ready() -> void:
	# Windows has a tray of its own inside the app.
	if OS.get_name() == "Windows" and _start_indicator():
		return
	if OS.get_name() != "Linux":
		return
	_cmd_path = _user_path("tray_cmd")
	_ready_path = _user_path("tray_ready")
	_icon_path = _user_path("tray_icon.png")
	_helper_path = _user_path("tray_helper.py")
	_log_path = _user_path("tray.log")
	_info_path = _user_path("tray_info")
	_clean_files()
	if not _write_files():
		return
	_pid = OS.create_process("python3", [_helper_path, _cmd_path, _icon_path, _ready_path, _log_path, _info_path])
	if _pid <= 0:
		_pid = -1


## The Windows tray: an icon with a tooltip and a small menu.
func _start_indicator() -> bool:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_STATUS_INDICATOR):
		return false
	var tex := load(ICON_PATH) as Texture2D
	if tex == null:
		return false
	_menu = PopupMenu.new()
	_menu.add_item("Restore " + AppInfo.NAME, 0)
	_menu.add_item("Quit", 1)
	_menu.id_pressed.connect(_on_menu_id)
	add_child(_menu)
	_indicator = StatusIndicator.new()
	_indicator.icon = tex
	_indicator.tooltip = "%s %s" % [AppInfo.NAME, AppInfo.VERSION]
	_indicator.pressed.connect(_on_indicator_pressed)
	add_child(_indicator)
	# The menu shows on a right click. A left click asks to restore.
	_indicator.menu = _indicator.get_path_to(_menu)
	_active = true
	return true


func _on_indicator_pressed(button: int, _position: Vector2i) -> void:
	if button == MOUSE_BUTTON_LEFT:
		restore_requested.emit()


func _on_menu_id(id: int) -> void:
	if id == 0:
		restore_requested.emit()
	elif id == 1:
		quit_requested.emit()


func is_active() -> bool:
	return _active


## Change the text the tray shows when the mouse rests on the icon.
func set_info(text: String) -> void:
	if _indicator != null:
		_indicator.tooltip = text
		return
	if _info_path == "":
		return
	var f := FileAccess.open(_info_path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(text)
	f.close()


func _process(delta: float) -> void:
	_tick += delta
	if _tick < 0.25:
		return
	_tick = 0.0
	if not _active:
		if not FileAccess.file_exists(_ready_path):
			return
		_active = true
	if not FileAccess.file_exists(_cmd_path):
		return
	var f := FileAccess.open(_cmd_path, FileAccess.READ)
	var cmd := f.get_as_text().strip_edges() if f != null else ""
	f = null
	DirAccess.remove_absolute(_cmd_path)
	if cmd == "restore":
		restore_requested.emit()
	elif cmd == "quit":
		quit_requested.emit()


func _write_files() -> bool:
	var tex := load(ICON_PATH) as Texture2D
	if tex == null:
		return false
	var img := tex.get_image()
	if img == null:
		return false
	img.resize(64, 64)
	if img.save_png(_icon_path) != OK:
		return false
	var f := FileAccess.open(_helper_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(HELPER.replace("__APP__", AppInfo.NAME))
	f.close()
	return true


func _clean_files() -> void:
	for path in [_cmd_path, _ready_path, _info_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _stop_helper() -> void:
	if _pid > 0:
		OS.kill(_pid)
		_pid = -1
	_active = false


func _user_path(file_name: String) -> String:
	return ProjectSettings.globalize_path("user://" + file_name)


func _exit_tree() -> void:
	if _indicator != null:
		_indicator.visible = false
	_stop_helper()
	_clean_files()
