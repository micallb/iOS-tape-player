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


# --- Physical models for loading and unloading -------------------------------------
# Real handling sounds are objects ringing when something excites them: a fingertip
# sliding along a shell (stick-slip friction), hard edges meeting (short impulses), loose
# reels rattling inside the cassette. So each object is a bank of resonators (its
# modes) and every event drives the same bank, the way the real part would ring.

def resonators(exc, bank):
    """Drive a bank of two-pole resonators (freq Hz, decay s, gain) with an excitation."""
    out = np.zeros(len(exc))
    for f, d, g in bank:
        f = f * (1 + rng.uniform(-0.015, 0.015))
        r = np.exp(-1.0 / (d * SR))
        w = 2 * np.pi * f / SR
        # Normalised so every mode peaks at its own gain, whatever its pitch and decay.
        out += signal.lfilter([g * (1 - r) * 2 * np.sin(w)], [1, -2 * r * np.cos(w), r * r], exc)
    return out


def impulse(n, at, amp=1.0, hard=0.3):
    """A contact: a raised-cosine pulse `hard` ms wide (narrower = harder, brighter)."""
    x = np.zeros(n)
    w = max(2, int(hard / 1000 * SR))
    i = int(at * SR)
    if i + w < n:
        x[i:i + w] += amp * 0.5 * (1 - np.cos(2 * np.pi * np.arange(w) / w))
    return x


def friction(n, start, dur, speed, amp=1.0):
    """Stick-slip friction: grains whose rate and size follow the sliding speed."""
    x = np.zeros(n)
    t = 0.0
    while t < dur:
        v = speed(t / dur)
        t += rng.exponential(1.0 / (400 + 2600 * v))
        i = int((start + t) * SR)
        if i < n - 3:
            x[i] += amp * v * rng.uniform(0.2, 1.0) * rng.choice([-1, 1])
    # plus the fine hiss of the surfaces rubbing
    m = int(dur * SR)
    i0 = int(start * SR)
    hiss = rng.standard_normal(m) * np.array([speed(k / m) for k in range(m)]) * amp * 0.05
    b, a = signal.butter(2, [1800 / (SR / 2), 12000 / (SR / 2)], btype="band")
    x[i0:i0 + m] += signal.lfilter(b, a, hiss)[: max(0, min(m, n - i0))]
    return x


def contact(exc, amp=0.5):
    """The crack of the contact itself, heard before anything rings."""
    b, a = signal.butter(2, 3500 / (SR / 2), btype="high")
    return amp * signal.lfilter(b, a, exc) * 0.25


def rattle(n, start, count, spread, amp=0.4):
    """Loose reels knocking about inside a shell after it's jolted: quick, irregular, dying."""
    x = np.zeros(n)
    t = start
    for k in range(count):
        t += rng.uniform(0.15, 1.0) * spread / (k + 1) ** 0.5
        x += impulse(n, t, amp * rng.uniform(0.4, 1.0) * 0.72 ** k, hard=rng.uniform(0.08, 0.18))
    return x


# Hollow polystyrene cassette shell (100 × 64 × 12 mm).
SHELL = [(760, 0.010, 0.5), (1290, 0.008, 0.7), (1870, 0.007, 0.6), (2620, 0.006, 0.55),
         (3440, 0.005, 0.4), (4710, 0.004, 0.3), (6150, 0.003, 0.2)]
# The two hubs and tape packs loose inside it: small, light, bright.
REELS = [(2950, 0.003, 0.6), (4380, 0.0025, 0.5), (6800, 0.002, 0.35), (9200, 0.0015, 0.2)]
# The deck: pressed-steel transport plate and the plastic housing around it.
CHASSIS = [(165, 0.035, 2.0), (290, 0.028, 1.6), (510, 0.02, 1.1), (780, 0.014, 0.8), (1190, 0.01, 0.5)]
# The cassette door / carrier: a thin moulded part.
DOOR = [(590, 0.012, 0.6), (1030, 0.01, 0.7), (1680, 0.008, 0.55), (2540, 0.006, 0.45), (3870, 0.004, 0.3)]
# Small steel springs and latch: long, quiet, inharmonic.
SPRING = [(2280, 0.16, 7.0), (3390, 0.11, 5.0), (5150, 0.07, 3.5), (7020, 0.05, 2.2)]


