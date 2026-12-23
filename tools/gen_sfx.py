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


# --- Линька (the cast skin) ----------------------------------------------------

def shed_hum(_variant: int) -> np.ndarray:
    """Линька, looped (6 s): the dry cast skin whispers on its own, a papery
    crackle that comes and goes over a faint hollow tone, as if the empty
    shell still breathed. Quiet and smooth: nothing in it strikes."""
    rng = np.random.default_rng(91000)
    t = seconds(6.8)
    # The hollow inside the shell: two soft tones beating slowly.
    hollow = np.sin(2 * np.pi * 196.0 * t) + 0.6 * np.sin(2 * np.pi * 197.3 * t + 1.0)
    hollow *= 0.55 + 0.45 * wander(t, rng, 0.25)
    # Papery crackle: sparse ticks through a bright band, in slow swells.
    ticks = (rng.random(t.size) < 0.0016) * rng.standard_normal(t.size)
    crackle = bandpass(ticks, 3400.0, 1.4)
    crackle /= np.max(np.abs(crackle))
    crackle *= np.clip(0.5 + 0.8 * wander(t, rng, 0.4), 0.0, 1.0)
    rustle = bandpass(pink_noise(t.size, rng), 2200.0 * 1.2 ** wander(t, rng, 0.3), 0.9)
    rustle /= np.max(np.abs(rustle))
    rustle *= np.clip(0.3 + 0.5 * wander(t, rng, 0.2), 0.0, 1.0)
    sound = 0.22 * hollow + 0.6 * crackle + 0.25 * rustle
    return finish(seamless(sound, 0.8), -6.0)


def shed_crack(_variant: int) -> np.ndarray:
    """The Wanderer sheds: the old skin splits down the back with a dry crack
    and crumbles, and a soft hollow breath goes out of it."""
    rng = np.random.default_rng(92000)
    t = seconds(1.3)
    split = bandpass(rng.standard_normal(t.size), glide(t, [(0, 2600), (0.25, 1500)]), 1.2)
    split *= np.exp(-t / 0.05) + 0.4 * (rng.random(t.size) < 0.01) * np.exp(-t / 0.25)
    crumble_ticks = (rng.random(t.size) < 0.004) * rng.standard_normal(t.size)
    crumble = bandpass(crumble_ticks, 3800.0, 1.2) * np.clip((t - 0.08) / 0.05, 0, 1) * np.exp(-t / 0.4)
    breath = bandpass(pink_noise(t.size, rng), glide(t, [(0, 500), (1.3, 220)]), 1.1)
    breath /= np.max(np.abs(breath))
    breath *= np.clip(t / 0.15, 0, 1) * np.exp(-t / 0.45)
    sound = split + 0.6 * crumble / max(np.max(np.abs(crumble)), 1e-6) + 0.35 * breath
    return soft_edges(finish(sound, -4.0), 0.002, 0.1)


# --- Тайник (the cache) and the Источник ----------------------------------------

def spring_bubble(_variant: int) -> np.ndarray:
    """The Источник, looped (6 s): warm water welling up — soft round bubbles
    rising through it at random, each a little upward plop, over a faint
    breath of steam. Calm: nothing in it strikes hard."""
    rng = np.random.default_rng(97000)
    t = seconds(6.8)
    bubbles = np.zeros_like(t)
    at = 0.05
    while at < t[-1] - 0.2:
        start = int(at * RATE)
        length = int(rng.uniform(0.05, 0.11) * RATE)
        local = np.arange(length) / RATE
        base = rng.uniform(260.0, 620.0)
        # A bubble's note rises as it closes at the surface.
        phase = 2 * np.pi * np.cumsum(base * (1.0 + 1.6 * local / local[-1])) / RATE
        bubble = np.sin(phase) * np.exp(-local / rng.uniform(0.02, 0.045))
        bubble *= np.clip(local / 0.004, 0, 1) * rng.uniform(0.4, 1.0)
        bubbles[start:start + length] += bubble[:max(0, min(length, t.size - start))]
        at += rng.exponential(0.16) + 0.04
    steam = bandpass(pink_noise(t.size, rng), 900.0 * 1.3 ** wander(t, rng, 0.3), 0.8)
    steam /= np.max(np.abs(steam))
    steam *= np.clip(0.45 + 0.4 * wander(t, rng, 0.25), 0.0, 1.0)
    sound = lowpass(bubbles, 2400.0) + 0.18 * steam
    return finish(seamless(sound, 0.8), -6.0)


def cache_chime_ice(_variant: int) -> np.ndarray:
    """The ice cave's hint that it hides a Тайник: far ice rings — two light
    strikes on a thin sheet of ice, inharmonic glassy partials that hang and
    die away, a cold shimmer between them. No direction, nothing like an
    enemy: a sound of the place."""
    rng = np.random.default_rng(98000)
    t = seconds(3.2)
    sound = np.zeros_like(t)
    for strike, gain, pitch in ((0.0, 1.0, 1.0), (0.21, 0.7, 1.335), (0.47, 0.45, 1.19)):
        local = np.clip(t - strike, 0.0, None)
        on = (t >= strike).astype(float)
        for ratio, part, decay in ((1.0, 1.0, 1.1), (2.76, 0.5, 0.6), (5.40, 0.28, 0.35), (8.93, 0.14, 0.2)):
            freq = 1180.0 * pitch * ratio * rng.uniform(0.997, 1.003)
            sound += on * gain * part * np.sin(2 * np.pi * freq * local) * np.exp(-local / decay)
        tick = bandpass(rng.standard_normal(t.size), 6000.0, 1.5) * on * np.exp(-local / 0.004)
        sound += 0.15 * gain * tick
    shimmer = bandpass(pink_noise(t.size, rng), 5200.0, 2.0)
    shimmer /= np.max(np.abs(shimmer))
    sound += 0.04 * shimmer * np.exp(-t / 0.9)
    return soft_edges(finish(sound, -5.0), 0.002, 0.4)


def cache_drip(_variant: int) -> np.ndarray:
    """Behind Тайник's wall of ice, looped (6 s): water dripping somewhere
    warm — single drops falling into a puddle now and then, each a quick
    "plink" with a short hollow echo off the grotto's ice."""
    rng = np.random.default_rng(99000)
    t = seconds(6.8)
    drops = np.zeros_like(t)
    at = 0.2
    while at < t[-1] - 0.4:
        start = int(at * RATE)
        length = int(0.12 * RATE)
        local = np.arange(length) / RATE
        base = rng.uniform(900.0, 1500.0)
        phase = 2 * np.pi * np.cumsum(base * (1.0 + 0.7 * np.clip(local / 0.02, 0, 1))) / RATE
        drop = np.sin(phase) * np.exp(-local / 0.03) * np.clip(local / 0.002, 0, 1) * rng.uniform(0.5, 1.0)
        for delay, gain in ((0.0, 1.0), (0.11, 0.28), (0.23, 0.1)):
            begin = start + int(delay * RATE)
            end = min(t.size, begin + length)
            drops[begin:end] += gain * drop[:end - begin]
        at += rng.uniform(0.5, 1.4)
    room = lowpass(pink_noise(t.size, rng), 300.0)
    room /= np.max(np.abs(room))
    sound = drops + 0.05 * room
    return finish(seamless(sound, 0.6), -7.0)


def prism_turn(_variant: int) -> np.ndarray:
    """A prism of ice turned a step on its foot (the ice cave's Тайник): a
    short dry grind of ice on ice, then a clear glassy ring that hangs a
    little — light, small, nothing like a hit on an enemy."""
    rng = np.random.default_rng(99500)
    t = seconds(1.1)
    grind = bandpass(rng.standard_normal(t.size), 2600.0, 1.2)
    grind *= np.clip(t / 0.005, 0, 1) * np.exp(-t / 0.05) * (0.6 + 0.4 * np.sin(2 * np.pi * 90.0 * t))
    ring = np.zeros_like(t)
    local = np.clip(t - 0.045, 0.0, None)
    on = (t >= 0.045).astype(float)
    for ratio, part, decay in ((1.0, 1.0, 0.35), (2.41, 0.45, 0.2), (4.13, 0.25, 0.12), (6.7, 0.1, 0.07)):
        freq = 1960.0 * ratio * rng.uniform(0.998, 1.002)
        ring += on * part * np.sin(2 * np.pi * freq * local) * np.exp(-local / decay)
    sound = 0.55 * grind + 0.5 * ring
    return soft_edges(finish(sound, -6.0), 0.001, 0.2)


def beam_hiss(_variant: int) -> np.ndarray:
    """Sunlight on the ice where Тайник is sealed, looped (4 s): ice softening
    under warmth — a thin steady hiss of steam, tiny crackles of the surface
    giving, a drop now and then. Quiet and warm."""
    rng = np.random.default_rng(99600)
    t = seconds(4.6)
    hiss = bandpass(pink_noise(t.size, rng), 4200.0 * 1.15 ** wander(t, rng, 0.4), 1.4)
    hiss /= np.max(np.abs(hiss))
    hiss *= 0.55 + 0.25 * wander(t, rng, 0.5)
    crackles = np.zeros_like(t)
    at = 0.03
    while at < t[-1] - 0.05:
        start = int(at * RATE)
        length = int(0.012 * RATE)
        local = np.arange(length) / RATE
        crackles[start:start + length] += rng.uniform(0.3, 1.0) * rng.standard_normal(length) * np.exp(-local / 0.002)
        at += rng.exponential(0.09) + 0.01
    crackles = bandpass(crackles, 5200.0, 1.0)
    drops = np.zeros_like(t)
    at = 0.4
    while at < t[-1] - 0.2:
        start = int(at * RATE)
        length = int(0.08 * RATE)
        local = np.arange(length) / RATE
        base = rng.uniform(1100.0, 1600.0)
        phase = 2 * np.pi * np.cumsum(base * (1.0 + 0.6 * np.clip(local / 0.02, 0, 1))) / RATE
        drops[start:start + length] += 0.6 * np.sin(phase) * np.exp(-local / 0.025)
        at += rng.uniform(0.7, 1.5)
    sound = 0.5 * hiss + 0.35 * crackles + drops
    return finish(seamless(sound, 0.5), -8.0)


def cache_thaw(_variant: int) -> np.ndarray:
    """Тайник's seal of ice gives way under the sun: a deep groan running
    through the ice, a crack, then a long soft rush of meltwater and steam
    sinking away, with a warm low swell under it — a reveal, not a blast."""
    rng = np.random.default_rng(99700)
    t = seconds(3.4)
    groan_freq = 70.0 * (1.0 + 0.25 * np.clip(t / 0.6, 0, 1)) * 1.03 ** wander(t, rng, 3.0)
    groan = np.sin(2 * np.pi * np.cumsum(groan_freq) / RATE) * np.clip(t / 0.08, 0, 1) * np.exp(-t / 0.5)
    crack_at = 0.32
    local = np.clip(t - crack_at, 0.0, None)
    on = (t >= crack_at).astype(float)
    crack = bandpass(rng.standard_normal(t.size), 1800.0, 0.8) * on * np.exp(-local / 0.06)
    rush = lowpass(pink_noise(t.size, rng), 1800.0)
    rush /= np.max(np.abs(rush))
    rush *= on * np.clip(local / 0.25, 0, 1) * np.exp(-local / 1.2)
    steam = bandpass(pink_noise(t.size, rng), 3800.0, 1.0)
    steam /= np.max(np.abs(steam))
    steam *= on * np.clip(local / 0.4, 0, 1) * np.exp(-local / 1.4)
    swell = np.sin(2 * np.pi * 110.0 * t) + 0.5 * np.sin(2 * np.pi * 165.0 * t)
    swell *= on * np.clip(local / 0.5, 0, 1) * np.exp(-local / 1.3)
    sound = 0.6 * groan + 0.7 * crack + 0.55 * rush + 0.25 * steam + 0.18 * swell
    return soft_edges(finish(sound, -4.0), 0.002, 0.6)


def cache_chime_fire(_variant: int) -> np.ndarray:
    """The volcano's hint that it hides a Тайник: stone cooling far off — a
    few dry ticks and snaps of a crust contracting, a low settling knock, a
    faint breath of heat between them. No direction, nothing like an enemy: a
    sound of the place."""
    rng = np.random.default_rng(98100)
    t = seconds(3.0)
    sound = np.zeros_like(t)
    for strike, gain, centre in ((0.0, 0.8, 3400.0), (0.13, 1.0, 2600.0), (0.31, 0.55, 4200.0),
                                 (0.62, 0.7, 3000.0), (0.74, 0.4, 5200.0), (1.25, 0.5, 2800.0)):
        local = np.clip(t - strike, 0.0, None)
        on = (t >= strike).astype(float)
        snap = bandpass(rng.standard_normal(t.size), centre, 2.2) * on * np.exp(-local / rng.uniform(0.004, 0.012))
        sound += gain * snap
    knock_at = 0.45
    local = np.clip(t - knock_at, 0.0, None)
    on = (t >= knock_at).astype(float)
    knock = np.sin(2 * np.pi * 95.0 * local) * on * np.exp(-local / 0.18) * np.clip(local / 0.004, 0, 1)
    sound += 0.5 * knock
    heat = lowpass(pink_noise(t.size, rng), 700.0)
    heat /= np.max(np.abs(heat))
    sound += 0.07 * heat * np.sin(np.pi * np.clip(t / t[-1], 0, 1))
    return soft_edges(finish(sound, -5.0), 0.002, 0.5)


def cache_chime_air(_variant: int) -> np.ndarray:
    """The islands' hint that they hide a Тайник: wind high over the clouds —
    a far gust swelling and sinking, a hollow breathy howl riding on it, a
    thin whistle at its top. No direction, nothing like an enemy: a sound of
    the place."""
    rng = np.random.default_rng(98400)
    t = seconds(3.4)
    swell = np.sin(np.pi * np.clip(t / t[-1], 0, 1)) ** 1.5
    gust = svf(pink_noise(t.size, rng), glide(t, [(0.0, 500.0), (1.4, 1400.0), (3.4, 600.0)]), 0.8, "low")
    gust /= np.max(np.abs(gust))
    howl = bandpass(pink_noise(t.size, rng), glide(t, [(0.0, 420.0), (1.5, 610.0), (3.4, 470.0)]) * 1.02 ** wander(t, rng, 1.2), 12.0)
    howl /= np.max(np.abs(howl))
    whistle = bandpass(pink_noise(t.size, rng), 1850.0 * 1.015 ** wander(t, rng, 2.0), 30.0)
    whistle /= np.max(np.abs(whistle))
    whistle *= np.clip(swell - 0.55, 0.0, None) * 2.2
    sound = (0.6 * gust + 0.55 * howl) * swell + 0.22 * whistle
    return soft_edges(finish(highpass(sound, 90.0), -6.0), 0.05, 0.6)


def cache_chime_earth(_variant: int) -> np.ndarray:
    """The giant forest's hint that it hides a Тайник: water dripping inside a
    hollow trunk far off — a few drops falling into a pool in the dark, each a
    round "plonk" with a long wooden boom of the hollow under it. No direction,
    nothing like an enemy: a sound of the place."""
    rng = np.random.default_rng(98600)
    t = seconds(3.2)
    sound = np.zeros_like(t)
    for strike, gain, base in ((0.0, 1.0, 760.0), (0.42, 0.7, 980.0), (0.71, 0.5, 690.0), (1.35, 0.6, 860.0)):
        start = int(strike * RATE)
        length = int(0.16 * RATE)
        local = np.arange(length) / RATE
        phase = 2 * np.pi * np.cumsum(base * (1.0 + 0.9 * np.clip(local / 0.025, 0, 1))) / RATE
        drop = np.sin(phase) * np.exp(-local / 0.04) * np.clip(local / 0.002, 0, 1)
        for delay, echo in ((0.0, 1.0), (0.17, 0.32), (0.36, 0.12)):
            begin = start + int(delay * RATE)
            end = min(t.size, begin + length)
            sound[begin:end] += gain * echo * drop[:end - begin]
        local = np.clip(t - strike, 0.0, None)
        on = (t >= strike).astype(float)
        boom = np.sin(2 * np.pi * 120.0 * local) + 0.4 * np.sin(2 * np.pi * 183.0 * local)
        sound += 0.22 * gain * on * boom * np.exp(-local / 0.35) * np.clip(local / 0.01, 0, 1)
    air = lowpass(pink_noise(t.size, rng), 400.0)
    air /= np.max(np.abs(air))
    sound += 0.05 * air * np.sin(np.pi * np.clip(t / t[-1], 0, 1))
    return soft_edges(finish(sound, -5.0), 0.002, 0.5)


def bud_grow(_variant: int) -> np.ndarray:
    """The sleeping bud by the giant breathes in a cloud of spores and grows
    into a fly agaric (1.5 s): a soft wet swelling rising in pitch, the creak
    of flesh stretching, a round pop as the cap opens. Soft and alive."""
    rng = np.random.default_rng(98700)
    t = seconds(1.8)
    swell = svf(pink_noise(t.size, rng), glide(t, [(0.0, 180.0), (1.3, 900.0), (1.8, 500.0)]), 1.2, "low")
    swell /= np.max(np.abs(swell))
    swell *= np.clip(t / 0.3, 0, 1) * np.clip((1.6 - t) / 0.3, 0, 1)
    creak_pitch = glide(t, [(0.0, 90.0), (1.4, 260.0)])
    creak = np.sign(np.sin(2 * np.pi * np.cumsum(creak_pitch) / RATE)) * 0.5
    creak = bandpass(creak, 700.0, 1.5) * np.clip(t / 0.5, 0, 1) * np.clip((1.4 - t) / 0.2, 0, 1)
    local = np.clip(t - 1.42, 0.0, None)
    on = (t >= 1.42).astype(float)
    pop = np.sin(2 * np.pi * np.cumsum(220.0 + 400.0 * np.exp(-local / 0.03)) / RATE) * on * np.exp(-local / 0.07)
    sound = 0.6 * swell + 0.25 * creak + 0.8 * pop
    return soft_edges(finish(sound, -5.0), 0.01, 0.15)


def amanita_bounce(_variant: int) -> np.ndarray:
    """The fly agaric's cap squats under the Wanderer and springs them up: a
    soft rubbery thump and a springy "boing" sliding up, a little wobble at
    its end."""
    rng = np.random.default_rng(98800)
    t = seconds(0.7)
    thump = lowpass(rng.standard_normal(t.size), 400.0) * np.exp(-t / 0.03)
    thump /= np.max(np.abs(thump))
    pitch = glide(t, [(0.0, 110.0), (0.25, 330.0), (0.7, 300.0)]) * (1.0 + 0.04 * np.sin(2 * np.pi * 14.0 * t) * np.clip(t / 0.3, 0, 1))
    boing = np.sin(2 * np.pi * np.cumsum(pitch) / RATE) * np.clip(t / 0.01, 0, 1) * np.exp(-t / 0.22)
    sound = 0.7 * thump + 0.6 * boing
    return soft_edges(finish(sound, -5.0), 0.001, 0.12)


def pipe_whistle(_variant: int) -> np.ndarray:
    """An open side hole of the islands' hub, looped (4 s): wind blown out of a
    round hole in the stone — a breathy reedy tone like a pipe, wavering a
    little, over a soft rush of air. The game plays it at three pitches, one a
    hole, so the hub whistles in a chord."""
    rng = np.random.default_rng(98200)
    t = seconds(4.6)
    pitch = 740.0 * 1.012 ** wander(t, rng, 0.8)
    tone = bandpass(pink_noise(t.size, rng), pitch, 22.0)
    tone /= np.max(np.abs(tone))
    over = bandpass(pink_noise(t.size, rng), pitch * 2.0, 18.0)
    over /= np.max(np.abs(over))
    air = bandpass(pink_noise(t.size, rng), 2600.0, 0.9)
    air /= np.max(np.abs(air))
    sound = (0.7 * tone + 0.18 * over + 0.3 * air) * (0.8 + 0.2 * wander(t, rng, 0.5))
    return finish(seamless(sound, 0.5), -9.0)


def pipe_wake(_variant: int) -> np.ndarray:
    """The islands' hub stopped up, its dead vent wakes: a deep breath drawn in
    under the stone, a hollow thump, then a roaring column of wind rushing up
    and thinning away — big, but a place, not a beast."""
    rng = np.random.default_rng(98300)
    t = seconds(3.6)
    rise = np.clip(t / 1.4, 0, 1)
    growl_freq = 46.0 + 34.0 * rise
    growl = np.sin(2 * np.pi * np.cumsum(growl_freq) / RATE) * rise * np.exp(-np.clip(t - 1.4, 0, None) / 0.6)
    breath = svf(pink_noise(t.size, rng), glide(t, [(0.0, 200.0), (1.4, 900.0)]), 0.7, "low")
    breath /= np.max(np.abs(breath))
    breath *= rise * np.exp(-np.clip(t - 1.4, 0, None) / 0.3)
    burst_at = 1.45
    local = np.clip(t - burst_at, 0.0, None)
    on = (t >= burst_at).astype(float)
    thump = np.sin(2 * np.pi * 60.0 * local) * on * np.exp(-local / 0.14)
    roar = svf(pink_noise(t.size, rng), glide(t, [(0.0, 800.0), (1.45, 800.0), (2.0, 3200.0), (3.6, 1500.0)]), 0.8, "low")
    roar /= np.max(np.abs(roar))
    roar *= on * np.clip(local / 0.08, 0, 1) * np.exp(-local / 1.2)
    sound = 0.45 * growl / max(np.max(np.abs(growl)), 1e-6) + 0.35 * breath + 0.8 * thump + 0.75 * roar
    return soft_edges(finish(sound, -3.0, 0.3), 0.002, 0.6)


# --- Version Marks (every map) ------------------------------------------------

def mark_hum(_variant: int) -> np.ndarray:
    """A Version Mark, looped (6 s): a far, glassy chord that hangs in the air
    as if heard from another reality — three soft tones beating slowly, a
    faint shimmer above them and a breath of air. The game pitches it per
    version (NelvarVersionMark.HUM_PITCH). Nothing in it strikes."""
    rng = np.random.default_rng(93000)
    t = seconds(6.8)
    chord = np.zeros_like(t)
    for freq, gain in ((262.0, 1.0), (392.0, 0.7), (523.5, 0.45), (524.6, 0.35)):
        chord += gain * np.sin(2 * np.pi * freq * t + rng.uniform(0, 2 * np.pi))
    chord *= 0.6 + 0.4 * wander(t, rng, 0.2)
    shimmer = bandpass(pink_noise(t.size, rng), 3200.0 * 1.15 ** wander(t, rng, 0.5), 2.5)
    shimmer /= np.max(np.abs(shimmer))
    shimmer *= np.clip(0.35 + 0.5 * wander(t, rng, 0.3), 0.0, 1.0)
    breath = bandpass(pink_noise(t.size, rng), 700.0, 0.8)
    breath /= np.max(np.abs(breath))
    sound = 0.3 * chord + 0.18 * shimmer + 0.12 * breath
    return finish(seamless(sound, 0.8), -6.0)


def mark_wake(_variant: int) -> np.ndarray:
    """The trial begins: the chord swells up from nothing and rises a fifth,
    air rushing in under it — the other version notices."""
    rng = np.random.default_rng(94000)
    t = seconds(1.4)
    rise = glide(t, [(0.0, 196.0), (0.9, 294.0), (1.4, 294.0)])
    phase = 2 * np.pi * np.cumsum(rise) / RATE
    tone = np.sin(phase) + 0.6 * np.sin(1.5 * phase) + 0.3 * np.sin(2.0 * phase)
    rush = bandpass(pink_noise(t.size, rng), glide(t, [(0.0, 500.0), (0.9, 2600.0), (1.4, 1200.0)]), 1.0)
    rush /= np.max(np.abs(rush))
    envelope = np.sin(0.5 * np.pi * np.clip(t / 0.9, 0, 1)) ** 2 * np.exp(-np.maximum(t - 0.9, 0) / 0.25)
    sound = (0.4 * tone + 0.5 * rush) * envelope
    return soft_edges(finish(sound, -4.0), 0.01, 0.08)


