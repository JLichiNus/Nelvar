"""The end of the run (locations/void/ending/): the sigil calling again, the Wanderer's
versions leaving its body, the Void filling it. Three variants of every sound (see
gen_boss_sfx.py); each variant is a different idea, not the same sound at another pitch.

The versions' sounds are pitched per version in the game (NelvarVoidEnding.PITCH), so
they are written around one note and stay simple enough to transpose."""

import numpy as np

from boss_sfx_common import (
    RATE, seconds, bandpass, pink_noise, lowpass, highpass, place, ramp, decay,
    attack_decay, fade, reverse, norm, sine, saw, fm, bell, shepard, tremolo, crackle,
    space, crush, stutter, sub_thump, noise, glide,
)
from boss_sfx_a import done, rng_for, _entry


# --- The call --------------------------------------------------------------------

def ending_call(variant: int) -> np.ndarray:
    """The sigil wakes again after the fight (about 4 s): the Void draws breath."""
    rng = rng_for(900, variant)
    total = 4.6
    t = seconds(total)
    swell = ramp(t, 0.0, 2.2, 1.6) * decay(t, 1.4, 2.4) + ramp(t, 0.0, 2.2, 1.6) * (t < 2.4)
    if variant == 1:
        # A low choir of fifths rising out of nothing, breathing slowly, under a long inhale.
        choir = sum(sine(f * (1.0 + 0.003 * np.sin(2.0 * np.pi * 0.3 * t + k)))
                    for k, f in enumerate((55.0, 82.4, 110.0, 164.8)))
        air = norm(bandpass(pink_noise(t.size, rng), 500.0 + 900.0 * ramp(t, 0.0, 2.4), 1.4))
        sound = (0.5 * choir * tremolo(t, 0.7, 0.25) + 0.35 * air) * swell
    elif variant == 2:
        # A slow Shepard fall, as if the floor were sinking, and dark air streaming in.
        fall = shepard(t, 40.0, 0.25, 6, rising=False)
        air = norm(lowpass(pink_noise(t.size, rng), 900.0))
        sound = (0.8 * fall + 0.3 * air) * swell
    else:
        # Two deep heartbeats under a drone that thickens with each.
        drone = norm(saw(55.0, t.size) + saw(55.4, t.size))
        drone = lowpass(drone, 300.0) * swell * 0.5
        beats = place(total, (0.4, sub_thump(seconds(1.2), 70.0, 32.0, 0.35), 1.0),
                      (1.6, sub_thump(seconds(1.2), 75.0, 32.0, 0.4), 1.2))
        sound = drone + beats
    return done(fade(space(sound, 2.0, 0.35)[: t.size], 0.05, 0.6), -6.0, 3000.0)


# --- The versions ----------------------------------------------------------------

def version_part(variant: int) -> np.ndarray:
    """A version comes out of the body as a light (1.6 s): soft and glassy."""
    rng = rng_for(910, variant)
    t = seconds(1.6)
    if variant == 1:
        # A small bell with a breath of air around it.
        tone = bell(t, 660.0, 0.5, ((1.0, 1.0), (2.0, 0.35), (3.01, 0.15)))
        air = norm(bandpass(noise(t.size, rng), 3200.0, 2.0)) * attack_decay(t, 0.03, 0.15)
        sound = tone + 0.25 * air
    elif variant == 2:
        # A glassy FM ping that blooms a little.
        sound = fm(t, 660.0, 2.0, 1.6 * decay(t, 0.2)) * attack_decay(t, 0.01, 0.45)
    else:
        # Two notes, the second a fifth up: out, then free.
        sound = place(1.6, (0.0, bell(seconds(1.6), 660.0, 0.35), 0.8),
                      (0.12, bell(seconds(1.48), 990.0, 0.45), 0.6))
    return done(fade(space(sound, 1.2, 0.3)[: t.size], 0.002, 0.3), -8.0, 7000.0)


def version_strain(variant: int) -> np.ndarray:
    """The Void pulls a version away (1.1 s, up to the snap): its tone stretched taut."""
    rng = rng_for(920, variant)
    t = seconds(1.15)
    k = ramp(t, 0.0, 1.1, 1.5)
    if variant == 1:
        # The version's note drawn up a fourth, trembling faster and faster.
        tone = sine(660.0 * 2.0 ** (5.0 / 12.0 * k)) * tremolo(t, 4.0 + 22.0 * k, 0.5 * k)
        sound = tone * (0.3 + 0.7 * k)
    elif variant == 2:
        # A bowed string, the bow pressing harder: it creaks.
        string = bandpass(saw(330.0 * (1.0 + 0.25 * k) * (1.0 + 0.01 * np.sin(2.0 * np.pi * 6.0 * t)), t.size),
                          900.0 + 1500.0 * k, 3.0)
        creak = norm(crackle(t, rng, 60.0 + 600.0 * k, 1800.0))
        sound = norm(string) * (0.3 + 0.7 * k) + 0.3 * creak * k
    else:
        # A short Shepard rise, the tension of it alone.
        sound = shepard(t, 220.0, 0.6 + 2.0 * k, 5) * (0.2 + 0.8 * k)
    return done(fade(sound, 0.03, 0.02), -12.0, 6000.0)


