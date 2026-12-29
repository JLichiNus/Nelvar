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
  agaric_creep     mushrooms sprouting all over the giant forest (loops seamlessly, 4 s): roots
               creaking, soft pops of mushrooms coming up, a low swell
  agaric_grow      the giant fly agaric heaves out of the floor, swells, then squats: earth
               tearing, wet stretching, a creak winding up
  agaric_fling     its cap springs: a deep twang, leaves lashing past, then the open sky
  islands_rumble   the islands about to fall (loops seamlessly, 4 s): rock grinding deep down,
               stones breaking off, the wind gusting
  islands_drop     one island goes: it breaks loose with a crack and sinks away, whistling
  islands_break    the last island cracks all over under the Wanderer, then bursts to pieces
  islands_fall     the fall among the pieces: open wind, then the clouds close over
  crystal_grow     ice crystals shoot up round the Wanderer, the great one seals them in, and
               all is still
  crystal_break    the crystal cracks in three jolts, bursts, and the frozen cave goes with it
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


def agaric_creep():
    length = 4.0
    t = t_of(length)

    def ground(seconds):
        return lowpass(lowpass(rng.standard_normal(int(seconds * RATE)), 130), 130)

    def creaks(seconds):
        # Roots and stems stretching: slow stick and slip, its pitch sliding.
        out = np.zeros(int(seconds * RATE))
        for _ in range(int(seconds * 2.2)):
            size = int(rng.uniform(0.3, 0.8) * RATE)
            start = rng.integers(0, len(out) - size)
            k = np.arange(size) / size
            f = rng.uniform(26, 60) * (1.0 + rng.uniform(0.3, 1.0) * k)
            saw = (np.cumsum(f) / RATE) % 1.0
            tick = np.exp(-saw * 9.0) * rng.uniform(0.4, 1.0)
            out[start:start + size] += bandpass(tick, 260, 1500) * np.sin(np.pi * k) ** 1.5
        return out

    def pops(seconds):
        out = np.zeros(int(seconds * RATE))
        for _ in range(int(seconds * 6)):
            size = int(rng.uniform(0.04, 0.08) * RATE)
            start = rng.integers(0, len(out) - size)
            tt = np.arange(size) / RATE
            f = rng.uniform(170, 420)
            out[start:start + size] += np.sin(2 * np.pi * (f * tt + f * 7.0 * tt * tt)) \
                * np.sin(np.pi * np.arange(size) / size) ** 2 * rng.uniform(0.2, 1.0)
        return out

    drone = np.zeros_like(t)
    # Whole cycles in the loop's 4 s: no seam.
    for f, amp in [(36.75, 1.0), (37.25, 0.8), (55.0, 0.5), (73.5, 0.3), (220.5, 0.05), (331.25, 0.03)]:
        drone += np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * amp
    heave = 0.72 + 0.28 * np.sin(2 * np.pi * 0.5 * t)
    return (looped(ground, length) * 8.0 + drone * 0.34) * heave + looped(creaks, length) * 1.5 \
        + looped(pops, length) * 0.28


def agaric_grow():
    # GROW, then SQUAT (thicket_expulsion.gd): the spring comes at 1.08 s.
    grow, spring = 0.8, 1.08
    t = t_of(1.2)
    k = np.minimum(t / grow, 1.0)
    heave = sweep(t, 38, 96) * np.sin(np.pi * np.minimum(k * 0.9 + 0.1, 1.0)) * 1.1
    tear = crackle(1.2, 1500, 60, 240, 2400, 0.012) * np.exp(-t / 0.32) * 2.4
    dirt = lowpass(rng.standard_normal(len(t)), 700) * env(t, 0.03, 0.22) * 2.2
    # Flesh stretching: a wet rubbery tone going up as it swells.
    f = 90 + 210 * k ** 1.5 + 9.0 * np.sin(2 * np.pi * 13 * t)
    stretch = np.sin(2 * np.pi * np.cumsum(f) / RATE)
    stretch = lowpass(np.tanh(stretch * 2.5), 900) * np.sin(np.pi * np.minimum(k, 1.0)) * 0.6
    # The squat: it winds down under the weight, creaking tighter and tighter.
    on = np.clip((t - grow) / (spring - grow), 0.0, 1.0)
    ticks = (np.cumsum(40 + 150 * on ** 2) / RATE) % 1.0
    wind = bandpass(np.exp(-ticks * 8.0), 300, 2600) * (on > 0) * (0.3 + on) * 1.8
    down = np.sin(2 * np.pi * np.cumsum(190 - 90 * on) / RATE) * (on > 0) * np.sin(np.pi * on) * 0.6
    return np.tanh((heave + tear + dirt + stretch + wind + down) * 0.8) * np.clip((1.2 - t) / 0.1, 0, 1)


