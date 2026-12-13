#!/usr/bin/env python3
"""Synthesize the mechanical sound effects used by Spindle.

Every sound is generated from scratch (modal synthesis + filtered noise), so the
app ships with no third-party recordings. Run:  python3 scripts/gen_sounds.py
Output: App/Resources/Sounds/*.wav (44.1 kHz, 16-bit mono)
"""
import os
import wave

import numpy as np
from scipy import signal

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "App", "Resources", "Sounds")
rng = np.random.default_rng(7)


def t_axis(dur):
    return np.arange(int(dur * SR)) / SR


def modes(dur, freqs, decays, amps, jitter=0.0):
    """Sum of exponentially decaying sinusoids (a struck object)."""
    t = t_axis(dur)
    out = np.zeros_like(t)
    for f, d, a in zip(freqs, decays, amps):
        f = f * (1 + jitter * rng.uniform(-1, 1))
        out += a * np.exp(-t / d) * np.sin(2 * np.pi * f * t + rng.uniform(0, 2 * np.pi))
    return out


def burst(dur, lo, hi, decay, amp=1.0):
    """Band-limited noise transient."""
    t = t_axis(dur)
    n = rng.standard_normal(len(t))
    b, a = signal.butter(2, [lo / (SR / 2), min(hi / (SR / 2), 0.99)], btype="band")
    return amp * signal.lfilter(b, a, n) * np.exp(-t / decay)


def thump(dur, f=110, decay=0.02, amp=1.0):
    t = t_axis(dur)
    sweep = f * (1 + 0.6 * np.exp(-t / 0.004))
    return amp * np.sin(2 * np.pi * np.cumsum(sweep) / SR) * np.exp(-t / decay)


def place(buf, snd, at):
    i = int(at * SR)
    end = min(len(buf), i + len(snd))
    buf[i:end] += snd[: end - i]
    return buf


def room(x, size=0.05, mix=0.12):
    """Tiny plastic-box/room reverb so clicks don't sound 'digital'."""
    n = int(size * SR)
    ir = rng.standard_normal(n) * np.exp(-np.arange(n) / (n / 5))
    b, a = signal.butter(2, 3500 / (SR / 2))
    ir = signal.lfilter(b, a, ir)
    ir /= np.max(np.abs(ir)) + 1e-9
    wet = signal.fftconvolve(x, ir)[: len(x)]
    wet /= np.max(np.abs(wet)) + 1e-9
    return x + mix * wet * np.max(np.abs(x))


def plastic_click(dur=0.09, tone=1.0, amp=1.0):
    s = modes(dur, [1150 * tone, 2380 * tone, 3720 * tone, 5600 * tone],
              [0.010, 0.007, 0.005, 0.003], [0.6, 0.5, 0.35, 0.2], jitter=0.04)
    s += burst(dur, 1500, 9000, 0.0025, 0.9)
    return amp * s


def metal_ring(dur=0.25, base=4200, amp=0.15):
    return amp * modes(dur, [base, base * 1.47, base * 2.09], [0.06, 0.04, 0.025], [1, 0.6, 0.3], jitter=0.02)


def finish(x, peak=0.85, fade_ms=4):
    x = x - np.mean(x)
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    n = int(fade_ms / 1000 * SR)
    if n:
        x[-n:] *= np.linspace(1, 0, n)
    return x


def write(name, x):
    os.makedirs(OUT, exist_ok=True)
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print(f"{name}.wav  {len(x) / SR:.2f}s")


def key_down():
    # Heavy mechanical piano key: plastic cap tap, then the latch slamming home.
    b = np.zeros(int(0.32 * SR))
    place(b, plastic_click(0.06, 0.9, 0.5), 0.0)
    place(b, burst(0.05, 300, 2500, 0.012, 0.35), 0.004)  # slide/friction
    place(b, thump(0.12, 95, 0.028, 0.9), 0.030)
    place(b, plastic_click(0.1, 0.75, 1.0), 0.031)
    place(b, metal_ring(0.25, 3900, 0.18), 0.032)
    return finish(room(b, 0.06, 0.18), 0.9)


