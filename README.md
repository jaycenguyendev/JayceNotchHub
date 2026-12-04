# JayceNotchHub

A small native macOS app that lives in the MacBook notch. Hover the notch and it opens into a panel with five tabs:

- **Media**: whatever macOS reports as Now Playing (the same source as Control Center): YouTube or any video in a browser, Apple Music, Spotify, Podcasts... Shows artwork (video thumbnails stay 16:9), the source app's icon, a scrubbable progress bar and playback controls. The accent color follows the artwork.
- **Focus**: a 15 / 25 / 50 minute focus timer with a progress ring.
- **Shelf**: drop files onto the notch to park them, then drag them out anywhere. Pick **Move** (cut and paste: the file leaves its old spot) or **Copy** (originals stay put). Right-click a file for Move to Folder…, Copy to Folder…, Show in Finder.

- **Agents**: which AI tools are running (Claude Code, Codex, Gemini CLI, Aider, Claude / ChatGPT / Cursor apps...) and a feed of alerts. When Claude Code finishes a turn or needs your approval, the notch drops open for a few seconds with a sound, then stays collapsed with a pulsing glow and a "Done" / "Ask" badge until you hover it.

- **Menu bar**: icons macOS hid behind the notch because the menu bar ran out of room. Click one to open its menu. Needs Accessibility (names and clicking) and Screen Recording (real icon images).

When music is playing or a focus session is running, the collapsed notch widens slightly to show artwork + equalizer bars, or the remaining time.

Right-click the panel to quit.

## Requirements

- macOS 14 or later, Apple Silicon
- Xcode or the Command Line Tools (Swift 5.10+)

## Build and run

```bash
make run
```

This builds `build/JayceNotchHub.app` (ad-hoc signed) and opens it.

## How agent alerts work

- **Claude Code alerts** (switch in the Agents tab, on by default): adds `Stop` and `Notification` hooks to `~/.claude/settings.json` that run `~/Library/Application Support/JayceNotchHub/claude-hook.sh`. The script drops the hook payload into an `events/` folder the app watches. Turning the switch off removes only these entries; other hooks are left alone. The original file is backed up once to `settings.json.jaycenotchhub-backup`.
- **Watch other AIs** (switch): CLIs without hooks are detected by process name. A stretch of CPU work followed by ~8 seconds of quiet counts as finished, so it can be a little early or late.

## How Now Playing works

macOS 15.4+ stops third-party apps from reading the private MediaRemote framework. `Bridge/NowPlayingBridge.m` is compiled into a small dylib that the app loads into `/usr/bin/perl` (via `Bridge/nowplaying.pl`), which macOS still allows. The bridge streams JSON lines to the app and handles play/pause, next, previous and seek. It relies on private API, so a future macOS update could break it.

For screenshots during development, pin a tab open:

```bash
NOTCHHUB_PIN=focus ./build/JayceNotchHub.app/Contents/MacOS/JayceNotchHub
```

## Layout

```
Bridge/                   MediaRemote bridge (Objective-C dylib + perl loader)
Sources/JayceNotchHub/
  main.swift              app entry, accessory (no Dock icon)
  Notch/                  panel window, hover tracking, notch shape, root view
  Media/                  system Now Playing via the bridge, media UI
  Focus/                  focus timer
  Shelf/                  file shelf (move / copy)
  Agents/                 Claude Code hooks, AI process watcher, alerts UI
  MenuBar/                hidden menu bar items: window scan, Accessibility, glyph capture
  Components/             shared buttons, equalizer, artwork, battery
```

## License

MIT, see [LICENSE](LICENSE).