def mark_claim(_variant: int) -> np.ndarray:
    """The trial held: a clear bell of glassy partials rings out and fades in
    a bright shimmer — the turn is the version's."""
    rng = np.random.default_rng(95000)
    t = seconds(2.2)
    bell = np.zeros_like(t)
    for ratio, gain, decay in ((1.0, 1.0, 0.9), (2.0, 0.5, 0.6), (2.76, 0.35, 0.45),
                               (4.07, 0.2, 0.3), (1.5, 0.45, 0.8)):
        bell += gain * np.sin(2 * np.pi * 523.0 * ratio * t) * np.exp(-t / decay)
    bell *= np.clip(t / 0.004, 0, 1)
    shimmer = bandpass(pink_noise(t.size, rng), 5200.0, 2.0)
    shimmer /= np.max(np.abs(shimmer))
    shimmer *= np.clip(t / 0.05, 0, 1) * np.exp(-t / 0.7)
    sound = bell + 0.25 * shimmer
    return soft_edges(finish(sound, -3.0), 0.002, 0.2)


# --- Nests (every map) ----------------------------------------------------------

def nest_hum(_variant: int) -> np.ndarray:
    """A nest, looped (6 s): something busy inside it — a soft scrabble of
    many small legs that swells and ebbs, a low hollow murmur under it. The
    game pitches it per nest (NelvarNest.hum_pitch). Quiet, nothing strikes."""
    rng = np.random.default_rng(96000)
    t = seconds(6.8)
    grains = (rng.random(t.size) < 0.006) * rng.standard_normal(t.size)
    scrabble = bandpass(grains, 2600.0 * 1.2 ** wander(t, rng, 0.6), 1.2)
    scrabble /= np.max(np.abs(scrabble))
    scrabble *= np.clip(0.45 + 0.6 * wander(t, rng, 0.5), 0.0, 1.0)
    murmur = bandpass(pink_noise(t.size, rng), 260.0 * 1.15 ** wander(t, rng, 0.3), 1.6)
    murmur /= np.max(np.abs(murmur))
    murmur *= 0.6 + 0.4 * wander(t, rng, 0.25)
    sound = 0.55 * scrabble + 0.35 * murmur
    return finish(seamless(sound, 0.8), -7.0)


def nest_swell(_variant: int) -> np.ndarray:
    """The nest swells before its brood comes out (1 s): the scrabble thickens
    and rises, a creak of something stretched, ending in a soft burst."""
    rng = np.random.default_rng(97000)
    t = seconds(1.15)
    grow = np.clip(t / 1.0, 0, 1) ** 1.5
    grains = (rng.random(t.size) < 0.004 + 0.03 * grow) * rng.standard_normal(t.size)
    scrabble = bandpass(grains, glide(t, [(0, 1800), (1.0, 3600)]), 1.4)
    scrabble /= np.max(np.abs(scrabble))
    creak = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 110), (1.0, 220)])) / RATE)
    creak *= bandpass(rng.standard_normal(t.size), 900.0, 2.0) * 0.5 + 0.5
    burst = bandpass(rng.standard_normal(t.size), 1200.0, 0.9) * np.exp(-np.maximum(t - 1.0, 0) / 0.03) * (t >= 1.0)
    sound = (0.6 * scrabble + 0.25 * creak) * (0.2 + 0.8 * grow) * (t < 1.0) + 0.8 * burst
    return soft_edges(finish(sound, -4.0), 0.02, 0.03)


def nest_break(_variant: int) -> np.ndarray:
    """The nest breaks: a dull crunch of packed earth and husk caving in, a
    patter of bits falling, a last scatter of small legs running off."""
    rng = np.random.default_rng(98000)
    t = seconds(1.4)
    crunch = bandpass(rng.standard_normal(t.size), glide(t, [(0, 900), (0.3, 400)]), 0.8) * np.exp(-t / 0.09)
    thud = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 120), (0.3, 60)])) / RATE) * np.exp(-t / 0.12)
    patter_grains = (rng.random(t.size) < 0.006) * rng.standard_normal(t.size)
    patter = bandpass(patter_grains, 2400.0, 1.0) * np.clip((t - 0.05) / 0.05, 0, 1) * np.exp(-t / 0.45)
    patter /= max(np.max(np.abs(patter)), 1e-6)
    rate = glide(t, [(0, 45), (1.4, 18)])
    legs = np.maximum(0, np.sin(2 * np.pi * np.cumsum(rate) / RATE)) ** 10
    legs = bandpass(rng.standard_normal(t.size), 3400, 2.0) * legs * np.clip((t - 0.25) / 0.1, 0, 1) * np.exp(-t / 0.5)
    sound = crunch + 0.6 * thud + 0.45 * patter + 0.3 * legs / max(np.max(np.abs(legs)), 1e-6)
    return soft_edges(finish(sound, -3.5, 1.2), 0.002, 0.1)


# --- the Mushroom (the giant forest) ---------------------------------------------

def mushroom_wake(variant: int) -> np.ndarray:
    """A dry crackle of skin splitting, three jerks, and a breathy sigh of spores."""
    rng = np.random.default_rng(35100 + variant)
    t = seconds(0.9)
    sound = np.zeros_like(t)
    for k, start in enumerate((0.0, 0.3, 0.6)):
        x = t - start - 0.01 * variant
        grains = (rng.random(t.size) < 0.004) * rng.standard_normal(t.size)
        crack = bandpass(grains + 0.2 * rng.standard_normal(t.size), 1800 + 300 * k, 1.1)
        sound += crack * np.exp(-np.maximum(x, 0) / 0.05) * (x >= 0)
    sigh = bandpass(pink_noise(t.size, rng), glide(t, [(0, 900), (0.9, 2200)]), 0.9)
    sigh /= np.max(np.abs(sigh))
    sound += 0.25 * sigh * np.sin(np.pi * np.clip(t / 0.9, 0, 1)) ** 2
    return soft_edges(finish(sound, -4.0, 1.2), 0.003, 0.06)


def mushroom_charge(variant: int) -> np.ndarray:
    """It swells: a soft rising creak of stretched skin and a breath drawn in."""
    rng = np.random.default_rng(35200 + variant)
    t = seconds(0.7)
    breath = bandpass(pink_noise(t.size, rng), glide(t, [(0, 500), (0.7, 1600 + 100 * variant)]), 1.2)
    breath /= np.max(np.abs(breath))
    creak_rate = glide(t, [(0, 30), (0.7, 70)])
    creak = np.maximum(0, np.sin(2 * np.pi * np.cumsum(creak_rate) / RATE)) ** 8
    creak *= bandpass(rng.standard_normal(t.size), 600, 2.0)
    sound = breath * (t / 0.7) ** 1.5 + 0.4 * creak * (t / 0.7)
    return soft_edges(finish(sound, -7.0), 0.03, 0.04)


def mushroom_shoot(variant: int) -> np.ndarray:
    """A dull "pff": the volley of spores lobbed out of its mouth."""
    rng = np.random.default_rng(35300 + variant)
    t = seconds(0.35)
    thump = np.sin(2 * np.pi * glide(t, [(0, 180 + 20 * variant), (0.35, 70)]).cumsum() / RATE) * np.exp(-t / 0.04)
    puff = bandpass(pink_noise(t.size, rng), glide(t, [(0, 1400), (0.35, 500)]), 0.8)
    puff /= np.max(np.abs(puff))
    sound = 0.6 * thump + puff * np.clip(t / 0.01, 0, 1) * np.exp(-t / 0.09)
    return soft_edges(finish(sound, -4.5), 0.002, 0.05)


def sprout_swell(variant: int) -> np.ndarray:
    """A thin whistle rising as a sprout swells to burst."""
    rng = np.random.default_rng(35400 + variant)
    t = seconds(0.6)
    tone = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 900 + 80 * variant), (0.6, 2400)])) / RATE)
    air = bandpass(rng.standard_normal(t.size), glide(t, [(0, 1500), (0.6, 4000)]), 1.5)
    air /= np.max(np.abs(air))
    sound = (0.35 * tone + air) * (t / 0.6) ** 2
    return soft_edges(finish(sound, -9.0), 0.02, 0.01)


def sprout_pop(variant: int) -> np.ndarray:
    """A sprout bursts: a small papery pop and a short hiss (quieter than a puffball)."""
    rng = np.random.default_rng(35500 + variant)
    t = seconds(0.35)
    pop = bandpass(rng.standard_normal(t.size), 900 + 120 * variant, 1.6) * np.exp(-t / 0.01)
    hiss = bandpass(pink_noise(t.size, rng), glide(t, [(0, 3600), (0.35, 1800)]), 0.8)
    hiss /= np.max(np.abs(hiss))
    sound = pop + 0.35 * hiss * np.clip(t / 0.02, 0, 1) * np.exp(-t / 0.1)
    return soft_edges(finish(sound, -7.0), 0.002, 0.05)


def mushroom_hiss(variant: int) -> np.ndarray:
    """It shrinks before its cloud: a tightening hiss through a pinched mouth."""
    rng = np.random.default_rng(35600 + variant)
    t = seconds(0.5)
    hiss = bandpass(pink_noise(t.size, rng), glide(t, [(0, 2000 + 200 * variant), (0.5, 5200)]), 1.4)
    hiss /= np.max(np.abs(hiss))
    sound = hiss * np.clip(t / 0.05, 0, 1) * (0.5 + 0.5 * t / 0.5)
    return soft_edges(finish(sound, -6.0), 0.01, 0.02)


def mushroom_hurt(variant: int) -> np.ndarray:
    """A soft spongy thud with a puff of dust."""
    rng = np.random.default_rng(35700 + variant)
    t = seconds(0.18)
    thud = np.sin(2 * np.pi * (150 + 25 * variant) * t) * np.exp(-t / 0.03)
    dust = bandpass(rng.standard_normal(t.size), 1100 + 150 * variant, 1.0) * np.exp(-t / 0.04)
    sound = thud + 0.6 * dust
    return soft_edges(finish(sound, -5.0), 0.002, 0.03)


def mushroom_death(variant: int) -> np.ndarray:
    """It crumples: a crunch of dry skin and a long sigh of dust running out."""
    rng = np.random.default_rng(35800 + variant)
    t = seconds(0.8)
    grains = (rng.random(t.size) < 0.01) * rng.standard_normal(t.size)
    crunch = bandpass(grains + 0.3 * rng.standard_normal(t.size), 1400 + 200 * variant, 0.9) * np.exp(-t / 0.08)
    sigh = bandpass(pink_noise(t.size, rng), glide(t, [(0, 1800), (0.8, 600)]), 0.8)
    sigh /= np.max(np.abs(sigh))
    sound = crunch + 0.4 * sigh * np.clip(t / 0.05, 0, 1) * np.exp(-t / 0.3)
    return soft_edges(finish(sound, -4.5), 0.002, 0.08)


# --- ants (the giant forest) ---------------------------------------------------

def ant_rear(variant: int) -> np.ndarray:
    """A rising dry chitter: the ant rears up before it bites."""
    rng = np.random.default_rng(36000 + variant)
    t = seconds(0.45)
    rate = glide(t, [(0, 28 + 3 * variant), (0.45, 60)])
    clicks = np.maximum(0, np.sin(2 * np.pi * np.cumsum(rate) / RATE)) ** 12
    noise = bandpass(rng.standard_normal(t.size), glide(t, [(0, 2400 + 150 * variant), (0.45, 4200)]), 2.0)
    sound = noise * (0.25 + clicks) * np.clip(t / 0.05, 0, 1) * (0.5 + 0.5 * t / 0.45)
    return soft_edges(finish(sound, -5.0), 0.004, 0.02)


def ant_bite(variant: int) -> np.ndarray:
    """Two hard little snaps of mandibles closing."""
    rng = np.random.default_rng(37000 + variant)
    t = seconds(0.12)
    sound = np.zeros_like(t)
    for start in (0.0, 0.035 + 0.005 * variant):
        x = t - start
        snap = bandpass(rng.standard_normal(t.size), 3200 + 300 * variant, 1.6) * np.exp(-np.maximum(x, 0) / 0.006)
        sound += snap * (x >= 0)
    sound += 0.15 * np.sin(2 * np.pi * 420 * t) * np.exp(-t / 0.02)
    return soft_edges(finish(sound, -4.5, 1.5), 0.001, 0.01)


def ant_hurt(variant: int) -> np.ndarray:
    """A brittle tick of shell."""
    rng = np.random.default_rng(38000 + variant)
    t = seconds(0.08)
    sound = bandpass(rng.standard_normal(t.size), 2000 + 250 * variant, 1.2) * np.exp(-t / 0.014)
    sound += 0.2 * np.sin(2 * np.pi * (700 + 60 * variant) * t) * np.exp(-t / 0.02)
    return soft_edges(finish(sound, -6.0), 0.001, 0.01)


def ant_death(variant: int) -> np.ndarray:
    """A crunch of shell and a last fading scrabble of legs."""
    rng = np.random.default_rng(39000 + variant)
    t = seconds(0.4)
    crunch = bandpass(rng.standard_normal(t.size), 1500 + 200 * variant, 0.9) * np.exp(-t / 0.03)
    rate = glide(t, [(0, 40), (0.4, 14)])
    scrabble = np.maximum(0, np.sin(2 * np.pi * np.cumsum(rate) / RATE)) ** 10
    legs = bandpass(rng.standard_normal(t.size), 3500, 2.0) * scrabble * np.exp(-t / 0.15) * (t > 0.05)
    sound = crunch + 0.5 * legs
    return soft_edges(finish(sound, -5.0, 1.2), 0.001, 0.03)


# --- the butterfly (the air islands) --------------------------------------------

def butterfly_flutter(variant: int) -> np.ndarray:
    """A soft papery rustle of wings: a few quick airy beats, quiet."""
    rng = np.random.default_rng(40000 + variant)
    t = seconds(0.22)
    rate = 16 + 2 * variant
    beats = np.maximum(0, np.sin(2 * np.pi * rate * t)) ** 3
    air = bandpass(pink_noise(t.size, rng), 1500 + 200 * variant, 0.9)
    sound = air * beats * np.sin(np.pi * t / t[-1]) ** 0.7
    return soft_edges(finish(sound, -8.0), 0.004, 0.03)


def butterfly_windup(variant: int) -> np.ndarray:
    """A swelling rustle as the wings open and draw the wind in (0.7 s): the beats
    quicken and the air rises and brightens toward the flap."""
    rng = np.random.default_rng(41000 + variant)
    t = seconds(0.7)
    rate = glide(t, [(0, 10 + variant), (0.7, 30)])
    beats = 0.45 + 0.55 * np.maximum(0, np.sin(2 * np.pi * np.cumsum(rate) / RATE)) ** 2
    rustle = bandpass(pink_noise(t.size, rng), glide(t, [(0, 1400), (0.7, 3200 + 150 * variant)]), 1.1)
    rustle /= np.max(np.abs(rustle))
    wind_in = svf(pink_noise(t.size, rng), glide(t, [(0, 400), (0.7, 1600)]), 0.8, "low")
    wind_in /= np.max(np.abs(wind_in))
    swell = (t / t[-1]) ** 1.6
    sound = (0.6 * rustle * beats + 0.7 * wind_in) * (0.15 + 0.85 * swell)
    return soft_edges(finish(sound, -4.0), 0.02, 0.01)


def butterfly_flap(variant: int) -> np.ndarray:
    """The flap: a soft papery clap and a short gust thrown forward."""
    rng = np.random.default_rng(42000 + variant)
    t = seconds(0.4)
    clap = bandpass(rng.standard_normal(t.size), 1900 + 150 * variant, 1.0) * np.exp(-t / 0.012)
    gust = bandpass(pink_noise(t.size, rng), glide(t, [(0, 2400), (0.4, 600)]), 0.7)
    gust /= np.max(np.abs(gust))
    thump = np.sin(2 * np.pi * (110 + 10 * variant) * t) * np.exp(-t / 0.04)
    sound = 0.8 * clap + 0.9 * gust * whoosh_envelope(t, 0.03) + 0.35 * thump
    return soft_edges(finish(sound, -3.5), 0.002, 0.03)


def butterfly_hurt(variant: int) -> np.ndarray:
    """A dry flick of struck wings with a tiny high squeak."""
    rng = np.random.default_rng(43000 + variant)
    t = seconds(0.1)
    flick = bandpass(rng.standard_normal(t.size), 3000 + 250 * variant, 1.3) * np.exp(-t / 0.015)
    freq = glide(t, [(0, 3600 + 100 * variant), (0.1, 2600)])
    squeak = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * whoosh_envelope(t, 0.01)
    sound = flick + 0.25 * squeak
    return soft_edges(finish(sound, -6.0), 0.002, 0.02)


def butterfly_death(variant: int) -> np.ndarray:
    """The wings crumble: a dry crackle that thins into a falling, fading flutter."""
    rng = np.random.default_rng(44000 + variant)
    t = seconds(0.7)
    crackle = bandpass(rng.standard_normal(t.size), 2600 + 200 * variant, 1.0)
    grains = (rng.random(t.size) < glide(t, [(0, 0.02), (0.7, 0.002)])).astype(float)
    grains = lowpass(grains, 3000.0)
    rate = glide(t, [(0, 22), (0.7, 6)])
    beats = np.maximum(0, np.sin(2 * np.pi * np.cumsum(rate) / RATE)) ** 3
    flutter = bandpass(pink_noise(t.size, rng), glide(t, [(0, 1800), (0.7, 800)]), 0.9)
    flutter /= np.max(np.abs(flutter))
    sound = crackle * np.exp(-t / 0.05) + 3.0 * grains * np.exp(-t / 0.3) \
        + 0.5 * flutter * beats * np.exp(-t / 0.3)
    return soft_edges(finish(sound, -5.0), 0.002, 0.05)


# --- the mosquito (the air islands) ----------------------------------------------

def mosquito_buzz(variant: int) -> np.ndarray:
    """A thin whine of wings: a high buzzy tone with a quick wobble, a short snatch."""
    rng = np.random.default_rng(45000 + variant)
    t = seconds(0.32)
    freq = 620 + 40 * variant + 25 * np.sin(2 * np.pi * (7 + variant) * t)
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    tone = np.sign(np.sin(phase)) * 0.5 + np.sin(2 * phase) * 0.35 + np.sin(3 * phase) * 0.2
    tone = bandpass(tone, 1500 + 100 * variant, 0.8)
    air = bandpass(rng.standard_normal(t.size), 4000, 1.5) * 0.08
    sound = (tone / np.max(np.abs(tone)) + air) * np.sin(np.pi * t / t[-1]) ** 0.6
    return soft_edges(finish(sound, -9.0), 0.02, 0.04)


def mosquito_windup(variant: int) -> np.ndarray:
    """The whine climbs (0.6 s) and tightens toward the stab."""
    rng = np.random.default_rng(46000 + variant)
    t = seconds(0.6)
    freq = glide(t, [(0, 600 + 30 * variant), (0.6, 1500 + 60 * variant)])
    freq = freq * (1.0 + 0.02 * np.sin(2 * np.pi * 9 * t))
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    tone = np.sign(np.sin(phase)) * 0.4 + np.sin(2 * phase) * 0.4
    tone = bandpass(tone, glide(t, [(0, 1400), (0.6, 3200)]), 0.9)
    tone /= np.max(np.abs(tone))
    hiss = bandpass(rng.standard_normal(t.size), 5000, 1.2) * 0.1
    sound = (tone + hiss) * (0.35 + 0.65 * (t / t[-1]) ** 1.3)
    return soft_edges(finish(sound, -5.0), 0.02, 0.01)


def mosquito_stab(variant: int) -> np.ndarray:
    """A short "tsyk": a bright hiss that snaps shut."""
    rng = np.random.default_rng(47000 + variant)
    t = seconds(0.14)
    hiss = bandpass(rng.standard_normal(t.size), glide(t, [(0, 5000 + 300 * variant), (0.14, 7500)]), 1.4)
    hiss *= np.exp(-t / 0.035)
    tick = bandpass(rng.standard_normal(t.size), 2500, 2.0) * np.exp(-t / 0.004)
    return soft_edges(finish(hiss + 0.8 * tick, -5.0), 0.001, 0.02)


def mosquito_drink(variant: int) -> np.ndarray:
    """A wet slurp: a few low gulps, bubbling up in pitch."""
    rng = np.random.default_rng(48000 + variant)
    t = seconds(0.32)
    sound = np.zeros(t.size)
    for k, at in enumerate([0.0, 0.09, 0.19]):
        local = np.maximum(t - at, 0.0)
        freq = 260 + 70 * k + 30 * variant + 900 * local
        gulp = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-local / 0.04) * (t >= at)
        sound += gulp
    wet = lowpass(rng.standard_normal(t.size), 1200) * 0.4 * np.exp(-t / 0.2)
    return soft_edges(finish(sound + wet, -6.0), 0.003, 0.03)


def mosquito_shoot(variant: int) -> np.ndarray:
    """A dry crack and a tiny whistle as the thorn leaves."""
    rng = np.random.default_rng(49000 + variant)
    t = seconds(0.2)
    crack = bandpass(rng.standard_normal(t.size), 2200 + 200 * variant, 1.2) * np.exp(-t / 0.01)
    freq = glide(t, [(0, 2600), (0.2, 1800)])
    whistle = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * whoosh_envelope(t, 0.03) * 0.3
    return soft_edges(finish(crack + whistle, -5.0, 1.2), 0.001, 0.03)


def mosquito_sprout(variant: int) -> np.ndarray:
    """A woody crunch as the spike pushes out of the ground."""
    rng = np.random.default_rng(50000 + variant)
    t = seconds(0.3)
    grains = crackle(t, rng, 120 + 20 * variant) * np.exp(-t / 0.1)
    thud = lowpass(rng.standard_normal(t.size), 400) * np.exp(-t / 0.05)
    return soft_edges(finish(grains + 0.8 * thud, -5.0, 1.3), 0.002, 0.04)


def mosquito_pop(variant: int) -> np.ndarray:
    """A wet pop: a quick low burst and a spatter."""
    rng = np.random.default_rng(51000 + variant)
    t = seconds(0.45)
    freq = glide(t, [(0, 380 + 40 * variant), (0.06, 120)])
    pop = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-t / 0.035)
    burst = bandpass(rng.standard_normal(t.size), 1400, 0.8) * np.exp(-t / 0.02)
    drops = (rng.random(t.size) < glide(t, [(0, 0.004), (0.45, 0.0005)])).astype(float)
    spatter = bandpass(drops, 2500, 1.0) * 6.0 * (t > 0.03) * np.exp(-t / 0.2)
    return soft_edges(finish(pop + 0.7 * burst + spatter, -3.0), 0.001, 0.05)


def mosquito_hurt(variant: int) -> np.ndarray:
    """A tiny high squeal cut short."""
    rng = np.random.default_rng(52000 + variant)
    t = seconds(0.1)
    freq = glide(t, [(0, 1700 + 120 * variant), (0.1, 1200)])
    squeal = np.sign(np.sin(2 * np.pi * np.cumsum(freq) / RATE)) * whoosh_envelope(t, 0.01)
    squeal = bandpass(squeal, 2500, 1.0)
    flick = bandpass(rng.standard_normal(t.size), 4000, 1.3) * np.exp(-t / 0.01)
    return soft_edges(finish(squeal + flick, -7.0), 0.002, 0.02)


