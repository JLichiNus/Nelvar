#!/usr/bin/env python3
"""Synthesises Nelvar's sound effects into assets/audio/sfx/.

Every sound is built from a few layers of filtered noise, so it can be tuned
by numbers and regenerated the same way every time (fixed seeds). A sound
with variants is written as <name>_<n>.wav, a single one as <name>.wav.

Run from the project root:  python3 tools/gen_sfx.py [name ...]
Needs numpy only.
"""

import sys
import wave
from pathlib import Path

import numpy as np

RATE = 48000
OUT = Path(__file__).resolve().parent.parent / "assets" / "audio" / "sfx"


# --- building blocks ---------------------------------------------------------

def seconds(duration: float) -> np.ndarray:
    return np.arange(int(duration * RATE)) / RATE


def svf(signal: np.ndarray, cutoff, q: float, mode: str) -> np.ndarray:
    """State-variable filter ("low", "band" or "high"); `cutoff` may be a
    number or a per-sample array, so the filter can move during the sound."""
    cutoff = np.broadcast_to(np.asarray(cutoff, dtype=float), signal.shape)
    coeff = 2.0 * np.sin(np.pi * np.minimum(cutoff, RATE / 6.0) / RATE)
    damping = 1.0 / q
    low = band = 0.0
    out = np.empty_like(signal)
    for i, x in enumerate(signal):
        f = coeff[i]
        high = x - low - damping * band
        band += f * high
        low += f * band
        out[i] = low if mode == "low" else band if mode == "band" else high
    return out


def bandpass(signal: np.ndarray, centre, q: float) -> np.ndarray:
    return svf(signal, centre, q, "band")


def pink_noise(size: int, rng: np.random.Generator) -> np.ndarray:
    """Noise with equal energy per octave: softer and "airier" than white."""
    spectrum = np.fft.rfft(rng.standard_normal(size))
    freqs = np.fft.rfftfreq(size, 1.0 / RATE)
    spectrum /= np.sqrt(np.maximum(freqs, 20.0))
    noise = np.fft.irfft(spectrum, size)
    return noise / np.max(np.abs(noise))


def lowpass(signal: np.ndarray, cutoff: float) -> np.ndarray:
    a = np.exp(-2.0 * np.pi * cutoff / RATE)
    out = np.empty_like(signal)
    y = 0.0
    for i, x in enumerate(signal):
        y = (1.0 - a) * x + a * y
        out[i] = y
    return out


def highpass(signal: np.ndarray, cutoff: float) -> np.ndarray:
    return signal - lowpass(signal, cutoff)


def finish(signal: np.ndarray, peak_db: float, drive: float = 0.0) -> np.ndarray:
    """Optional soft saturation (`drive` > 0 roughens the sound, keep it off
    for air), DC removal and normalisation to `peak_db`."""
    if drive > 0.0:
        signal = np.tanh(drive * signal / np.max(np.abs(signal)))
    signal = highpass(signal, 30.0)
    signal *= 10 ** (peak_db / 20.0) / np.max(np.abs(signal))
    return signal


