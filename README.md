# Tawaki

A small chat app for two people on the same network. No account, no server, no cost.
The look follows Discord. Made with Godot 4.8.

Download the newest version from the [releases page](https://github.com/EpicxChip/Tawaki/releases).

## Run it

### Linux

1. Download `Tawaki-linux-x86_64.AppImage`.
2. Make it runnable: right-click it, open **Properties**, then allow it to run as a
   program. Or run `chmod +x Tawaki-linux-x86_64.AppImage`.
3. Start it.

If your system has no FUSE, start it like this:

```
./Tawaki-linux-x86_64.AppImage --appimage-extract-and-run
```

There is also a plain file, `chat-app-linux.x86_64`, for systems where the
AppImage does not start. Run it with `chmod +x` and `./chat-app-linux.x86_64`.

### Windows

1. Download `chat-app-windows.exe`.
2. Start it.

Windows may show a SmartScreen warning, because the file is not signed. Choose
**More info**, then **Run anyway**.

Keep the app in a folder you can write to. The update button must replace the
app file in that folder.

## First steps

1. Type your name in the profile window. You can also pick a picture and a color.
2. On the other computer, start Tawaki too.
3. Press **+** and enter the address of the other computer. The app shows its
   own address as soon as it starts.

Both people need the same version.

## Calls

Press **Call** in the chat header to ring the other person. Both computers need a
microphone, and the app asks the system for it on the first call. Use
headphones if you can, because the app removes no echo.

A bar above the chat shows both people in the call. The picture of the person who
talks gets a green ring. **Mute**, **Deafen** and **End** sit on the right.
**Deafen** stops the other voice and your own microphone.

Both people need the same version for calls.

The cogwheel at the bottom left opens **Settings**. There you can pick the input
and output device, move the input and output volume, and test the microphone
with a live level bar. **Test microphone** plays your own voice back. In a call
it deafens you until you stop the test, so the two voices do not mix. Use
headphones, or the speakers will feed the microphone. The voice choices are
saved on this computer only.

## Firewall

Allow these ports on both computers:

- **UDP 7777** for messages.
- **UDP 47777** for the network list.

If port 7777 is busy, the app takes the next free port and shows the number.
Both computers must be on the same network, such as the same Wi-Fi.

## Updates

A file build checks GitHub once at start, then every 30 minutes. When a newer
release exists, an **Update** button appears in the title bar. Press it to see
the release notes from GitHub and the download progress. **Hide** closes the
window; the download continues. On Linux the app replaces its own file; inside
an AppImage it replaces the AppImage.

## Build from source

You need Godot 4.8, the export templates, and `squashfs-tools` for the AppImage.

```
godot --headless --path . --export-release "Linux" builds/chat-app-linux.x86_64
godot --headless --path . --export-release "Windows Desktop" builds/chat-app-windows.exe
```

The AppImage is built with one script. It reads the version from
`scripts/app_info.gd` and puts `builds/Tawaki-linux-x86_64.AppImage` in place:

```
GODOT=/path/to/godot packaging/build_appimage.sh
```

The script downloads the [type2-runtime](https://github.com/AppImage/type2-runtime/releases)
start program. It uses your `mksquashfs`, or takes one from `appimagetool` when
you do not have it. The second and later runs reuse the downloads in
`/tmp/tawaki-appimage`.

The version number lives in `scripts/app_info.gd` only.

## What the app keeps

- `settings.cfg`: your name, color and the last address.
- `history.json`: the messages of each chat.
- `media/`: the pictures you sent and got (the newest 200).
- `avatar.png`: your profile picture.

On Linux these files are in `~/.local/share/godot/app_userdata/Tawaki/`.
On Windows they are in `%APPDATA%\Godot\app_userdata\Tawaki\`.
