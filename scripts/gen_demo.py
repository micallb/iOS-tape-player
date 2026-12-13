#!/usr/bin/env python3
"""Synthesize the original demo tape that ships with Spindle (no samples, no licensing).

Writes App/Resources/Demo/*.m4a (needs ffmpeg).
"""
import os
import subprocess
import tempfile
import wave

import numpy as np
from scipy import signal

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "App", "Resources", "Demo")


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def env(n, a=0.01, d=0.3, s=0.6, r=0.3, length=None):
    length = length or n
    t = np.arange(n) / SR
    e = np.minimum(1, t / a)
    e *= np.where(t < a + d, 1 - (1 - s) * np.clip((t - a) / d, 0, 1), s)
    rel_start = max(0, length - int(r * SR))
    rel = np.ones(n)
    rel[rel_start:] = np.linspace(1, 0, n - rel_start)
    return e * rel


def epiano(f, dur, vel=0.5):
    n = int(dur * SR)
    t = np.arange(n) / SR
    mod = np.sin(2 * np.pi * f * 14 * t) * 1.4 * np.exp(-t * 7)
    car = np.sin(2 * np.pi * f * t + mod) + 0.25 * np.sin(2 * np.pi * 2 * f * t)
    return vel * car * env(n, 0.004, 1.2, 0.25, 0.25)


def pad(f, dur, vel=0.2):
    n = int(dur * SR)
    t = np.arange(n) / SR
    x = sum(signal.sawtooth(2 * np.pi * f * (1 + dt) * t) for dt in (-0.004, 0, 0.005))
    b, a = signal.butter(2, 1800 / (SR / 2))
    return vel * signal.lfilter(b, a, x) * env(n, 0.6, 0.5, 0.8, 0.8)


def bass(f, dur, vel=0.5):
    n = int(dur * SR)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * f * t) + 0.3 * np.sin(4 * np.pi * f * t)
    return vel * x * env(n, 0.005, 0.25, 0.7, 0.08)


def kick():
    n = int(0.35 * SR)
    t = np.arange(n) / SR
    f = 48 + 90 * np.exp(-t / 0.03)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.12)


def snare(rng):
    n = int(0.25 * SR)
    t = np.arange(n) / SR
    b, a = signal.butter(2, [1200 / (SR / 2), 7000 / (SR / 2)], btype="band")
    return 0.6 * signal.lfilter(b, a, rng.standard_normal(n)) * np.exp(-t / 0.06) + 0.3 * np.sin(2 * np.pi * 190 * t) * np.exp(-t / 0.04)


def hat(rng):
    n = int(0.06 * SR)
    t = np.arange(n) / SR
    b, a = signal.butter(2, 7000 / (SR / 2), btype="high")
    return 0.25 * signal.lfilter(b, a, rng.standard_normal(n)) * np.exp(-t / 0.015)


def add(buf, x, at, pan=0.0):
    i = int(at * SR)
    end = min(buf.shape[1], i + len(x))
    if end <= i:
        return
    l, r = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
    buf[0, i:end] += x[: end - i] * l
    buf[1, i:end] += x[: end - i] * r


def song(seed, bpm, chords, melody_scale, bars, title):
    rng = np.random.default_rng(seed)
    beat = 60 / bpm
    total = bars * 4 * beat + 3
    buf = np.zeros((2, int(total * SR)))
    for bar in range(bars):
        root, quality = chords[bar % len(chords)]
        t0 = bar * 4 * beat
        notes = [root + i for i in quality]
        for k, nn in enumerate(notes):
            add(buf, pad(midi(nn), 4 * beat + 0.4), t0, pan=-0.4 + 0.4 * k)
        for step in range(8):  # epiano comping
            if rng.random() < 0.55:
                nn = notes[rng.integers(len(notes))] + 12
                add(buf, epiano(midi(nn), beat * 1.5, 0.22), t0 + step * beat / 2 + rng.uniform(0, 0.012), pan=0.25)
        for step, nn in enumerate([root - 12, root - 12, root - 5, root - 12]):
            add(buf, bass(midi(nn), beat * 0.9, 0.55), t0 + step * beat)
        if bar >= 2:
            for b4 in range(4):
                add(buf, kick() * 0.8, t0 + b4 * beat) if b4 in (0, 2) else add(buf, snare(rng) * 0.6, t0 + b4 * beat)
                for h in range(2):
                    add(buf, hat(rng), t0 + b4 * beat + h * beat / 2 + 0.008, pan=0.3)
        if bar >= 4:  # melody
            for step in range(4):
                if rng.random() < 0.7:
                    nn = melody_scale[rng.integers(len(melody_scale))] + 24
                    add(buf, epiano(midi(nn), beat * 2, 0.32), t0 + step * beat, pan=-0.15)
    # gentle tape-ish glue: lowpass + soft clip + fade
    b, a = signal.butter(2, 12000 / (SR / 2))
    buf = signal.lfilter(b, a, buf, axis=1)
    buf = np.tanh(buf / (np.max(np.abs(buf)) + 1e-9) * 1.6) / np.tanh(1.6) * 0.85
    fade = int(2.5 * SR)
    buf[:, -fade:] *= np.linspace(1, 0, fade)
    buf[:, : int(0.05 * SR)] *= np.linspace(0, 1, int(0.05 * SR))
    return buf


def save_m4a(name, buf):
    os.makedirs(OUT, exist_ok=True)
    with tempfile.TemporaryDirectory() as d:
        wav = os.path.join(d, "x.wav")
        data = (np.clip(buf.T, -1, 1) * 32767).astype(np.int16)
        with wave.open(wav, "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(data.tobytes())
        out = os.path.join(OUT, name + ".m4a")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "aac", "-b:a", "160k", out], check=True)
        print(out, f"{buf.shape[1] / SR:.1f}s")


if __name__ == "__main__":
    # Original compositions written for this app.
    save_m4a("demo_a1_static_bloom", song(1, 84, [(57, [0, 3, 7, 10]), (53, [0, 4, 7, 11]), (48, [0, 4, 7, 11]), (55, [0, 4, 7, 10])], [57, 60, 62, 64, 67], 14, "Static Bloom"))
    save_m4a("demo_a2_window_seat", song(5, 96, [(50, [0, 3, 7, 10]), (55, [0, 4, 7, 10]), (48, [0, 4, 7, 11]), (57, [0, 3, 7, 10])], [50, 53, 55, 57, 60], 12, "Window Seat"))
    save_m4a("demo_b1_night_drive", song(3, 90, [(52, [0, 3, 7, 10]), (48, [0, 4, 7, 11]), (55, [0, 4, 7, 11]), (50, [0, 4, 7, 10])], [52, 55, 57, 59, 62], 16, "Night Drive"))