def write(name: str, signal: np.ndarray) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    data = np.round(np.clip(signal, -1.0, 1.0) * 32767).astype("<i2")
    with wave.open(str(OUT / f"{name}.wav"), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(data.tobytes())


# --- sounds ------------------------------------------------------------------

def wander(t: np.ndarray, rng: np.random.Generator, rate: float) -> np.ndarray:
    """Smooth random curve in -1..1 that drifts about `rate` times a second."""
    curve = lowpass(lowpass(lowpass(rng.standard_normal(t.size), rate), rate), rate)
    curve -= curve.mean()
    return curve / np.max(np.abs(curve))


def seamless(signal: np.ndarray, overlap: float) -> np.ndarray:
    """Turns a sound into a loop without a seam: its last `overlap` seconds
    are cross-faded (equal power) into its beginning and then cut off."""
    fade = int(overlap * RATE)
    body = signal[:-fade].copy()
    ramp = np.linspace(0.0, 0.5 * np.pi, fade)
    body[:fade] = signal[:fade] * np.sin(ramp) + signal[-fade:] * np.cos(ramp)
    return body


def wind(_variant: int) -> np.ndarray:
    """LMB: plain wind, looped (6 s).

    Shots have no sound of their own: every shot feeds this wind and it dies
    down without them (player.gd), so a tap is a small puff and held LMB is
    one steady wind instead of a rattle of separate sounds.

    Two layers of pink noise: a soft low-passed bed and a gently resonant
    band that drifts slowly up and down — the faint "howl" that makes noise
    read as wind. Brightness and loudness drift only a little and slowly, so
    the wind stays smooth; nothing in it ever strikes.
    """
    rng = np.random.default_rng(8000)
    t = seconds(6.8)
    bed = svf(pink_noise(t.size, rng), 1300.0 * 1.2 ** wander(t, rng, 0.2), 0.6, "low")
    bed /= np.max(np.abs(bed))
    howl = bandpass(pink_noise(t.size, rng), 650.0 * 1.35 ** wander(t, rng, 0.15), 1.6)
    howl /= np.max(np.abs(howl))
    air = highpass(bed + 0.35 * howl, 120.0)
    air *= 1.0 + 0.1 * wander(t, rng, 0.3)
    return finish(seamless(air, 0.8), -3.0)


def glide(t: np.ndarray, points: list[tuple[float, float]]) -> np.ndarray:
    """A value moving exponentially through (time, value) points."""
    times = np.array([p[0] for p in points])
    logs = np.log([p[1] for p in points])
    return np.exp(np.interp(t, times, logs))


def whoosh_envelope(t: np.ndarray, peak: float) -> np.ndarray:
    """Smooth everywhere: swells in (sin²) to its top at `peak` seconds, then
    sinks along a soft cosine curve to exact silence at the end."""
    env = np.empty_like(t)
    rise = t < peak
    env[rise] = np.sin(0.5 * np.pi * t[rise] / peak) ** 2
    fall = (t[~rise] - peak) / (t[-1] - peak)
    env[~rise] = (0.5 + 0.5 * np.cos(np.pi * fall)) ** 1.6
    return env


def wind_wave(variant: int) -> np.ndarray:
    """RMB: the wave — one big gust, "vuu-uh", that rushes ahead with it.

    The same wind as the LMB (pink noise bed plus a soft howl band) but
    pushed: it swells in over ~90 ms as the wave is thrown, its brightness
    flares while the wave flies (0.55 s) and sinks as the wave spreads and
    fades, with a soft low rush under it for weight. No strike, no tone.
    The wave comes every few seconds, so three variants with a small pitch
    spread are enough.
    """
    rng = np.random.default_rng(9000 + variant)
    jitter = lambda spread: 1.0 + rng.uniform(-spread, spread)
    t = seconds(0.95)
    flare = 2400.0 * jitter(0.1)
    cutoff = glide(t, [(0.0, 500.0), (0.12 * jitter(0.15), flare), (0.55, 1100.0), (0.95, 450.0)])
    bed = svf(pink_noise(t.size, rng), cutoff, 0.7, "low")
    bed /= np.max(np.abs(bed))
    howl = bandpass(pink_noise(t.size, rng), cutoff * 0.45, 1.6)
    howl /= np.max(np.abs(howl))
    rush = svf(pink_noise(t.size, rng), 260.0, 0.7, "low")
    rush /= np.max(np.abs(rush))
    air = highpass(bed + 0.35 * howl + 0.3 * rush, 70.0)
    air *= whoosh_envelope(t, 0.09 * jitter(0.15)) * (1.0 + 0.08 * wander(t, rng, 4.0))
    return finish(air, -3.0)


# The compression (R): waves converge on the target for this long, then strike.
COMPRESSION_APPROACH = 0.3
# The hold loop throbs this many times a second, in step with the visual
# pulse of the squeezing waves (wind_compression.gd: pulse_frequency).
COMPRESSION_PULSE = 4.0


def compression_start(variant: int) -> np.ndarray:
    """R, part one: the air rushes in from both sides and strikes.

    A whoosh played "backwards": it swells and brightens faster and faster
    while the waves converge (COMPRESSION_APPROACH), and at the moment they
    meet it turns into a soft, dense "whumpf" — air packed tight, low and
    round, with no click (it still swells in over ~12 ms).
    """
    rng = np.random.default_rng(10000 + variant)
    jitter = lambda spread: 1.0 + rng.uniform(-spread, spread)
    t = seconds(0.6)
    hit = COMPRESSION_APPROACH
    approach = np.clip(t / hit, 0.0, 1.0)
    cutoff = np.where(t < hit, 450.0 * (2300.0 * jitter(0.1) / 450.0) ** (approach ** 2), 2300.0)
    rush = svf(pink_noise(t.size, rng), cutoff, 0.9, "low")
    rush /= np.max(np.abs(rush))
    # Swells in like the squared approach, gone shortly after the strike.
    rush_env = np.where(t < hit, approach ** 2.2, np.exp(-(t - hit) / 0.035))
    thud_cutoff = glide(t, [(0.0, 900.0), (hit, 900.0), (0.6, 160.0)])
    thud = svf(pink_noise(t.size, rng), thud_cutoff, 0.8, "low")
    thud /= np.max(np.abs(thud))
    after = np.maximum(t - hit, 0.0)
    thud_env = np.where(t < hit, 0.0, np.sin(0.5 * np.pi * np.minimum(after / 0.012, 1.0)) ** 2
                        * np.exp(-after / 0.11))
    sound = 0.75 * rush * rush_env + thud * thud_env
    end = t > t[-1] - 0.05
    sound[end] *= 0.5 + 0.5 * np.cos(np.pi * (t[end] - (t[-1] - 0.05)) / 0.05)
    return finish(highpass(sound, 60.0), -3.0)


def compression_hold(_variant: int) -> np.ndarray:
    """R, part two: the target held and squeezed — a tight, swirling wind
    under pressure, looped (2 s). It throbs softly with the waves'
    pulse; the game raises its pitch over the squeeze, so the pressure
    builds, and fades it out when the squeeze ends.
    """
    rng = np.random.default_rng(11000)
    loop = 2.0
    overlap = 0.5
    t = seconds(loop + overlap)
    swirl = bandpass(pink_noise(t.size, rng), 900.0 * 1.25 ** wander(t, rng, 1.5), 2.4)
    swirl /= np.max(np.abs(swirl))
    press = svf(pink_noise(t.size, rng), 230.0, 0.8, "low")
    press /= np.max(np.abs(press))
    # Whole pulses fit the loop, so the throb runs on across the seam.
    throb = 1.0 + 0.15 * np.sin(2.0 * np.pi * COMPRESSION_PULSE * t)
    sound = highpass((swirl + 0.5 * press) * throb, 70.0)
    return finish(seamless(sound, overlap), -3.0)


def flight_lift(variant: int) -> np.ndarray:
    """Shift, take-off: a soft upward gust, "fyu-uu" — air pushed down as the
    body rises. Swells in over ~70 ms while it brightens (rising), then
    sinks into the flight stream that follows."""
    rng = np.random.default_rng(12000 + variant)
    jitter = lambda spread: 1.0 + rng.uniform(-spread, spread)
    t = seconds(0.5)
    cutoff = glide(t, [(0.0, 600.0), (0.12, 2600.0 * jitter(0.1)), (0.5, 1400.0)])
    air = svf(pink_noise(t.size, rng), cutoff, 0.9, "low")
    air /= np.max(np.abs(air))
    lift = bandpass(pink_noise(t.size, rng), cutoff * 0.5, 2.0)
    lift /= np.max(np.abs(lift))
    sound = highpass(air + 0.3 * lift, 150.0) * whoosh_envelope(t, 0.07 * jitter(0.15))
    return finish(sound, -3.0)


def flight_air(_variant: int) -> np.ndarray:
    """Shift, in flight: air rushing past the body, looped (4 s). Brighter
    and more open than the LMB wind (no howl, a lighter low end), so the two
    can play together without blending into one. The game makes it louder
    and a touch higher the faster the player flies."""
    rng = np.random.default_rng(13000)
    t = seconds(4.6)
    rush = svf(pink_noise(t.size, rng), 2300.0 * 1.2 ** wander(t, rng, 0.4), 0.7, "low")
    rush /= np.max(np.abs(rush))
    flutter = bandpass(pink_noise(t.size, rng), 1600.0 * 1.3 ** wander(t, rng, 0.6), 1.2)
    flutter /= np.max(np.abs(flutter))
    sound = highpass(rush + 0.3 * flutter, 300.0) * (1.0 + 0.08 * wander(t, rng, 0.8))
    return finish(seamless(sound, 0.6), -3.0)


def flight_land(variant: int) -> np.ndarray:
    """Shift, landing: the rush sinks and darkens as the body settles, ending
    in a soft low "pf" of air pressed against the ground — no thump: it
    swells in over ~15 ms and stays low and round."""
    rng = np.random.default_rng(14000 + variant)
    jitter = lambda spread: 1.0 + rng.uniform(-spread, spread)
    t = seconds(0.45)
    cutoff = glide(t, [(0.0, 1800.0 * jitter(0.1)), (0.12, 700.0), (0.45, 250.0)])
    settle = svf(pink_noise(t.size, rng), cutoff, 0.8, "low")
    settle /= np.max(np.abs(settle))
    puff = svf(pink_noise(t.size, rng), 300.0, 0.7, "low")
    puff /= np.max(np.abs(puff))
    landed = np.maximum(t - 0.1, 0.0)
    puff_env = np.sin(0.5 * np.pi * np.minimum(landed / 0.015, 1.0)) ** 2 * np.exp(-landed / 0.07)
    puff_env[t < 0.1] = 0.0
    sound = settle * whoosh_envelope(t, 0.03) + 0.5 * puff * puff_env
    end = t > t[-1] - 0.04
    sound[end] *= 0.5 + 0.5 * np.cos(np.pi * (t[end] - (t[-1] - 0.04)) / 0.04)
    return finish(highpass(sound, 60.0), -3.0)


def reed_tone(t: np.ndarray, frequency: np.ndarray) -> np.ndarray:
    """Breathy pipe tone with a quiet woody second harmonic."""
    phase = 2.0 * np.pi * np.cumsum(frequency) / RATE
    return np.sin(phase) + 0.16 * np.sin(2.0 * phase)


def soft_edges(signal: np.ndarray, attack: float, release: float) -> np.ndarray:
    """Fade the finished sound to exact silence at both edges."""
    n = signal.size
    a, b = int(attack * RATE), int(release * RATE)
    signal[:a] *= np.sin(np.linspace(0.0, np.pi / 2, a)) ** 2
    signal[n-b:] *= np.cos(np.linspace(0.0, np.pi / 2, b)) ** 2
    return signal


def whistler_inhale(variant: int) -> np.ndarray:
    """A rising hiss and strained pipe whistle warn of the incoming breath."""
    rng = np.random.default_rng(15000 + variant)
    t = seconds(0.9)
    freq = glide(t, [(0, 700), (0.9, 1000)]) * (1 + 0.012 * (t / 0.9) * np.sin(2 * np.pi * 6 * t))
    air = bandpass(pink_noise(t.size, rng), glide(t, [(0, 1000), (0.9, 2800)]), 1.1)
    air /= np.max(np.abs(air))
    sound = (0.55 * air + 0.48 * reed_tone(t, freq)) * (0.12 + 0.88 * (t / 0.9) ** 1.4)
    return soft_edges(finish(sound, -4.0), 0.02, 0.04)


def whistler_blow(variant: int) -> np.ndarray:
    """A breathy falling pipe note with tiny bubbles forming in the puff."""
    rng = np.random.default_rng(16000 + variant)
    t = seconds(0.45)
    air = bandpass(pink_noise(t.size, rng), 1500, 0.8)
    air /= np.max(np.abs(air))
    freq = glide(t, [(0, 900 + 25 * (variant - 2)), (0.45, 600)])
    sound = (0.7 * air + 0.5 * reed_tone(t, freq)) * whoosh_envelope(t, 0.01)
    for start in (0.09, 0.15, 0.22):
        x = np.maximum(t - start - 0.005 * variant, 0)
        sound += 0.13 * np.sin(2 * np.pi * (1800 * x - 9000 * x * x)) * np.exp(-x / 0.012) * (t >= start + 0.005 * variant)
    return soft_edges(finish(sound, -4.0), 0.003, 0.025)


def whistler_toot(variant: int) -> np.ndarray:
    """One breathy reed note; three pitches make a little sequential trill."""
    rng = np.random.default_rng(17000 + variant)
    t = seconds(0.2)
    air = bandpass(pink_noise(t.size, rng), 1500, 1.0)
    air /= np.max(np.abs(air))
    freq = np.full_like(t, [760, 850, 960][variant - 1])
    sound = (0.3 * air + reed_tone(t, freq)) * whoosh_envelope(t, 0.025)
    return soft_edges(finish(sound, -5.0), 0.005, 0.02)


def whistler_hurt(variant: int) -> np.ndarray:
    """A small hollow reed knock and a fleeting upward squeak."""
    rng = np.random.default_rng(18000 + variant)
    t = seconds(0.14)
    knock = bandpass(pink_noise(t.size, rng), 450 + 45 * variant, 5.0)
    knock /= np.max(np.abs(knock))
    squeak = reed_tone(t, glide(t, [(0, 800), (0.1, 1200)]))
    sound = knock * np.exp(-t / 0.06) + 0.2 * squeak * np.exp(-t / 0.035)
    return soft_edges(finish(sound, -6.0), 0.006, 0.025)


def whistler_death(variant: int) -> np.ndarray:
    """The bag deflates with a wavering falling whistle and a dark last puff."""
    rng = np.random.default_rng(19000 + variant)
    t = seconds(0.8)
    air = bandpass(pink_noise(t.size, rng), glide(t, [(0, 2200), (0.8, 400)]), 0.8)
    air /= np.max(np.abs(air))
    freq = glide(t, [(0, 800), (0.8, 250)]) * (1 + 0.035 * wander(t, rng, 9))
    sound = (0.75 * air + 0.48 * reed_tone(t, freq)) * whoosh_envelope(t, 0.035)
    puff = svf(pink_noise(t.size, rng), 450, 0.7, "low")
    puff /= np.max(np.abs(puff))
    x = np.maximum(t - 0.62, 0)
    sound += 0.3 * puff * np.sin(np.pi * np.minimum(x / 0.18, 1)) ** 2
    return soft_edges(finish(sound, -4.0), 0.01, 0.03)


def bubble_pop(variant: int) -> np.ndarray:
    """A soft descending bubble plop followed by little droplets."""
    rng = np.random.default_rng(20000 + variant)
    t = seconds(0.12)
    freq = glide(t, [(0, 2500), (0.025, 1200), (0.12, 1100)])
    sound = reed_tone(t, freq) * np.exp(-t / 0.012)
    for start in (0.038, 0.058, 0.078):
        x = np.maximum(t - start - rng.uniform(0, 0.004), 0)
        sound += 0.17 * np.sin(2 * np.pi * (2000 + 300 * rng.random()) * x) * np.exp(-x / 0.004) * (x > 0)
    sound = soft_edges(finish(sound, -6.0), 0.002, 0.015)
    return sound * (10 ** (-6.0 / 20.0) / np.max(np.abs(sound)))


def bubble_deflect(variant: int) -> np.ndarray:
    """A buoyant upward rubbery chirp with a light breath of air."""
    rng = np.random.default_rng(21000 + variant)
    t = seconds(0.25)
    freq = glide(t, [(0, 500), (0.18, 1400 + 40 * variant), (0.25, 1300)])
    air = bandpass(pink_noise(t.size, rng), 1800, 1.0)
    air /= np.max(np.abs(air))
    sound = (reed_tone(t, freq) + 0.2 * air) * whoosh_envelope(t, 0.04)
    return soft_edges(finish(sound, -4.0), 0.005, 0.025)


def runner_step(variant: int) -> np.ndarray:
    """A tiny dry footfall on earth and grass."""
    rng = np.random.default_rng(22000 + variant)
    t = seconds(0.07)
    noise = bandpass(rng.standard_normal(t.size), 2600 + 200 * variant, 1.2)
    sound = noise * np.exp(-t / 0.012) + 0.07 * np.sin(2 * np.pi * 200 * t) * np.exp(-t / 0.014)
    sound = soft_edges(finish(sound, -6.0), 0.002, 0.01)
    return sound * (10 ** (-6.0 / 20.0) / np.max(np.abs(sound)))


def runner_chirp(variant: int) -> np.ndarray:
    """Two quick chirps lead into a rising, trilling warning."""
    t = seconds(0.6)
    sound = np.zeros_like(t)
    for start in (0.015, 0.095):
        x = t - start
        u = np.clip(x / 0.038, 0, 1)
        sound += 0.55 * np.sin(2 * np.pi * (2500 * x + 1500 * x * u / 2)) * np.sin(np.pi * u) ** 2 * ((x >= 0) & (x < 0.038))
    x = np.maximum(t - 0.18, 0)
    freq = 2700 + 1100 * x / 0.42 + 100 * np.sin(2 * np.pi * 25 * x) + 65 * (variant - 1)
    env = np.clip(x / 0.035, 0, 1) * (0.35 + 0.65 * x / 0.42)
    sound += np.sin(2 * np.pi * np.cumsum(freq) / RATE) * env * (t >= 0.18)
    return soft_edges(finish(sound, -4.0), 0.003, 0.03)


def runner_dash(variant: int) -> np.ndarray:
    """A short airy burst carries a fading flutter of wings."""
    rng = np.random.default_rng(23000 + variant)
    t = seconds(0.45)
    noise = rng.standard_normal(t.size)
    air = bandpass(noise, glide(t, [(0, 500), (0.04, 4200), (0.45, 1000)]), 0.8)
    flutter = bandpass(rng.standard_normal(t.size), 1100 + 100 * variant, 0.9)
    pulses = np.maximum(0, np.sin(2 * np.pi * 20 * t)) ** 2 * np.exp(-t / 0.16)
    sound = 0.6 * air * whoosh_envelope(t, 0.018) + flutter * pulses
    return soft_edges(finish(sound, -4.5), 0.003, 0.025)


def runner_skid(variant: int) -> np.ndarray:
    """Rough little claws scrape the ground as their pitch falls."""
    rng = np.random.default_rng(24000 + variant)
    t = seconds(0.35)
    noise = bandpass(rng.standard_normal(t.size), glide(t, [(0, 3000 + 100 * variant), (0.35, 1500)]), 1.4)
    rough = 0.55 + 0.45 * np.sin(2 * np.pi * (45 + 3 * variant) * t)
    sound = noise * rough * (1 - t / 0.35) ** 0.7
    return soft_edges(finish(sound, -5.0), 0.004, 0.025)


def runner_bonk(variant: int) -> np.ndarray:
    """A hollow wooden bump gives way to three dizzy descending tweets."""
    rng = np.random.default_rng(25000 + variant)
    t = seconds(1.0)
    sound = np.sin(2 * np.pi * (165 + 20 * variant) * t) * np.exp(-t / 0.055)
    sound += 0.4 * bandpass(rng.standard_normal(t.size), 850, 3.0) * np.exp(-t / 0.025)
    for start in (0.22, 0.45, 0.68):
        x = t - start
        u = np.clip(x / 0.15, 0, 1)
        freq = 2800 - 900 * u + 70 * np.sin(2 * np.pi * 9 * x) + 70 * variant
        sound += 0.22 * np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.sin(np.pi * u) ** 2 * ((x >= 0) & (x < 0.15))
    return soft_edges(finish(sound, -4.5), 0.003, 0.025)


def runner_hurt(variant: int) -> np.ndarray:
    """A brief, quiet upward and downward bird squeak."""
    rng = np.random.default_rng(26000 + variant)
    t = seconds(0.12)
    freq = glide(t, [(0, 2100 + 80 * variant), (0.045, 3200), (0.12, 2300)])
    sound = (np.sin(2 * np.pi * np.cumsum(freq) / RATE) + 0.07 * rng.standard_normal(t.size)) * whoosh_envelope(t, 0.012)
    return soft_edges(finish(sound, -6.0), 0.003, 0.02)


def runner_death(variant: int) -> np.ndarray:
    """A falling comic squeal dissolves into a soft feather puff."""
    rng = np.random.default_rng(27000 + variant)
    t = seconds(0.6)
    freq = glide(t, [(0, 3800 + 100 * variant), (0.12, 1800), (0.6, 1800)])
    squeal = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.sin(np.pi * np.clip(t / 0.12, 0, 1)) ** 2
    x = np.maximum(t - 0.08, 0)
    puff = bandpass(pink_noise(t.size, rng), glide(t, [(0, 2600), (0.6, 700)]), 0.8)
    sound = squeal + 0.7 * puff * np.clip(x / 0.04, 0, 1) * np.exp(-x / 0.18) * (t >= 0.08)
    return soft_edges(finish(sound, -4.5), 0.003, 0.04)


# --- the giant forest (Земля 2) -----------------------------------------------

def acorn_rustle(variant: int) -> np.ndarray:
    """Up in the crown something knocks through the leaves: a rustle swelling over
    the 1.1 s before an acorn lands."""
    rng = np.random.default_rng(32000 + variant)
    t = seconds(1.1)
    leaves = highpass(bandpass(pink_noise(t.size, rng), 4200, 0.7), 1500)
    leaves /= np.max(np.abs(leaves))
    flutter = 0.5 + 0.5 * np.abs(wander(t, rng, 14.0))
    sound = leaves * flutter * (t / 1.1) ** 1.6
    return soft_edges(finish(sound, -12.0), 0.05, 0.03)


def acorn_thud(variant: int) -> np.ndarray:
    """An acorn the size of a boulder hits the ground: a dull wooden knock."""
    rng = np.random.default_rng(33000 + variant)
    t = seconds(0.35)
    body = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 140 + 10 * variant), (0.35, 55)])) / RATE)
    knock = bandpass(rng.standard_normal(t.size), 900, 2.0)
    dirt = bandpass(pink_noise(t.size, rng), 2400, 0.8)
    sound = body * np.exp(-t / 0.09) + 0.5 * knock * np.exp(-t / 0.02) + 0.25 * dirt * np.exp(-t / 0.12)
    return soft_edges(finish(sound, -3.0, drive=1.2), 0.001, 0.05)