def key_up():
    b = np.zeros(int(0.22 * SR))
    place(b, metal_ring(0.2, 5100, 0.25), 0.0)  # spring
    place(b, plastic_click(0.07, 1.25, 0.6), 0.018)
    place(b, thump(0.06, 160, 0.012, 0.25), 0.018)
    return finish(room(b, 0.04, 0.15), 0.6)


def stop():
    # Stop key: press + all latched keys popping up.
    b = np.zeros(int(0.42 * SR))
    place(b, plastic_click(0.06, 0.95, 0.6), 0.0)
    place(b, thump(0.1, 90, 0.025, 0.8), 0.022)
    place(b, plastic_click(0.1, 0.8, 0.9), 0.024)
    place(b, metal_ring(0.25, 4600, 0.22), 0.07)
    place(b, plastic_click(0.08, 1.2, 0.7), 0.085)
    place(b, thump(0.06, 170, 0.01, 0.35), 0.086)
    return finish(room(b, 0.06, 0.18), 0.9)


def pause():
    b = np.zeros(int(0.16 * SR))
    place(b, plastic_click(0.06, 1.3, 0.7), 0.0)
    place(b, thump(0.05, 180, 0.01, 0.35), 0.006)
    place(b, plastic_click(0.05, 1.6, 0.4), 0.03)
    return finish(room(b, 0.03, 0.12), 0.55)


def door_open():
    # Latch release, spring shove, door swinging to its stop with a rattle.
    b = np.zeros(int(0.6 * SR))
    place(b, plastic_click(0.05, 1.1, 0.8), 0.0)
    place(b, metal_ring(0.35, 3300, 0.35), 0.01)
    place(b, burst(0.18, 600, 4000, 0.05, 0.25), 0.02)  # swing
    place(b, plastic_click(0.1, 0.7, 1.0), 0.16)
    place(b, thump(0.1, 120, 0.02, 0.6), 0.16)
    for i, at in enumerate([0.2, 0.23, 0.255]):  # cassette rattle
        place(b, plastic_click(0.04, 1.4 + 0.2 * i, 0.35 / (i + 1)), at)
    return finish(room(b, 0.07, 0.2), 0.85)


def door_close():
    b = np.zeros(int(0.35 * SR))
    place(b, burst(0.06, 800, 5000, 0.02, 0.2), 0.0)
    place(b, thump(0.12, 85, 0.03, 1.0), 0.05)
    place(b, plastic_click(0.1, 0.7, 1.0), 0.05)
    place(b, plastic_click(0.05, 1.5, 0.5), 0.075)  # latch catches
    place(b, metal_ring(0.2, 4400, 0.12), 0.076)
    return finish(room(b, 0.06, 0.2), 0.95)


def insert():
    # Cassette sliding into the holder and seating on the spindles.
    b = np.zeros(int(0.5 * SR))
    slide = burst(0.22, 400, 6000, 0.12, 0.3)
    slide *= np.linspace(0.3, 1, len(slide))
    place(b, slide, 0.0)
    place(b, plastic_click(0.08, 0.85, 0.9), 0.2)
    place(b, plastic_click(0.06, 1.3, 0.6), 0.235)
    place(b, thump(0.08, 130, 0.015, 0.5), 0.236)
    return finish(room(b, 0.05, 0.2), 0.8)


def flip():
    # Cassette lifted, turned over in the fingers, set back down.
    b = np.zeros(int(0.7 * SR))
    for i, at in enumerate(np.linspace(0.0, 0.32, 7)):
        place(b, plastic_click(0.04, 1.2 + 0.25 * rng.uniform(), 0.25 + 0.2 * rng.uniform()), at + rng.uniform(0, 0.02))
    place(b, burst(0.3, 1500, 9000, 0.1, 0.12), 0.05)  # tape shell rattle
    place(b, plastic_click(0.08, 0.85, 0.9), 0.48)
    place(b, thump(0.08, 140, 0.015, 0.45), 0.48)
    return finish(room(b, 0.05, 0.15), 0.7)