def agaric_fling():
    # Over the crowns OUT seconds after the spring (thicket_expulsion.gd).
    out_at = 0.64
    t = t_of(4.2)
    boom = sweep(t, 88, 30) * env(t, 0.003, 0.3) * 1.5
    # A great rubber string let go: the pitch jumps up and wobbles down.
    wobble = 1.0 + 0.28 * np.exp(-t / 0.22) * np.sin(2 * np.pi * 11 * t)
    f = (112 + 170 * np.exp(-t / 0.09)) * wobble
    phase = 2 * np.pi * np.cumsum(f) / RATE
    twang = (np.sin(phase) + 0.5 * np.sin(2 * phase) + 0.25 * np.sin(3 * phase)) * env(t, 0.003, 0.26) * 1.1
    puff = lowpass(rng.standard_normal(len(t)), 2600) * env(t, 0.002, 0.1) * 1.8
    # Leaves lashing past, till they are out over them.
    among = np.clip((t - 0.1) / 0.14, 0, 1) * np.exp(-np.maximum(t - out_at, 0.0) / 0.13)
    lash = highpass(crackle(4.2, 1500, 1500, 900, 6500, 0.02), 700) * among * 2.2
    rustle = bandpass(rng.standard_normal(len(t)), 900, 5200) * among \
        * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 17 * t + 2.0 * np.sin(2 * np.pi * 3 * t)))) * 0.8
    burst = lowpass(rng.standard_normal(len(t)), 3400) * env(np.maximum(t - out_at, 0.0), 0.01, 0.2) * (t >= out_at) * 1.0
    # The open sky: wind, slower and slower, and the Void coming in under it.
    by = np.clip(lowpass(rng.standard_normal(len(t)), 4) * 34.0, -1, 1)
    high = np.clip((t - out_at) / 0.4, 0, 1) * np.clip((4.2 - t) / 1.6, 0, 1)
    wind = bandpass(rng.standard_normal(len(t)), 240, 900 + 380 * by) * high * 0.9
    void = (np.sin(2 * np.pi * 55 * t) + np.sin(2 * np.pi * 55.7 * t) + 0.3 * np.sin(2 * np.pi * 165.3 * t)) \
        * np.clip((t - 1.1) / 1.2, 0, 1) * np.clip((4.2 - t) / 1.4, 0, 1) * 0.2
    return np.tanh((boom + twang + puff + lash + rustle + burst) * 0.8) + wind + void


def islands_rumble():
    length = 4.0
    t = t_of(length)

    def ground(seconds):
        return lowpass(lowpass(rng.standard_normal(int(seconds * RATE)), 100), 100)

    def grinding(seconds):
        # Rock against rock: rough noise in slow uneven strokes.
        n = int(seconds * RATE)
        strokes = np.clip(lowpass(rng.standard_normal(n), 2.2) * 55.0, 0.0, 1.0)
        return bandpass(rng.standard_normal(n), 140, 720) * strokes

    def stones(seconds):
        return crackle(seconds, 11, 11, 260, 2400, 0.022)

    def gusts(seconds):
        n = int(seconds * RATE)
        by = np.clip(lowpass(rng.standard_normal(n), 1.6) * 60.0, -1.0, 1.0)
        return bandpass(rng.standard_normal(n), 300, 900 + 500 * by) * (0.55 + 0.45 * by)

    drone = np.zeros_like(t)
    # Whole cycles in the loop's 4 s: no seam.
    for f, amp in [(34.0, 1.0), (34.5, 0.8), (51.25, 0.5), (68.0, 0.25), (293.75, 0.03)]:
        drone += np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * amp
    heave = 0.75 + 0.25 * np.sin(2 * np.pi * 0.25 * t)
    return (looped(ground, length) * 9.5 + drone * 0.32) * heave + looped(grinding, length) * 0.75 \
        + looped(stones, length) * 0.6 + looped(gusts, length) * 0.3