def branch_crack(_variant: int) -> np.ndarray:
    """A branch breaks off far above: wood creaks for over a second, then cracks."""
    rng = np.random.default_rng(34000)
    t = seconds(1.6)
    creak_freq = 90 + 40 * wander(t, rng, 3.0)
    creak = np.sign(np.sin(2 * np.pi * np.cumsum(creak_freq) / RATE)) * bandpass(rng.standard_normal(t.size), 700, 1.5)
    creak *= np.clip(t / 1.3, 0, 1) * (t < 1.35)
    x = np.maximum(t - 1.35, 0)
    crack = bandpass(rng.standard_normal(t.size), 2200, 0.9) * np.exp(-x / 0.06) * (t >= 1.35)
    sound = 0.35 * creak + crack
    return soft_edges(finish(sound, -4.0), 0.02, 0.05)


def puffball_pop(variant: int) -> np.ndarray:
    """A puffball bursts: a soft papery pop and the hiss of its spores."""
    rng = np.random.default_rng(35000 + variant)
    t = seconds(0.6)
    pop = bandpass(rng.standard_normal(t.size), 600 + 100 * variant, 1.5) * np.exp(-t / 0.015)
    hiss = bandpass(pink_noise(t.size, rng), glide(t, [(0, 3000), (0.6, 1400)]), 0.8)
    hiss /= np.max(np.abs(hiss))
    sound = pop + 0.45 * hiss * np.clip(t / 0.03, 0, 1) * np.exp(-t / 0.2)
    return soft_edges(finish(sound, -5.0), 0.002, 0.08)