def version_tear(variant: int) -> np.ndarray:
    """A version's thread snaps and the Void carries it off (2.4 s)."""
    rng = rng_for(930, variant)
    t = seconds(2.4)
    snap = norm(highpass(noise(int(0.08 * RATE), rng), 2500.0)) * decay(seconds(0.08), 0.012)
    if variant == 1:
        # A crack, then the version's note falling away into the distance.
        fall = sine(glide(t, [(0.0, 660.0), (2.4, 110.0)])) * attack_decay(t, 0.005, 0.7)
        shimmer = bell(t, 1320.0, 0.25) * 0.3
        sound = place(2.4, (0.0, snap, 0.9)) + 0.7 * fall + shimmer
    elif variant == 2:
        # A string snapping: a twang that sags, and a thin whistle going away.
        twang = fm(t, glide(t, [(0.0, 330.0), (0.4, 250.0)]), 1.0, 2.0 * decay(t, 0.1)) * decay(t, 0.35)
        whistle = sine(glide(t, [(0.0, 1500.0), (2.4, 400.0)])) * attack_decay(t, 0.05, 0.6) * 0.25
        sound = place(2.4, (0.0, snap, 0.8)) + twang + whistle
    else:
        # Glass breaking in slow motion, the shards still ringing.
        glass = sum(bell(t, f, 0.6) for f in (880.0, 1174.0, 1568.0)) * 0.3
        rain = norm(crackle(t, rng, 1500.0 * decay(t, 0.3), 4500.0)) * 0.4
        sound = place(2.4, (0.0, snap, 1.0)) + glass + rain + 0.6 * sub_thump(t, 90.0, 40.0, 0.2)
    return done(fade(space(sound, 1.8, 0.4)[: t.size], 0.001, 0.5), -6.0, 6500.0)


def version_return(variant: int) -> np.ndarray:
    """The player's own version sinks back into the body (1.5 s, then a soft close); the game
    pitches it per version."""
    rng = rng_for(940, variant)
    total = 2.2
    t = seconds(1.5)
    if variant == 1:
        # Its chime played backwards, swallowed by a soft low thump.
        chime = reverse(bell(t, 660.0, 0.45, ((1.0, 1.0), (2.0, 0.3), (3.01, 0.12))))
        sound = place(total, (0.0, chime, 0.8), (1.5, sub_thump(seconds(0.7), 90.0, 45.0, 0.2), 0.7))
    elif variant == 2:
        # A shimmer sliding down into the body, closing on one low note.
        slide = sine(glide(t, [(0.0, 1320.0), (1.5, 330.0)])) * ramp(t, 0.0, 0.3) * 0.5
        sound = place(total, (0.0, slide, 0.7), (1.5, bell(seconds(0.7), 330.0, 0.4), 0.6))
    else:
        # A breath drawn in, and held.
        breath = norm(bandpass(pink_noise(t.size, rng), 1800.0, 1.2)) * ramp(t, 0.0, 1.5, 2.0)
        sound = place(total, (0.0, breath, 0.6), (1.5, sine(330.0, int(0.7 * RATE)) * decay(seconds(0.7), 0.15), 0.3))
    return done(fade(space(sound, 1.2, 0.3)[: int(total * RATE)], 0.02, 0.2), -10.0, 6000.0)


# --- The form --------------------------------------------------------------------

def ending_fill(variant: int) -> np.ndarray:
    """The Void fills the body (3.2 s, up to the boom of the Only One's intro): it swells
    and stops dead."""
    rng = rng_for(950, variant)
    t = seconds(3.2)
    k = ramp(t, 0.0, 3.2, 2.2)
    if variant == 1:
        # Dark noise played backwards and a falling Shepard: the Void pouring in.
        roar = reverse(norm(lowpass(noise(t.size, rng), 700.0)) * decay(t, 0.9))
        sound = 0.6 * roar + 0.5 * shepard(t, 60.0, 0.4 + 1.2 * k, 6, rising=False) * k
    elif variant == 2:
        # A long inhale of dark air sweeping down, a rumble growing under it.
        air = norm(bandpass(pink_noise(t.size, rng), glide(t, [(0.0, 2400.0), (3.2, 300.0)]), 1.5))
        rumble = norm(lowpass(noise(t.size, rng), 120.0))
        sound = (0.5 * air + 0.6 * rumble) * k
    else:
        # The body's sound torn up: crushed and stuttering more and more.
        roar = norm(bandpass(noise(t.size, rng), 400.0 + 600.0 * k, 0.8)) * k
        sound = 0.6 * stutter(crush(roar, 5, 5), rng, 24, 0.4) + 0.4 * roar
    return done(fade(sound, 0.1, 0.01), -7.0, 4000.0)


SOUNDS = {
    "ending_call": _entry("Финал", "Сигил просыпается снова", ending_call,
                          ["Низкий хор квинт и долгий вдох", "Медленное падение Шепарда и тёмный воздух",
                           "Два глубоких удара сердца и гул"]),
    "version_part": _entry("Финал", "Версия выходит из тела", version_part,
                           ["Колокольчик и дыхание", "Стеклянный FM-звон", "Две ноты, вторая выше на квинту"]),
    "version_strain": _entry("Финал", "Пустота тянет версию", version_strain,
                             ["Нота натягивается и дрожит", "Смычок по струне, скрип", "Короткий подъём Шепарда"]),
    "version_tear": _entry("Финал", "Нить рвётся, версия уходит", version_tear,
                           ["Треск и падающая нота", "Лопнувшая струна и уходящий свист", "Медленно бьющееся стекло"]),
    "version_return": _entry("Финал", "Своя версия возвращается в тело", version_return,
                             ["Колокольчик задом наперёд и мягкий удар", "Мерцание скользит вниз", "Вдох, задержанный"]),
    "ending_fill": _entry("Финал", "Пустота заполняет тело", ending_fill,
                          ["Тёмный шум задом наперёд, падение Шепарда", "Вдох тёмного воздуха и гул",
                           "Рваный, заикающийся рёв"]),
}
