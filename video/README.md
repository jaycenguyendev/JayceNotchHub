# JayceNotchHub demo video

A 34-second, 1080p60 product demo with motion graphics, rendered from code.

- `scenes.html`: every scene, driven by `renderAt(t)` so each frame is deterministic. Also defines the sound cue sheet (`window.SFX`).
- `render.mjs`: opens the page in headless Chrome, captures each frame and encodes `out/video.mp4`.
- `audio.py`: synthesises an original soundtrack and sound effects (no samples) and writes `out/audio.wav`.
- `build.sh`: runs all of the above and muxes `out/JayceNotchHub-demo.mp4` (−14 LUFS).

```bash
./build.sh                          # full render, about 5 minutes
node render.mjs --stills 2,9.5,24   # PNG stills in out/stills for quick review
```

Requires Node 20+, Python 3 with NumPy, ffmpeg and Google Chrome.

Scene timeline (seconds): hook (0–3.5), notch reveal (3.5–7), now playing (7–12), focus timer (12–16),
file shelf (16–20.5), AI agent alerts (20.5–26), hidden menu bar icons (26–29.5), call to action (29.5–34).