# --- the Soul Devourer (GDD §2.3): demon fire and souls ----------------------

def crackle(t: np.ndarray, rng: np.random.Generator, rate: float, decay: float = 0.004) -> np.ndarray:
    """Fire crackle: sparse tiny pops (about `rate` a second) of bright noise,
    each a few milliseconds long, with random loudness."""
    pops = np.zeros(t.size)
    count = max(int(rate * t[-1]), 1)
    at = rng.integers(0, t.size, count)
    pops[at] = rng.uniform(0.2, 1.0, count) * rng.choice([-1.0, 1.0], count)
    kernel_t = seconds(decay * 5.0)
    kernel = rng.standard_normal(kernel_t.size) * np.exp(-kernel_t / decay)
    return highpass(np.convolve(pops, kernel)[:t.size], 1800.0)


def roar(t: np.ndarray, rng: np.random.Generator, cutoff, q: float = 0.8) -> np.ndarray:
    """The body of a fire: dark noise that churns (its brightness wanders)."""
    body = svf(pink_noise(t.size, rng), cutoff * 1.25 ** wander(t, rng, 6.0), q, "low")
    return body / np.max(np.abs(body))


def ghost(t: np.ndarray, rng: np.random.Generator, frequency: np.ndarray, voices: int = 4,
          detune: float = 0.012) -> np.ndarray:
    """Souls' voice: a few slightly detuned hollow tones that waver, with a
    breath of noise around their pitch — a choir of "oo" more felt than sung."""
    out = np.zeros(t.size)
    for k in range(voices):
        shift = 1.0 + detune * (k - (voices - 1) / 2.0) + rng.uniform(-0.003, 0.003)
        vibrato = 1.0 + 0.012 * np.sin(2.0 * np.pi * rng.uniform(4.5, 6.5) * t + rng.uniform(0, 6.3))
        phase = 2.0 * np.pi * np.cumsum(frequency * shift * vibrato) / RATE
        out += np.sin(phase) + 0.25 * np.sin(2.0 * phase + 0.7) + 0.08 * np.sin(3.0 * phase)
    out /= np.max(np.abs(out))
    breath = bandpass(pink_noise(t.size, rng), frequency * 1.5, 3.0)
    breath /= np.max(np.abs(breath))
    return out + 0.35 * breath


