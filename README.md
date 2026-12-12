# Tawaki

A small chat app for two people on the same network. No account, no server, no cost.
Made with Godot 4.8.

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

Press the phone icon in the chat header to ring the other person. Both computers
need a microphone, and the app asks the system for it on the first call. Use
headphones if you can, because the app removes no echo.

A bar above the chat shows both people in the call. The picture of the person who
talks gets a green ring. On the right sit a microphone, a headset and a red
phone. The microphone mutes you, the headset deafens you, and the red phone ends
the call. A hover tip names each one. **Deafen** stops the other voice and your
own microphone. A crossed out picture on the button shows that mute or deafen
is on.

In **Settings** you can turn on **Push to talk**. Then your microphone is open
only while you hold **Ctrl+Space**, or the **Talk** button in the call bar.
Click **Ctrl+Space** next to the check box and press another key to change the
talk key. A mouse button also works, for example a side button on the mouse.
**Esc** cancels the change. The same tab has **Cut background noise**,
which stops quiet room sounds.

When the link drops, a red strip at the top of the chat says so. The app tries
the last address again for about two minutes, then a green **Reconnected** strip
shows that the link is back.

A call that comes in while the window is hidden or in the background also shows
a desktop box: **Incoming call**, with the name of the person. On Linux, a click
on the box opens the app on that chat, where you can answer.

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

## Message actions

Right-click a message to open a small menu:

- **Reply** quotes the message above your new one. Press the **X** in the bar
  above the message box to cancel the reply.
- **Copy text** puts the message text on the clipboard. For a file, it copies
  the file name.
- **Delete** removes your own message here and on the other computer. You
  cannot delete the messages of the other person.

## Saved chats

After a restart, the app shows your old chats in the list. They stay offline
until the other person connects again. You can open them, read them, search
them and delete messages in them. You cannot send a message until the other
person is online. The trash button in the chat header removes a whole chat from
the disk.

## Search and new messages

Press the magnifier in the chat header to search the open conversation. The
search shows only the messages that match, and the number of results.

A new message plays a short chime when the window is hidden or another chat is
open. When the window is hidden or in the background, a new message also shows
a desktop notification with the name and the text. On Linux, a click on the box
opens the app on that chat. The number of unread
messages shows in the title bar, in the window title, and in the tray tooltip.
**Close** keeps the app in the tray.

The app must run to get a message. In the tray it keeps the link open and can
show notifications.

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
