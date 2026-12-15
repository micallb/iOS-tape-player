#!/usr/bin/env python3
"""Cut Spindle's mechanical sounds from real cassette-player recordings.

Every source is public domain (CC0): free for commercial use, no attribution needed.
Download them into one folder, then run:

    python3 scripts/import_sounds.py <folder>

  sony_snap.wav  freesound.org/s/477684  "Button snap sound from a vintage Sony Cassette
                 Player" by Joao_Janz (CC0). The keys: play, stop, pause, release, auto-stop.
  bsb_0571.wav   bigsoundbank.com/sound-0571 "Cassette Player: Cassette" by Joseph Sardin
                 (CC0). The door opening and closing, the cassette going in and coming out.

Writes 44.1 kHz 16-bit mono WAVs to App/Resources/Sounds. gen_sounds.py synthesizes the
rest (UI click, flip, reverse, the loops) and leaves these files alone.
"""
import os
import sys
import wave

import numpy as np
from scipy import signal

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "App", "Resources", "Sounds")
RECORDED = ["key_down", "key_up", "stop", "pause", "autostop",
            "door_open", "door_close", "insert", "remove"]


def load(path):
    with wave.open(path) as w:
        sr, ch, sw = w.getframerate(), w.getnchannels(), w.getsampwidth()
        raw = w.readframes(w.getnframes())
    if sw == 2:
        x = np.frombuffer(raw, np.int16) / 32768.0
    elif sw == 3:
        b = np.frombuffer(raw, np.uint8).reshape(-1, 3)
        v = (b[:, 0].astype(np.int32) | (b[:, 1].astype(np.int32) << 8) | (b[:, 2].astype(np.int32) << 16))
        x = np.where(v >= 1 << 23, v - (1 << 24), v) / float(1 << 23)
    else:
        x = np.frombuffer(raw, np.int32) / float(1 << 31)
    x = x.reshape(-1, ch).mean(axis=1)
    if sr != SR:
        g = np.gcd(sr, SR)
        x = signal.resample_poly(x, SR // g, sr // g)
    # Rumble and DC go: nothing in a cassette mechanism lives below 40 Hz.
    return signal.sosfiltfilt(signal.butter(2, 40 / (SR / 2), "high", output="sos"), x)


def cut(x, start, end, fade_in_ms=3, fade_out_ms=40):
    y = x[int(start * SR):int(end * SR)].copy()
    n = int(fade_in_ms / 1000 * SR)
    y[:n] *= np.linspace(0, 1, n)
    n = min(int(fade_out_ms / 1000 * SR), len(y))
    y[-n:] *= np.linspace(1, 0, n) ** 2
    return y


def quiet_tail(y, floor_db=-52):
    """A gentle expander: room hiss between the clicks sinks instead of hanging on."""
    win = int(0.004 * SR)
    env = np.sqrt(np.convolve(y ** 2, np.ones(win) / win, mode="same")) + 1e-9
    ref = env.max()
    db = 20 * np.log10(env / ref)
    gain = np.clip((db - floor_db) / 12, 0, 1)
    gain = np.convolve(gain, np.ones(win) / win, mode="same")
    return y * (0.15 + 0.85 * gain)


def rate(y, r):
    """Play r times faster: a smaller, tighter key sounds higher and shorter."""
    return signal.resample(y, int(len(y) / r))


def mix(*parts):
    n = max(int(at * SR) + len(p) for p, at, _ in parts)
    out = np.zeros(n)
    for p, at, g in parts:
        i = int(at * SR)
        out[i:i + len(p)] += p * g
    return out


def norm(y, peak):
    return y / np.abs(y).max() * peak


def write(name, y):
    os.makedirs(OUT, exist_ok=True)
    data = (np.clip(y, -1, 1) * 32767).astype(np.int16)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print(f"{name}.wav  {len(y) / SR:.3f}s")


def main(folder):
    snap = load(os.path.join(folder, "sony_snap.wav"))
    bsb = load(os.path.join(folder, "bsb_0571.wav"))

    # The Sony key: one snap-action switch, its echoes gone by ~25 ms.
    s = quiet_tail(cut(snap, 0.0, 0.16, 1, 60))
    s = norm(s, 1.0)

    write("key_down", norm(s, 0.89))
    # Releasing a key: the same switch letting go, lighter and a touch higher.
    write("key_up", norm(rate(s, 1.12), 0.5))
    # Pause is a smaller latch on the same mechanism.
    write("pause", norm(rate(s, 1.06), 0.72))
    # Stop: its own key goes down, then the play key it unlatches springs back up.
    write("stop", norm(mix((rate(s, 0.94), 0, 1.0), (rate(s, 1.12), 0.032, 0.42)), 0.89))
    # Auto-stop: the end-of-tape trip lets go, a beat later the key pops up.
    write("autostop", norm(mix((rate(s, 0.86), 0, 0.8), (rate(s, 1.1), 0.055, 0.55)), 0.8))

    # Door and cassette handling: one real machine, so they sound like one object.
    write("door_open", norm(quiet_tail(cut(bsb, 11.70, 11.98)), 0.89))
    write("door_close", norm(quiet_tail(cut(bsb, 27.96, 28.24)), 0.89))
    write("insert", norm(quiet_tail(cut(bsb, 4.10, 4.95, 6, 80)), 0.7))
    write("remove", norm(quiet_tail(cut(bsb, 13.84, 14.58, 6, 80)), 0.7))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
