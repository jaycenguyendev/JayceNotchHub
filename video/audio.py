"""Synthesises an original soundtrack and sound effects for the demo video.

Everything is generated from scratch (no samples), so the result is free to use.
Reads out/sfx.json (written by render.mjs) and writes out/audio.wav.
"""
import json
import wave
from pathlib import Path

import numpy as np

SR = 48000
DURATION = 34.0
BPM = 112
BEAT = 60 / BPM
N = int(SR * DURATION)
OUT = Path(__file__).parent / "out"
rng = np.random.default_rng(11)


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def t_axis(seconds):
    return np.arange(int(seconds * SR)) / SR


def place(buf, start, sig, pan=0.0, gain=1.0):
    i = int(start * SR)
    if i >= len(buf):
        return
    left, right = np.cos((pan + 1) * np.pi / 4) * 1.414, np.sin((pan + 1) * np.pi / 4) * 1.414
    j = min(len(buf), i + len(sig))
    buf[i:j, 0] += sig[: j - i] * left * gain
    buf[i:j, 1] += sig[: j - i] * right * gain


def envelope(n, attack, release):
    env = np.ones(n)
    a, r = int(attack * SR), int(release * SR)
    if a:
        env[:a] = np.linspace(0, 1, a)
    if r:
        env[-r:] *= np.linspace(1, 0, r)
    return env


def lowpass(sig, cutoff):
    # One-pole low-pass, good enough for softening pads and noise.
    a = np.exp(-2 * np.pi * cutoff / SR)
    out = np.empty_like(sig)
    acc = 0.0
    for i, x in enumerate(sig):
        acc = (1 - a) * x + a * acc
        out[i] = acc
    return out


def reverb(stereo, seconds=2.2, mix=0.22):
    n = int(seconds * SR)
    ir_t = np.arange(n) / SR
    out = np.empty_like(stereo)
    for ch in range(2):
        ir = rng.standard_normal(n) * np.exp(-ir_t * 3.2)
        ir /= np.sqrt(np.sum(ir ** 2))
        size = 1 << int(np.ceil(np.log2(len(stereo) + n)))
        wet = np.fft.irfft(np.fft.rfft(stereo[:, ch], size) * np.fft.rfft(ir, size), size)[: len(stereo)]
        out[:, ch] = stereo[:, ch] * (1 - mix) + wet * mix
    return out


# ---------------- Music ----------------
music = np.zeros((N, 2))

# Warm pad: Fmaj9 → Am7 → Dm9 → Bbmaj7, two bars each.
CHORDS = [[53, 57, 60, 64, 67], [57, 60, 64, 67, 72], [50, 57, 60, 65, 64], [46, 53, 57, 62, 65]]
BAR = 4 * BEAT
start = 0.0
ci = 0
while start < DURATION:
    length = 2 * BAR
    t = t_axis(length + 0.6)
    pad = np.zeros_like(t)
    for k, note in enumerate(CHORDS[ci % 4]):
        f = midi(note)
        detune = 1 + 0.003 * (k - 2)
        pad += np.sin(2 * np.pi * f * detune * t) + 0.35 * np.sin(2 * np.pi * f * 2.003 * t)
    pad *= envelope(len(t), 0.5, 0.9) * 0.035
    place(music, start, pad, pan=-0.15 if ci % 2 else 0.15)
    start += length
    ci += 1