def close_room(x, mix=0.16):
    """A desk in a small room heard close up: the desk bounce, a few walls, a short tail."""
    n = int(0.12 * SR)
    ir = np.zeros(n)
    ir[0] = 1.0
    for ms, g in [(1.3, 0.45), (2.9, 0.22), (4.6, 0.18), (7.8, 0.12), (11.5, 0.09)]:
        ir[int(ms / 1000 * SR)] += g * rng.choice([-1, 1])
    tail = rng.standard_normal(n) * np.exp(-np.arange(n) / (0.025 * SR)) * 0.06
    b, a = signal.butter(2, 5000 / (SR / 2))
    ir += signal.lfilter(b, a, tail)
    wet = signal.fftconvolve(x, ir)[: len(x)]
    y = (1 - mix) * x + mix * wet / (np.max(np.abs(wet)) + 1e-9) * np.max(np.abs(x))
    # A small-diaphragm mic close up: no rumble, a slightly soft top.
    b, a = signal.butter(2, 60 / (SR / 2), btype="high")
    y = signal.lfilter(b, a, y)
    b, a = signal.butter(1, 13000 / (SR / 2))
    return signal.lfilter(b, a, y)


def door_open():
    # EJECT: the latch lets go with a steel tick, the spring shoves the door, it swings
    # out and clacks against its stop, and the loose reels in the cassette rattle.
    n = int(0.62 * SR)
    latch = impulse(n, 0.004, 0.9, 0.12) + impulse(n, 0.011, 0.35, 0.1)
    swing = friction(n, 0.02, 0.09, lambda u: np.sin(np.pi * u) * 0.5, 0.35)
    stop_hit = impulse(n, 0.118, 1.0, 0.28) + impulse(n, 0.131, 0.3, 0.2)  # hits stop, bounces
    x = resonators(latch, SPRING) * 1.8 + resonators(latch, CHASSIS) * 0.6 + contact(latch, 0.6)
    x += resonators(swing, DOOR) * 0.5
    x += resonators(stop_hit, DOOR) + resonators(stop_hit, CHASSIS) * 0.6 + resonators(stop_hit, SHELL) * 0.45
    x += contact(stop_hit, 0.35)
    x += resonators(rattle(n, 0.122, 6, 0.03, 0.5), REELS) * 0.9
    x += resonators(stop_hit * 0.4, SPRING)
    return finish(close_room(x), 0.88)


def door_close():
    # Door pushed shut: it meets the latch cam, scrapes over it, snaps home against the
    # frame, the cassette settles on the spindles and the reels give a last tick.
    n = int(0.42 * SR)
    push = friction(n, 0.0, 0.05, lambda u: 0.3 + 0.7 * u, 0.3)
    cam = friction(n, 0.05, 0.022, lambda u: 1.0, 0.6)
    snap = impulse(n, 0.074, 1.0, 0.1)
    seat = impulse(n, 0.078, 0.9, 0.35)
    x = resonators(push, DOOR) * 0.35
    x += resonators(cam, DOOR) * 0.5 + resonators(cam, SPRING) * 0.6
    x += resonators(snap, SPRING) * 3 + resonators(snap, DOOR) * 0.7 + contact(snap, 0.6)
    x += resonators(seat, DOOR) + resonators(seat, CHASSIS) * 0.9 + resonators(seat, SHELL) * 0.5
    x += resonators(impulse(n, 0.093, 0.35, 0.25), SHELL)  # cassette drops onto the spindles
    x += resonators(rattle(n, 0.085, 4, 0.025, 0.35), REELS) * 0.8
    return finish(close_room(x), 0.95)


