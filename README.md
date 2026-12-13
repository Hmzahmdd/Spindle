# Spindle

A record player that lives on your Mac (or [Windows](#windows)) desktop. Spindle draws a cosy desk scene behind your windows and icons: a turntable that spins whatever is playing in Spotify or Apple Music, the album cover beside it, a lamp, a pile of the records you've played, and a wall of posters and album covers you can arrange yourself.

![Spindle on the desktop](readme/desk.png)

## What it does

**The turntable**
- Spins with the song playing in **Spotify** or **Music**, showing its artwork on the record label.
- **Drag the record** to scrub backward or forward through the song.
- The **left knob** is play/pause, the **volume knob** turns the volume up and down, and the **⏮ ⏭ buttons** skip tracks.
- Five finishes: walnut, black, white, silver and teal.

**Lyrics**
- Synced lyrics from [LRCLIB](https://lrclib.net) scroll under the song title. They can be turned off.

**The desk**
- **Album cover:** shows the current song's cover. It can float, stand on the desk, lie flat or sit on a small easel, and you can drag it anywhere.
- **History pile:** a 3D stack of the covers you've played. Click one to play that song again, or drag the pile somewhere else.
- **Lamp:** orange mushroom, modern dome, opal globe or classic glass. Drag it around the desk; its light, shadow and cord follow it. Change its size from the menu or with ⌥ Option-drag.
- **Room:** evening, midnight, sage, rose and daylight backgrounds, your wallpaper, or your own picture. Six desk finishes (walnut, light oak, cherry, ebony, painted white, painted green), or one that matches the room.

**The wall**
- Hang real album covers (25 favourites built in, or search for any album), 18 original band posters, or your own pictures. Up to 16 at a time.
- Drag anything on the wall to move it. Right-click to take it down.

![Midnight room with a black deck, a globe lamp and the cover on a stand](readme/midnight.png)

![The four ways the album cover can sit: floating, standing, lying flat and on a stand](readme/cover-modes.png)

## Using it

Spindle has no Dock icon. Everything lives in the **◉ record icon in the menu bar** (top right of the screen): the scene, lyrics, background, turntable finish, desk, lamp, album cover, wall, and Launch at Login.

The first time it talks to Spotify or Music, macOS asks for permission to control them; allow it so the turntable can follow and control playback.

## Building

Needs macOS 14 or later and Xcode's Swift toolchain.

```bash
./build.sh
open Spindle.app
```

`build.sh` builds a release binary, wraps it into `Spindle.app` and signs it for this Mac.

## How it works

- **SwiftUI + AppKit.** The scene is drawn once into a window that sits at desktop level and ignores the mouse, and once more into a nearly invisible panel just above the desktop icons that catches clicks and drags on the record, knobs, buttons, lamp, cover, pile and wall.
- **Now playing** comes from Spotify and Music through AppleScript.
- **Album covers** for the wall are looked up in Apple's iTunes catalogue, falling back to MusicBrainz and the Cover Art Archive, then cached on disk.
- Settings live in user defaults. History, the wall layout and downloaded covers live in `~/Library/Application Support/Spindle`.

| File | What's in it |
| --- | --- |
| `App.swift` | App startup, settings, windows, menu bar menu |
| `NowPlaying.swift` | Talking to Spotify and Music |
| `TurntableScene.swift` | The turntable, knobs, buttons and scrubbing |
| `DeskScene.swift` | The desk scene: wall, desk, cover, lamp, pile |
| `Lamps.swift` | The lamp designs |
| `Covers.swift` | Album cover display modes |
| `Wall.swift` | Wall layout, dragging, album cover lookup |
| `Posters.swift` | Band posters and desk woods |
| `History.swift` | Play history and the history pile |
| `Lyrics.swift` | Lyrics lookup and display |
| `Styles.swift` | Backgrounds and turntable finishes |

## Windows

The `windows/` folder has a separate Windows version with the same scene, menu and features. It runs on Windows 10 (version 2004 or later) and Windows 11.

**Getting it:** open this repo's **Actions** tab on GitHub, pick the latest **Windows build** run and download **Spindle-Windows** from its Artifacts. Unzip it and run `Spindle.exe`; nothing needs installing. (Windows SmartScreen may warn the first time because the app isn't signed: choose *More info → Run anyway*.)

**Using it:** everything lives in the **record icon in the notification area** (by the clock; it may be under the **^** arrow). Right-clicking anywhere on the scene opens the same menu. Hold **Alt** and drag the lamp to resize it.

**Differences from the Mac version:**
- Now playing works with any player that shows up in Windows' media controls: Spotify, Apple Music, YouTube or Spotify in a browser, and most others.
- Clicking a record in the history pile **searches for that song** in Spotify (or YouTube Music) instead of playing it straight away, because Windows doesn't let apps ask a player for a particular song.
- Spindle covers the **main screen** only.
- If Windows can't put the scene behind the desktop icons, it draws it just above the desktop instead; turn off **Behind Desktop Icons** in the menu to do that on purpose.

**Building it yourself** needs the [.NET 10 SDK](https://dotnet.microsoft.com/download) (it can build on a Mac too):

```bash
dotnet publish windows/Spindle.csproj -c Release -o out
```

**How it works:** a C# app (WPF and Windows Forms). The scene is drawn in HTML and CSS (`windows/web/`) inside WebView2, in a window tucked behind the desktop icons. A nearly invisible window above the icons catches clicks only where there's something to click and passes them to the scene. Now playing comes from Windows' media controls, the volume knob uses Windows' Core Audio, and settings, history, the wall and covers live in `%APPDATA%\Spindle`.

To preview the scene without Windows, open `windows/web/index.html` in a browser: it fills in a sample song. Add settings to the address to try them, e.g. `index.html?bg=midnight&deck=black&lamp=globe&cover=stand`.

| File | What's in it |
| --- | --- |
| `src/App.cs` | Startup, and wiring the scene to everything else |
| `src/SceneWindow.cs` | The scene window and putting it behind the icons |
| `src/ClickLayer.cs` | The click-catching window above the icons |
| `src/Desktop.cs` | Finding Explorer's desktop windows |
| `src/Tray.cs` | The notification area icon and menu |
| `src/NowPlaying.cs` | What's playing, and play/pause/skip/seek |
| `src/Volume.cs` | The speaker volume |
| `src/Online.cs` | Lyrics and album cover lookup |
| `src/Store.cs`, `src/Model.cs` | Settings, wall and history |
| `web/scene.js` | The scene itself, and its drags and clicks |
| `web/catalog.js` | Backgrounds, finishes, posters and lamps |

A personal project, inspired by [Vinyl for Mac](https://www.vinylformac.com/).