# Bass on the chord roots, eighth-note pulse once the features start.
for b in range(int(DURATION / BEAT) * 2):
    at = b * BEAT / 2
    if at < 3.5 or at > 30.0:
        continue
    root = CHORDS[int(at // (2 * BAR)) % 4][0] - 12
    t = t_axis(BEAT / 2)
    note = np.sin(2 * np.pi * midi(root) * t) * np.exp(-t * 7) * 0.16
    place(music, at, note)

# Drums: soft kick on beats, hats on off-beats, from the reveal to the CTA.
def kick():
    t = t_axis(0.35)
    f = 120 * np.exp(-t * 18) + 45
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 9) * 0.5


def hat():
    t = t_axis(0.06)
    noise = rng.standard_normal(len(t))
    noise = noise - lowpass(noise, 6000)
    return noise * np.exp(-t * 70) * 0.06


beat_i = 0
at = 3.5
while at < 30.0:
    place(music, at, kick())
    place(music, at + BEAT / 2, hat(), pan=0.3)
    if beat_i % 2:
        place(music, at + BEAT * 0.75, hat() * 0.6, pan=-0.3)
    at += BEAT
    beat_i += 1

# Gentle ending swell over the CTA.
t = t_axis(4.0)
swell = sum(np.sin(2 * np.pi * midi(n) * t) for n in [53, 60, 65, 69, 72]) * envelope(len(t), 0.8, 2.6) * 0.045
place(music, 30.0, swell)


# ---------------- Sound effects ----------------
sfx = np.zeros((N, 2))


def whoosh(length=0.55, gain=0.35):
    t = t_axis(length)
    noise = rng.standard_normal(len(t))
    sweep = np.sin(np.pi * t / length) ** 2
    bright = noise - lowpass(noise, 900)
    return lowpass(bright * sweep, 5000) * gain


def pop():
    t = t_axis(0.18)
    f = 900 * np.exp(-t * 25) + 380
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 22) * 0.3


def soft():
    return whoosh(0.4, 0.14)


def tick():
    t = t_axis(0.03)
    return np.sin(2 * np.pi * 2400 * t) * np.exp(-t * 200) * 0.18


def drop():
    t = t_axis(0.3)
    thump = np.sin(2 * np.pi * (140 * np.exp(-t * 14) + 60) * t) * np.exp(-t * 14) * 0.35
    blip = np.sin(2 * np.pi * 1320 * t) * np.exp(-t * 30) * 0.12
    return thump + blip


def chime():
    t = t_axis(1.6)
    sig = np.zeros_like(t)
    for f, g in [(1046.5, 1), (1568, 0.6), (2093, 0.35), (2637, 0.2)]:
        sig += g * np.sin(2 * np.pi * f * t) * np.exp(-t * 3.2)
    second = np.zeros_like(t)
    off = int(0.12 * SR)
    for f, g in [(1318.5, 1), (1975.5, 0.5), (2637, 0.3)]:
        second[off:] += g * np.sin(2 * np.pi * f * t[:-off]) * np.exp(-t[:-off] * 3.2)
    return (sig + second) * 0.09


def impact():
    t = t_axis(1.8)
    boom = np.sin(2 * np.pi * (70 * np.exp(-t * 4) + 38) * t) * np.exp(-t * 3) * 0.55
    noise = rng.standard_normal(len(t))
    air = lowpass(noise, 2500) * np.exp(-t * 5) * 0.25
    return boom + air


FX = {"whoosh": whoosh, "pop": pop, "soft": soft, "tick": tick, "drop": drop, "chime": chime, "impact": impact}

cues = json.loads((OUT / "sfx.json").read_text())
for cue in cues:
    kind = cue["type"]
    if kind == "ticks":
        steps = int(cue.get("dur", 1) / 0.09)
        for k in range(steps):
            place(sfx, cue["t"] + k * 0.09, tick(), pan=0.2 if k % 2 else -0.2, gain=0.7)
        continue
    place(sfx, cue["t"], FX[kind](), pan=0.0)

# ---------------- Mix ----------------
mix = reverb(music * 0.9, 2.4, 0.28) + reverb(sfx, 1.2, 0.18)
fade = int(2.5 * SR)
mix[-fade:] *= np.linspace(1, 0, fade)[:, None]
mix[: int(0.05 * SR)] *= np.linspace(0, 1, int(0.05 * SR))[:, None]
peak = np.max(np.abs(mix))
mix = mix / peak * 0.89

OUT.mkdir(exist_ok=True)
pcm = (mix * 32767).astype("<i2")
with wave.open(str(OUT / "audio.wav"), "wb") as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(pcm.tobytes())
print(f"Wrote {OUT / 'audio.wav'} ({DURATION:.0f}s)")