def boom(t: np.ndarray, rng: np.random.Generator, at: float, decay: float, depth: float = 140.0) -> np.ndarray:
    """A low blow at `at` seconds: dark noise and a falling sub tone, swelling
    in over ~8 ms (no click) and dying over `decay`."""
    after = np.maximum(t - at, 0.0)
    env = np.sin(0.5 * np.pi * np.minimum(after / 0.008, 1.0)) ** 2 * np.exp(-after / decay)
    env[t < at] = 0.0
    thump = svf(pink_noise(t.size, rng), glide(t, [(0.0, depth * 3.0), (at + 0.001, depth * 3.0),
                                                    (t[-1] + 0.01, depth * 0.6)]), 0.8, "low")
    thump /= np.max(np.abs(thump))
    sub = np.sin(2.0 * np.pi * np.cumsum(glide(t, [(0.0, 70.0), (at + 0.001, 70.0), (at + decay * 3.0, 38.0),
                                                    (t[-1] + 1.0, 38.0)])) / RATE)
    return (thump + 0.8 * sub) * env


def devourer_swipe(variant: int) -> np.ndarray:
    """LMB: a claw of fire cuts the air — a short bright "fshh" that drops as
    the arc sweeps, a churn of flame under it and a few sparks after.
    Comes about three times a second when held, so it stays short and soft."""
    rng = np.random.default_rng(20000 + variant)
    jitter = lambda spread: 1.0 + rng.uniform(-spread, spread)
    t = seconds(0.34)
    cutoff = glide(t, [(0.0, 1200.0), (0.05, 4200.0 * jitter(0.12)), (0.34, 700.0)])
    cut = svf(pink_noise(t.size, rng), cutoff, 1.4, "band")
    cut /= np.max(np.abs(cut))
    flame = roar(t, rng, 900.0 * jitter(0.1))
    sparks = crackle(t, rng, 45.0)
    sparks *= np.clip((t - 0.06) / 0.05, 0.0, 1.0)
    sound = (cut + 0.45 * flame) * whoosh_envelope(t, 0.045 * jitter(0.2)) + 0.35 * sparks * np.exp(-t / 0.12)
    return finish(soft_edges(highpass(sound, 90.0), 0.002, 0.04), -3.0)


def devourer_swipe_hit(variant: int) -> np.ndarray:
    """LMB on a foe: the claws bite — a dull short thud and the hiss of a sear."""
    rng = np.random.default_rng(21000 + variant)
    t = seconds(0.3)
    thud = boom(t, rng, 0.0, 0.035, 220.0 * (1.0 + rng.uniform(-0.1, 0.1)))
    sizzle = highpass(pink_noise(t.size, rng), 2500.0)
    sizzle /= np.max(np.abs(sizzle))
    sizzle *= np.sin(0.5 * np.pi * np.minimum(t / 0.01, 1.0)) ** 2 * np.exp(-t / 0.09)
    sound = thud + 0.4 * sizzle + 0.4 * crackle(t, rng, 60.0) * np.exp(-t / 0.08)
    return finish(soft_edges(sound, 0.001, 0.05), -3.0)