def insert():
    # A cassette pushed into the open carrier: fingers slide it along the guides, its
    # leading edge knocks the back stop, it drops onto the spindles, reels rattle.
    n = int(0.55 * SR)
    slide = friction(n, 0.0, 0.17, lambda u: np.sin(np.pi * min(1, u * 1.15)) ** 0.7, 0.55)
    knock = impulse(n, 0.172, 1.0, 0.25)
    drop = impulse(n, 0.205, 0.8, 0.45)
    x = resonators(slide, SHELL) * 0.6 + resonators(slide, DOOR) * 0.35
    x += resonators(knock, SHELL) + resonators(knock, DOOR) * 0.8 + contact(knock, 0.4)
    x += resonators(drop, CHASSIS) * 0.8 + resonators(drop, SHELL) * 0.6
    x += resonators(impulse(n, 0.212, 0.3, 0.15), REELS)  # hubs find the spindle teeth
    x += resonators(rattle(n, 0.176, 6, 0.035, 0.5), REELS) * 0.9
    return finish(close_room(x), 0.85)


def remove():
    # Taking the cassette out of the open door: hubs pull off the spindle teeth, the
    # shell slides out of the carrier guides, reels rattle as it's lifted away.
    n = int(0.5 * SR)
    unseat = impulse(n, 0.006, 0.5, 0.15) + impulse(n, 0.017, 0.4, 0.15)
    slide = friction(n, 0.03, 0.16, lambda u: np.sin(np.pi * u) ** 0.6, 0.55)
    clear = impulse(n, 0.19, 0.45, 0.3)  # last edge leaves the guide
    x = resonators(unseat, REELS) * 0.9 + resonators(unseat, SHELL) * 0.5 + resonators(unseat * 0.5, CHASSIS)
    x += resonators(slide, SHELL) * 0.6 + resonators(slide, DOOR) * 0.3
    x += resonators(clear, SHELL) * 0.8 + resonators(clear, DOOR) * 0.5 + contact(clear + unseat, 0.3)
    x += resonators(rattle(n, 0.2, 7, 0.05, 0.45), REELS) * 0.9
    x += resonators(rattle(n, 0.2, 3, 0.06, 0.3), SHELL) * 0.4
    return finish(close_room(x), 0.75)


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



def radio_static():
    # FM between stations: dense hiss through the IF filter, a soft ripple of
    # multipath flutter, faint crackles and a distant heterodyne whistle drifting.
    dur = 4.0
    t = t_axis(dur)
    srng = np.random.default_rng(1983)
    n = srng.standard_normal(len(t))
    b, a = signal.butter(3, [180 / (SR / 2), 9500 / (SR / 2)], btype="band")
    hiss = signal.lfilter(b, a, n)
    b, a = signal.butter(2, 1200 / (SR / 2), btype="low")
    body = signal.lfilter(b, a, srng.standard_normal(len(t))) * 0.6
    flutter = 0.78 + 0.12 * np.sin(2 * np.pi * 0.5 * t) + 0.1 * np.sin(2 * np.pi * 2.75 * t + 1.3)
    crackle = np.zeros(len(t))
    for _ in range(26):
        at = int(srng.uniform(0, len(t) - 400))
        k = int(srng.uniform(20, 220))
        crackle[at:at + k] += srng.standard_normal(k) * srng.uniform(0.3, 1.2) * np.hanning(k)
    f = 3100 + 140 * np.sin(2 * np.pi * 0.25 * t)
    whistle = 0.025 * np.sin(2 * np.pi * np.cumsum(f) / SR)
    x = (hiss * 0.8 + body) * flutter + crackle * 0.5 + whistle
    return finish(loop_crossfade(x, 0.4), 0.6, 0)

if __name__ == "__main__":
    for name, fn in [
        ("key_down", key_down), ("key_up", key_up), ("stop", stop), ("pause", pause),
        ("door_open", door_open), ("door_close", door_close), ("insert", insert),
        ("remove", remove), ("flip", flip), ("autostop", autostop), ("click", click), ("reverse", reverse),
        ("wind_loop", wind_loop), ("motor_loop", motor_loop), ("radio_static", radio_static),
    ]:
        write(name, fn())