def islands_drop():
    t = t_of(2.8)
    snap = crackle(2.8, 900, 0, 300, 4200, 0.012) * env(t, 0.002, 0.2) * 2.4
    boom = sweep(t, 74, 26) * env(t, 0.004, 0.5) * 1.5
    slide = lowpass(rng.standard_normal(len(t)), 260 + 900 * np.exp(-t / 0.5)) * env(t, 0.05, 0.7) * 2.2
    # Going down: the air whistles lower and farther.
    away = np.clip(t / 0.25, 0, 1) * np.exp(-np.maximum(t - 0.5, 0.0) / 0.65) * np.clip((2.8 - t) / 0.5, 0, 1)
    f = 150 + 330 * np.exp(-t / 0.9)
    whistle = np.sin(2 * np.pi * np.cumsum(f) / RATE) * away * 0.22
    air = bandpass(rng.standard_normal(len(t)), 120, 380 + 900 * np.exp(-t / 0.8)) * away * 1.3
    return np.tanh((snap + boom + slide) * 0.8) * np.clip((2.8 - t) / 0.4, 0, 1) + whistle + air


def islands_break():
    # The burst comes SPLIT (islands_expulsion.gd) after the first crack.
    burst_at = 0.7
    t = t_of(3.0)
    after = np.maximum(t - burst_at, 0.0)
    on = t >= burst_at
    k = np.minimum(t / burst_at, 1.0)
    first = crackle(3.0, 700, 700, 300, 5200, 0.01) * env(t, 0.001, 0.08) * 2.2
    race = crackle(3.0, 80, 5200, 350, 5200, 0.01) * k ** 1.6 * (~on) * 1.3
    strain = lowpass(rng.standard_normal(len(t)), 80 + 240 * k ** 2) * k * (~on) * 4.0
    boom = sweep(np.maximum(after, 1e-6), 96, 24) * env(after, 0.004, 0.6) * on * 1.6
    blast = lowpass(rng.standard_normal(len(t)), 1900) * env(after, 0.001, 0.13) * on * 2.8
    rocks = crackle(3.0, 1100, 0, 220, 2800, 0.018) * env(after, 0.01, 0.6) * on * 2.4
    void = highpass(shimmer(t, 60, 900, 3600, 0.25), 700) * env(after, 0.03, 0.7) * on * 0.3
    return np.tanh((first + race + strain + boom + blast + rocks + void) * 0.8) * np.clip((3.0 - t) / 0.3, 0, 1)


def islands_fall():
    # In the clouds IN_CLOUDS seconds after the burst (islands_expulsion.gd).
    t = t_of(4.4)
    rise = np.minimum(t / 0.7, 1.0) ** 1.3
    away = np.clip((4.4 - t) / 1.5, 0.0, 1.0)
    cloud = np.clip((t - 0.6) / 0.6, 0.0, 1.0)
    by = np.clip(lowpass(rng.standard_normal(len(t)), 5) * 30.0, -1, 1)
    # Open air, wide and bright; the clouds muffle it.
    wind = bandpass(rng.standard_normal(len(t)), 220 - 90 * cloud, (2600 + 700 * by) * (1.0 - cloud) + (620 + 160 * by) * cloud)
    puffs = lowpass(rng.standard_normal(len(t)), 320) * np.clip(np.sin(2 * np.pi * 3.1 * t + 1.5 * by), 0, 1) ** 3 * cloud * 2.0
    rocks = crackle(4.4, 50, 2, 240, 2000, 0.02) * np.exp(-t / 1.0) * 1.2
    void = (np.sin(2 * np.pi * 55 * t) + np.sin(2 * np.pi * 55.7 * t) + 0.3 * np.sin(2 * np.pi * 165.3 * t)) \
        * np.clip((t - 1.0) / 1.2, 0, 1) * 0.2
    return (wind * 1.4 + puffs + rocks + void) * rise * away