def devourer_brand_cast(variant: int) -> np.ndarray:
    """RMB: the sigil burns itself into the ground — a crackling hiss and a
    low hum that swell for the 0.4 s before the blast (brand.gd)."""
    rng = np.random.default_rng(22000 + variant)
    t = seconds(0.42)
    swell = (t / t[-1]) ** 1.6
    hiss = svf(pink_noise(t.size, rng), glide(t, [(0.0, 900.0), (0.42, 3600.0)]), 1.2, "band")
    hiss /= np.max(np.abs(hiss))
    hum_f = glide(t, [(0.0, 80.0), (0.42, 120.0)])
    phase = 2.0 * np.pi * np.cumsum(hum_f) / RATE
    hum = np.sin(phase) + 0.4 * np.sin(2.0 * phase) + 0.2 * np.sin(3.0 * phase)
    sound = (0.6 * hiss + 0.5 * hum) * swell + 0.5 * crackle(t, rng, 70.0) * swell
    return finish(soft_edges(highpass(sound, 50.0), 0.01, 0.02), -3.0)


def devourer_brand_blast(variant: int) -> np.ndarray:
    """RMB, the blast: a deep boom, a column of fire roaring up and dying
    down, and crackling embers falling after it."""
    rng = np.random.default_rng(23000 + variant)
    jitter = lambda spread: 1.0 + rng.uniform(-spread, spread)
    t = seconds(1.3)
    hit = boom(t, rng, 0.0, 0.22 * jitter(0.1), 120.0)
    fire = roar(t, rng, glide(t, [(0.0, 2600.0 * jitter(0.1)), (0.3, 1300.0), (1.3, 400.0)]))
    fire *= np.sin(0.5 * np.pi * np.minimum(t / 0.02, 1.0)) ** 2 * np.exp(-t / 0.38)
    embers = crackle(t, rng, 55.0) * np.clip((t - 0.1) / 0.1, 0.0, 1.0) * np.exp(-t / 0.5)
    sound = 1.1 * hit + 0.6 * fire + 0.45 * embers
    return finish(soft_edges(highpass(sound, 30.0), 0.001, 0.15), -2.0, drive=1.4)


def devourer_dash(variant: int) -> np.ndarray:
    """Shift: the body bursts into flame and throws itself forward — a "vuff"
    of ignition, a rush of fire that tears past and crackles out."""
    rng = np.random.default_rng(24000 + variant)
    jitter = lambda spread: 1.0 + rng.uniform(-spread, spread)
    t = seconds(0.55)
    ignite = boom(t, rng, 0.0, 0.05, 260.0)
    cutoff = glide(t, [(0.0, 700.0), (0.08, 3800.0 * jitter(0.1)), (0.55, 600.0)])
    rush = svf(pink_noise(t.size, rng), cutoff, 0.9, "low")
    rush /= np.max(np.abs(rush))
    flame = roar(t, rng, 1100.0)
    sound = 0.7 * ignite + (rush + 0.5 * flame) * whoosh_envelope(t, 0.06 * jitter(0.2)) \
        + 0.35 * crackle(t, rng, 70.0) * np.exp(-t / 0.2)
    return finish(soft_edges(highpass(sound, 50.0), 0.001, 0.06), -3.0)


# Exodus winds up this long (exodus.gd: windup); the gathering sound fills it.
EXODUS_WINDUP = 0.8


def devourer_exodus_gather(_variant: int) -> np.ndarray:
    """R, the wind-up: the souls are drawn into the chest — a rising whisper
    of air and a choir of hollow voices climbing and swelling to the release,
    cut off right at it (the release sound takes over)."""
    rng = np.random.default_rng(25000)
    t = seconds(EXODUS_WINDUP + 0.02)
    share = np.clip(t / EXODUS_WINDUP, 0.0, 1.0)
    voices = ghost(t, rng, glide(t, [(0.0, 140.0), (EXODUS_WINDUP, 290.0)]), voices=5, detune=0.018)
    pull = svf(pink_noise(t.size, rng), glide(t, [(0.0, 500.0), (EXODUS_WINDUP, 3200.0)]), 1.3, "band")
    pull /= np.max(np.abs(pull))
    sound = (0.7 * voices + 0.6 * pull) * share ** 1.8
    return finish(soft_edges(highpass(sound, 60.0), 0.02, 0.025), -3.0)


def devourer_exodus_release(variant: int) -> np.ndarray:
    """R, the release: the souls burst out — a heavy blow, a rush of air
    flung outwards and the souls' wail, falling and fading as they fly."""
    rng = np.random.default_rng(26000 + variant)
    t = seconds(1.6)
    hit = boom(t, rng, 0.0, 0.3, 100.0)
    rush = svf(pink_noise(t.size, rng), glide(t, [(0.0, 5000.0), (0.25, 2200.0), (1.6, 500.0)]), 0.8, "low")
    rush /= np.max(np.abs(rush))
    rush *= np.sin(0.5 * np.pi * np.minimum(t / 0.01, 1.0)) ** 2 * np.exp(-t / 0.35)
    wail = ghost(t, rng, glide(t, [(0.0, 520.0 * (1.0 + rng.uniform(-0.05, 0.05))), (0.15, 600.0),
                                   (1.6, 230.0)]), voices=6, detune=0.03)
    wail *= np.sin(0.5 * np.pi * np.minimum(t / 0.03, 1.0)) ** 2 * np.exp(-t / 0.55)
    sound = 1.0 * hit + 0.55 * rush + 0.6 * wail
    return finish(soft_edges(highpass(sound, 30.0), 0.001, 0.2), -2.0, drive=1.2)


def soul_lost(variant: int) -> np.ndarray:
    """A blow knocks a soul out: a short hollow whimper falling away."""
    rng = np.random.default_rng(28000 + variant)
    t = seconds(0.45)
    start = 560.0 * (1.0 + rng.uniform(-0.06, 0.06))
    voice = ghost(t, rng, glide(t, [(0.0, start), (0.45, start * 0.55)]), voices=3, detune=0.02)
    voice *= whoosh_envelope(t, 0.03)
    return finish(soft_edges(highpass(voice, 120.0), 0.002, 0.06), -3.0)


# --- Sculptor: stone, soil and wood ----------------------------------------

def sculptor_hammer_swing(variant: int) -> np.ndarray:
    rng = np.random.default_rng(30000 + variant)
    t = seconds(0.35)
    air = svf(pink_noise(t.size, rng), glide(t, [(0, 350), (0.12, 1500 + variant * 90), (0.35, 350)]), 0.8, "low")
    air /= np.max(np.abs(air))
    return finish(soft_edges(air * whoosh_envelope(t, 0.11), 0.005, 0.05), -4.0)


