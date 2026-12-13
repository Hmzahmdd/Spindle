# Spindle

A record player that lives on your Mac desktop. Spindle draws a cosy desk scene behind your windows and icons: a turntable that spins whatever is playing in Spotify or Apple Music, the album cover beside it, a lamp, a pile of the records you've played, and a wall of posters and album covers you can arrange yourself.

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

A personal project, inspired by [Vinyl for Mac](https://www.vinylformac.com/).
