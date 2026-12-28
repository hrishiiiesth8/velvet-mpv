# Velvet for mpv

Switched to mpv but still reaching for VLC’s shortcuts? Velvet gives mpv on Windows a Netflix-style player with familiar keyboard, mouse and touchpad controls.

![Velvet playing a sunset scene with a red seek bar, skip buttons and track controls](Velvet.jpg)

Missed a line? Press **Shift + ←** to go back three seconds. If you’re on a laptop, scroll sideways with two fingers to find the spot, then scroll up or down to adjust the volume. Move the pointer away from the controls and they’ll fade out as you watch.

## Try it on Windows

You’ll need a recent [mpv build for Windows](https://mpv.io/installation/) with Lua support. Velvet was tested with mpv 0.42 on Windows. It draws its own icons, so there’s no font pack to install.

1. [Download the ZIP](https://github.com/hrishiiiesth8/velvet-mpv/archive/refs/heads/main.zip) and extract it.
2. Close mpv. Paste `%APPDATA%\mpv` into File Explorer’s address bar. If the folder doesn’t exist, create an `mpv` folder under `%APPDATA%`.
3. **Already have settings?** Back up that folder first. For a clean trial, rename it to an unused backup name and create a fresh `mpv` folder. That also keeps other on-screen controllers from running alongside Velvet.
4. Copy the two `.conf` files into the new folder. Create a `scripts` subfolder and put `velvet.lua` inside it.

```text
%APPDATA%\mpv\
├── input.conf
├── mpv.conf
└── scripts\
    └── velvet.lua
```

Open mpv and drop a video onto the window. You can also press **Ctrl + O** to choose one or more files. The file picker uses Windows PowerShell.

If you use mpv’s `portable_config` folder, put the same three files there in the same layout. The optional toggle script only works with the standard `%APPDATA%\mpv` location.

## Get comfortable

| What you want to do | Keyboard | Mouse or touchpad |
| --- | --- | --- |
| Play or pause | Space | Click the play or pause button |
| Go fullscreen | F, then Esc to leave | Double-click the video |
| Adjust volume | Ctrl + ↑ / ↓ | Scroll vertically over the video |
| Mute | M | Click the speaker |
| Skip 3 seconds | Shift + ← / → | Scroll horizontally |
| Skip 10 seconds | Alt + ← / → | Click either 10-second button |
| Jump 1 or 5 minutes | Ctrl + ← / → or Ctrl + Alt + ← / → | Drag the playhead |
| Choose audio or subtitles | B for audio, V for subtitles | Click the speech bubble |
| Change playback speed | [ and ] in 0.1× steps, = to reset | Click the speed dial |
| See the playlist | Ctrl + L | Click the list icon |
| Hide or reveal the controls | I | Middle-click the video |

**Right-click** for more options. You can also navigate the menus with the arrow keys, Enter and Esc. Open **Velvet controls.html** from the extracted folder to search the full shortcut guide offline. Keep **Velvet.jpg** next to it so the preview loads.

Two-finger scrolling follows the wheel events your Windows driver sends. On the timeline, vertical scrolling seeks. In a menu, it moves the selection.

### Prefer a single click to pause?

By default, clicking the picture brings up the controls. To make it pause or resume playback, remove the leading `#` from this line in `mpv.conf` and reopen mpv.

```ini
script-opts-append=velvet-click_pause=yes
```

### Save a moment

**Shift + S** takes a snapshot. For a short clip, put [FFmpeg](https://ffmpeg.org/download.html) on your Windows PATH, press **Shift + R** at the start, then press it again at the end of the same local video. Wait for “Clip saved” before closing mpv.

Velvet copies the first video track and the audio tracks into an MKV in your snapshot folder. The clip can start a little early because the video is copied from a keyframe. FFmpeg is optional for everything else.

### Go back to your old setup

Close mpv and run **Toggle Velvet.cmd** from the extracted folder to disable the three Velvet files. Run it again to turn them back on. It checks the filenames and headers before renaming anything. If you backed up an existing configuration, restore that folder separately to get your own settings back.

Velvet only changes mpv. You can keep using VLC as usual.