def sculptor_hammer_hit(variant: int) -> np.ndarray:
    rng = np.random.default_rng(31000 + variant)
    t = seconds(0.4)
    hit = boom(t, rng, 0.0, 0.11, 105 + 5 * variant)
    stone = highpass(pink_noise(t.size, rng), 900) * np.exp(-t / 0.035)
    gravel = crackle(t, rng, 65) * np.exp(-t / 0.12)
    return finish(soft_edges(hit + 0.8 * stone + 0.45 * gravel, 0.001, 0.06), -3.0, drive=1.2)


def sculptor_spikes(variant: int) -> np.ndarray:
    rng = np.random.default_rng(32000 + variant)
    t = seconds(0.6)
    rumble = lowpass(pink_noise(t.size, rng), 180) * np.exp(-t / 0.25)
    cracks = np.zeros_like(t)
    for onset in np.linspace(0.015, 0.34, 7):
        dt = np.maximum(t - onset, 0)
        cracks += (t >= onset) * highpass(rng.standard_normal(t.size), 1200) * np.exp(-dt / 0.009) * 0.25
    sound = 2.0 * rumble + cracks + 0.25 * crackle(t, rng, 60) * np.exp(-t / 0.25)
    return finish(soft_edges(sound, 0.001, 0.08), -3.0, drive=1.1)


def sculptor_roots(variant: int) -> np.ndarray:
    rng = np.random.default_rng(33000 + variant)
    t = seconds(0.7)
    freq = glide(t, [(0, 145 + variant * 8), (0.3, 95), (0.7, 70)])
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    groan = (np.sin(phase) + 0.35 * np.sin(2.03 * phase)) * whoosh_envelope(t, 0.1)
    soil = lowpass(pink_noise(t.size, rng), 1800) * whoosh_envelope(t, 0.07)
    sound = 0.5 * groan + soil + 0.5 * crackle(t, rng, 40) * np.exp(-t / 0.3)
    return finish(soft_edges(sound, 0.004, 0.08), -4.0)


def sculptor_palisade_stance(_variant: int) -> np.ndarray:
    rng = np.random.default_rng(34000)
    t = seconds(0.6)
    rumble = svf(pink_noise(t.size, rng), glide(t, [(0, 100), (0.6, 320)]), 0.8, "low")
    rumble /= np.max(np.abs(rumble))
    phase = 2 * np.pi * np.cumsum(glide(t, [(0, 48), (0.6, 85)])) / RATE
    sound = (rumble + 0.35 * np.sin(phase)) * (t / 0.6) ** 1.5
    return finish(soft_edges(sound, 0.01, 0.003), -3.0)


def sculptor_palisade(variant: int) -> np.ndarray:
    rng = np.random.default_rng(35000 + variant)
    t = seconds(1.2)
    hit = boom(t, rng, 0, 0.3, 85 + variant * 4)
    fracture = highpass(pink_noise(t.size, rng), 600) * np.exp(-t / 0.12)
    debris = crackle(t, rng, 85) * np.exp(-t / 0.45)
    rumble = lowpass(pink_noise(t.size, rng), 230) * np.exp(-t / 0.4)
    return finish(soft_edges(1.4 * hit + fracture + 0.7 * debris + rumble, 0.001, 0.15), -1.0, drive=1.5)


# --- Frostbound: ice, air and crystalline fragments -------------------------

def ice_tinks(t: np.ndarray, rng: np.random.Generator, starts) -> np.ndarray:
    sound = np.zeros_like(t)
    for start in starts:
        x = np.maximum(t - start, 0)
        freq = rng.uniform(1300, 2400)
        env = np.sin(np.pi / 2 * np.minimum(x / 0.002, 1)) ** 2 * np.exp(-x / 0.055)
        sound += (np.sin(2 * np.pi * freq * x) + 0.3 * np.sin(2 * np.pi * freq * 1.73 * x)) * env * (t >= start)
    return sound


def frostbound_slash(variant: int) -> np.ndarray:
    """A blade of ice cuts the air: a quick bright swish with a glassy edge."""
    rng = np.random.default_rng(40000 + variant)
    t = seconds(0.26)
    air = bandpass(pink_noise(t.size, rng), glide(t, [(0, 2600 + 120 * variant), (0.12, 1500), (0.26, 900)]), 0.8)
    air /= np.max(np.abs(air))
    freq = glide(t, [(0, 2300 + 90 * variant), (0.26, 1700)])
    ring = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-t / 0.05)
    sound = air * whoosh_envelope(t, 0.035) + 0.12 * ring
    return finish(soft_edges(sound, 0.001, 0.05), -8.0)


def frostbound_slash_hit(variant: int) -> np.ndarray:
    """The blade bites: a crisp crack of ice on flesh."""
    rng = np.random.default_rng(41000 + variant)
    t = seconds(0.22)
    knock = bandpass(rng.standard_normal(t.size), 1500 + 150 * variant, 1.0) * np.exp(-t / 0.014)
    crack = highpass(rng.standard_normal(t.size), 2500) * np.exp(-t / 0.006)
    sound = knock + 0.6 * crack + 0.3 * ice_tinks(t, rng, [0.004, 0.02])
    return finish(soft_edges(sound, 0.001, 0.04), -7.0)


def frostbound_spin(variant: int) -> np.ndarray:
    """Both blades whirl around the body: a full turning whoosh with a ringing edge."""
    rng = np.random.default_rng(42000 + variant)
    t = seconds(0.42)
    centre = glide(t, [(0, 900), (0.2, 2400), (0.42, 1100)])
    air = bandpass(pink_noise(t.size, rng), centre, 0.8)
    air /= np.max(np.abs(air))
    wobble = 0.65 + 0.35 * np.sin(2 * np.pi * 7.0 * t)
    ring = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 1600), (0.42, 2200)])) / RATE) * np.exp(-t / 0.18)
    sound = air * whoosh_envelope(t, 0.12) * wobble + 0.1 * ring + 0.2 * ice_tinks(t, rng, [0.03, 0.2])
    return finish(soft_edges(sound, 0.003, 0.06), -5.0)


def frostbound_slide(variant: int) -> np.ndarray:
    """It skates forward on its own ice: a hissing glide."""
    rng = np.random.default_rng(43000 + variant)
    t = seconds(0.32)
    hiss = bandpass(pink_noise(t.size, rng), glide(t, [(0, 3400), (0.32, 2000)]), 0.6)
    hiss /= np.max(np.abs(hiss))
    scrape = highpass(rng.standard_normal(t.size), 5000) * 0.25
    sound = (hiss + scrape) * whoosh_envelope(t, 0.06)
    return finish(soft_edges(sound, 0.003, 0.06), -7.0)