def crystal_grow():
    # The times are cave_expulsion.gd's: the great crystal at SEALED, all grown at GROW.
    sealed, grown = 0.42, 0.9
    t = t_of(1.7)
    k = np.minimum(t / grown, 1.0)
    after = np.maximum(t - sealed, 0.0)
    on = t >= sealed
    rime = highpass(crackle(1.7, 300, 5200, 2400, 11000, 0.003), 2000) * k * (t < grown) * 1.1
    frost = bandpass(rng.standard_normal(len(t)), 2500, 7500) * k ** 2 * np.exp(-np.maximum(t - grown, 0) / 0.05) * 0.35
    strain = sweep(t, 90, 340) * k ** 2 * np.exp(-np.maximum(t - sealed, 0) / 0.12) * 0.35
    thud = sweep(np.maximum(after, 1e-6), 120, 38) * env(after, 0.003, 0.2) * on * 1.3
    slam = lowpass(rng.standard_normal(len(t)), 3000) * env(after, 0.001, 0.05) * on * 1.6
    # The ice rings on in the hush, like a glass.
    ring = np.zeros_like(t)
    for f, amp in [(1174.7, 1.0), (1760.0, 0.6), (2637.0, 0.5), (3951.0, 0.25)]:
        ring += np.sin(2 * np.pi * f * after) * amp * env(after, 0.004, 0.42) * on
    return np.tanh((rime + frost + strain + thud + slam + ring * 0.3) * 0.9) * np.clip((1.7 - t) / 0.3, 0, 1)


def crystal_break():
    # The jolts and the burst after the first of them: JOLTS, CRACK_TIME (cave_expulsion.gd).
    burst_at = 0.62
    t = t_of(3.4)
    out = np.zeros_like(t)
    for at, force in [(0.0, 0.7), (0.26, 0.85), (0.46, 1.0)]:
        local = np.maximum(t - at, 0.0)
        on = t >= at
        out += crackle(3.4, 3000, 3000, 900, 9000, 0.005) * env(local, 0.001, 0.05) * on * 2.4 * force
        out += sweep(np.maximum(local, 1e-6), 150, 50) * env(local, 0.002, 0.07) * on * 0.7 * force
    after = np.maximum(t - burst_at, 0.0)
    on = t >= burst_at
    boom = sweep(np.maximum(after, 1e-6), 88, 24) * env(after, 0.004, 0.55) * on * 1.4
    blast = lowpass(rng.standard_normal(len(t)), 4200) * env(after, 0.001, 0.09) * on * 2.6
    glass = highpass(shimmer(t, 170, 1900, 7400, 0.14), 1500) * env(after, 0.01, 0.6) * on * 0.7
    plates = crackle(3.4, 1100, 0, 300, 3400, 0.014) * env(after, 0.05, 0.5) * on * 2.0
    void = (np.sin(2 * np.pi * 55 * t) + np.sin(2 * np.pi * 55.7 * t)) * np.clip(after / 0.9, 0, 1) * 0.16
    return np.tanh((out + boom + blast + glass + plates + void) * 0.8) * np.clip((3.4 - t) / 1.2, 0, 1)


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
    # No longer in the game and not written, but still made: the sounds after them take their
    # random numbers from where these leave off.
    crevasse_split()
    crevasse_fall()
    write("agaric_creep", agaric_creep(), 0.8)
    write("agaric_grow", agaric_grow())
    write("agaric_fling", agaric_fling())
    write("islands_rumble", islands_rumble(), 0.8)
    write("islands_drop", islands_drop())
    write("islands_break", islands_break())
    write("islands_fall", islands_fall(), 0.8)
    write("crystal_grow", crystal_grow())
    write("crystal_break", crystal_break())
