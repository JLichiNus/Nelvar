#!/usr/bin/env python3
"""The Rejection's sounds (fx/rejection/), synthesized: run from the project root.

    python3 tools/gen_rejection_sounds.py

Writes assets/audio/sfx/rejection_*.wav (44.1 kHz, 16-bit mono):
  rift_open    a rift snaps open: a sharp crackle over a low thump, a cold shimmer after
  rupture_hum  a reality tearing (loops seamlessly, 4 s): a low beating drone and rumble
  tear_crackle cracks crawl out from the Wanderer: dense electric crackle, a rising rip
  tear_open    the cracks part: a swelling whoosh, glass tinkling, a falling sub
  arrive       the next reality takes the Wanderer: a deep boom and a bright tail
Seeded: the same files every run.
"""
import os
import wave

import numpy as np

RATE = 44100
OUT = "assets/audio/sfx"
rng = np.random.default_rng(20261202)


def t_of(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def lowpass(x, cutoff):
    """One-pole low-pass; `cutoff` a number or an array (Hz) per sample."""
    cutoff = np.broadcast_to(np.asarray(cutoff, dtype=float), x.shape)
    a = 1.0 - np.exp(-2.0 * np.pi * cutoff / RATE)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += a[i] * (x[i] - acc)
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def bandpass(x, low, high):
    return highpass(lowpass(x, high), low)


def env(t, attack, decay):
    """Fast attack, exponential decay."""
    return np.minimum(t / max(attack, 1e-4), 1.0) * np.exp(-np.maximum(t - attack, 0.0) / decay)


def sweep(t, f0, f1):
    """A sine gliding from f0 to f1 over t (exponentially)."""
    f = f0 * (f1 / f0) ** (t / t[-1])
    return np.sin(2.0 * np.pi * np.cumsum(f) / RATE)


def crackle(length, rate_from, rate_to, low=1800.0, high=9000.0, burst=0.004):
    """Random clicks, `rate_from` to `rate_to` a second, each a tiny burst of noise."""
    n = int(length * RATE)
    out = np.zeros(n)
    rates = np.linspace(rate_from, rate_to, n)
    hits = np.nonzero(rng.random(n) < rates / RATE)[0]
    size = int(burst * RATE)
    shape = np.exp(-np.arange(size) / (size / 4.0))
    for h in hits:
        part = rng.standard_normal(size) * shape * rng.uniform(0.2, 1.0) ** 2
        end = min(n, h + size)
        out[h:end] += part[: end - h]
    return bandpass(out, low, high)


def shimmer(t, count, low, high, life):
    """Glassy tinkles: short high sines at random moments."""
    out = np.zeros_like(t)
    for _ in range(count):
        start = rng.uniform(0.0, t[-1] * 0.85)
        f = rng.uniform(low, high)
        local = np.maximum(t - start, 0.0)
        out += np.sin(2 * np.pi * f * local) * env(local, 0.002, life * rng.uniform(0.5, 1.5)) \
            * (t >= start) * rng.uniform(0.3, 1.0)
    return out


def write(name, x, peak=0.89):
    x = x - np.mean(x)
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    # Tiny fades so nothing clicks at the ends.
    fade = int(0.004 * RATE)
    x[:fade] *= np.linspace(0, 1, fade)
    x[-fade:] *= np.linspace(1, 0, fade)
    data = (x * 32767).astype(np.int16)
    path = os.path.join(OUT, "rejection_%s.wav" % name)
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.tobytes())
    print("wrote", path, "%.2f s" % (len(x) / RATE))


def rift_open():
    t = t_of(1.1)
    snap = crackle(1.1, 2600, 0, 1500, 8000, 0.003) * env(t, 0.001, 0.09) * 2.5
    thump = sweep(t, 70, 32) * env(t, 0.004, 0.22) * 0.9
    rumble = lowpass(rng.standard_normal(len(t)), 180) * env(t, 0.01, 0.35) * 2.0
    cold = (np.sin(2 * np.pi * 880 * t) + 0.6 * np.sin(2 * np.pi * 1187 * t)) \
        * env(np.maximum(t - 0.05, 0), 0.08, 0.35) * (t > 0.05) * 0.08 \
        * (0.6 + 0.4 * np.sin(2 * np.pi * 9 * t))
    return snap + thump + rumble + cold


def rupture_hum():
    # 4 s, every partial a whole number of cycles in it: the loop has no seam.
    length = 4.0
    t = t_of(length)
    drone = np.zeros_like(t)
    for f, amp in [(41.0, 1.0), (41.5, 0.8), (55.0, 0.6), (82.25, 0.35), (110.0, 0.18), (164.5, 0.08)]:
        drone += np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * amp
    # Rumble: noise made periodic by blending its end into its start.
    noise = lowpass(lowpass(rng.standard_normal(len(t) + RATE), 140), 140)
    body, tail = noise[: len(t)].copy(), noise[len(t):]
    blend = np.linspace(0, 1, RATE)
    body[:RATE] = body[:RATE] * blend + tail * (1 - blend)
    pulse = 0.75 + 0.25 * np.sin(2 * np.pi * 0.5 * t)
    return (drone * 0.5 + body * 9.0) * pulse


def tear_crackle():
    t = t_of(1.8)
    clicks = crackle(1.8, 300, 4200, 1200, 10000, 0.005) * (0.4 + 0.6 * np.minimum(t / 1.2, 1.0))
    zaps = crackle(1.8, 20, 120, 300, 2500, 0.03) * 0.6
    rip = sweep(t, 90, 420) * np.minimum(t / 1.6, 1.0) ** 2 * 0.25 \
        * (0.7 + 0.3 * np.sign(np.sin(2 * np.pi * 31 * t)))
    rip = lowpass(rip, 1600)
    swell = lowpass(rng.standard_normal(len(t)), np.linspace(200, 1400, len(t))) \
        * np.minimum(t / 1.8, 1.0) ** 2 * 1.2
    return clicks * 1.4 + zaps + rip + swell


def tear_open():
    t = t_of(2.4)
    cutoff = 150 + 3200 * np.sin(np.pi * np.minimum(t / 2.0, 1.0)) ** 2
    whoosh = lowpass(rng.standard_normal(len(t)), cutoff) * np.sin(np.pi * np.minimum(t / 2.3, 1.0)) * 2.4
    glass = highpass(shimmer(t, 70, 2200, 7000, 0.18), 1500) * 0.35
    sub = sweep(t, 55, 24) * np.sin(np.pi * np.minimum(t / 2.4, 1.0)) * 0.7
    shards = crackle(2.4, 900, 100, 2500, 9000, 0.002) * 0.8
    return whoosh + glass + sub + shards


def arrive():
    t = t_of(2.0)
    boom = sweep(t, 62, 26) * env(t, 0.006, 0.45) * 1.2
    blast = lowpass(rng.standard_normal(len(t)), 900) * env(t, 0.002, 0.16) * 3.0
    air = lowpass(rng.standard_normal(len(t)), np.linspace(4000, 300, len(t))) * env(t, 0.02, 0.6) * 0.9
    bright = highpass(shimmer(t, 40, 1800, 5200, 0.5), 1200) * env(t, 0.05, 0.7) * 0.4
    return boom + blast + air + bright


if __name__ == "__main__":
    write("rift_open", rift_open())
    write("rupture_hum", rupture_hum(), 0.8)
    write("tear_crackle", tear_crackle())
    write("tear_open", tear_open())
    write("arrive", arrive())