def autostop():
    # End-of-tape: tension thunk then the keys release.
    b = np.zeros(int(0.5 * SR))
    place(b, thump(0.15, 70, 0.04, 0.8), 0.0)
    place(b, burst(0.08, 200, 1200, 0.02, 0.4), 0.0)
    place(b, metal_ring(0.3, 4000, 0.25), 0.12)
    place(b, plastic_click(0.08, 1.1, 0.9), 0.13)
    place(b, thump(0.06, 170, 0.012, 0.4), 0.13)
    return finish(room(b, 0.06, 0.2), 0.85)


def click():
    b = np.zeros(int(0.08 * SR))
    place(b, plastic_click(0.05, 1.8, 0.8), 0.0)
    return finish(room(b, 0.02, 0.1), 0.45)


def reverse():
    # Auto-reverse solenoid flipping the head.
    b = np.zeros(int(0.3 * SR))
    place(b, thump(0.07, 140, 0.012, 0.6), 0.0)
    place(b, plastic_click(0.06, 1.0, 0.8), 0.0)
    place(b, metal_ring(0.2, 3600, 0.2), 0.005)
    place(b, plastic_click(0.05, 1.4, 0.6), 0.07)
    return finish(room(b, 0.05, 0.18), 0.7)


def loop_crossfade(x, fade=0.25):
    n = int(fade * SR)
    head, body, tail = x[:n], x[n:-n], x[-n:]
    w = np.linspace(0, 1, n)
    joined = tail * (1 - w) + head * w
    return np.concatenate([body, joined])


def wind_loop():
    # Fast-wind: motor whine + spinning reels + tape hiss rushing past the guides.
    dur = 2.6
    t = t_axis(dur)
    f0 = 310 * (1 + 0.004 * np.sin(2 * np.pi * 3.0 * t))
    ph = 2 * np.pi * np.cumsum(f0) / SR
    motor = sum(a * np.sin(k * ph) for k, a in [(1, 0.3), (2, 0.18), (3, 0.12), (5, 0.05), (8, 0.03)])
    n = rng.standard_normal(len(t))
    b, a = signal.butter(2, [1800 / (SR / 2), 9000 / (SR / 2)], btype="band")
    rush = signal.lfilter(b, a, n) * (0.55 + 0.25 * np.sin(2 * np.pi * 7.5 * t))
    b, a = signal.butter(2, [120 / (SR / 2), 600 / (SR / 2)], btype="band")
    rumble = signal.lfilter(b, a, rng.standard_normal(len(t))) * 0.35
    x = 0.5 * motor + 0.7 * rush + rumble
    return finish(loop_crossfade(x), 0.5, 0)


def motor_loop():
    # Play-speed capstan motor and the faint tick of the mechanism.
    dur = 3.2
    t = t_axis(dur)
    f0 = 92 * (1 + 0.003 * np.sin(2 * np.pi * 0.625 * t))
    ph = 2 * np.pi * np.cumsum(f0) / SR
    hum = 0.25 * np.sin(ph) + 0.12 * np.sin(2 * ph) + 0.06 * np.sin(3 * ph)
    n = rng.standard_normal(len(t))
    b, a = signal.butter(2, [2500 / (SR / 2), 7000 / (SR / 2)], btype="band")
    hiss = signal.lfilter(b, a, n) * 0.12
    ticks = np.zeros(len(t))
    for at in np.arange(0, dur, 0.625):
        place(ticks, plastic_click(0.02, 2.2, 0.05), at)
    x = hum + hiss + ticks
    return finish(loop_crossfade(x, 0.3), 0.35, 0)


if __name__ == "__main__":
    for name, fn in [
        ("key_down", key_down), ("key_up", key_up), ("stop", stop), ("pause", pause),
        ("door_open", door_open), ("door_close", door_close), ("insert", insert),
        ("flip", flip), ("autostop", autostop), ("click", click), ("reverse", reverse),
        ("wind_loop", wind_loop), ("motor_loop", motor_loop),
    ]:
        write(name, fn())