def frostbound_crystals(variant: int) -> np.ndarray:
    """Crystals burst out of the ground along the slide: a rippling crunch of ice."""
    rng = np.random.default_rng(44000 + variant)
    t = seconds(0.7)
    sound = np.zeros_like(t)
    for onset in np.linspace(0.0, 0.18, 6):
        dt = np.maximum(t - onset, 0)
        sound += (t >= onset) * bandpass(rng.standard_normal(t.size), rng.uniform(1700, 2600), 0.9) \
            * np.exp(-dt / 0.03) * 0.5
    thud = boom(t, rng, 0.0, 0.08, 140 + 6 * variant)
    sound += 0.6 * thud + 0.3 * ice_tinks(t, rng, rng.uniform(0.05, 0.5, 8))
    return finish(soft_edges(sound, 0.001, 0.08), -3.5, drive=1.1)


def frostbound_tomb(variant: int) -> np.ndarray:
    """A blast of cold seals everything ahead in ice: a rushing gust that sets with a crack."""
    rng = np.random.default_rng(45000 + variant)
    t = seconds(1.0)
    gust = svf(pink_noise(t.size, rng), glide(t, [(0, 600), (0.25, 2600), (1.0, 900)]), 0.8, 'band')
    gust /= np.max(np.abs(gust))
    gust *= np.exp(-t / 0.3) * np.minimum(t / 0.03, 1)
    crack = highpass(pink_noise(t.size, rng), 1500) * np.exp(-np.maximum(t - 0.08, 0) / 0.08) * (t >= 0.08)
    groan = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 260), (1.0, 120)])) / RATE) * np.exp(-t / 0.4)
    sound = gust + 0.8 * crack + 0.3 * groan + 0.3 * ice_tinks(t, rng, rng.uniform(0.1, 0.7, 10))
    return finish(soft_edges(sound, 0.002, 0.12), -2.0, drive=1.2)


def frostbound_shatter(variant: int) -> np.ndarray:
    rng = np.random.default_rng(46000 + variant)
    t = seconds(0.6)
    smash = bandpass(rng.standard_normal(t.size), 2600, 0.9) * np.exp(-t / 0.045)
    fragments = ice_tinks(t, rng, rng.uniform(0.015, 0.38, 9))
    sound = smash + 0.3 * fragments + 0.2 * crackle(t, rng, 65) * np.exp(-t / 0.18)
    return finish(soft_edges(sound, 0.001, 0.07), -4.0)


def frostbound_freeze(variant: int) -> np.ndarray:
    rng = np.random.default_rng(47000 + variant)
    t = seconds(0.35)
    crunch = bandpass(rng.standard_normal(t.size), 2100, 0.9) * whoosh_envelope(t, 0.035)
    sound = crunch + 0.45 * crackle(t, rng, 90) * np.exp(-t / 0.14) + 0.2 * ice_tinks(t, rng, [0.035, 0.09, 0.16])
    return finish(soft_edges(sound, 0.002, 0.05), -4.0)


# name -> (builder, variants); 0 variants = a single file <name>.wav.
SOUNDS = {
    "frostbound_slash": (frostbound_slash, 3),
    "frostbound_slash_hit": (frostbound_slash_hit, 3),
    "frostbound_spin": (frostbound_spin, 2),
    "frostbound_slide": (frostbound_slide, 2),
    "frostbound_crystals": (frostbound_crystals, 2),
    "frostbound_tomb": (frostbound_tomb, 2),
    "frostbound_shatter": (frostbound_shatter, 3),
    "frostbound_freeze": (frostbound_freeze, 2),


    "sculptor_hammer_swing": (sculptor_hammer_swing, 3),
    "sculptor_hammer_hit": (sculptor_hammer_hit, 3),
    "sculptor_spikes": (sculptor_spikes, 2),
    "sculptor_roots": (sculptor_roots, 2),
    "sculptor_palisade_stance": (sculptor_palisade_stance, 0),
    "sculptor_palisade": (sculptor_palisade, 2),

    "runner_step": (runner_step, 4),
    "runner_chirp": (runner_chirp, 2),
    "runner_dash": (runner_dash, 2),
    "runner_skid": (runner_skid, 2),
    "runner_bonk": (runner_bonk, 2),
    "runner_hurt": (runner_hurt, 3),
    "runner_death": (runner_death, 2),

    "whistler_inhale": (whistler_inhale, 2),
    "whistler_blow": (whistler_blow, 3),
    "whistler_toot": (whistler_toot, 3),
    "whistler_hurt": (whistler_hurt, 3),
    "whistler_death": (whistler_death, 2),
    "bubble_pop": (bubble_pop, 3),
    "bubble_deflect": (bubble_deflect, 2),

    "wind": (wind, 0),
    "wind_wave": (wind_wave, 3),
    "compression_start": (compression_start, 2),
    "compression_hold": (compression_hold, 0),
    "flight_lift": (flight_lift, 2),
    "flight_air": (flight_air, 0),
    "flight_land": (flight_land, 2),

    "acorn_rustle": (acorn_rustle, 2),
    "acorn_thud": (acorn_thud, 2),
    "branch_crack": (branch_crack, 0),
    "puffball_pop": (puffball_pop, 2),

    "devourer_swipe": (devourer_swipe, 3),
    "devourer_swipe_hit": (devourer_swipe_hit, 3),
    "devourer_brand_cast": (devourer_brand_cast, 2),
    "devourer_brand_blast": (devourer_brand_blast, 2),
    "devourer_dash": (devourer_dash, 2),
    "devourer_exodus_gather": (devourer_exodus_gather, 0),
    "devourer_exodus_release": (devourer_exodus_release, 2),
    "soul_lost": (soul_lost, 2),
}


def main(names: list[str]) -> None:
    for name in names or SOUNDS:
        build, variants = SOUNDS[name]
        if variants == 0:
            write(name, build(0))
        for variant in range(1, variants + 1):
            write(f"{name}_{variant}", build(variant))
        # The randomizer over the variants, if the sound has none yet (the older ones were
        # written by hand in the same form).
        if variants > 0 and not (OUT / f"{name}.tres").exists():
            lines = [f'[gd_resource type="AudioStreamRandomizer" load_steps={variants + 1} format=3]', '']
            lines += [f'[ext_resource type="AudioStream" path="res://assets/audio/sfx/{name}_{i}.wav" id="{i}"]' for i in range(1, variants + 1)]
            lines += ['', '[resource]', 'playback_mode = 0', 'random_pitch = 1.06', f'streams_count = {variants}']
            lines += [f'stream_{i - 1}/stream = ExtResource("{i}")' for i in range(1, variants + 1)]
            (OUT / f"{name}.tres").write_text("\n".join(lines) + "\n")
        print(f"{name}: {max(variants, 1)} file(s) -> {OUT}")


if __name__ == "__main__":
    main(sys.argv[1:])