def mosquito_death(variant: int) -> np.ndarray:
    """The whine drops and sputters out."""
    rng = np.random.default_rng(53000 + variant)
    t = seconds(0.5)
    freq = glide(t, [(0, 700 + 40 * variant), (0.5, 220)])
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    stutter = (np.sin(2 * np.pi * glide(t, [(0, 30), (0.5, 8)]) * t) > -0.3).astype(float)
    tone = bandpass(np.sign(np.sin(phase)), glide(t, [(0, 1600), (0.5, 600)]), 0.9) * stutter
    tick = bandpass(rng.standard_normal(t.size), 3000, 1.5) * np.exp(-t / 0.01)
    sound = tone / np.max(np.abs(tone)) * np.exp(-t / 0.25) + 0.5 * tick
    return soft_edges(finish(sound, -6.0), 0.002, 0.05)


# --- the salamander (the volcano) -------------------------------------------------

def salamander_hiss(variant: int) -> np.ndarray:
    """The aim's hiss (0.8 s): a breathy, rattling hiss from an open throat that swells."""
    rng = np.random.default_rng(94000 + variant)
    t = seconds(0.8)
    hiss = bandpass(pink_noise(t.size, rng), glide(t, [(0, 2600 + 150 * variant), (0.8, 3800)]), 0.7)
    hiss /= np.max(np.abs(hiss))
    rattle = 0.65 + 0.35 * np.sin(2 * np.pi * (26 + 3 * variant) * t)
    throat = bandpass(rng.standard_normal(t.size), 900 + 60 * variant, 1.4) * 0.35
    swell = np.minimum(1.0, t / 0.1) * (0.6 + 0.4 * t / t[-1])
    sound = (hiss * rattle + throat) * swell
    return soft_edges(finish(sound, -5.0), 0.01, 0.05)


def salamander_tongue(variant: int) -> np.ndarray:
    """The tongue lashes out: a quick wet whip, a snap of air."""
    rng = np.random.default_rng(94100 + variant)
    t = seconds(0.2)
    lash = bandpass(rng.standard_normal(t.size), glide(t, [(0, 1200), (0.06, 4200 + 300 * variant), (0.2, 2000)]), 1.3)
    lash *= whoosh_envelope(t, 0.04)
    crack = bandpass(rng.standard_normal(t.size), 3000, 1.5) * np.exp(-np.maximum(t - 0.05, 0) / 0.006) * (t >= 0.05)
    return soft_edges(finish(lash + 0.8 * crack, -4.0, 1.2), 0.001, 0.03)


def salamander_stick(variant: int) -> np.ndarray:
    """The tongue's tip slaps onto rock and sticks: a soft, wet smack."""
    rng = np.random.default_rng(94200 + variant)
    t = seconds(0.2)
    smack = lowpass(rng.standard_normal(t.size), 1400 + 150 * variant) * np.exp(-t / 0.02)
    pop = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 320 + 30 * variant), (0.05, 140)])) / RATE) * np.exp(-t / 0.03)
    return soft_edges(finish(smack + 0.7 * pop, -5.0), 0.001, 0.04)


def salamander_pull(variant: int) -> np.ndarray:
    """The pull: a stretching, squelching drag with a low strain under it."""
    rng = np.random.default_rng(94300 + variant)
    t = seconds(0.6)
    squelch = bandpass(rng.standard_normal(t.size), glide(t, [(0, 500), (0.6, 900 + 80 * variant)]), 1.2)
    squelch *= 0.6 + 0.4 * np.sin(2 * np.pi * (11 + variant) * t)
    strain = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 90), (0.6, 130)])) / RATE) * 0.5
    sound = (squelch / np.max(np.abs(squelch)) + strain) * whoosh_envelope(t, 0.2)
    return soft_edges(finish(sound, -6.0, 1.1), 0.02, 0.06)


def salamander_snap(variant: int) -> np.ndarray:
    """The tongue torn off: a wet snap and a slurp as it whips back."""
    rng = np.random.default_rng(94400 + variant)
    t = seconds(0.3)
    snap = bandpass(rng.standard_normal(t.size), 2200 + 200 * variant, 1.4) * np.exp(-t / 0.008)
    back = bandpass(rng.standard_normal(t.size), glide(t, [(0, 2600), (0.3, 700)]), 1.1)
    back *= whoosh_envelope(t, 0.08) * 0.6
    return soft_edges(finish(snap + back, -4.0, 1.2), 0.001, 0.05)


def salamander_bite(variant: int) -> np.ndarray:
    """Small jaws clamp shut: a short crunch."""
    rng = np.random.default_rng(94500 + variant)
    t = seconds(0.16)
    crunch = bandpass(rng.standard_normal(t.size), 1500 + 150 * variant, 1.6) * np.exp(-t / 0.015)
    click = bandpass(rng.standard_normal(t.size), 3600, 2.0) * np.exp(-t / 0.004)
    thud = np.sin(2 * np.pi * (220 + 20 * variant) * t) * np.exp(-t / 0.025)
    return soft_edges(finish(crunch + 0.6 * click + 0.5 * thud, -3.5, 1.2), 0.001, 0.03)


def salamander_step(variant: int) -> np.ndarray:
    """A quick patter of small clawed feet on hot rock."""
    rng = np.random.default_rng(94600 + variant)
    t = seconds(0.12)
    sound = np.zeros(t.size)
    for k, at in enumerate([0.0, 0.045]):
        local = np.maximum(t - at, 0.0)
        tick = bandpass(rng.standard_normal(t.size), 3000 + 250 * variant + 200 * k, 1.6) * np.exp(-local / 0.006)
        sound += tick * (t >= at) * (1.0 - 0.3 * k)
    return soft_edges(finish(sound, -9.0), 0.001, 0.02)


def salamander_hurt(variant: int) -> np.ndarray:
    """A sharp, angry hiss cut short."""
    rng = np.random.default_rng(94700 + variant)
    t = seconds(0.16)
    hiss = bandpass(rng.standard_normal(t.size), 3200 + 250 * variant, 1.0) * whoosh_envelope(t, 0.015)
    chirp = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 900 + 60 * variant), (0.16, 600)])) / RATE)
    chirp *= np.exp(-t / 0.05) * 0.5
    return soft_edges(finish(hiss + chirp, -5.0, 1.2), 0.002, 0.03)


def salamander_death(variant: int) -> np.ndarray:
    """A hiss that sinks and dies, and embers crumbling to ash."""
    rng = np.random.default_rng(94800 + variant)
    t = seconds(0.9)
    hiss = bandpass(pink_noise(t.size, rng), glide(t, [(0, 3200 + 150 * variant), (0.6, 900)]), 0.8)
    hiss = hiss / np.max(np.abs(hiss)) * np.exp(-t / 0.3)
    grains = crackle(t, rng, 90 + 10 * variant) * (t >= 0.3) * np.exp(-np.maximum(t - 0.3, 0) / 0.3)
    sound = hiss + 0.9 * grains / (np.max(np.abs(grains)) + 1e-9)
    return soft_edges(finish(sound, -5.0), 0.005, 0.08)


# --- the fire shark (the volcano) ------------------------------------------------

def bubble_blips(t: np.ndarray, rng: np.random.Generator, rate, low: float, high: float) -> np.ndarray:
    """Little rising "bloop"s of bubbles bursting in thick lava, `rate` a second
    (a number or a curve), pitched between `low` and `high`."""
    out = np.zeros_like(t)
    rate = np.broadcast_to(np.asarray(rate, dtype=float), t.shape)
    starts = np.nonzero(rng.random(t.size) < rate / RATE)[0]
    for start in starts:
        length = int(rng.uniform(0.025, 0.06) * RATE)
        end = min(start + length, t.size)
        x = np.arange(end - start) / RATE
        f0 = rng.uniform(low, high)
        freq = f0 * (1.0 + 2.5 * x / (length / RATE))
        out[start:end] += np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.sin(np.pi * x / (length / RATE)) \
            * rng.uniform(0.4, 1.0)
    return out


def shark_swim(variant: int) -> np.ndarray:
    """A quiet hiss of lava parting round the fin, with a slow wash in it."""
    rng = np.random.default_rng(45000 + variant)
    t = seconds(0.45)
    hiss = bandpass(rng.standard_normal(t.size), 3800 + 300 * variant, 0.8)
    wash = svf(pink_noise(t.size, rng), 700 + 80 * variant, 0.7, "low")
    wash /= np.max(np.abs(wash))
    sound = (0.6 * hiss + 0.7 * wash) * np.sin(np.pi * t / t[-1]) ** 1.2
    return soft_edges(finish(sound, -10.0), 0.02, 0.05)


def shark_boil(variant: int) -> np.ndarray:
    """The lava starts to boil round the fin (0.8 s): thick bubbles burst faster and
    higher over a rising rumble."""
    rng = np.random.default_rng(46000 + variant)
    t = seconds(0.8)
    blips = bubble_blips(t, rng, glide(t, [(0, 10), (0.8, 55)]), 140 + 20 * variant, 420)
    rumble = svf(pink_noise(t.size, rng), glide(t, [(0, 120), (0.8, 380)]), 0.9, "low")
    rumble /= np.max(np.abs(rumble))
    sizzle = bandpass(rng.standard_normal(t.size), 4200, 1.0)
    swell = (t / t[-1]) ** 1.3
    sound = (0.9 * blips + 0.6 * rumble + 0.12 * sizzle) * (0.2 + 0.8 * swell)
    return soft_edges(finish(sound, -4.0, 1.2), 0.02, 0.01)


def shark_spit(variant: int) -> np.ndarray:
    """A thick wet spit: a gulp in the throat, then the clot thrown out with a hiss."""
    rng = np.random.default_rng(47000 + variant)
    t = seconds(0.35)
    gulp = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 90 + 10 * variant), (0.08, 220), (0.35, 150)])) / RATE) \
        * np.exp(-t / 0.05)
    burst = svf(rng.standard_normal(t.size), glide(t, [(0, 600), (0.06, 2600), (0.35, 900)]), 0.8, "low")
    burst /= np.max(np.abs(burst))
    hiss = bandpass(rng.standard_normal(t.size), 3500, 1.0) * np.exp(-t / 0.12)
    sound = 0.9 * gulp + 0.8 * burst * whoosh_envelope(t, 0.04) + 0.25 * hiss
    return soft_edges(finish(sound, -3.0, 1.5), 0.002, 0.04)


def shark_lunge(variant: int) -> np.ndarray:
    """It bursts out of the lava: a heavy splash, then the jaws snap shut."""
    rng = np.random.default_rng(48000 + variant)
    t = seconds(0.4)
    splash = svf(rng.standard_normal(t.size), glide(t, [(0, 3000), (0.4, 500)]), 0.7, "low")
    splash /= np.max(np.abs(splash))
    thump = np.sin(2 * np.pi * (70 + 8 * variant) * t) * np.exp(-t / 0.06)
    snap_at = 0.17 + 0.01 * variant
    x = t - snap_at
    snap = bandpass(rng.standard_normal(t.size), 2400 + 200 * variant, 1.4) * np.exp(-np.maximum(x, 0) / 0.008) * (x >= 0)
    sound = 0.8 * splash * np.exp(-t / 0.12) + 0.7 * thump + 1.2 * snap
    return soft_edges(finish(sound, -2.5, 1.4), 0.002, 0.03)


def shark_hurt(variant: int) -> np.ndarray:
    """A crack of crust and a short hiss of the lava under it."""
    rng = np.random.default_rng(49000 + variant)
    t = seconds(0.16)
    crack = bandpass(rng.standard_normal(t.size), 1300 + 200 * variant, 1.0) * np.exp(-t / 0.012)
    hiss = bandpass(rng.standard_normal(t.size), 4500, 1.2) * np.exp(-t / 0.06) * 0.4
    grunt = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 160 + 15 * variant), (0.16, 110)])) / RATE) * np.exp(-t / 0.05)
    sound = crack + hiss + 0.4 * grunt
    return soft_edges(finish(sound, -5.0, 1.3), 0.001, 0.02)


def shark_death(variant: int) -> np.ndarray:
    """The body cracks and crumbles into coals that hiss out."""
    rng = np.random.default_rng(50000 + variant)
    t = seconds(0.9)
    crack = bandpass(rng.standard_normal(t.size), 1100 + 150 * variant, 0.9) * np.exp(-t / 0.05)
    grains = (rng.random(t.size) < glide(t, [(0, 0.012), (0.9, 0.001)])).astype(float)
    grains = bandpass(grains, 1800, 0.8)
    grains /= np.max(np.abs(grains)) + 1e-9
    sizzle = bandpass(rng.standard_normal(t.size), 4000, 0.9) * np.exp(-t / 0.4)
    groan = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 120), (0.5, 60)])) / RATE) * np.exp(-t / 0.2)
    sound = crack + 0.8 * grains * np.exp(-t / 0.35) + 0.3 * sizzle + 0.4 * groan
    return soft_edges(finish(sound, -4.0, 1.2), 0.002, 0.06)


def magma_splat(variant: int) -> np.ndarray:
    """A clot of magma lands: a soft heavy splat and a sizzle."""
    rng = np.random.default_rng(51000 + variant)
    t = seconds(0.45)
    splat = svf(rng.standard_normal(t.size), glide(t, [(0, 1800), (0.45, 300)]), 0.7, "low")
    splat /= np.max(np.abs(splat))
    thud = np.sin(2 * np.pi * (85 + 10 * variant) * t) * np.exp(-t / 0.05)
    sizzle = bandpass(rng.standard_normal(t.size), 3800 + 200 * variant, 1.0) * np.exp(-t / 0.18)
    sound = 0.8 * splat * np.exp(-t / 0.07) + 0.8 * thud + 0.3 * sizzle
    return soft_edges(finish(sound, -4.0, 1.3), 0.002, 0.04)


# --- the shield bearer (the ice cave) --------------------------------------------

def ice_ring(t: np.ndarray, rng: np.random.Generator, base: float, decay: float) -> np.ndarray:
    """A glassy ring of struck ice: a few inharmonic partials that die away."""
    out = np.zeros_like(t)
    for ratio, gain in [(1.0, 1.0), (2.32, 0.6), (3.71, 0.4), (5.12, 0.25)]:
        f = base * ratio * rng.uniform(0.98, 1.02)
        out += gain * np.sin(2 * np.pi * f * t + rng.uniform(0, np.pi)) * np.exp(-t * ratio / decay)
    return out


def shield_step(variant: int) -> np.ndarray:
    """A heavy, muffled step on packed snow and stone, with a faint creak of ice."""
    rng = np.random.default_rng(52000 + variant)
    t = seconds(0.22)
    thud = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 75 + 6 * variant), (0.22, 45)])) / RATE) * np.exp(-t / 0.05)
    crunch = svf(rng.standard_normal(t.size), 900 + 100 * variant, 0.8, "low") * np.exp(-t / 0.03)
    creak = bandpass(rng.standard_normal(t.size), 2600, 3.0) * np.exp(-t / 0.04) * 0.15
    sound = thud + 0.5 * crunch / np.max(np.abs(crunch)) + creak
    return soft_edges(finish(sound, -8.0, 1.1), 0.002, 0.03)


def shield_clang(variant: int) -> np.ndarray:
    """A hit taken by the shield: a hard ringing knock of ice, bright and short."""
    rng = np.random.default_rng(53000 + variant)
    t = seconds(0.45)
    knock = bandpass(rng.standard_normal(t.size), 2200 + 250 * variant, 1.2) * np.exp(-t / 0.008)
    ring = ice_ring(t, rng, 1450 + 120 * variant, 0.22)
    sound = 1.2 * knock + 0.6 * ring
    return soft_edges(finish(sound, -3.0), 0.001, 0.05)


def shield_raise(variant: int) -> np.ndarray:
    """The shield goes up (0.8 s): a grinding scrape of ice that rises and tightens."""
    rng = np.random.default_rng(54000 + variant)
    t = seconds(0.8)
    grind = bandpass(rng.standard_normal(t.size), glide(t, [(0, 500), (0.8, 1700 + 100 * variant)]), 2.5)
    grind /= np.max(np.abs(grind))
    rate = glide(t, [(0, 18), (0.8, 45)])
    chatter = 0.5 + 0.5 * np.maximum(0, np.sin(2 * np.pi * np.cumsum(rate) / RATE)) ** 2
    hum = svf(pink_noise(t.size, rng), glide(t, [(0, 150), (0.8, 400)]), 1.0, "low")
    hum /= np.max(np.abs(hum))
    swell = (t / t[-1]) ** 1.4
    sound = (0.8 * grind * chatter + 0.5 * hum) * (0.2 + 0.8 * swell)
    return soft_edges(finish(sound, -4.0, 1.3), 0.03, 0.01)


def shield_slam(variant: int) -> np.ndarray:
    """The shield hits the floor: a deep boom and a crack of ice."""
    rng = np.random.default_rng(55000 + variant)
    t = seconds(0.6)
    boom = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 85 + 8 * variant), (0.6, 38)])) / RATE) * np.exp(-t / 0.14)
    crack = bandpass(rng.standard_normal(t.size), 1700 + 150 * variant, 0.9) * np.exp(-t / 0.03)
    rumble = svf(pink_noise(t.size, rng), 260, 0.8, "low") * np.exp(-t / 0.2)
    rumble /= np.max(np.abs(rumble))
    sound = 1.0 * boom + 0.8 * crack + 0.5 * rumble
    return soft_edges(finish(sound, -1.5, 1.6), 0.001, 0.08)


def spikes_rise(variant: int) -> np.ndarray:
    """Spikes burst out of the floor in a run: a quick string of glassy cracks."""
    rng = np.random.default_rng(56000 + variant)
    t = seconds(0.7)
    out = np.zeros_like(t)
    hits = np.linspace(0.0, 0.42, 9) + rng.uniform(-0.01, 0.01, 9)
    for k, start in enumerate(hits):
        x = t - start
        on = x >= 0
        tick = bandpass(rng.standard_normal(t.size), 2800 + 200 * (k % 3) + 100 * variant, 1.4)
        out += on * tick * np.exp(-np.maximum(x, 0) / 0.01) * (1.0 - 0.05 * k)
        out += on * 0.15 * ice_ring(np.maximum(x, 0), rng, 2100 + 90 * k, 0.08)
    hiss = bandpass(rng.standard_normal(t.size), 5000, 0.8) * np.exp(-t / 0.3) * 0.1
    return soft_edges(finish(out + hiss, -4.0), 0.001, 0.06)


def shield_swing(variant: int) -> np.ndarray:
    """The shield drawn back for a bash: a short heavy whistle of air."""
    rng = np.random.default_rng(57000 + variant)
    t = seconds(0.3)
    air = bandpass(pink_noise(t.size, rng), glide(t, [(0, 700), (0.3, 1900 + 100 * variant)]), 1.6)
    air /= np.max(np.abs(air))
    sound = air * whoosh_envelope(t, 0.22)
    return soft_edges(finish(sound, -6.0), 0.01, 0.02)


def shield_bash(variant: int) -> np.ndarray:
    """The bash: a heavy flat smack of the shield and a thump."""
    rng = np.random.default_rng(58000 + variant)
    t = seconds(0.35)
    smack = svf(rng.standard_normal(t.size), glide(t, [(0, 2600), (0.35, 500)]), 0.8, "low") * np.exp(-t / 0.04)
    smack /= np.max(np.abs(smack))
    thump = np.sin(2 * np.pi * (95 + 8 * variant) * t) * np.exp(-t / 0.06)
    ring = ice_ring(t, rng, 1100 + 80 * variant, 0.12) * 0.25
    sound = smack + 0.9 * thump + ring
    return soft_edges(finish(sound, -2.5, 1.4), 0.001, 0.04)


def shield_stagger(variant: int) -> np.ndarray:
    """Knocked off balance: a dull grunt and a scrape of feet on ice."""
    rng = np.random.default_rng(59000 + variant)
    t = seconds(0.5)
    grunt = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 150 + 10 * variant), (0.2, 95)])) / RATE) \
        * whoosh_envelope(t, 0.03) * np.exp(-t / 0.15)
    scrape = bandpass(rng.standard_normal(t.size), glide(t, [(0, 1800), (0.5, 900)]), 2.0) * np.exp(-t / 0.2)
    sound = grunt + 0.5 * scrape / np.max(np.abs(scrape))
    return soft_edges(finish(sound, -4.0, 1.4), 0.004, 0.05)


def shield_break(variant: int) -> np.ndarray:
    """The shield shatters: a loud crack, then a shower of tinkling ice."""
    rng = np.random.default_rng(60000 + variant)
    t = seconds(0.9)
    crack = bandpass(rng.standard_normal(t.size), 1500 + 100 * variant, 0.8) * np.exp(-t / 0.025)
    out = np.zeros_like(t)
    for _ in range(26):
        start = rng.uniform(0.02, 0.6)
        x = np.maximum(t - start, 0)
        out += (t >= start) * ice_ring(x, rng, rng.uniform(1800, 4200), 0.05) * rng.uniform(0.2, 0.6)
    sound = 1.2 * crack + 0.5 * out
    return soft_edges(finish(sound, -2.0, 1.2), 0.001, 0.08)


def shield_grow(variant: int) -> np.ndarray:
    """New ice grows on the arm (1 s): a creaking, rising crackle that ends in a ring."""
    rng = np.random.default_rng(61000 + variant)
    t = seconds(1.0)
    grains = (rng.random(t.size) < glide(t, [(0, 0.002), (1.0, 0.02)])).astype(float)
    grains = bandpass(grains, glide(t, [(0, 1500), (1.0, 3500)]), 1.2)
    grains /= np.max(np.abs(grains)) + 1e-9
    creak = bandpass(rng.standard_normal(t.size), glide(t, [(0, 400), (1.0, 900 + 60 * variant)]), 4.0)
    creak /= np.max(np.abs(creak))
    x = np.maximum(t - 0.9, 0)
    ring = (t >= 0.9) * ice_ring(x, rng, 1700, 0.15)
    sound = (0.7 * grains + 0.4 * creak) * (t / t[-1]) + 0.6 * ring
    return soft_edges(finish(sound, -6.0), 0.05, 0.02)


def shield_hurt(variant: int) -> np.ndarray:
    """A hit on the body: a crunch of frosted hide and a low grunt."""
    rng = np.random.default_rng(62000 + variant)
    t = seconds(0.18)
    crunch = bandpass(rng.standard_normal(t.size), 1100 + 150 * variant, 1.0) * np.exp(-t / 0.015)
    grunt = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 125 + 12 * variant), (0.18, 85)])) / RATE) * np.exp(-t / 0.06)
    sound = crunch + 0.6 * grunt
    return soft_edges(finish(sound, -5.0, 1.3), 0.001, 0.02)


def shield_death(variant: int) -> np.ndarray:
    """It falls: a groan, a heavy slump, and frost crumbling away."""
    rng = np.random.default_rng(63000 + variant)
    t = seconds(1.0)
    groan = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 110 + 8 * variant), (0.6, 55)])) / RATE) * np.exp(-t / 0.3)
    slump = np.sin(2 * np.pi * 50 * t) * np.exp(-np.maximum(t - 0.35, 0) / 0.1) * (t > 0.35)
    grains = (rng.random(t.size) < glide(t, [(0, 0.01), (1.0, 0.001)])).astype(float)
    grains = bandpass(grains, 2400, 0.8)
    grains /= np.max(np.abs(grains)) + 1e-9
    sound = 0.6 * groan + 0.8 * slump + 0.6 * grains * np.exp(-t / 0.4)
    return soft_edges(finish(sound, -4.0, 1.2), 0.004, 0.08)


# --- the pterodactyl (the volcano) -------------------------------------------------

