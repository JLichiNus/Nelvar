#!/usr/bin/env python3
"""The Rejection's sounds (fx/rejection/), synthesized: run from the project root.

    python3 tools/gen_rejection_sounds.py

Writes assets/audio/sfx/rejection_*.wav (44.1 kHz, 16-bit mono):
  rift_open    a rift snaps open: a sharp crackle over a low thump, a cold shimmer after
  rupture_hum  a reality tearing (loops seamlessly, 4 s): a low beating drone and rumble
  tear_crackle cracks crawl out from the Wanderer: dense electric crackle, a rising rip
  tear_open    the cracks part: a swelling whoosh, glass tinkling, a falling sub
  arrive       the next reality takes the Wanderer: a deep boom and a bright tail
  eruption_rumble  the volcano about to erupt (loops seamlessly, 4 s): the ground's rumble,
               lava gurgling in it
  eruption_blast   it erupts under the Wanderer: a boom, rock cracking, a long roar of fire
  eruption_flood   the lava comes over the brim: a roar swelling to the blast, hissing, gurgling
  crevasse_groan   the ice cave about to split (loops seamlessly, 4 s): the ice groaning under
               its own weight, creaking, a cold ring in it
  crevasse_split   the ice splits under the Wanderer: cracks racing off, then it bursts
  crevasse_fall    the fall down the crevasse: air rushing past close walls, shards ringing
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


def looped(make, length, blend=1.0):
    """`make(seconds)` of noise made periodic: its end blended into its start."""
    n, over = int(length * RATE), int(blend * RATE)
    x = make(length + blend)
    body, tail = x[:n].copy(), x[n:n + over]
    k = np.linspace(0, 1, over)
    # Equal power: noise blended straight would dip in the middle of the seam.
    body[:over] = body[:over] * np.sin(k * np.pi / 2) + tail * np.cos(k * np.pi / 2)
    return body


def eruption_rumble():
    length = 4.0
    t = t_of(length)

    def ground(seconds):
        noise = rng.standard_normal(int(seconds * RATE))
        return lowpass(lowpass(noise, 90), 120)

    def grit(seconds):
        return bandpass(rng.standard_normal(int(seconds * RATE)), 180, 520)

    def gurgle(seconds):
        # Bubbles of lava: short low sweeps upward at random moments.
        out = np.zeros(int(seconds * RATE))
        for _ in range(int(seconds * 7)):
            size = int(rng.uniform(0.06, 0.16) * RATE)
            start = rng.integers(0, len(out) - size)
            tt = np.arange(size) / RATE
            f = rng.uniform(70, 150)
            out[start:start + size] += np.sin(2 * np.pi * (f * tt + f * 3.0 * tt * tt)) \
                * np.sin(np.pi * np.arange(size) / size) ** 2 * rng.uniform(0.3, 1.0)
        return out

    drone = np.zeros_like(t)
    for f, amp in [(32.0, 1.0), (32.5, 0.7), (48.0, 0.5), (64.25, 0.25)]:
        drone += np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * amp
    heave = 0.7 + 0.3 * np.sin(2 * np.pi * 0.5 * t) * np.sin(2 * np.pi * 0.75 * t + 1.0)
    return (looped(ground, length) * 16.0 + drone * 0.35) * heave + looped(grit, length) * 0.7 \
        + looped(gurgle, length) * 0.35


def eruption_blast():
    t = t_of(3.2)
    boom = sweep(t, 78, 22) * env(t, 0.004, 0.6) * 1.5
    burst = lowpass(rng.standard_normal(len(t)), 1500) * env(t, 0.002, 0.13) * 3.2
    rocks = crackle(3.2, 700, 0, 350, 3200, 0.012) * env(t, 0.01, 0.5) * 2.2
    # The column's roar, flapping, dying as it falls behind.
    flap = 0.75 + 0.25 * lowpass(rng.standard_normal(len(t)), 14) * 24.0
    roar = lowpass(rng.standard_normal(len(t)), 260 + 1500 * np.exp(-t / 0.9)) * flap \
        * np.minimum(t / 0.08, 1.0) * np.exp(-np.maximum(t - 0.7, 0.0) / 0.75) * 2.4
    return np.tanh((boom + burst + rocks + roar) * 0.8)


def eruption_flood():
    t = t_of(1.15)
    k = t / t[-1]
    surge = lowpass(lowpass(rng.standard_normal(len(t)), 90 + 520 * k ** 2), 900) * (0.15 + k ** 1.6) * 5.0
    hiss = highpass(lowpass(rng.standard_normal(len(t)), 5200), 1700) * np.sin(np.pi * np.minimum(k * 1.15, 1.0)) * 0.3
    sub = sweep(t, 30, 66) * k ** 1.3 * 0.8
    rock = crackle(1.15, 260, 40, 250, 2600, 0.014) * (1.0 - 0.6 * k) * 1.6
    gurgle = np.zeros_like(t)
    for _ in range(16):
        size = int(rng.uniform(0.05, 0.12) * RATE)
        start = rng.integers(0, len(t) - size)
        tt = np.arange(size) / RATE
        f = rng.uniform(80, 190)
        gurgle[start:start + size] += np.sin(2 * np.pi * (f * tt + f * 3.5 * tt * tt)) \
            * np.sin(np.pi * np.arange(size) / size) ** 2 * rng.uniform(0.3, 1.0)
    return np.tanh((surge + hiss + sub + rock + gurgle * 0.5) * 0.9)


def crevasse_groan():
    length = 4.0
    t = t_of(length)

    def ground(seconds):
        return lowpass(lowpass(rng.standard_normal(int(seconds * RATE)), 110), 110)

    def groan(seconds):
        # Ice bending: low tones that sag and rise, rough as a bow on a string.
        out = np.zeros(int(seconds * RATE))
        for _ in range(int(seconds * 1.6)):
            size = int(rng.uniform(0.7, 1.5) * RATE)
            start = rng.integers(0, len(out) - size)
            k = np.arange(size) / size
            f = rng.uniform(58, 120) * (1.0 + 0.35 * np.sin(np.pi * k * rng.uniform(0.7, 1.6)) * rng.choice([-1, 1]))
            phase = 2 * np.pi * np.cumsum(f) / RATE
            tone = np.sin(phase) + 0.5 * np.sin(2.01 * phase) + 0.3 * np.sin(3.98 * phase)
            rough = 0.6 + 0.4 * np.sign(np.sin(2 * np.pi * rng.uniform(17, 34) * k * size / RATE))
            out[start:start + size] += lowpass(tone * rough, 900) * np.sin(np.pi * k) ** 2 * rng.uniform(0.4, 1.0)
        return out

    def creaks(seconds):
        return crackle(seconds, 9, 9, 700, 4200, 0.018)

    ring = np.zeros_like(t)
    # Whole cycles in the loop's 4 s: no seam.
    for f, amp in [(41.0, 1.0), (41.5, 0.7), (246.5, 0.1), (369.25, 0.06), (740.0, 0.03)]:
        ring += np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * amp
    heave = 0.75 + 0.25 * np.sin(2 * np.pi * 0.25 * t)
    return (looped(ground, length) * 9.0 + ring * 0.3) * heave + looped(groan, length) * 0.55 \
        + looped(creaks, length) * 0.5


def crevasse_split():
    # The burst comes SPLIT (cave_expulsion.gd) after the first crack.
    burst_at = 0.55
    t = t_of(2.6)
    after = np.maximum(t - burst_at, 0.0)
    on = t >= burst_at
    snap = crackle(2.6, 900, 900, 900, 7000, 0.006) * env(t, 0.001, 0.07) * 2.4
    race = crackle(2.6, 60, 2400, 700, 8000, 0.006) * np.minimum(t / burst_at, 1.0) ** 1.5 * (~on) * 1.3
    boom = sweep(np.maximum(after, 1e-6), 84, 24) * env(after, 0.004, 0.5) * on * 1.5
    blast = lowpass(rng.standard_normal(len(t)), 2400) * env(after, 0.001, 0.1) * on * 2.8
    blocks = crackle(2.6, 900, 0, 300, 3600, 0.014) * env(after, 0.01, 0.45) * on * 2.2
    glass = highpass(shimmer(t, 90, 1900, 6800, 0.16), 1400) * env(after, 0.02, 0.55) * on * 0.5
    return np.tanh((snap + race + boom + blast + blocks + glass) * 0.8)


def crevasse_fall():
    t = t_of(4.4)
    rise = np.minimum(t / 0.9, 1.0) ** 1.4
    away = np.clip((4.4 - t) / 1.5, 0.0, 1.0)
    # The walls going by: the rush opens and closes unevenly.
    by = lowpass(rng.standard_normal(len(t)), 5) * 30.0
    rush = bandpass(rng.standard_normal(len(t)), 160, 700 + 900 * rise * (1.0 + 0.4 * np.clip(by, -1, 1)))
    whistle = np.sin(2 * np.pi * np.cumsum(520 + 160 * np.sin(2 * np.pi * 0.31 * t) + 60 * np.clip(by, -1, 1)) / RATE)
    low = lowpass(rng.standard_normal(len(t)), 90) * 5.0
    shards = highpass(shimmer(t, 34, 1700, 5200, 0.22), 1300) * 0.12
    void = (np.sin(2 * np.pi * 55 * t) + np.sin(2 * np.pi * 55.7 * t)) * np.clip((t - 1.0) / 1.5, 0, 1) * 0.16
    return (rush * 1.5 + whistle * 0.05 + low * 0.7 + shards + void) * rise * away


if __name__ == "__main__":
    write("rift_open", rift_open())
    write("rupture_hum", rupture_hum(), 0.8)
    write("tear_crackle", tear_crackle())
    write("tear_open", tear_open())
    write("arrive", arrive())
    write("eruption_rumble", eruption_rumble(), 0.8)
    write("eruption_blast", eruption_blast())
    write("eruption_flood", eruption_flood())
    write("crevasse_groan", crevasse_groan(), 0.8)
    write("crevasse_split", crevasse_split())
    write("crevasse_fall", crevasse_fall(), 0.8)