def ptero_flap(variant: int) -> np.ndarray:
    """A heavy beat of leathery wings: a low whump of air and a flap of skin."""
    rng = np.random.default_rng(60000 + variant)
    t = seconds(0.35)
    whump = svf(pink_noise(t.size, rng), glide(t, [(0, 900), (0.35, 250)]), 0.8, "low")
    whump /= np.max(np.abs(whump))
    skin = bandpass(rng.standard_normal(t.size), 1100 + 120 * variant, 1.2) * np.exp(-t / 0.02)
    thump = np.sin(2 * np.pi * (75 + 8 * variant) * t) * np.exp(-t / 0.05)
    sound = whump * whoosh_envelope(t, 0.05) + 0.5 * skin + 0.5 * thump
    return soft_edges(finish(sound, -4.0), 0.003, 0.04)


def ptero_cry(variant: int) -> np.ndarray:
    """A far, hoarse reptile cry: a rasping note that rises a little and falls."""
    rng = np.random.default_rng(61000 + variant)
    t = seconds(0.55)
    freq = glide(t, [(0, 520 + 40 * variant), (0.15, 640 + 50 * variant), (0.55, 380)])
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    rasp = 0.6 + 0.4 * np.sin(2 * np.pi * 55 * t)
    tone = (np.sin(phase) + 0.5 * np.sin(2 * phase) + 0.25 * np.sin(3 * phase)) * rasp
    breath = bandpass(rng.standard_normal(t.size), 2200, 1.0) * 0.25
    sound = (tone + breath) * whoosh_envelope(t, 0.12)
    return soft_edges(finish(sound, -6.0, 1.5), 0.01, 0.06)


def ptero_screech(variant: int) -> np.ndarray:
    """The stoop's screech (0.8 s): a piercing, wavering shriek that climbs."""
    rng = np.random.default_rng(62000 + variant)
    t = seconds(0.8)
    freq = glide(t, [(0, 900 + 60 * variant), (0.5, 1500 + 80 * variant), (0.8, 1300)])
    freq = freq * (1.0 + 0.03 * np.sin(2 * np.pi * 18 * t))
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    tone = np.sin(phase) + 0.6 * np.sin(2 * phase) + 0.3 * np.sin(3.01 * phase)
    hiss = bandpass(rng.standard_normal(t.size), 4000, 0.9) * 0.3
    swell = np.minimum(1.0, t / 0.12) * (0.75 + 0.25 * t / t[-1])
    sound = (tone + hiss) * swell
    return soft_edges(finish(sound, -3.5, 1.6), 0.01, 0.05)


def ptero_swoop(variant: int) -> np.ndarray:
    """Air torn by a dive: a rising, then falling whistle of wind over wings."""
    rng = np.random.default_rng(63000 + variant)
    t = seconds(0.5)
    air = bandpass(pink_noise(t.size, rng), glide(t, [(0, 700), (0.2, 2600 + 200 * variant), (0.5, 900)]), 1.6)
    air /= np.max(np.abs(air))
    sound = air * whoosh_envelope(t, 0.18)
    return soft_edges(finish(sound, -4.0), 0.01, 0.05)


def ptero_bite(variant: int) -> np.ndarray:
    """The long beak snaps shut: a hard, hollow clack."""
    rng = np.random.default_rng(64000 + variant)
    t = seconds(0.18)
    clack = bandpass(rng.standard_normal(t.size), 1800 + 200 * variant, 2.0) * np.exp(-t / 0.01)
    hollow = np.sin(2 * np.pi * (620 + 40 * variant) * t) * np.exp(-t / 0.03)
    sound = clack + 0.6 * hollow
    return soft_edges(finish(sound, -3.0, 1.2), 0.001, 0.03)


def ptero_step(variant: int) -> np.ndarray:
    """A light clawed step on rock."""
    rng = np.random.default_rng(65000 + variant)
    t = seconds(0.08)
    tick = bandpass(rng.standard_normal(t.size), 2600 + 300 * variant, 1.5) * np.exp(-t / 0.008)
    pad = np.sin(2 * np.pi * (180 + 20 * variant) * t) * np.exp(-t / 0.015)
    sound = tick + 0.5 * pad
    return soft_edges(finish(sound, -8.0), 0.001, 0.02)


def ptero_hurt(variant: int) -> np.ndarray:
    """A short, hoarse squawk."""
    rng = np.random.default_rng(66000 + variant)
    t = seconds(0.18)
    freq = glide(t, [(0, 700 + 60 * variant), (0.18, 480)])
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    tone = (np.sin(phase) + 0.5 * np.sin(2 * phase)) * (0.6 + 0.4 * np.sin(2 * np.pi * 70 * t))
    thud = bandpass(rng.standard_normal(t.size), 900, 1.0) * np.exp(-t / 0.015)
    sound = tone * whoosh_envelope(t, 0.02) + 0.8 * thud
    return soft_edges(finish(sound, -5.0, 1.4), 0.002, 0.03)


def ptero_death(variant: int) -> np.ndarray:
    """A falling, failing cry, a thud and a dry crumble of ash."""
    rng = np.random.default_rng(67000 + variant)
    t = seconds(1.0)
    freq = glide(t, [(0, 700 + 50 * variant), (0.6, 260)])
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    cry = (np.sin(phase) + 0.4 * np.sin(2 * phase)) * whoosh_envelope(t, 0.05) * np.exp(-t / 0.35)
    thud_at = 0.55
    x = np.maximum(t - thud_at, 0)
    thud = np.sin(2 * np.pi * 70 * x) * np.exp(-x / 0.06) * (t >= thud_at)
    grains = (rng.random(t.size) < 0.006).astype(float) * (t >= thud_at)
    grains = bandpass(grains, 2200, 0.8)
    grains /= np.max(np.abs(grains)) + 1e-9
    sound = 0.8 * cry + 0.8 * thud + 0.5 * grains * np.exp(-x / 0.3)
    return soft_edges(finish(sound, -4.0, 1.3), 0.005, 0.06)


# --- the spider (the giant forest) ------------------------------------------------

def spider_descend(variant: int) -> np.ndarray:
    """A thread paying out from high up: a thin, rising whistle of silk with a faint
    creak, swelling as the spider comes down (1.0 s)."""
    rng = np.random.default_rng(68000 + variant)
    t = seconds(1.0)
    freq = glide(t, [(0, 1700 + 80 * variant), (0.8, 3000 + 120 * variant), (1.0, 3200)])
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    tone = np.sin(phase) * (0.8 + 0.2 * np.sin(2 * np.pi * 9 * t))
    hiss = bandpass(rng.standard_normal(t.size), glide(t, [(0, 3500), (1.0, 6000)]), 2.0)
    hiss /= np.max(np.abs(hiss))
    creak = (rng.random(t.size) < 0.002).astype(float)
    creak = bandpass(creak, 1400, 3.0)
    creak /= np.max(np.abs(creak)) + 1e-9
    swell = np.minimum(1.0, t / 0.6) ** 1.5
    sound = (0.35 * tone + 0.5 * hiss + 0.25 * creak) * swell
    return soft_edges(finish(sound, -12.0), 0.02, 0.05)


def spider_bite(variant: int) -> np.ndarray:
    """Fangs snap shut: a dry double click with a wet hiss."""
    rng = np.random.default_rng(69000 + variant)
    t = seconds(0.2)
    clicks = np.zeros(t.size)
    for at in (0.0, 0.035 + 0.005 * variant):
        x = np.maximum(t - at, 0)
        clicks += bandpass(rng.standard_normal(t.size), 3200 + 300 * variant, 2.5) * np.exp(-x / 0.006) * (t >= at)
    hiss = bandpass(rng.standard_normal(t.size), 5000, 1.0) * np.exp(-t / 0.05) * 0.3
    sound = clicks + hiss
    return soft_edges(finish(sound, -3.0, 1.2), 0.001, 0.03)


def spider_snap(variant: int) -> np.ndarray:
    """The thread is cut: a sharp, high twang that drops away."""
    rng = np.random.default_rng(70000 + variant)
    t = seconds(0.35)
    freq = glide(t, [(0, 2600 + 200 * variant), (0.35, 900)])
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    twang = np.sin(phase) * np.exp(-t / 0.08)
    crack = bandpass(rng.standard_normal(t.size), 4500, 1.5) * np.exp(-t / 0.008)
    sound = 0.6 * twang + crack
    return soft_edges(finish(sound, -4.0, 1.3), 0.001, 0.04)


def spider_thud(variant: int) -> np.ndarray:
    """A small body lands on its back on the forest floor: a soft thump and leaf litter."""
    rng = np.random.default_rng(71000 + variant)
    t = seconds(0.3)
    thump = np.sin(2 * np.pi * (95 + 10 * variant) * t) * np.exp(-t / 0.04)
    litter = bandpass(rng.standard_normal(t.size), 1600, 0.8) * np.exp(-t / 0.05)
    sound = thump + 0.6 * litter
    return soft_edges(finish(sound, -4.0), 0.001, 0.04)


def web_tear(variant: int) -> np.ndarray:
    """A web torn by the wind: a dry, crackling rip of fine threads giving way one after
    another."""
    rng = np.random.default_rng(72000 + variant)
    t = seconds(0.45)
    pops = (rng.random(t.size) < glide(t, [(0, 0.004), (0.15, 0.01), (0.45, 0.0005)])).astype(float)
    pops = bandpass(pops, 3800 + 300 * variant, 1.2)
    pops /= np.max(np.abs(pops)) + 1e-9
    rip = bandpass(pink_noise(t.size, rng), glide(t, [(0, 2500), (0.45, 5000)]), 1.0)
    rip /= np.max(np.abs(rip))
    sound = pops + 0.45 * rip * whoosh_envelope(t, 0.06)
    return soft_edges(finish(sound, -5.0, 1.2), 0.002, 0.06)


def spider_hurt(variant: int) -> np.ndarray:
    """A short, dry chitter."""
    rng = np.random.default_rng(73000 + variant)
    t = seconds(0.16)
    rattle = (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * (60 + 8 * variant) * t)))
    chirp = bandpass(rng.standard_normal(t.size), 2400 + 200 * variant, 2.0) * rattle
    thud = bandpass(rng.standard_normal(t.size), 700, 1.0) * np.exp(-t / 0.012)
    sound = chirp * whoosh_envelope(t, 0.02) + 0.7 * thud
    return soft_edges(finish(sound, -6.0, 1.3), 0.002, 0.03)


def spider_death(variant: int) -> np.ndarray:
    """A failing chitter, a soft fall and the legs curling up with a dry crackle."""
    rng = np.random.default_rng(74000 + variant)
    t = seconds(0.8)
    rate = glide(t, [(0, 70 + 6 * variant), (0.5, 20)])
    rattle = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * np.cumsum(rate) / RATE))
    chitter = bandpass(rng.standard_normal(t.size), 2200, 2.0) * rattle * np.exp(-t / 0.3)
    thud_at = 0.35
    x = np.maximum(t - thud_at, 0)
    thud = np.sin(2 * np.pi * 90 * x) * np.exp(-x / 0.05) * (t >= thud_at)
    crackle = (rng.random(t.size) < 0.004).astype(float) * (t >= thud_at)
    crackle = bandpass(crackle, 3000, 1.0)
    crackle /= np.max(np.abs(crackle)) + 1e-9
    sound = 0.7 * chitter + 0.8 * thud + 0.4 * crackle * np.exp(-x / 0.25)
    return soft_edges(finish(sound, -5.0, 1.2), 0.005, 0.06)


# --- the icicler (the ice cave) ---------------------------------------------------

def ice_ring(t: np.ndarray, base: float, decay: float, rng: np.random.Generator) -> np.ndarray:
    """A few inharmonic partials of a struck piece of ice, each dying at its own rate."""
    ring = np.zeros(t.size)
    for k, ratio in enumerate((1.0, 2.41, 3.87, 5.3)):
        f = base * ratio * (1.0 + 0.01 * rng.standard_normal())
        ring += np.sin(2 * np.pi * f * t + rng.random() * 6.28) * np.exp(-t / (decay / (1 + 0.6 * k))) / (1 + k)
    return ring


def icicler_crack(variant: int) -> np.ndarray:
    """Ice cracking high overhead: a dry crackle of snaps, muffled and far, with a faint
    creak under it (0.6 s)."""
    rng = np.random.default_rng(75000 + variant)
    t = seconds(0.6)
    snaps = (rng.random(t.size) < glide(t, [(0, 0.0004), (0.2, 0.003), (0.6, 0.0002)])).astype(float)
    snaps = bandpass(snaps, 2600 + 200 * variant, 1.5)
    snaps /= np.max(np.abs(snaps)) + 1e-9
    creak = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 180), (0.6, 140)])) / RATE)
    creak *= 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 35 * t))
    creak = lowpass(creak, 900.0)
    creak /= np.max(np.abs(creak)) + 1e-9
    sound = lowpass(snaps + 0.35 * creak * whoosh_envelope(t, 0.2), 5000.0)
    return soft_edges(finish(sound, -6.0, 1.2), 0.005, 0.08)


def icicler_impact(variant: int) -> np.ndarray:
    """A heavy icicle driven into the floor: a deep thud, a crunch of snow and a ring of
    ice over it (0.7 s)."""
    rng = np.random.default_rng(76000 + variant)
    t = seconds(0.7)
    thud = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 120 + 8 * variant), (0.2, 55)])) / RATE) * np.exp(-t / 0.09)
    crunch = bandpass(rng.standard_normal(t.size), 1800, 0.8) * np.exp(-t / 0.05)
    ring = ice_ring(t, 1250 + 90 * variant, 0.35, rng)
    ring /= np.max(np.abs(ring))
    sound = thud + 0.6 * crunch + 0.3 * ring
    return soft_edges(finish(sound, -2.0, 1.3), 0.001, 0.1)


def icicler_rise(variant: int) -> np.ndarray:
    """Pulled out of the ice: a grinding creak rising in pitch, ending in a pop (0.6 s)."""
    rng = np.random.default_rng(77000 + variant)
    t = seconds(0.6)
    rate = glide(t, [(0, 30 + 4 * variant), (0.5, 70), (0.6, 80)])
    grit = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * np.cumsum(rate) / RATE))
    grind = bandpass(rng.standard_normal(t.size), glide(t, [(0, 700), (0.55, 1800)]), 3.0) * grit
    grind /= np.max(np.abs(grind))
    pop_at = 0.5
    x = np.maximum(t - pop_at, 0)
    pop = bandpass(rng.standard_normal(t.size), 2400, 1.5) * np.exp(-x / 0.012) * (t >= pop_at)
    sound = grind * np.minimum(1.0, t / 0.4) * (t < pop_at + 0.02) + 1.2 * pop
    return soft_edges(finish(sound, -5.0, 1.2), 0.01, 0.05)


def icicler_windup(variant: int) -> np.ndarray:
    """Ice scraping into a rising, ringing whine as it aims its point (0.6 s)."""
    rng = np.random.default_rng(78000 + variant)
    t = seconds(0.6)
    freq = glide(t, [(0, 1500 + 100 * variant), (0.6, 3100 + 150 * variant)])
    whine = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * (0.7 + 0.3 * np.sin(2 * np.pi * 22 * t))
    scrape = bandpass(rng.standard_normal(t.size), glide(t, [(0, 2500), (0.6, 5000)]), 2.0)
    scrape /= np.max(np.abs(scrape))
    swell = np.minimum(1.0, t / 0.45) ** 1.5
    sound = (0.45 * whine + 0.6 * scrape) * swell
    return soft_edges(finish(sound, -7.0), 0.02, 0.04)


def icicler_thrust(variant: int) -> np.ndarray:
    """A short, sharp whistle of the thrust through the air (0.25 s)."""
    rng = np.random.default_rng(79000 + variant)
    t = seconds(0.25)
    air = bandpass(pink_noise(t.size, rng), glide(t, [(0, 2200 + 200 * variant), (0.25, 5200)]), 2.5)
    air /= np.max(np.abs(air))
    sound = air * whoosh_envelope(t, 0.07)
    return soft_edges(finish(sound, -4.0), 0.002, 0.04)


def icicler_hurt(variant: int) -> np.ndarray:
    """A hit on ice: a bright clink with a tiny crack (0.25 s)."""
    rng = np.random.default_rng(80000 + variant)
    t = seconds(0.25)
    ring = ice_ring(t, 1900 + 260 * variant, 0.08, rng)
    ring /= np.max(np.abs(ring))
    tick = bandpass(rng.standard_normal(t.size), 4200, 1.5) * np.exp(-t / 0.006)
    sound = ring + 0.8 * tick
    return soft_edges(finish(sound, -6.0, 1.1), 0.001, 0.03)


def icicler_death(variant: int) -> np.ndarray:
    """The icicle splits: a loud crack, pieces falling and tinkling on the floor (0.8 s)."""
    rng = np.random.default_rng(81000 + variant)
    t = seconds(0.8)
    crack = bandpass(rng.standard_normal(t.size), 3000, 0.9) * np.exp(-t / 0.02)
    sound = 1.2 * crack
    for k in range(7):
        at = 0.12 + 0.6 * rng.random() ** 1.5
        x = np.maximum(t - at, 0)
        piece = ice_ring(x, 1500 + 1800 * rng.random(), 0.06, rng) * (t >= at)
        sound += piece / (1.5 + k * 0.3)
    return soft_edges(finish(sound, -3.0, 1.2), 0.001, 0.08)


# --- the skater (the ice cave) ----------------------------------------------------

def skater_carve(variant: int) -> np.ndarray:
    """Blades cutting a ring in the ice: a bright scrape that rises as the ring closes, with
    the beat of the strokes in it (2.0 s)."""
    rng = np.random.default_rng(100000 + variant)
    t = seconds(2.0)
    scrape = bandpass(rng.standard_normal(t.size), glide(t, [(0, 2200 + 150 * variant), (2.0, 5200)]), 2.2)
    scrape /= np.max(np.abs(scrape))
    freq = glide(t, [(0, 900 + 60 * variant), (2.0, 1900)])
    ring = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * (0.6 + 0.4 * np.sin(2 * np.pi * 13 * t))
    strokes = 0.65 + 0.35 * np.sin(2 * np.pi * 3.2 * t) ** 2
    sound = (0.8 * scrape + 0.14 * ring) * strokes * (0.5 + 0.5 * t / 2.0)
    return soft_edges(finish(sound, -8.0), 0.05, 0.12)


def skater_crack(variant: int) -> np.ndarray:
    """The ring is closed: a snap, and the ice inside creaks and crackles faster and faster
    until the spikes come (0.6 s)."""
    rng = np.random.default_rng(100100 + variant)
    t = seconds(0.6)
    snap = bandpass(rng.standard_normal(t.size), 3200 + 200 * variant, 1.0) * np.exp(-t / 0.015)
    snaps = (rng.random(t.size) < glide(t, [(0, 0.0006), (0.6, 0.006)])).astype(float)
    snaps = bandpass(snaps, 2900 + 200 * variant, 1.6)
    snaps /= np.max(np.abs(snaps)) + 1e-9
    groan = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 130), (0.6, 260)])) / RATE)
    groan *= 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 28), (0.6, 60)])) / RATE))
    groan = lowpass(groan, 1100.0)
    sound = snap + 0.8 * snaps + 0.45 * groan * np.minimum(1.0, t / 0.3)
    return soft_edges(finish(sound, -3.0, 1.2), 0.001, 0.05)


def skater_windup(variant: int) -> np.ndarray:
    """It crouches: blades grinding on the spot, faster and higher (0.6 s)."""
    rng = np.random.default_rng(100200 + variant)
    t = seconds(0.6)
    grit = 0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 14), (0.6, 42)])) / RATE)
    grind = bandpass(rng.standard_normal(t.size), glide(t, [(0, 1800 + 150 * variant), (0.6, 4600)]), 2.5) * grit
    return soft_edges(finish(grind * np.minimum(1.0, t / 0.4), -6.0), 0.02, 0.04)


def skater_dash(variant: int) -> np.ndarray:
    """It shoots off: one long slice over the ice (0.45 s)."""
    rng = np.random.default_rng(100300 + variant)
    t = seconds(0.45)
    slice_ = bandpass(rng.standard_normal(t.size), glide(t, [(0, 5600 + 200 * variant), (0.45, 2400)]), 2.0)
    slice_ /= np.max(np.abs(slice_))
    air = bandpass(pink_noise(t.size, rng), 900, 1.2)
    air /= np.max(np.abs(air))
    return soft_edges(finish((slice_ + 0.5 * air) * whoosh_envelope(t, 0.06), -4.0), 0.002, 0.05)


def skater_bonk(variant: int) -> np.ndarray:
    """Into a wall: a hollow knock and its blades ringing (0.5 s)."""
    rng = np.random.default_rng(100400 + variant)
    t = seconds(0.5)
    knock = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 260 + 20 * variant), (0.12, 120)])) / RATE) * np.exp(-t / 0.05)
    ring = ice_ring(t, 1500 + 120 * variant, 0.22, rng)
    ring /= np.max(np.abs(ring))
    return soft_edges(finish(knock + 0.4 * ring, -3.0, 1.2), 0.001, 0.08)


def skater_hurt(variant: int) -> np.ndarray:
    """A hit on its shell: a dry click and a short chirr (0.25 s)."""
    rng = np.random.default_rng(100500 + variant)
    t = seconds(0.25)
    click = bandpass(rng.standard_normal(t.size), 1700 + 200 * variant, 1.4) * np.exp(-t / 0.012)
    chirr = np.sin(2 * np.pi * (780 + 90 * variant) * t) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 62 * t))) * np.exp(-t / 0.07)
    return soft_edges(finish(click + 0.4 * lowpass(chirr, 3000.0), -6.0, 1.1), 0.001, 0.04)


def skater_death(variant: int) -> np.ndarray:
    """Its legs give way: a falling chirr, the blades clinking on the ice (0.8 s)."""
    rng = np.random.default_rng(100600 + variant)
    t = seconds(0.8)
    fall = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 900 + 60 * variant), (0.45, 240)])) / RATE)
    fall *= (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 48 * t))) * np.exp(-t / 0.18)
    sound = 0.7 * lowpass(fall, 2600.0)
    for k in range(4):
        at = 0.14 + 0.13 * k + 0.05 * rng.random()
        x = np.maximum(t - at, 0)
        sound += ice_ring(x, 1700 + 900 * rng.random(), 0.09, rng) * (t >= at) / (2.0 + 0.5 * k)
    return soft_edges(finish(sound, -4.0, 1.1), 0.001, 0.08)


# --- the cloud ray (the air islands, past the edge) --------------------------------

def cloud_ray_rise(variant: int) -> np.ndarray:
    """The clouds part: a soft, swelling rustle of air that opens up and brightens (0.6 s)."""
    rng = np.random.default_rng(82000 + variant)
    t = seconds(0.6)
    air = bandpass(pink_noise(t.size, rng), glide(t, [(0, 500 + 60 * variant), (0.45, 1600), (0.6, 1300)]), 0.9)
    air /= np.max(np.abs(air))
    flutter = 0.75 + 0.25 * np.sin(2 * np.pi * glide(t, [(0, 9), (0.6, 17)]) * t)
    sound = air * flutter * whoosh_envelope(t, 0.38)
    return soft_edges(finish(lowpass(sound, 4000.0), -7.0), 0.02, 0.06)


def cloud_ray_charge(variant: int) -> np.ndarray:
    """A rising, airy hum gathering into a bright whistle as the belly glows (0.5 s)."""
    rng = np.random.default_rng(83000 + variant)
    t = seconds(0.5)
    freq = glide(t, [(0, 240 + 20 * variant), (0.5, 720 + 40 * variant)])
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    hum = np.sin(phase) + 0.4 * np.sin(2 * phase) + 0.2 * np.sin(3.01 * phase)
    hum /= np.max(np.abs(hum))
    breath = bandpass(pink_noise(t.size, rng), glide(t, [(0, 900), (0.5, 3200)]), 2.0)
    breath /= np.max(np.abs(breath))
    swell = np.minimum(1.0, t / 0.45) ** 1.6
    sound = (0.6 * hum + 0.45 * breath) * swell
    return soft_edges(finish(sound, -7.0), 0.02, 0.03)


def cloud_ray_shot(variant: int) -> np.ndarray:
    """A soft, muffled puff of a clot let go: "fff-p" (0.25 s)."""
    rng = np.random.default_rng(84000 + variant)
    t = seconds(0.25)
    puff = bandpass(pink_noise(t.size, rng), glide(t, [(0, 1400 + 150 * variant), (0.25, 500)]), 1.2)
    puff /= np.max(np.abs(puff))
    thump = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 190), (0.15, 90)])) / RATE) * np.exp(-t / 0.04)
    sound = puff * whoosh_envelope(t, 0.025) + 0.5 * thump
    return soft_edges(finish(lowpass(sound, 3500.0), -5.0), 0.002, 0.05)


def cloud_bolt_pop(variant: int) -> np.ndarray:
    """A clot of cloud bursting: a short, fluffy "pff" (0.2 s)."""
    rng = np.random.default_rng(85000 + variant)
    t = seconds(0.2)
    fluff = bandpass(rng.standard_normal(t.size), 1800 + 250 * variant, 0.9) * np.exp(-t / 0.035)
    soft = bandpass(pink_noise(t.size, rng), 700, 0.8) * np.exp(-t / 0.06)
    sound = fluff + 0.8 * soft
    return soft_edges(finish(lowpass(sound, 5000.0), -6.0), 0.001, 0.04)


def cloud_ray_pass(variant: int) -> np.ndarray:
    """A whistle of air rising along the shore before the ray sweeps by (0.9 s)."""
    rng = np.random.default_rng(86000 + variant)
    t = seconds(0.9)
    centre = glide(t, [(0, 700 + 80 * variant), (0.8, 2600), (0.9, 2300)])
    air = bandpass(pink_noise(t.size, rng), centre, 4.0)
    air /= np.max(np.abs(air))
    whistle = np.sin(2 * np.pi * np.cumsum(centre * 1.02) / RATE)
    swell = np.minimum(1.0, t / 0.75) ** 2
    sound = (air + 0.25 * whistle) * swell * (t < 0.86)
    return soft_edges(finish(sound, -6.0), 0.02, 0.05)


def cloud_ray_hurt(variant: int) -> np.ndarray:
    """A hit on a soft body: a dull, padded slap (0.2 s)."""
    rng = np.random.default_rng(87000 + variant)
    t = seconds(0.2)
    slap = bandpass(rng.standard_normal(t.size), 900 + 120 * variant, 1.0) * np.exp(-t / 0.02)
    body = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 160 + 15 * variant), (0.2, 90)])) / RATE) * np.exp(-t / 0.05)
    sound = 0.8 * slap + body
    return soft_edges(finish(lowpass(sound, 2500.0), -6.0, 1.1), 0.001, 0.04)


def cloud_ray_death(variant: int) -> np.ndarray:
    """A long breath let out, then a rustle of the body coming apart into puffs (0.9 s)."""
    rng = np.random.default_rng(88000 + variant)
    t = seconds(0.9)
    breath = bandpass(pink_noise(t.size, rng), glide(t, [(0, 900 + 60 * variant), (0.9, 300)]), 1.0)
    breath /= np.max(np.abs(breath))
    breath *= whoosh_envelope(t, 0.08)
    rustle = bandpass(rng.standard_normal(t.size), 2600, 1.2)
    rustle *= 0.6 + 0.4 * np.sin(2 * np.pi * 23 * t)
    rustle /= np.max(np.abs(rustle))
    rustle *= np.clip((t - 0.2) / 0.2, 0.0, 1.0) * np.exp(-np.maximum(t - 0.4, 0) / 0.2)
    sound = breath + 0.35 * rustle
    return soft_edges(finish(lowpass(sound, 4500.0), -4.0), 0.002, 0.1)


# --- the snowballs (the ice cave) --------------------------------------------------

def snow_crunch(t: np.ndarray, rng: np.random.Generator, density: float, centre: float) -> np.ndarray:
    """Packed snow giving way: sparse grains of noise, bandpassed."""
    grains = (rng.random(t.size) < density).astype(float) * rng.uniform(0.3, 1.0, t.size)
    grains = bandpass(grains, centre, 0.9)
    return grains / (np.max(np.abs(grains)) + 1e-9)


def snow_roll(variant: int) -> np.ndarray:
    """A small snowball rolling: a soft, low rustle of snow."""
    rng = np.random.default_rng(70000 + variant)
    t = seconds(0.35)
    hush = svf(pink_noise(t.size, rng), 900 + 120 * variant, 0.7, "low")
    hush /= np.max(np.abs(hush))
    sound = (0.7 * hush + 0.4 * snow_crunch(t, rng, 0.004, 1800)) * whoosh_envelope(t, 0.15)
    return soft_edges(finish(sound, -10.0), 0.03, 0.06)


def snow_aim(variant: int) -> np.ndarray:
    """The icicle goes up over its head: a short squeaky creak of ice."""
    rng = np.random.default_rng(71000 + variant)
    t = seconds(0.3)
    creak = bandpass(rng.standard_normal(t.size), glide(t, [(0, 900), (0.3, 1900 + 150 * variant)]), 6.0)
    creak /= np.max(np.abs(creak))
    chatter = 0.5 + 0.5 * np.maximum(0, np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 25), (0.3, 50)])) / RATE))
    sound = creak * chatter * (0.3 + 0.7 * t / t[-1])
    return soft_edges(finish(sound, -8.0, 1.2), 0.01, 0.03)


def icicle_throw(variant: int) -> np.ndarray:
    """An icicle thrown: a thin quick whistle of air."""
    rng = np.random.default_rng(72000 + variant)
    t = seconds(0.22)
    air = bandpass(pink_noise(t.size, rng), glide(t, [(0, 1600), (0.22, 3200 + 200 * variant)]), 3.0)
    air /= np.max(np.abs(air))
    return soft_edges(finish(air * whoosh_envelope(t, 0.05), -8.0), 0.005, 0.04)


def icicle_break(variant: int) -> np.ndarray:
    """An icicle shatters: a bright tick and a few tinkles."""
    rng = np.random.default_rng(73000 + variant)
    t = seconds(0.35)
    tick = bandpass(rng.standard_normal(t.size), 3000 + 300 * variant, 1.4) * np.exp(-t / 0.008)
    out = np.zeros_like(t)
    for _ in range(6):
        start = rng.uniform(0.0, 0.12)
        x = np.maximum(t - start, 0)
        out += (t >= start) * ice_ring(x, rng, rng.uniform(2500, 5000), 0.04) * rng.uniform(0.2, 0.5)
    return soft_edges(finish(tick + 0.5 * out, -5.0), 0.001, 0.05)


def snow_stab_wind(variant: int) -> np.ndarray:
    """Drawing back for a stab: a small scrape and an intake of air."""
    rng = np.random.default_rng(74000 + variant)
    t = seconds(0.3)
    scrape = bandpass(rng.standard_normal(t.size), glide(t, [(0, 2400), (0.3, 1500 + 100 * variant)]), 3.0)
    scrape /= np.max(np.abs(scrape))
    sound = scrape * (t / t[-1]) ** 1.5
    return soft_edges(finish(sound, -9.0), 0.02, 0.02)


def snow_stab(variant: int) -> np.ndarray:
    """The poke: a short sharp swish ending in a tick of ice."""
    rng = np.random.default_rng(75000 + variant)
    t = seconds(0.16)
    swish = bandpass(pink_noise(t.size, rng), glide(t, [(0, 1200), (0.16, 3500)]), 2.0)
    swish /= np.max(np.abs(swish))
    tick = bandpass(rng.standard_normal(t.size), 3800 + 200 * variant, 1.5) * np.exp(-np.maximum(t - 0.07, 0) / 0.01) * (t > 0.07)
    sound = swish * whoosh_envelope(t, 0.06) + 0.8 * tick
    return soft_edges(finish(sound, -6.0), 0.002, 0.03)


def snow_dodge(variant: int) -> np.ndarray:
    """A hop aside: a puff of snow and a little boing of a squeak."""
    rng = np.random.default_rng(76000 + variant)
    t = seconds(0.2)
    puff = svf(pink_noise(t.size, rng), 1400, 0.8, "low") * np.exp(-t / 0.05)
    puff /= np.max(np.abs(puff))
    squeak = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 700 + 80 * variant), (0.1, 1100), (0.2, 900)])) / RATE)
    sound = puff + 0.35 * squeak * whoosh_envelope(t, 0.04) * np.exp(-t / 0.08)
    return soft_edges(finish(sound, -8.0), 0.002, 0.04)


def snow_huddle(variant: int) -> np.ndarray:
    """Three huddle (1 s): a crunching that grows and packs tighter."""
    rng = np.random.default_rng(77000 + variant)
    t = seconds(1.0)
    grains = (rng.random(t.size) < glide(t, [(0, 0.003), (1.0, 0.03)])).astype(float)
    grains = bandpass(grains, glide(t, [(0, 1200), (1.0, 2200)]), 1.0)
    grains /= np.max(np.abs(grains)) + 1e-9
    hush = svf(pink_noise(t.size, rng), glide(t, [(0, 300), (1.0, 900 + 100 * variant)]), 0.8, "low")
    hush /= np.max(np.abs(hush))
    sound = (0.8 * grains + 0.5 * hush) * (0.15 + 0.85 * (t / t[-1]) ** 1.3)
    return soft_edges(finish(sound, -5.0, 1.1), 0.03, 0.03)


def clump_form(variant: int) -> np.ndarray:
    """They stick together: a soft heavy thump of packed snow."""
    rng = np.random.default_rng(78000 + variant)
    t = seconds(0.45)
    thump = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 120 + 10 * variant), (0.45, 60)])) / RATE) * np.exp(-t / 0.09)
    crunch = svf(rng.standard_normal(t.size), 1200, 0.7, "low") * np.exp(-t / 0.05)
    crunch /= np.max(np.abs(crunch))
    sound = thump + 0.6 * crunch + 0.3 * snow_crunch(t, rng, 0.01, 2000) * np.exp(-t / 0.15)
    return soft_edges(finish(sound, -3.0, 1.3), 0.002, 0.06)


def clump_charge(variant: int) -> np.ndarray:
    """The clump winds up (0.7 s): snow churning faster and faster under it."""
    rng = np.random.default_rng(79000 + variant)
    t = seconds(0.7)
    rate = glide(t, [(0, 6), (0.7, 22)])
    churn = 0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(rate) / RATE)
    hush = svf(pink_noise(t.size, rng), glide(t, [(0, 400), (0.7, 1400 + 100 * variant)]), 0.9, "low")
    hush /= np.max(np.abs(hush))
    sound = hush * churn * (0.3 + 0.7 * t / t[-1]) + 0.3 * snow_crunch(t, rng, 0.01, 1600)
    return soft_edges(finish(sound, -4.0, 1.2), 0.03, 0.02)


def clump_hit(variant: int) -> np.ndarray:
    """The clump hits a wall: a deep thud and snow bursting apart."""
    rng = np.random.default_rng(80000 + variant)
    t = seconds(0.6)
    thud = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 90 + 8 * variant), (0.6, 40)])) / RATE) * np.exp(-t / 0.12)
    burst = svf(rng.standard_normal(t.size), glide(t, [(0, 3000), (0.6, 600)]), 0.7, "low") * np.exp(-t / 0.12)
    burst /= np.max(np.abs(burst))
    sound = thud + 0.7 * burst
    return soft_edges(finish(sound, -1.5, 1.6), 0.001, 0.08)


def clump_break(variant: int) -> np.ndarray:
    """A wave breaks the clump: a whump and three puffs flying apart."""
    rng = np.random.default_rng(81000 + variant)
    t = seconds(0.55)
    whump = svf(pink_noise(t.size, rng), 700, 0.8, "low") * np.exp(-t / 0.08)
    whump /= np.max(np.abs(whump))
    puffs = np.zeros_like(t)
    for k in range(3):
        start = 0.03 + 0.06 * k + rng.uniform(0, 0.02)
        x = np.maximum(t - start, 0)
        p = bandpass(rng.standard_normal(t.size), 1500 + 400 * k + 100 * variant, 1.0) * np.exp(-x / 0.04)
        puffs += (t >= start) * p
    sound = whump + 0.5 * puffs / np.max(np.abs(puffs))
    return soft_edges(finish(sound, -2.5, 1.2), 0.002, 0.06)


def snow_hurt(variant: int) -> np.ndarray:
    """A hit on a snowball: a crunch and a squeak."""
    rng = np.random.default_rng(82000 + variant)
    t = seconds(0.14)
    crunch = bandpass(rng.standard_normal(t.size), 1500 + 200 * variant, 1.0) * np.exp(-t / 0.02)
    squeak = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 1100 + 100 * variant), (0.14, 800)])) / RATE) * np.exp(-t / 0.04)
    sound = crunch + 0.4 * squeak
    return soft_edges(finish(sound, -6.0, 1.2), 0.001, 0.02)


def snow_death(variant: int) -> np.ndarray:
    """A snowball bursts: a soft pop and snow falling apart, a tinkle of its icicle."""
    rng = np.random.default_rng(83000 + variant)
    t = seconds(0.5)
    pop = svf(pink_noise(t.size, rng), 1600, 0.8, "low") * np.exp(-t / 0.03)
    pop /= np.max(np.abs(pop))
    fall = snow_crunch(t, rng, 0.02, 2000) * np.exp(-t / 0.15)
    tinkle = ice_ring(np.maximum(t - 0.05, 0), rng, 3200 + 200 * variant, 0.06) * (t > 0.05)
    sound = pop + 0.5 * fall + 0.25 * tinkle
    return soft_edges(finish(sound, -5.0), 0.001, 0.06)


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



# --- the Rhino Beetle (mini-boss of the thicket) and the mini-bosses' shared sounds ------

def chitin(t: np.ndarray, rng: np.random.Generator, base: float, decay: float) -> np.ndarray:
    """A dry knock of a beetle's shell: a click of noise through a few broad,
    damped resonances. No sine partials: those ring like a pot, chitin goes "tok"."""
    hit = rng.standard_normal(t.size) * np.exp(-t / 0.0012)
    out = np.zeros_like(t)
    for ratio, gain, q in [(1.0, 1.0, 5.0), (2.37, 0.55, 3.5), (4.1, 0.3, 2.5)]:
        band = bandpass(hit, base * ratio * rng.uniform(0.95, 1.05), q)
        out += gain * band / np.max(np.abs(band))
    return out * np.exp(-t / min(decay, 0.03))


def ratchet(t: np.ndarray, rng: np.random.Generator, rate, centre: float, jitter: float = 0.15) -> np.ndarray:
    """A beetle's stridulation: the file of its belly rubbed on the wing-cases, a
    train of tiny clicks (`rate` a second, may glide) through a nasal resonance.
    Fast it squeaks and hisses, slow it creaks."""
    rate = np.broadcast_to(np.asarray(rate, dtype=float), t.shape)
    clicks = np.zeros_like(t)
    at = rng.uniform(0.0, 0.003)
    while at < t[-1]:
        n = int(at * RATE)
        clicks[n] += rng.uniform(0.5, 1.0)
        at += (1.0 + rng.uniform(-jitter, jitter)) / rate[n]
    out = bandpass(clicks, centre, 4.0) + 0.6 * bandpass(clicks, centre * 1.62, 3.0)
    return out / np.max(np.abs(out))


def wings(t: np.ndarray, rng: np.random.Generator, freq) -> np.ndarray:
    """A big beetle's wings: a low wingbeat (`freq`, may glide) that never quite
    holds its pitch, rich in harmonics, each stroke a puff of air. The wander
    and the puffs keep it a living buzz and not a hum of wires."""
    freq = np.asarray(freq, dtype=float) * (1.0 + 0.035 * wander(t, rng, 9.0))
    phase = np.cumsum(freq) / RATE
    tone = np.zeros_like(t)
    for n in range(1, 16):
        level = (1.0 / n ** 0.9) * (0.7 + 0.3 * wander(t, rng, 4.0))
        tone += level * np.sin(2 * np.pi * n * phase + rng.uniform(0, 2 * np.pi))
    tone = svf(tone, 1400.0, 0.7, "low")
    stroke = np.abs(np.sin(np.pi * phase)) ** 3
    air = bandpass(pink_noise(t.size, rng), 650.0, 0.7)
    sound = tone / np.max(np.abs(tone)) * (0.55 + 0.45 * stroke) + 0.55 * air / np.max(np.abs(air)) * stroke
    return sound / np.max(np.abs(sound))


def rhino_step(variant: int) -> np.ndarray:
    """A heavy six-legged step on soft earth: a low thump and a scratch of claws."""
    rng = np.random.default_rng(61000 + variant)
    t = seconds(0.25)
    thump = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 70 + 6 * variant), (0.25, 40)])) / RATE) * np.exp(-t / 0.06)
    scratch = bandpass(rng.standard_normal(t.size), 2600 + 200 * variant, 1.5) * np.exp(-t / 0.025)
    sound = thump + 0.35 * scratch / np.max(np.abs(scratch))
    return soft_edges(finish(sound, -8.0, 1.2), 0.002, 0.04)


def rhino_clack(variant: int) -> np.ndarray:
    """A hit taken by the armour: a hard dry "tk" of thick chitin and a scrape of the blade glancing off."""
    rng = np.random.default_rng(62000 + variant)
    t = seconds(0.22)
    shell = chitin(t, rng, 900 + 110 * variant, 0.02)
    glance = bandpass(rng.standard_normal(t.size), 5200 + 400 * variant, 1.2)
    glance *= np.exp(-t / 0.018) * (0.3 + 0.7 * np.abs(wander(t, rng, 200.0)))
    sound = shell + 0.175 * glance / np.max(np.abs(glance))
    return soft_edges(finish(sound, -3.0, 1.6), 0.0005, 0.03)


def rhino_dig(variant: int) -> np.ndarray:
    """The horn digs into the earth (1.2 s): crumbly scrapes in quick bursts."""
    rng = np.random.default_rng(63000 + variant)
    t = seconds(1.2)
    earth = svf(pink_noise(t.size, rng), 1400 + 200 * variant, 0.7, "low")
    earth /= np.max(np.abs(earth))
    rate = 7.0 + variant
    bursts = np.maximum(0, np.sin(2 * np.pi * rate * t + rng.uniform(0, 6))) ** 3
    crumbs = bandpass(rng.standard_normal(t.size), 3200, 2.0) * (rng.random(t.size) < 0.004)
    sound = earth * (0.25 + 0.75 * bursts) + 0.6 * crumbs
    return soft_edges(finish(sound, -6.0, 1.1), 0.03, 0.08)


def rhino_toss(variant: int) -> np.ndarray:
    """The horn flicks up: a whoosh and a spray of earth thrown into the air."""
    rng = np.random.default_rng(64000 + variant)
    t = seconds(0.45)
    whoosh = bandpass(pink_noise(t.size, rng), glide(t, [(0, 500), (0.45, 1800)]), 1.2)
    whoosh /= np.max(np.abs(whoosh))
    spray = bandpass(rng.standard_normal(t.size), 2800, 1.0) * (0.5 + 0.5 * np.abs(wander(t, rng, 30.0)))
    sound = (whoosh + 0.4 * spray / np.max(np.abs(spray))) * whoosh_envelope(t, 0.08)
    return soft_edges(finish(sound, -4.0), 0.002, 0.05)


def pebble_thud(variant: int) -> np.ndarray:
    """A pebble the size of a stone lands: a stony knock and grit."""
    rng = np.random.default_rng(65000 + variant)
    t = seconds(0.3)
    knock = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 190 + 20 * variant), (0.3, 80)])) / RATE) * np.exp(-t / 0.05)
    grit = bandpass(rng.standard_normal(t.size), 3000, 1.0) * np.exp(-t / 0.04)
    sound = knock + 0.5 * grit / np.max(np.abs(grit))
    return soft_edges(finish(sound, -4.0, 1.3), 0.001, 0.04)


def rhino_scrape(variant: int) -> np.ndarray:
    """Claws dig in before a charge: a rough scraping, getting harder."""
    rng = np.random.default_rng(66000 + variant)
    t = seconds(0.5)
    grind = bandpass(rng.standard_normal(t.size), glide(t, [(0, 900), (0.5, 1500)]), 2.0)
    grind /= np.max(np.abs(grind))
    chatter = 0.4 + 0.6 * np.maximum(0, np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 14), (0.5, 26)])) / RATE)) ** 2
    sound = grind * chatter * (0.4 + 0.6 * t / t[-1])
    return soft_edges(finish(sound, -5.0, 1.2), 0.02, 0.03)


def rhino_ram(variant: int) -> np.ndarray:
    """The charge: a heavy rush and the drum of six legs."""
    rng = np.random.default_rng(67000 + variant)
    t = seconds(0.45)
    rush = svf(pink_noise(t.size, rng), glide(t, [(0, 400), (0.15, 1600), (0.45, 500)]), 0.8, "low")
    rush /= np.max(np.abs(rush))
    drum = np.sin(2 * np.pi * 60 * t) * (np.maximum(0, np.sin(2 * np.pi * 22 * t)) ** 6)
    sound = (rush + 0.8 * drum) * whoosh_envelope(t, 0.06)
    return soft_edges(finish(sound, -2.0, 1.4), 0.002, 0.06)


def rhino_thunk(variant: int) -> np.ndarray:
    """The horn sticks in a trunk: a deep wooden thunk and a crack of bark."""
    rng = np.random.default_rng(68000 + variant)
    t = seconds(0.6)
    wood = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 120 + 10 * variant), (0.6, 60)])) / RATE) * np.exp(-t / 0.12)
    crack = bandpass(rng.standard_normal(t.size), 1600, 1.2) * np.exp(-t / 0.03)
    sound = wood + 0.6 * crack / np.max(np.abs(crack)) + 0.4 * chitin(t, rng, 420, 0.1)
    return soft_edges(finish(sound, -1.5, 1.5), 0.001, 0.08)


def rhino_creak(variant: int) -> np.ndarray:
    """The tilted shell creaks on its legs: slow stick-slip clicks of chitin speeding up."""
    rng = np.random.default_rng(69000 + variant)
    t = seconds(0.5)
    creak = ratchet(t, rng, glide(t, [(0, 28 + 5 * variant), (0.5, 70)]), 1100 + 120 * variant, 0.25)
    sound = creak * whoosh_envelope(t, 0.25)
    return soft_edges(finish(sound, -6.0, 1.2), 0.01, 0.05)


def rhino_flip(variant: int) -> np.ndarray:
    """Thrown on its back: the shell hits the ground, hollow and heavy."""
    rng = np.random.default_rng(70000 + variant)
    t = seconds(0.7)
    hit = boom(t, rng, 0.0, 0.18, 110.0)
    shell = chitin(t, rng, 330 + 20 * variant, 0.15)
    dirt = bandpass(pink_noise(t.size, rng), 2000, 0.8) * np.exp(-t / 0.1)
    sound = hit + 0.6 * shell + 0.3 * dirt / np.max(np.abs(dirt))
    return soft_edges(finish(sound, -1.0, 1.3), 0.001, 0.1)


def rhino_flail(variant: int) -> np.ndarray:
    """Legs flailing in the air (1.5 s): dry ticks of leg joints, a scrabble of claws
    and the squeaks of an upset beetle."""
    rng = np.random.default_rng(71000 + variant)
    t = seconds(1.5)
    ticks = np.zeros_like(t)
    for at in np.sort(rng.uniform(0.0, 1.45, 34)):
        n = int(at * RATE)
        k = t[: min(int(0.04 * RATE), t.size - n)]
        ticks[n:n + k.size] += chitin(k, rng, rng.uniform(1400, 2600), 0.01) * rng.uniform(0.3, 1.0)
    scrabble = bandpass(rng.standard_normal(t.size), 3800, 1.5) * np.maximum(0, wander(t, rng, 12.0)) ** 2
    squeak = np.zeros_like(t)
    for at in [0.15 + 0.1 * variant, 0.75, 1.15 - 0.1 * variant]:
        n = int(at * RATE)
        k = t[: int(0.22 * RATE)]
        burst = ratchet(k, rng, glide(k, [(0, 260), (0.22, 180)]), 2600 + 300 * variant) * whoosh_envelope(k, 0.06)
        squeak[n:n + k.size] += burst[: t.size - n]
    sound = (ticks / np.max(np.abs(ticks)) + 0.25 * scrabble / np.max(np.abs(scrabble)) + 0.35 * squeak)
    sound *= 1.0 - 0.5 * t / t[-1]
    return soft_edges(finish(sound, -7.0, 1.2), 0.005, 0.1)


def rhino_roll(variant: int) -> np.ndarray:
    """It rocks and rolls back onto its feet: a swish of earth and a thump."""
    rng = np.random.default_rng(72000 + variant)
    t = seconds(0.6)
    swish = bandpass(pink_noise(t.size, rng), glide(t, [(0, 600), (0.6, 1400)]), 1.0)
    swish /= np.max(np.abs(swish))
    sound = swish * whoosh_envelope(t, 0.3) * 0.6 + boom(t, rng, 0.45, 0.08, 120.0)
    return soft_edges(finish(sound, -3.0, 1.2), 0.01, 0.05)


def rhino_buzz(_variant: int) -> np.ndarray:
    """Its wings (a loop): a deep, loud, fluttering drone of a heavy beetle in flight."""
    rng = np.random.default_rng(73000)
    t = seconds(1.6)
    sound = wings(t, rng, 58.0 * (1.0 + 0.03 * np.sin(2 * np.pi * 1.25 * t)))
    sound *= 0.85 + 0.15 * np.sin(2 * np.pi * 2.5 * t)
    return seamless(finish(sound, -4.0, 1.3), 0.1)


def rhino_roar(variant: int) -> np.ndarray:
    """The second phase: it rears up, its wing-cases clap open, the wings roar up
    to a drone and a loud angry stridulation rasps over it; the cases clap shut."""
    rng = np.random.default_rng(74000 + variant)
    t = seconds(1.2)
    drone = wings(t, rng, glide(t, [(0, 35), (0.35, 70), (1.2, 55)])) * whoosh_envelope(t, 0.5)
    rasp = ratchet(t, rng, glide(t, [(0, 120), (0.45, 320), (1.0, 200)]), 2300 + 200 * variant)
    rasp *= np.sin(np.pi * np.clip((t - 0.1) / 0.9, 0.0, 1.0)) ** 2
    claps = chitin(t, rng, 600, 0.02) + np.roll(chitin(t, rng, 560, 0.02), int(0.95 * RATE))
    sound = drone + 0.5 * rasp + 0.8 * claps / np.max(np.abs(claps))
    return soft_edges(finish(sound, -1.0, 1.3), 0.002, 0.1)


def rhino_land(variant: int) -> np.ndarray:
    """It comes down out of the air: a heavy blow on the ground and a burst of dust."""
    rng = np.random.default_rng(75000 + variant)
    t = seconds(0.8)
    hit = boom(t, rng, 0.0, 0.22, 90.0)
    dust = svf(pink_noise(t.size, rng), 1200, 0.7, "low") * np.exp(-t / 0.2)
    sound = hit + 0.5 * dust / np.max(np.abs(dust)) + 0.3 * chitin(t, rng, 380, 0.08)
    return soft_edges(finish(sound, -0.8, 1.4), 0.001, 0.1)


def rhino_hurt(variant: int) -> np.ndarray:
    """A hit that got through: a short angry "zh" of the wings. A low buzz
    (~100 Hz, harmonics) whose every stroke puffs a hiss of air, like a voiced
    "zh"; it swells in softly (no knock) and dies away. Kept quiet (-10 dB):
    louder, it reads as a rude noise and not as a beetle."""
    rng = np.random.default_rng(76000 + variant)
    t = seconds(0.26 + 0.02 * variant)
    f0 = 100.0 + 8.0 * variant
    freq = glide(t, [(0, f0 * 1.1), (t[-1], f0 * 0.9)]) * (1.0 + 0.03 * wander(t, rng, 20.0))
    phase = np.cumsum(freq) / RATE
    voice = np.zeros_like(t)
    for n in range(1, 14):
        voice += np.sin(2 * np.pi * n * phase + rng.uniform(0, 2 * np.pi)) / n ** 0.8
    voice = svf(voice, 1200.0, 0.7, "low")
    stroke = np.abs(np.sin(np.pi * phase)) ** 4
    noise = rng.standard_normal(t.size)
    hiss = bandpass(noise, 2100.0 + 150 * variant, 0.9) + 0.5 * bandpass(noise, 3600.0, 1.5)
    sound = 0.6 * voice / np.max(np.abs(voice)) + 0.8 * hiss / np.max(np.abs(hiss)) * (0.25 + 0.75 * stroke)
    sound *= np.sin(0.5 * np.pi * np.minimum(t / 0.025, 1.0)) ** 2 * (1.0 - (t / t[-1]) ** 2)
    return soft_edges(finish(sound, -10.0, 1.3), 0.005, 0.05)


def rhino_death(variant: int) -> np.ndarray:
    """It dies: the wings sputter and wind down, weaker and weaker squeaks, the
    shell knocks down on the ground and crumbles still."""
    rng = np.random.default_rng(77000 + variant)
    t = seconds(2.0)
    drone = wings(t, rng, glide(t, [(0, 60), (1.3, 18), (2.0, 12)])) * np.exp(-t / 0.55)
    drone *= 0.6 + 0.4 * np.maximum(0, wander(t, rng, 6.0))
    rate = glide(t, [(0, 220), (1.5, 60)])
    squeaks = ratchet(t, rng, rate, 2200 + 200 * variant) * np.exp(-t / 0.5)
    squeaks *= np.maximum(0, np.sin(2 * np.pi * 2.2 * t + 1.2)) ** 2
    thud = boom(t, rng, 0.55, 0.15, 110.0) + 0.6 * np.roll(chitin(t, rng, 420, 0.03), int(0.55 * RATE))
    crumble = svf(pink_noise(t.size, rng), 1500, 0.7, "low") * whoosh_envelope(t, 1.4)
    sound = drone + 0.45 * squeaks + 0.7 * thud + 0.35 * crumble / np.max(np.abs(crumble))
    return soft_edges(finish(sound, -2.0, 1.2), 0.01, 0.3)


# --- the Fire Giant ----------------------------------------------------------

def gravel(t: np.ndarray, rng: np.random.Generator, density: float, centre: float, decay: float = 0.004) -> np.ndarray:
    """Stony clicks scattered over the sound: `density` a second, each a short knock."""
    out = np.zeros_like(t)
    for at in rng.uniform(0.0, t[-1], int(density * t[-1]) + 1):
        n = int(at * RATE)
        k = np.arange(min(t.size - n, int(0.05 * RATE))) / RATE
        f = centre * rng.uniform(0.6, 1.5)
        out[n:n + k.size] += np.sin(2 * np.pi * f * k) * np.exp(-k / decay) * rng.uniform(0.3, 1.0)
    return out


def grind(t: np.ndarray, rng: np.random.Generator, centre, q: float = 1.5) -> np.ndarray:
    """Stone grinding on stone: a rough band of noise, chattering."""
    band = bandpass(rng.standard_normal(t.size), centre, q)
    band /= np.max(np.abs(band))
    chatter = 0.5 + 0.5 * np.abs(wander(t, rng, 25.0))
    return band * chatter


def hiss(t: np.ndarray, rng: np.random.Generator, centre: float = 5000.0) -> np.ndarray:
    """Lava on stone: a bright hiss with bubbles popping in it."""
    air = svf(rng.standard_normal(t.size), centre, 0.7, "high")
    air /= np.max(np.abs(air))
    pops = gravel(t, rng, 30.0, 900.0, 0.01)
    return air + 0.5 * pops / max(np.max(np.abs(pops)), 1e-9)


def giant_step(variant: int) -> np.ndarray:
    """A giant's step on rock: a deep thud and a crunch of stone underfoot."""
    rng = np.random.default_rng(80000 + variant)
    t = seconds(0.5)
    thud = boom(t, rng, 0.0, 0.12, 60.0 + 6 * variant)
    crunch = gravel(t, rng, 60.0, 1400.0) * np.exp(-t / 0.08)
    sound = thud + 0.4 * crunch / np.max(np.abs(crunch))
    return soft_edges(finish(sound, -4.0, 1.3), 0.001, 0.1)


def giant_rumble(_variant: int) -> np.ndarray:
    """Its lair's rumble (a loop): a deep groan of hot stone, heard more than listened to."""
    rng = np.random.default_rng(80100)
    t = seconds(4.6)
    bed = svf(pink_noise(t.size, rng), 140.0 * 1.3 ** wander(t, rng, 0.4), 0.8, "low")
    bed /= np.max(np.abs(bed))
    sub = np.sin(2 * np.pi * np.cumsum(42.0 * (1.0 + 0.06 * wander(t, rng, 0.3))) / RATE)
    crackle = gravel(t, rng, 3.0, 700.0, 0.01)
    sound = bed + 0.6 * sub + 0.15 * crackle / max(np.max(np.abs(crackle)), 1e-9)
    sound *= 0.85 + 0.15 * wander(t, rng, 0.5)
    return seamless(finish(sound, -6.0, 1.1), 0.6)


def giant_rise(variant: int) -> np.ndarray:
    """The heap stands up (1.5 s): boulders roll together grinding, a groan swells."""
    rng = np.random.default_rng(80200 + variant)
    t = seconds(1.5)
    groan = svf(pink_noise(t.size, rng), glide(t, [(0, 90), (1.0, 220), (1.5, 120)]), 1.2, "low")
    groan /= np.max(np.abs(groan))
    knocks = gravel(t, rng, 14.0, 300.0, 0.03)
    sound = groan * whoosh_envelope(t, 1.0) + 0.5 * grind(t, rng, 700.0) * whoosh_envelope(t, 0.8) \
        + 0.6 * knocks / np.max(np.abs(knocks))
    return soft_edges(finish(sound, -2.0, 1.3), 0.02, 0.2)


def giant_hiss(variant: int) -> np.ndarray:
    """Lava poured over hot stone: a loud hiss and bubbling (0.9 s)."""
    rng = np.random.default_rng(80300 + variant)
    t = seconds(0.9)
    sound = hiss(t, rng, 4200.0 + 500 * variant) * whoosh_envelope(t, 0.12)
    return soft_edges(finish(sound, -5.0), 0.01, 0.15)


def giant_steam(variant: int) -> np.ndarray:
    """The burst of steam: a roaring blast of vapour (1.1 s)."""
    rng = np.random.default_rng(80400 + variant)
    t = seconds(1.1)
    blast = svf(rng.standard_normal(t.size), glide(t, [(0, 900), (0.1, 3500), (1.1, 1500)]), 0.6, "low")
    blast /= np.max(np.abs(blast))
    low = boom(t, rng, 0.0, 0.2, 80.0)
    sound = blast * whoosh_envelope(t, 0.06) + 0.5 * low + 0.3 * hiss(t, rng) * whoosh_envelope(t, 0.3)
    return soft_edges(finish(sound, -1.5, 1.1), 0.002, 0.2)


def giant_cool(variant: int) -> np.ndarray:
    """It cools: a falling hiss and stone ticking as it contracts (0.9 s)."""
    rng = np.random.default_rng(80500 + variant)
    t = seconds(0.9)
    fall = svf(rng.standard_normal(t.size), glide(t, [(0, 5000), (0.9, 1200)]), 0.8, "band")
    fall /= np.max(np.abs(fall))
    ticks = gravel(t, rng, 20.0, 2200.0, 0.003)
    sound = fall * np.exp(-t / 0.35) + 0.7 * ticks / np.max(np.abs(ticks))
    return soft_edges(finish(sound, -5.0), 0.005, 0.15)


def giant_raise(variant: int) -> np.ndarray:
    """Both fists go up: stone creaks and a low hum swells (0.8 s)."""
    rng = np.random.default_rng(80600 + variant)
    t = seconds(0.8)
    hum = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 50), (0.8, 85)])) / RATE)
    hum = svf(np.sign(hum) * 0.5 + hum, 400, 0.8, "low")
    hum /= np.max(np.abs(hum))
    sound = hum * (t / t[-1]) ** 1.5 + 0.4 * grind(t, rng, 900.0) * whoosh_envelope(t, 0.3)
    return soft_edges(finish(sound, -3.0, 1.3), 0.01, 0.05)


def giant_slam(variant: int) -> np.ndarray:
    """The fists come down: a huge blow, rock breaking under it."""
    rng = np.random.default_rng(80700 + variant)
    t = seconds(1.0)
    hit = boom(t, rng, 0.0, 0.32, 70.0)
    crunch = gravel(t, rng, 160.0, 1100.0, 0.006) * np.exp(-t / 0.15)
    sound = hit + 0.5 * crunch / np.max(np.abs(crunch))
    return soft_edges(finish(sound, -0.5, 1.6), 0.001, 0.2)


def giant_crack(variant: int) -> np.ndarray:
    """Stone splits: sharp snaps over a dull thud (its seams crack, the cracks open)."""
    rng = np.random.default_rng(80800 + variant)
    t = seconds(0.6)
    snaps = gravel(t[: int(0.25 * RATE)], rng, 60.0, 2600.0, 0.002)
    snaps = np.concatenate([snaps, np.zeros(t.size - snaps.size)])
    sound = snaps / np.max(np.abs(snaps)) + 0.7 * boom(t, rng, 0.02, 0.12, 110.0)
    return soft_edges(finish(sound, -2.0, 1.4), 0.001, 0.1)


def giant_wave_windup(variant: int) -> np.ndarray:
    """It draws its arm back: grinding and a roar of heat rising (1.0 s)."""
    rng = np.random.default_rng(80900 + variant)
    t = seconds(1.0)
    roar = svf(pink_noise(t.size, rng), glide(t, [(0, 250), (1.0, 900)]), 1.0, "low")
    roar /= np.max(np.abs(roar))
    sound = roar * (t / t[-1]) ** 1.2 + 0.5 * grind(t, rng, 600.0) * whoosh_envelope(t, 0.5)
    return soft_edges(finish(sound, -3.0, 1.2), 0.02, 0.04)


def giant_wave(variant: int) -> np.ndarray:
    """The roll of red-hot rubble: a rushing roar full of rattling stones (0.9 s)."""
    rng = np.random.default_rng(81000 + variant)
    t = seconds(0.9)
    rush = svf(pink_noise(t.size, rng), glide(t, [(0, 300), (0.2, 1600), (0.9, 500)]), 0.8, "low")
    rush /= np.max(np.abs(rush))
    stones = gravel(t, rng, 200.0, 1200.0, 0.005)
    sound = (rush + 0.6 * stones / np.max(np.abs(stones))) * whoosh_envelope(t, 0.12) + 0.5 * boom(t, rng, 0.0, 0.15, 80.0)
    return soft_edges(finish(sound, -1.0, 1.4), 0.002, 0.12)


def giant_tear(variant: int) -> np.ndarray:
    """A boulder torn off its shoulder: a grinding crack and grit falling."""
    rng = np.random.default_rng(81100 + variant)
    t = seconds(0.7)
    tear = grind(t, rng, glide(t, [(0, 500), (0.4, 1200)]), 2.0) * whoosh_envelope(t, 0.25)
    grit = gravel(t, rng, 50.0, 2500.0, 0.003) * np.clip((t - 0.2) * 4.0, 0.0, 1.0)
    sound = tear + 0.5 * grit / np.max(np.abs(grit)) + 0.5 * boom(t, rng, 0.25, 0.08, 120.0)
    return soft_edges(finish(sound, -3.0, 1.3), 0.005, 0.1)


def giant_throw(variant: int) -> np.ndarray:
    """The throw: a heavy whoosh of a boulder going up."""
    rng = np.random.default_rng(81200 + variant)
    t = seconds(0.55)
    whoosh = bandpass(pink_noise(t.size, rng), glide(t, [(0, 250), (0.55, 900)]), 1.0)
    whoosh /= np.max(np.abs(whoosh))
    sound = whoosh * whoosh_envelope(t, 0.15) + 0.4 * boom(t, rng, 0.0, 0.06, 100.0)
    return soft_edges(finish(sound, -3.0), 0.003, 0.08)


def boulder_land(variant: int) -> np.ndarray:
    """A thrown boulder lands: a heavy thud and a crunch."""
    rng = np.random.default_rng(81300 + variant)
    t = seconds(0.7)
    hit = boom(t, rng, 0.0, 0.2, 85.0 + 8 * variant)
    crunch = gravel(t, rng, 120.0, 1300.0, 0.005) * np.exp(-t / 0.1)
    sound = hit + 0.5 * crunch / np.max(np.abs(crunch))
    return soft_edges(finish(sound, -1.0, 1.5), 0.001, 0.12)


def boulder_hum(variant: int) -> np.ndarray:
    """The thread of magma glows: a low, bubbling hum (0.8 s)."""
    rng = np.random.default_rng(81400 + variant)
    t = seconds(0.8)
    tone = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 65 + 5 * variant), (0.8, 95)])) / RATE)
    bubbles = gravel(t, rng, 25.0, 500.0, 0.012)
    sound = tone * whoosh_envelope(t, 0.5) + 0.4 * bubbles / np.max(np.abs(bubbles))
    return soft_edges(finish(sound, -5.0, 1.4), 0.02, 0.08)


def boulder_roll(variant: int) -> np.ndarray:
    """A boulder rolls back: a heavy tumbling rumble (1.0 s)."""
    rng = np.random.default_rng(81500 + variant)
    t = seconds(1.0)
    rumble = svf(pink_noise(t.size, rng), 300.0, 0.9, "low")
    rumble /= np.max(np.abs(rumble))
    tumble = 0.6 + 0.4 * np.maximum(0, np.sin(2 * np.pi * 7.0 * t)) ** 2
    stones = gravel(t, rng, 40.0, 900.0, 0.006)
    sound = rumble * tumble * whoosh_envelope(t, 0.2) + 0.4 * stones / np.max(np.abs(stones))
    return soft_edges(finish(sound, -3.0, 1.3), 0.02, 0.15)


def boulder_break(variant: int) -> np.ndarray:
    """A boulder shatters: a crack and a shower of stone."""
    rng = np.random.default_rng(81600 + variant)
    t = seconds(0.8)
    crack = boom(t, rng, 0.0, 0.1, 140.0)
    shower = gravel(t, rng, 260.0, 1800.0, 0.004) * np.exp(-t / 0.2)
    sound = crack + 0.8 * shower / np.max(np.abs(shower))
    return soft_edges(finish(sound, -1.5, 1.5), 0.001, 0.12)


def boulder_sink(variant: int) -> np.ndarray:
    """A boulder sinks in the lava: a gloop and a long hiss."""
    rng = np.random.default_rng(81700 + variant)
    t = seconds(1.0)
    gloop = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 180), (0.15, 70), (1.0, 60)])) / RATE) * np.exp(-t / 0.12)
    sound = gloop + 0.5 * hiss(t, rng, 3800.0) * whoosh_envelope(t, 0.1)
    return soft_edges(finish(sound, -3.0, 1.2), 0.002, 0.2)


def giant_roar(variant: int) -> np.ndarray:
    """The eruption: a deep roar of the giant and its chest splitting (1.6 s)."""
    rng = np.random.default_rng(81900 + variant)
    t = seconds(1.6)
    phase = 2 * np.pi * np.cumsum(glide(t, [(0, 48), (0.5, 72), (1.6, 40)])) / RATE
    voice = np.sign(np.sin(phase)) * 0.5 + np.sin(2 * phase) * 0.4 + np.sin(3 * phase) * 0.2
    voice = svf(voice, 700, 0.9, "low")
    voice /= np.max(np.abs(voice))
    fire = svf(pink_noise(t.size, rng), 1200, 0.7, "low")
    fire /= np.max(np.abs(fire))
    snaps = gravel(t, rng, 30.0, 2000.0, 0.003)
    sound = voice * whoosh_envelope(t, 0.5) + 0.5 * fire * whoosh_envelope(t, 0.7) \
        + 0.4 * snaps / np.max(np.abs(snaps)) + 0.6 * boom(t, rng, 0.0, 0.3, 60.0)
    return soft_edges(finish(sound, -0.5, 1.5), 0.01, 0.2)


def giant_crouch(variant: int) -> np.ndarray:
    """It crouches for the leap: boulders grind against each other (0.8 s)."""
    rng = np.random.default_rng(82000 + variant)
    t = seconds(0.8)
    sound = grind(t, rng, glide(t, [(0, 400), (0.8, 260)]), 2.5) * whoosh_envelope(t, 0.6)
    return soft_edges(finish(sound, -4.0, 1.2), 0.02, 0.05)


def giant_land(variant: int) -> np.ndarray:
    """It lands from its leap: the heaviest blow of all, and stones bouncing."""
    rng = np.random.default_rng(82100 + variant)
    t = seconds(1.2)
    hit = boom(t, rng, 0.0, 0.4, 55.0)
    bounce = gravel(t, rng, 50.0, 900.0, 0.01) * np.exp(-t / 0.3)
    sound = hit + 0.4 * bounce / np.max(np.abs(bounce))
    return soft_edges(finish(sound, 0.0, 1.6), 0.001, 0.25)


def giant_hurt(variant: int) -> np.ndarray:
    """A hit gets through: a dull knock of stone and a spit of sparks."""
    rng = np.random.default_rng(82200 + variant)
    t = seconds(0.35)
    knock = boom(t, rng, 0.0, 0.06, 130.0 + 15 * variant)
    spit = svf(rng.standard_normal(t.size), 4500, 0.8, "high") * np.exp(-t / 0.05)
    sound = knock + 0.35 * spit / np.max(np.abs(spit))
    return soft_edges(finish(sound, -4.0, 1.3), 0.001, 0.06)


def giant_death(variant: int) -> np.ndarray:
    """It dies: a last groan, its seams hissing out, and the whole of it falling apart."""
    rng = np.random.default_rng(82300 + variant)
    t = seconds(2.8)
    phase = 2 * np.pi * np.cumsum(glide(t, [(0, 60), (1.5, 30)])) / RATE
    groan = svf(np.sign(np.sin(phase)), 500, 0.9, "low")
    groan = groan / np.max(np.abs(groan)) * np.exp(-t / 0.8)
    fizz = hiss(t, rng, 3500.0) * np.exp(-t / 1.0)
    fall = gravel(t, rng, 80.0, 700.0, 0.02) * whoosh_envelope(t, 1.6)
    sound = groan + 0.3 * fizz + 0.8 * fall / np.max(np.abs(fall)) + 0.7 * boom(t, rng, 1.5, 0.4, 60.0)
    return soft_edges(finish(sound, -1.0, 1.3), 0.01, 0.4)


def ice_snaps(t: np.ndarray, rng: np.random.Generator, rate: float, centre: float, until: float) -> np.ndarray:
    """Dry snaps of splitting ice, scattered over the first `until` seconds."""
    n = min(int(until * RATE), t.size)
    snaps = gravel(t[:n], rng, rate, centre, 0.0018)
    snaps = np.concatenate([snaps, np.zeros(t.size - n)])
    return snaps / max(np.max(np.abs(snaps)), 1e-9)


def beast_heartbeat(_variant: int) -> np.ndarray:
    """A heart beating in the ice (a loop): two dull, slow thumps muffled by the wall."""
    rng = np.random.default_rng(83000)
    t = seconds(2.4)
    sound = np.zeros_like(t)
    for start in (0.0, 1.2):
        sound += boom(t, rng, start + 0.05, 0.11, 45.0) + 0.6 * boom(t, rng, start + 0.33, 0.09, 50.0)
    sound = svf(sound, 260.0, 0.7, "low")
    return seamless(finish(sound, -6.0, 1.2), 0.05)


def beast_groan(variant: int) -> np.ndarray:
    """The beast stirs in its wall: a long, muffled groan and creaking ice (1.4 s)."""
    rng = np.random.default_rng(83100 + variant)
    t = seconds(1.4)
    phase = 2 * np.pi * np.cumsum(glide(t, [(0, 55 + 4 * variant), (0.7, 75), (1.4, 48)])) / RATE
    voice = svf(np.sign(np.sin(phase)) * 0.5 + np.sin(2 * phase) * 0.5, 420, 0.9, "low")
    voice /= np.max(np.abs(voice))
    creak = ice_snaps(t, rng, 12.0, 1900.0, 1.3)
    sound = voice * whoosh_envelope(t, 0.6) + 0.3 * creak
    return soft_edges(finish(sound, -3.0, 1.3), 0.03, 0.2)


def beast_crack(variant: int) -> np.ndarray:
    """The ice wall splits: loud snaps and a glassy ring over a dull thud."""
    rng = np.random.default_rng(83200 + variant)
    t = seconds(0.8)
    snaps = ice_snaps(t, rng, 70.0, 2800.0, 0.3)
    ring = ice_ring(t, 900.0 + 120 * variant, 0.25, rng)
    sound = snaps + 0.35 * ring / np.max(np.abs(ring)) + 0.6 * boom(t, rng, 0.01, 0.12, 100.0)
    return soft_edges(finish(sound, -1.5, 1.4), 0.001, 0.15)


def beast_burst(variant: int) -> np.ndarray:
    """It bursts out of the wall: a huge blast of breaking ice and a shower of shards."""
    rng = np.random.default_rng(83300 + variant)
    t = seconds(1.6)
    blast = boom(t, rng, 0.0, 0.4, 55.0)
    shards = gravel(t, rng, 300.0, 3000.0, 0.003) * np.exp(-t / 0.4)
    ring = ice_ring(t, 1300.0, 0.6, rng)
    roar_ = svf(pink_noise(t.size, rng), 900, 0.8, "low") * whoosh_envelope(t, 0.15)
    sound = blast + 0.7 * shards / np.max(np.abs(shards)) + 0.25 * ring / np.max(np.abs(ring)) \
        + 0.4 * roar_ / np.max(np.abs(roar_))
    return soft_edges(finish(sound, 0.0, 1.6), 0.001, 0.3)


def beast_step(variant: int) -> np.ndarray:
    """A heavy padded step: a soft thud and a crunch of snow."""
    rng = np.random.default_rng(83400 + variant)
    t = seconds(0.4)
    thud = boom(t, rng, 0.0, 0.08, 75.0 + 6 * variant)
    crunch = svf(rng.standard_normal(t.size), 2500, 1.0, "band") * np.exp(-t / 0.06)
    sound = thud + 0.3 * crunch / np.max(np.abs(crunch))
    return soft_edges(finish(sound, -6.0, 1.2), 0.001, 0.08)


def beast_scrape(variant: int) -> np.ndarray:
    """Claws scraping on ice: a harsh rising screech (0.6 s)."""
    rng = np.random.default_rng(83500 + variant)
    t = seconds(0.6)
    screech = grind(t, rng, glide(t, [(0, 1800 + 200 * variant), (0.6, 3200)]), 4.0)
    sound = screech * whoosh_envelope(t, 0.3) + 0.3 * ice_snaps(t, rng, 30.0, 3500.0, 0.6)
    return soft_edges(finish(sound, -5.0, 1.2), 0.01, 0.1)


def beast_snort(variant: int) -> np.ndarray:
    """A snort before the charge: a hard puff of breath through the nose."""
    rng = np.random.default_rng(83600 + variant)
    t = seconds(0.45)
    puff = svf(rng.standard_normal(t.size), glide(t, [(0, 1600), (0.45, 700)]), 1.2, "band")
    puff /= np.max(np.abs(puff))
    rasp = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 110), (0.45, 80)])) / RATE)
    sound = (puff + 0.25 * np.sign(rasp) * 0.5) * whoosh_envelope(t, 0.05)
    return soft_edges(finish(sound, -4.0, 1.2), 0.002, 0.1)


def beast_paw(variant: int) -> np.ndarray:
    """It paws the ground: two scrapes of claws over snow and ice."""
    rng = np.random.default_rng(83700 + variant)
    t = seconds(0.7)
    sound = np.zeros_like(t)
    for at in (0.0, 0.33):
        k = np.clip((t - at) / 0.22, 0.0, 1.0)
        env = np.sin(np.pi * k) ** 2
        sound += grind(t, rng, 1400.0 + 300 * variant, 2.0) * env
    return soft_edges(finish(sound, -6.0, 1.2), 0.005, 0.08)


def beast_ram(variant: int) -> np.ndarray:
    """The charge begins: a pounding rush and a roar of breath (0.9 s)."""
    rng = np.random.default_rng(83800 + variant)
    t = seconds(0.9)
    rush = svf(pink_noise(t.size, rng), glide(t, [(0, 300), (0.9, 900)]), 0.8, "low")
    rush /= np.max(np.abs(rush))
    pounding = np.zeros_like(t)
    for at in np.arange(0.0, 0.85, 0.16):
        pounding += boom(t, rng, at, 0.05, 70.0)
    sound = rush * whoosh_envelope(t, 0.5) + 0.7 * pounding / np.max(np.abs(pounding))
    return soft_edges(finish(sound, -2.0, 1.3), 0.005, 0.12)


def beast_skid(variant: int) -> np.ndarray:
    """It skids on ice: a long grinding hiss of claws and body sliding (1.0 s)."""
    rng = np.random.default_rng(83900 + variant)
    t = seconds(1.0)
    slide = svf(rng.standard_normal(t.size), glide(t, [(0, 2600), (1.0, 1200)]), 1.4, "band")
    slide /= np.max(np.abs(slide))
    screech = grind(t, rng, 2400.0 + 200 * variant, 5.0)
    sound = (slide + 0.4 * screech) * np.exp(-t / 0.5) + 0.2 * ice_snaps(t, rng, 20.0, 3000.0, 0.8)
    return soft_edges(finish(sound, -3.0, 1.2), 0.005, 0.2)


def beast_crash(variant: int) -> np.ndarray:
    """It slams into a wall: a heavy blow, ice cracking and shards falling."""
    rng = np.random.default_rng(84000 + variant)
    t = seconds(1.0)
    hit = boom(t, rng, 0.0, 0.3, 60.0)
    snaps = ice_snaps(t, rng, 90.0, 2600.0, 0.25)
    shards = gravel(t, rng, 80.0, 3200.0, 0.003) * np.clip((t - 0.1) * 5, 0, 1) * np.exp(-t / 0.35)
    sound = hit + 0.5 * snaps + 0.4 * shards / np.max(np.abs(shards))
    return soft_edges(finish(sound, -0.5, 1.6), 0.001, 0.2)


def beast_slab(variant: int) -> np.ndarray:
    """An ice slab breaks off its back: a sharp crack and a ringing shatter."""
    rng = np.random.default_rng(84100 + variant)
    t = seconds(1.0)
    snaps = ice_snaps(t, rng, 120.0, 3000.0, 0.15)
    ring = ice_ring(t, 1100.0 + 150 * variant, 0.35, rng)
    shatter = gravel(t, rng, 220.0, 3800.0, 0.0025) * np.exp(-t / 0.25)
    sound = snaps + 0.4 * ring / np.max(np.abs(ring)) + 0.6 * shatter / np.max(np.abs(shatter)) \
        + 0.5 * boom(t, rng, 0.0, 0.08, 120.0)
    return soft_edges(finish(sound, -1.0, 1.4), 0.001, 0.2)


def beast_fall(variant: int) -> np.ndarray:
    """It drops into a crevasse: a scrabbling roar falling away, then a dull blow far down."""
    rng = np.random.default_rng(84200 + variant)
    t = seconds(1.2)
    roar_ = svf(pink_noise(t.size, rng), glide(t, [(0, 900), (0.6, 300)]), 0.9, "low")
    roar_ = roar_ / np.max(np.abs(roar_)) * np.exp(-t / 0.3)
    scrabble = grind(t, rng, 1500.0, 2.0) * np.exp(-t / 0.2)
    sound = roar_ + 0.4 * scrabble + 0.6 * svf(boom(t, rng, 0.65, 0.2, 60.0), 300, 0.7, "low")
    return soft_edges(finish(sound, -2.0, 1.3), 0.002, 0.2)


def beast_climb(variant: int) -> np.ndarray:
    """It claws its way up: scrapes on ice and grunts of effort (0.8 s)."""
    rng = np.random.default_rng(84300 + variant)
    t = seconds(0.8)
    scrape = grind(t, rng, 1700.0 + 200 * variant, 2.5) * whoosh_envelope(t, 0.25)
    phase = 2 * np.pi * np.cumsum(glide(t, [(0, 85), (0.4, 95), (0.8, 70)])) / RATE
    grunt = svf(np.sign(np.sin(phase)), 500, 0.9, "low") * whoosh_envelope(t, 0.45)
    sound = scrape + 0.5 * grunt / np.max(np.abs(grunt)) + 0.3 * ice_snaps(t, rng, 15.0, 2500.0, 0.8)
    return soft_edges(finish(sound, -4.0, 1.2), 0.01, 0.12)


def beast_splash(variant: int) -> np.ndarray:
    """It breaks through the ice into water: a crack and a heavy plunge."""
    rng = np.random.default_rng(84400 + variant)
    t = seconds(1.2)
    snaps = ice_snaps(t, rng, 80.0, 2800.0, 0.12)
    plunge = svf(rng.standard_normal(t.size), glide(t, [(0, 600), (0.1, 2400), (1.2, 900)]), 0.7, "low")
    plunge = plunge / np.max(np.abs(plunge)) * whoosh_envelope(t, 0.12)
    gloop = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 220), (0.2, 80), (1.2, 70)])) / RATE) * np.exp(-t / 0.15)
    bubbles = bubble_blips(t, rng, 18.0, 300.0, 900.0)
    sound = 0.6 * snaps + plunge + 0.5 * gloop + 0.25 * bubbles / max(np.max(np.abs(bubbles)), 1e-9) \
        + 0.5 * boom(t, rng, 0.03, 0.15, 70.0)
    return soft_edges(finish(sound, -1.0, 1.3), 0.001, 0.25)


def beast_swim(variant: int) -> np.ndarray:
    """A stroke of the paws in icy water: a slosh and a few bubbles."""
    rng = np.random.default_rng(84500 + variant)
    t = seconds(0.6)
    slosh = svf(rng.standard_normal(t.size), glide(t, [(0, 700), (0.25, 1600), (0.6, 600)]), 0.9, "low")
    slosh = slosh / np.max(np.abs(slosh)) * whoosh_envelope(t, 0.2)
    bubbles = bubble_blips(t, rng, 10.0, 350.0, 1000.0)
    sound = slosh + 0.3 * bubbles / max(np.max(np.abs(bubbles)), 1e-9)
    return soft_edges(finish(sound, -6.0, 1.1), 0.01, 0.12)


def beast_rear(variant: int) -> np.ndarray:
    """It rears up on its hind legs: a deep rising growl (0.7 s)."""
    rng = np.random.default_rng(84600 + variant)
    t = seconds(0.7)
    phase = 2 * np.pi * np.cumsum(glide(t, [(0, 60), (0.7, 95 + 6 * variant)])) / RATE
    growl = svf(np.sign(np.sin(phase)) * 0.6 + np.sin(3 * phase) * 0.3, 650, 0.9, "low")
    growl = growl / np.max(np.abs(growl)) * (0.4 + 0.6 * np.abs(wander(t, rng, 18.0)))
    sound = growl * (t / t[-1]) ** 0.8
    return soft_edges(finish(sound, -3.0, 1.3), 0.02, 0.05)


def beast_swipe(variant: int) -> np.ndarray:
    """A swing of a clawed paw: a heavy whoosh."""
    rng = np.random.default_rng(84700 + variant)
    t = seconds(0.45)
    whoosh = bandpass(pink_noise(t.size, rng), glide(t, [(0, 400), (0.2, 1400), (0.45, 500)]), 1.1)
    whoosh /= np.max(np.abs(whoosh))
    sound = whoosh * whoosh_envelope(t, 0.18)
    return soft_edges(finish(sound, -3.0, 1.1), 0.003, 0.08)


def beast_roar(variant: int) -> np.ndarray:
    """It sheds its ice and roars: a long, deep bellow with ice crumbling off it (1.8 s)."""
    rng = np.random.default_rng(84800 + variant)
    t = seconds(1.8)
    phase = 2 * np.pi * np.cumsum(glide(t, [(0, 70), (0.4, 110), (1.8, 55)])) / RATE
    voice = np.sign(np.sin(phase)) * 0.5 + np.sin(2 * phase) * 0.4 + np.sin(3 * phase) * 0.25
    voice = svf(voice, 900, 0.9, "low")
    voice = voice / np.max(np.abs(voice)) * (0.75 + 0.25 * np.abs(wander(t, rng, 22.0)))
    breath = svf(pink_noise(t.size, rng), 1500, 0.7, "low")
    breath /= np.max(np.abs(breath))
    crumble = gravel(t, rng, 60.0, 3200.0, 0.003) * whoosh_envelope(t, 0.5)
    sound = voice * whoosh_envelope(t, 0.45) + 0.4 * breath * whoosh_envelope(t, 0.5) \
        + 0.35 * crumble / np.max(np.abs(crumble))
    return soft_edges(finish(sound, -0.5, 1.5), 0.01, 0.25)


def beast_dig(variant: int) -> np.ndarray:
    """It digs down into the floor: frantic scraping and chunks thrown aside (1.0 s)."""
    rng = np.random.default_rng(84900 + variant)
    t = seconds(1.0)
    strokes = 0.5 + 0.5 * np.maximum(0, np.sin(2 * np.pi * 9.0 * t)) ** 2
    scrape = grind(t, rng, 1200.0 + 150 * variant, 1.6) * strokes
    chunks = gravel(t, rng, 40.0, 900.0, 0.01)
    sound = (scrape + 0.6 * chunks / np.max(np.abs(chunks))) * whoosh_envelope(t, 0.5) \
        + 0.4 * boom(t, rng, 0.0, 0.1, 90.0)
    return soft_edges(finish(sound, -3.0, 1.3), 0.01, 0.15)


def beast_rumble(_variant: int) -> np.ndarray:
    """It moves under the floor (a loop): a deep grinding rumble with ice creaking above it."""
    rng = np.random.default_rng(85000)
    t = seconds(3.2)
    bed = svf(pink_noise(t.size, rng), 160.0 * 1.3 ** wander(t, rng, 0.8), 0.8, "low")
    bed /= np.max(np.abs(bed))
    grit = grind(t, rng, 500.0, 1.2)
    creak = gravel(t, rng, 6.0, 2000.0, 0.003)
    sound = bed + 0.3 * grit + 0.2 * creak / max(np.max(np.abs(creak)), 1e-9)
    return seamless(finish(sound, -5.0, 1.1), 0.5)


def beast_emerge(variant: int) -> np.ndarray:
    """It bursts up through the floor: a blow from below and ice flying."""
    rng = np.random.default_rng(85100 + variant)
    t = seconds(1.2)
    blow = boom(t, rng, 0.0, 0.3, 50.0)
    snaps = ice_snaps(t, rng, 100.0, 2600.0, 0.2)
    shards = gravel(t, rng, 200.0, 3400.0, 0.003) * np.exp(-t / 0.3)
    sound = blow + 0.6 * snaps + 0.5 * shards / np.max(np.abs(shards))
    return soft_edges(finish(sound, -0.5, 1.6), 0.001, 0.25)


def beast_hurt(variant: int) -> np.ndarray:
    """A hit gets through: a short bellow of pain (0.45 s), the same voice as its roar but
    torn upward in a yelp and dropping off, with breath and a chip of ice off its hide."""
    rng = np.random.default_rng(85200 + variant)
    t = seconds(0.45)
    phase = 2 * np.pi * np.cumsum(glide(t, [(0, 85), (0.06, 135 + 10 * variant), (0.45, 60)])) / RATE
    voice = np.sign(np.sin(phase)) * 0.5 + np.sin(2 * phase) * 0.4 + np.sin(3 * phase) * 0.25
    voice = svf(voice, 900, 0.9, "low")
    voice = voice / np.max(np.abs(voice)) * (0.55 + 0.45 * np.abs(wander(t, rng, 20.0)))
    breath = svf(pink_noise(t.size, rng), 1500, 0.7, "low")
    breath /= np.max(np.abs(breath))
    chip = ice_snaps(t, rng, 30.0, 3000.0, 0.1)
    sound = voice * whoosh_envelope(t, 0.06) + 0.4 * breath * whoosh_envelope(t, 0.05) \
        + 0.25 * chip + 0.35 * boom(t, rng, 0.0, 0.06, 90.0)
    return soft_edges(finish(sound, -1.5, 1.5), 0.003, 0.1)


def beast_death(variant: int) -> np.ndarray:
    """It dies: a last fading bellow, a heavy fall, and frost creeping over it."""
    rng = np.random.default_rng(85300 + variant)
    t = seconds(2.8)
    phase = 2 * np.pi * np.cumsum(glide(t, [(0, 85), (1.4, 40)])) / RATE
    groan = svf(np.sign(np.sin(phase)) * 0.6 + np.sin(2 * phase) * 0.4, 600, 0.9, "low")
    groan = groan / np.max(np.abs(groan)) * np.exp(-t / 0.7)
    fall = boom(t, rng, 1.3, 0.4, 55.0)
    frost = gravel(t, rng, 40.0, 3600.0, 0.002) * np.clip((t - 1.5) / 0.5, 0, 1) * np.exp(-np.maximum(t - 1.5, 0) / 0.9)
    sound = groan + 0.8 * fall + 0.3 * frost / np.max(np.abs(frost))
    return soft_edges(finish(sound, -1.0, 1.3), 0.01, 0.4)


def mini_boss_call(_variant: int) -> np.ndarray:
    """A mini-boss's fight begins: a low swelling horn of the earth, felt more than heard."""
    rng = np.random.default_rng(78000)
    t = seconds(2.4)
    f = glide(t, [(0, 55), (0.8, 62), (2.4, 50)])
    phase = 2 * np.pi * np.cumsum(f) / RATE
    horn = np.sin(phase) + 0.5 * np.sin(2 * phase + 0.4) + 0.25 * np.sin(3 * phase + 1.1) + 0.12 * np.sin(5 * phase)
    rumble = svf(pink_noise(t.size, rng), 180, 0.7, "low")
    sound = horn / np.max(np.abs(horn)) + 0.5 * rumble / np.max(np.abs(rumble))
    sound *= whoosh_envelope(t, 0.7)
    return soft_edges(finish(sound, -1.5, 1.6), 0.05, 0.3)


def objective_done(_variant: int) -> np.ndarray:
    """An objective is done: a soft bright two-note chime."""
    t = seconds(0.7)
    out = np.zeros_like(t)
    for at, f in [(0.0, 880.0), (0.11, 1318.5)]:
        k = np.maximum(t - at, 0.0)
        tone = np.sin(2 * np.pi * f * k) + 0.3 * np.sin(2 * np.pi * 2 * f * k)
        out += np.where(t >= at, tone * np.exp(-k / 0.22), 0.0)
    return soft_edges(finish(out, -6.0), 0.003, 0.1)


# --- the Sky Jelly ------------------------------------------------------------

def jelly_tone(t: np.ndarray, freq, wobble: float, rng: np.random.Generator) -> np.ndarray:
    """A soft, round, watery voice: a sine and its octave, gently wobbling."""
    f = np.broadcast_to(np.asarray(freq, dtype=float), t.shape) * (1.0 + wobble * wander(t, rng, 3.0))
    phase = 2 * np.pi * np.cumsum(f) / RATE
    return np.sin(phase) + 0.35 * np.sin(2 * phase + 0.3) + 0.12 * np.sin(3 * phase)


def jelly_hum(_variant: int) -> np.ndarray:
    """Its hum over the lair (a loop): a low, breathing drone with a slow shimmer."""
    rng = np.random.default_rng(91000)
    t = seconds(4.8)
    drone = jelly_tone(t, 58.0, 0.03, rng) + 0.5 * jelly_tone(t, 87.0, 0.04, rng)
    breath = 0.75 + 0.25 * np.sin(2 * np.pi * t / 2.4)
    shimmer = bandpass(rng.standard_normal(t.size), 1400.0, 2.0) * (0.5 + 0.5 * wander(t, rng, 0.8))
    shimmer /= np.max(np.abs(shimmer))
    sound = svf(drone, 300.0, 0.7, "low") * breath + 0.05 * shimmer
    return seamless(finish(sound, -8.0), 0.4)


def jelly_sift(variant: int) -> np.ndarray:
    """Tentacles sifting a bush: a soft rustle of leaves and wet little slaps."""
    rng = np.random.default_rng(91100 + variant)
    t = seconds(0.7)
    leaves = bandpass(rng.standard_normal(t.size), 3200.0 + 300 * variant, 1.2) * (0.5 + 0.5 * wander(t, rng, 12.0))
    slaps = bubble_blips(t, rng, 10.0, 300.0, 600.0)
    sound = leaves / np.max(np.abs(leaves)) * whoosh_envelope(t, 0.25) + 0.4 * slaps
    return soft_edges(finish(sound, -10.0), 0.02, 0.1)


def jelly_wake(variant: int) -> np.ndarray:
    """It wakes: a deep swelling moan rising under a rush of air into the dome."""
    rng = np.random.default_rng(91200 + variant)
    t = seconds(1.2)
    moan = jelly_tone(t, glide(t, [(0, 45.0), (0.8, 90.0 + 6 * variant), (1.2, 80.0)]), 0.05, rng)
    rush = svf(pink_noise(t.size, rng), glide(t, [(0, 300.0), (1.0, 1600.0)]), 0.8, "low")
    rush /= np.max(np.abs(rush))
    sound = moan * whoosh_envelope(t, 0.8) + 0.4 * rush * whoosh_envelope(t, 0.9)
    return soft_edges(finish(sound, -2.0, 0.6), 0.03, 0.2)


def jelly_pulse(variant: int) -> np.ndarray:
    """One beat of the dome: a muffled, wet "whumm"."""
    rng = np.random.default_rng(91300 + variant)
    t = seconds(0.6)
    body = jelly_tone(t, glide(t, [(0, 70.0 + 5 * variant), (0.6, 52.0)]), 0.02, rng)
    sound = svf(body, 260.0, 0.8, "low") * np.exp(-t / 0.18) * np.sin(np.pi * np.minimum(t / 0.05, 0.5))
    return soft_edges(finish(sound, -10.0), 0.01, 0.1)


def jelly_lift(variant: int) -> np.ndarray:
    """A tentacle rises: a rising wet creak and a thin glassy whine at its tip."""
    rng = np.random.default_rng(91400 + variant)
    t = seconds(0.9)
    creak = bandpass(rng.standard_normal(t.size), glide(t, [(0, 400.0), (0.9, 1300.0)]), 3.0)
    creak /= np.max(np.abs(creak))
    whine = np.sin(2 * np.pi * np.cumsum(glide(t, [(0, 900.0 + 60 * variant), (0.9, 1800.0)])) / RATE)
    sound = 0.6 * creak * whoosh_envelope(t, 0.6) + 0.3 * whine * whoosh_envelope(t, 0.8)
    return soft_edges(finish(sound, -5.0), 0.02, 0.08)


def jelly_lash(variant: int) -> np.ndarray:
    """The tentacle lashes the grass: a whip of air and a wet heavy slap."""
    rng = np.random.default_rng(91500 + variant)
    t = seconds(0.55)
    whip = svf(rng.standard_normal(t.size), glide(t, [(0, 2500.0), (0.08, 900.0), (0.55, 600.0)]), 1.0, "band")
    whip = whip / np.max(np.abs(whip)) * np.exp(-t / 0.06)
    slap = boom(t, rng, 0.04, 0.12, 120.0 + 10 * variant)
    splat = bubble_blips(t, rng, glide(t, [(0, 200.0), (0.3, 5.0), (0.55, 1.0)]), 250.0, 700.0)
    sound = 0.7 * whip + slap + 0.4 * splat
    return soft_edges(finish(sound, -1.5, 1.2), 0.001, 0.1)


def jelly_squeeze(variant: int) -> np.ndarray:
    """The dome squeezes: a long, rising, gurgling groan."""
    rng = np.random.default_rng(91600 + variant)
    t = seconds(1.0)
    groan = jelly_tone(t, glide(t, [(0, 60.0), (1.0, 110.0 + 8 * variant)]), 0.08, rng)
    gurgle = bubble_blips(t, rng, glide(t, [(0, 10.0), (1.0, 60.0)]), 200.0, 500.0)
    sound = svf(groan, 500.0, 0.8, "low") * whoosh_envelope(t, 0.85) + 0.5 * gurgle
    return soft_edges(finish(sound, -3.0, 0.8), 0.03, 0.08)


def jelly_drip(variant: int) -> np.ndarray:
    """A stinging drop lands: a fat "plip" and a short sizzle."""
    rng = np.random.default_rng(91700 + variant)
    t = seconds(0.4)
    freq = glide(t, [(0, 500.0 + 80 * variant), (0.05, 1100.0), (0.4, 900.0)])
    plip = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-t / 0.04)
    sizzle = bandpass(rng.standard_normal(t.size), 5200.0, 1.5) * np.exp(-np.maximum(t - 0.03, 0.0) / 0.12)
    sizzle[t < 0.03] = 0.0
    sound = plip + 0.25 * sizzle / np.max(np.abs(sizzle))
    return soft_edges(finish(sound, -6.0), 0.002, 0.08)


def jelly_hover(variant: int) -> np.ndarray:
    """A tentacle hangs over the player: a low, tense, swaying tone."""
    rng = np.random.default_rng(91800 + variant)
    t = seconds(1.0)
    tone = jelly_tone(t, 140.0 + 10 * variant, 0.06, rng) * (0.7 + 0.3 * np.sin(2 * np.pi * 5.0 * t))
    air = svf(pink_noise(t.size, rng), 900.0, 0.7, "low")
    air /= np.max(np.abs(air))
    sound = svf(tone, 700.0, 0.8, "low") * whoosh_envelope(t, 0.7) + 0.3 * air * whoosh_envelope(t, 0.5)
    return soft_edges(finish(sound, -6.0), 0.05, 0.1)


def jelly_grab(variant: int) -> np.ndarray:
    """It catches the player: a wet clench and a whoosh up."""
    rng = np.random.default_rng(91900 + variant)
    t = seconds(0.6)
    clench = boom(t, rng, 0.0, 0.08, 160.0) \
        + 0.5 * bubble_blips(t, rng, glide(t, [(0, 120.0), (0.2, 2.0), (0.6, 1.0)]), 300.0, 800.0)
    up = svf(rng.standard_normal(t.size), glide(t, [(0, 400.0), (0.6, 2000.0)]), 1.0, "band")
    up /= np.max(np.abs(up))
    sound = clench + 0.4 * up * whoosh_envelope(t, 0.35)
    return soft_edges(finish(sound, -2.0), 0.002, 0.1)


def jelly_throw(variant: int) -> np.ndarray:
    """It flings the player: a big falling whoosh."""
    rng = np.random.default_rng(92000 + variant)
    t = seconds(0.7)
    air = svf(rng.standard_normal(t.size), glide(t, [(0, 2200.0), (0.7, 500.0)]), 0.9, "band")
    air /= np.max(np.abs(air))
    sound = air * whoosh_envelope(t, 0.2) + 0.4 * boom(t, rng, 0.0, 0.1, 140.0)
    return soft_edges(finish(sound, -3.0), 0.005, 0.15)


def jelly_pop(variant: int) -> np.ndarray:
    """A gas bubble bursts: a bright pop and a hiss of gas going out."""
    rng = np.random.default_rng(92100 + variant)
    t = seconds(0.5)
    freq = glide(t, [(0, 1500.0 + 150 * variant), (0.03, 600.0), (0.5, 500.0)])
    pop = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-t / 0.03)
    hiss = bandpass(rng.standard_normal(t.size), glide(t, [(0, 4500.0), (0.5, 2200.0)]), 1.0)
    hiss = hiss / np.max(np.abs(hiss)) * np.exp(-t / 0.15)
    sound = pop + 0.45 * hiss + 0.3 * boom(t, rng, 0.0, 0.05, 220.0)
    return soft_edges(finish(sound, -1.5), 0.001, 0.08)


def jelly_bubble(variant: int) -> np.ndarray:
    """A bubble fills with gas again: a soft rising glow of a tone."""
    rng = np.random.default_rng(92200 + variant)
    t = seconds(0.8)
    tone = jelly_tone(t, glide(t, [(0, 300.0 + 20 * variant), (0.8, 620.0)]), 0.01, rng)
    sound = svf(tone, 1500.0, 0.7, "low") * whoosh_envelope(t, 0.6)
    return soft_edges(finish(sound, -9.0), 0.05, 0.1)


def jelly_sink(variant: int) -> np.ndarray:
    """The gas goes out: a long falling sigh and the dome flopping onto the grass."""
    rng = np.random.default_rng(92300 + variant)
    t = seconds(1.1)
    sigh = svf(pink_noise(t.size, rng), glide(t, [(0, 1800.0), (1.1, 250.0)]), 0.8, "low")
    sigh /= np.max(np.abs(sigh))
    moan = jelly_tone(t, glide(t, [(0, 90.0), (1.1, 45.0 + 3 * variant)]), 0.05, rng)
    flop = boom(t, rng, 0.6, 0.18, 70.0)
    sound = 0.6 * sigh * whoosh_envelope(t, 0.2) + 0.5 * svf(moan, 300.0, 0.8, "low") * whoosh_envelope(t, 0.4) + flop
    return soft_edges(finish(sound, -2.0, 0.6), 0.02, 0.2)


def jelly_swell(variant: int) -> np.ndarray:
    """It swells up again: a rising breath and gurgles filling the dome."""
    rng = np.random.default_rng(92400 + variant)
    t = seconds(1.5)
    breath = svf(pink_noise(t.size, rng), glide(t, [(0, 250.0), (1.5, 1500.0)]), 0.8, "low")
    breath /= np.max(np.abs(breath))
    tone = jelly_tone(t, glide(t, [(0, 50.0), (1.5, 95.0 + 5 * variant)]), 0.04, rng)
    gurgle = bubble_blips(t, rng, 18.0, 250.0, 600.0)
    sound = 0.5 * breath * whoosh_envelope(t, 1.2) + 0.6 * svf(tone, 400.0, 0.8, "low") * whoosh_envelope(t, 1.1) \
        + 0.3 * gurgle
    return soft_edges(finish(sound, -3.0), 0.05, 0.2)


def jelly_crack(variant: int) -> np.ndarray:
    """The dome cracks: a tearing, wet groan and splitting membrane."""
    rng = np.random.default_rng(92500 + variant)
    t = seconds(1.6)
    groan = jelly_tone(t, glide(t, [(0, 110.0), (0.5, 70.0), (1.6, 40.0 + 3 * variant)]), 0.1, rng)
    tear = bandpass(rng.standard_normal(t.size), glide(t, [(0, 900.0), (0.6, 2200.0), (1.6, 700.0)]), 2.0)
    tear = tear / np.max(np.abs(tear)) * (0.5 + 0.5 * wander(t, rng, 20.0))
    sound = svf(groan, 450.0, 0.8, "low") * whoosh_envelope(t, 0.4) + 0.5 * tear * whoosh_envelope(t, 0.5) \
        + 0.8 * boom(t, rng, 0.05, 0.3, 80.0)
    return soft_edges(finish(sound, -1.0, 1.0), 0.005, 0.3)


def jelly_hurt(variant: int) -> np.ndarray:
    """A hit on the dome: a hollow, wobbling thump."""
    rng = np.random.default_rng(92600 + variant)
    t = seconds(0.35)
    thump = jelly_tone(t, glide(t, [(0, 160.0 + 20 * variant), (0.35, 90.0)]), 0.1, rng) * np.exp(-t / 0.1)
    sound = svf(thump, 600.0, 0.9, "low") + 0.4 * boom(t, rng, 0.0, 0.06, 180.0)
    return soft_edges(finish(sound, -5.0), 0.002, 0.06)


def jelly_death(variant: int) -> np.ndarray:
    """It dies: a long sinking moan, the gas going out of it, a last wet flop."""
    rng = np.random.default_rng(92700 + variant)
    t = seconds(2.6)
    moan = jelly_tone(t, glide(t, [(0, 120.0), (1.2, 70.0), (2.6, 32.0 + 2 * variant)]), 0.08, rng)
    sigh = svf(pink_noise(t.size, rng), glide(t, [(0, 2000.0), (2.6, 200.0)]), 0.8, "low")
    sigh /= np.max(np.abs(sigh))
    sound = svf(moan, 400.0, 0.8, "low") * whoosh_envelope(t, 0.5) + 0.4 * sigh * whoosh_envelope(t, 1.2) \
        + boom(t, rng, 2.0, 0.25, 60.0)
    return soft_edges(finish(sound, -1.0, 0.6), 0.02, 0.3)


def tentacle_crawl(variant: int) -> np.ndarray:
    """A torn tentacle crawls: a soft wet slither over grass."""
    rng = np.random.default_rng(92800 + variant)
    t = seconds(0.4)
    slither = bandpass(rng.standard_normal(t.size), 2200.0 + 200 * variant, 1.3) * (0.5 + 0.5 * wander(t, rng, 15.0))
    sound = slither / np.max(np.abs(slither)) * np.sin(np.pi * t / t[-1]) + 0.3 * bubble_blips(t, rng, 15.0, 400.0, 900.0)
    return soft_edges(finish(sound, -14.0), 0.02, 0.05)


def tentacle_lash(variant: int) -> np.ndarray:
    """A torn tentacle lashes: a small whip and a wet smack."""
    rng = np.random.default_rng(92900 + variant)
    t = seconds(0.35)
    whip = svf(rng.standard_normal(t.size), glide(t, [(0, 3200.0), (0.06, 1200.0), (0.35, 800.0)]), 1.0, "band")
    whip = whip / np.max(np.abs(whip)) * np.exp(-t / 0.04)
    sound = 0.6 * whip + 0.7 * boom(t, rng, 0.03, 0.07, 200.0)
    return soft_edges(finish(sound, -4.0, 1.0), 0.001, 0.06)


def tentacle_death(variant: int) -> np.ndarray:
    """A torn tentacle shrivels: a short squelch going limp."""
    rng = np.random.default_rng(93000 + variant)
    t = seconds(0.5)
    squelch = bubble_blips(t, rng, glide(t, [(0, 80.0), (0.5, 2.0)]), 200.0, 500.0)
    tone = jelly_tone(t, glide(t, [(0, 260.0), (0.5, 120.0)]), 0.1, rng) * np.exp(-t / 0.15)
    sound = squelch + 0.5 * svf(tone, 800.0, 0.8, "low")
    return soft_edges(finish(sound, -6.0), 0.002, 0.1)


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
    "shed_hum": (shed_hum, 0),
    "shed_crack": (shed_crack, 0),
    "mark_hum": (mark_hum, 0),
    "spring_bubble": (spring_bubble, 0),
    "cache_chime_ice": (cache_chime_ice, 0),
    "cache_drip": (cache_drip, 0),
    "prism_turn": (prism_turn, 0),
    "beam_hiss": (beam_hiss, 0),
    "cache_thaw": (cache_thaw, 0),
    "cache_chime_fire": (cache_chime_fire, 0),
    "cache_chime_air": (cache_chime_air, 0),
    "cache_chime_earth": (cache_chime_earth, 0),
    "bud_grow": (bud_grow, 0),
    "amanita_bounce": (amanita_bounce, 0),
    "pipe_whistle": (pipe_whistle, 0),
    "pipe_wake": (pipe_wake, 0),
    "mark_wake": (mark_wake, 0),
    "mark_claim": (mark_claim, 0),
    "nest_hum": (nest_hum, 0),
    "nest_swell": (nest_swell, 0),
    "nest_break": (nest_break, 0),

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
    "mushroom_wake": (mushroom_wake, 2),
    "mushroom_charge": (mushroom_charge, 2),
    "mushroom_shoot": (mushroom_shoot, 2),
    "sprout_swell": (sprout_swell, 2),
    "sprout_pop": (sprout_pop, 3),
    "mushroom_hiss": (mushroom_hiss, 2),
    "mushroom_hurt": (mushroom_hurt, 3),
    "mushroom_death": (mushroom_death, 2),

    "ant_rear": (ant_rear, 2),
    "ant_bite": (ant_bite, 3),
    "ant_hurt": (ant_hurt, 3),
    "ant_death": (ant_death, 2),

    "butterfly_flutter": (butterfly_flutter, 3),
    "butterfly_windup": (butterfly_windup, 2),
    "butterfly_flap": (butterfly_flap, 2),
    "butterfly_hurt": (butterfly_hurt, 3),
    "butterfly_death": (butterfly_death, 2),

    "mosquito_buzz": (mosquito_buzz, 3),
    "mosquito_windup": (mosquito_windup, 2),
    "mosquito_stab": (mosquito_stab, 2),
    "mosquito_drink": (mosquito_drink, 2),
    "mosquito_shoot": (mosquito_shoot, 2),
    "mosquito_sprout": (mosquito_sprout, 2),
    "mosquito_pop": (mosquito_pop, 3),
    "mosquito_hurt": (mosquito_hurt, 3),
    "mosquito_death": (mosquito_death, 2),

    "salamander_hiss": (salamander_hiss, 2),
    "salamander_tongue": (salamander_tongue, 2),
    "salamander_stick": (salamander_stick, 2),
    "salamander_pull": (salamander_pull, 2),
    "salamander_snap": (salamander_snap, 2),
    "salamander_bite": (salamander_bite, 2),
    "salamander_step": (salamander_step, 3),
    "salamander_hurt": (salamander_hurt, 3),
    "salamander_death": (salamander_death, 2),

    "shark_swim": (shark_swim, 3),
    "shark_boil": (shark_boil, 2),
    "shark_spit": (shark_spit, 2),
    "shark_lunge": (shark_lunge, 2),
    "shark_hurt": (shark_hurt, 3),
    "shark_death": (shark_death, 2),
    "magma_splat": (magma_splat, 2),

    "shield_step": (shield_step, 3),
    "shield_clang": (shield_clang, 3),
    "shield_raise": (shield_raise, 2),
    "shield_slam": (shield_slam, 2),
    "spikes_rise": (spikes_rise, 2),
    "shield_swing": (shield_swing, 2),
    "shield_bash": (shield_bash, 2),
    "shield_stagger": (shield_stagger, 2),
    "shield_break": (shield_break, 2),
    "shield_grow": (shield_grow, 2),
    "shield_hurt": (shield_hurt, 3),
    "shield_death": (shield_death, 2),

    "ptero_flap": (ptero_flap, 2),
    "ptero_cry": (ptero_cry, 2),
    "ptero_screech": (ptero_screech, 2),
    "ptero_swoop": (ptero_swoop, 2),
    "ptero_bite": (ptero_bite, 2),
    "ptero_step": (ptero_step, 3),
    "ptero_hurt": (ptero_hurt, 3),
    "ptero_death": (ptero_death, 2),

    "spider_descend": (spider_descend, 2),
    "spider_bite": (spider_bite, 2),
    "spider_snap": (spider_snap, 2),
    "spider_thud": (spider_thud, 2),
    "web_tear": (web_tear, 2),
    "spider_hurt": (spider_hurt, 3),
    "spider_death": (spider_death, 2),

    "icicler_crack": (icicler_crack, 2),
    "icicler_impact": (icicler_impact, 2),
    "icicler_rise": (icicler_rise, 2),
    "icicler_windup": (icicler_windup, 2),
    "icicler_thrust": (icicler_thrust, 2),
    "icicler_hurt": (icicler_hurt, 3),
    "icicler_death": (icicler_death, 2),
    "skater_carve": (skater_carve, 2),
    "skater_crack": (skater_crack, 2),
    "skater_windup": (skater_windup, 2),
    "skater_dash": (skater_dash, 2),
    "skater_bonk": (skater_bonk, 2),
    "skater_hurt": (skater_hurt, 3),
    "skater_death": (skater_death, 2),

    "cloud_ray_rise": (cloud_ray_rise, 2),
    "cloud_ray_charge": (cloud_ray_charge, 2),
    "cloud_ray_shot": (cloud_ray_shot, 2),
    "cloud_bolt_pop": (cloud_bolt_pop, 3),
    "cloud_ray_pass": (cloud_ray_pass, 2),
    "cloud_ray_hurt": (cloud_ray_hurt, 3),
    "cloud_ray_death": (cloud_ray_death, 2),

    "snow_roll": (snow_roll, 3),
    "snow_aim": (snow_aim, 2),
    "icicle_throw": (icicle_throw, 2),
    "icicle_break": (icicle_break, 3),
    "snow_stab_wind": (snow_stab_wind, 2),
    "snow_stab": (snow_stab, 2),
    "snow_dodge": (snow_dodge, 3),
    "snow_huddle": (snow_huddle, 2),
    "clump_form": (clump_form, 2),
    "clump_charge": (clump_charge, 2),
    "clump_hit": (clump_hit, 2),
    "clump_break": (clump_break, 2),
    "snow_hurt": (snow_hurt, 3),
    "snow_death": (snow_death, 2),

    "devourer_swipe": (devourer_swipe, 3),
    "devourer_swipe_hit": (devourer_swipe_hit, 3),
    "devourer_brand_cast": (devourer_brand_cast, 2),
    "devourer_brand_blast": (devourer_brand_blast, 2),
    "devourer_dash": (devourer_dash, 2),
    "devourer_exodus_gather": (devourer_exodus_gather, 0),
    "devourer_exodus_release": (devourer_exodus_release, 2),
    "soul_lost": (soul_lost, 2),

    "rhino_step": (rhino_step, 3),
    "rhino_clack": (rhino_clack, 3),
    "rhino_dig": (rhino_dig, 2),
    "rhino_toss": (rhino_toss, 2),
    "pebble_thud": (pebble_thud, 3),
    "rhino_scrape": (rhino_scrape, 2),
    "rhino_ram": (rhino_ram, 2),
    "rhino_thunk": (rhino_thunk, 2),
    "rhino_creak": (rhino_creak, 3),
    "rhino_flip": (rhino_flip, 2),
    "rhino_flail": (rhino_flail, 2),
    "rhino_roll": (rhino_roll, 2),
    "rhino_buzz": (rhino_buzz, 0),
    "rhino_roar": (rhino_roar, 2),
    "rhino_land": (rhino_land, 2),
    "rhino_hurt": (rhino_hurt, 3),
    "rhino_death": (rhino_death, 2),
    "giant_step": (giant_step, 3),
    "giant_rumble": (giant_rumble, 0),
    "giant_rise": (giant_rise, 2),
    "giant_hiss": (giant_hiss, 3),
    "giant_steam": (giant_steam, 2),
    "giant_cool": (giant_cool, 2),
    "giant_raise": (giant_raise, 2),
    "giant_slam": (giant_slam, 2),
    "giant_crack": (giant_crack, 2),
    "giant_wave_windup": (giant_wave_windup, 2),
    "giant_wave": (giant_wave, 2),
    "giant_tear": (giant_tear, 2),
    "giant_throw": (giant_throw, 2),
    "boulder_land": (boulder_land, 2),
    "boulder_hum": (boulder_hum, 2),
    "boulder_roll": (boulder_roll, 2),
    "boulder_break": (boulder_break, 2),
    "boulder_sink": (boulder_sink, 2),
    "giant_roar": (giant_roar, 2),
    "giant_crouch": (giant_crouch, 2),
    "giant_land": (giant_land, 2),
    "giant_hurt": (giant_hurt, 3),
    "giant_death": (giant_death, 2),
    "beast_heartbeat": (beast_heartbeat, 0),
    "beast_groan": (beast_groan, 2),
    "beast_crack": (beast_crack, 3),
    "beast_burst": (beast_burst, 2),
    "beast_step": (beast_step, 3),
    "beast_scrape": (beast_scrape, 2),
    "beast_snort": (beast_snort, 2),
    "beast_paw": (beast_paw, 2),
    "beast_ram": (beast_ram, 2),
    "beast_skid": (beast_skid, 2),
    "beast_crash": (beast_crash, 2),
    "beast_slab": (beast_slab, 2),
    "beast_fall": (beast_fall, 2),
    "beast_climb": (beast_climb, 2),
    "beast_splash": (beast_splash, 2),
    "beast_swim": (beast_swim, 3),
    "beast_rear": (beast_rear, 2),
    "beast_swipe": (beast_swipe, 3),
    "beast_roar": (beast_roar, 2),
    "beast_dig": (beast_dig, 2),
    "beast_rumble": (beast_rumble, 0),
    "beast_emerge": (beast_emerge, 2),
    "beast_hurt": (beast_hurt, 3),
    "beast_death": (beast_death, 2),
    "jelly_hum": (jelly_hum, 0),
    "jelly_sift": (jelly_sift, 2),
    "jelly_wake": (jelly_wake, 2),
    "jelly_pulse": (jelly_pulse, 2),
    "jelly_lift": (jelly_lift, 2),
    "jelly_lash": (jelly_lash, 3),
    "jelly_squeeze": (jelly_squeeze, 2),
    "jelly_drip": (jelly_drip, 3),
    "jelly_hover": (jelly_hover, 2),
    "jelly_grab": (jelly_grab, 2),
    "jelly_throw": (jelly_throw, 2),
    "jelly_pop": (jelly_pop, 3),
    "jelly_bubble": (jelly_bubble, 2),
    "jelly_sink": (jelly_sink, 2),
    "jelly_swell": (jelly_swell, 2),
    "jelly_crack": (jelly_crack, 2),
    "jelly_hurt": (jelly_hurt, 3),
    "jelly_death": (jelly_death, 2),
    "tentacle_crawl": (tentacle_crawl, 2),
    "tentacle_lash": (tentacle_lash, 2),
    "tentacle_death": (tentacle_death, 2),
    "mini_boss_call": (mini_boss_call, 0),
    "objective_done": (objective_done, 0),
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
