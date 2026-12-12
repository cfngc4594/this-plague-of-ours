#!/usr/bin/env python3
"""Render the original shelter score, weather beds and close foley to WAV.

Run with python3 tools/generate_audio.py (NumPy + SciPy, offline only).
Loops stay stereo. Close sounds are mono for in-game panning.
"""
from functools import lru_cache
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

AUDIO = Path(__file__).resolve().parents[1] / "assets" / "audio"
RATE = 22050
TAU = 2 * np.pi
rng = np.random.default_rng(1587)
uniform = rng.uniform


def time(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def silence(seconds):
    return np.zeros(round(seconds * RATE))


def unit(x):
    return x / np.sqrt(np.mean(x * x))


def drift(t, hz):
    """Random smooth modulation, no low-frequency oscillator repetition."""
    points = np.linspace(0, t[-1], int(t[-1] * hz) + 2)
    return np.interp(t, points, uniform(-1, 1, len(points)))


@lru_cache(maxsize=80)
def bandpass(lo, hi):
    return signal.butter(2, (lo, hi), "bandpass", fs=RATE, output="sos")


def air(t, lo, hi):
    return unit(signal.sosfilt(bandpass(lo, hi), rng.standard_normal(len(t))))


def envelope(t, attack, decay):
    return -np.expm1(-t / attack) * np.exp(-t / decay)


def add(track, offset, sound, gain=1, pan=0):
    """Mix at a time in seconds. Wrap tails, including reflections, for loops."""
    i = round(offset * RATE) % len(track)
    gain = gain * np.sqrt([1 - pan, 1 + pan]) if track.ndim == 2 else gain
    clip = gain * (sound[:, None] if track.ndim == 2 else sound)
    n = min(len(track) - i, len(clip))
    track[i:i + n] += clip[:n]
    if n < len(clip):
        track[:len(clip) - n] += clip[n:]


def room(track, decay, wet):
    """Diffuse tail plus discrete wall reflections baked into the samples."""
    t = time(decay)
    response = air(t, 125, 3900) * np.exp(-6 * t / decay)
    response[:round(0.021 * RATE)] = 0
    response /= np.linalg.norm(response)
    for delay, level in ((.012, .51), (.027, -.38), (.046, .36), (.081, .24)):
        response[round((delay + uniform(-.004, .004)) * RATE)] += level
    echoes = signal.fftconvolve(track, response) * wet
    if decay > 1:  # longer responses are used by looping beds and score
        echoes[:len(echoes) - len(track)] += echoes[len(track):]
    return track + echoes[:len(track)]


def save(name, track, peak=-4, rms=None):
    # Keep soft detail without letting a single random gravel tick set the gain.
    limit = 10 ** (peak / 20)
    if rms is None:
        track *= 1.28 * limit / np.max(np.abs(track))
    else:
        track = unit(track) * 10 ** (rms / 20)
    track = np.tanh(track / limit) * limit
    if rms is None:
        track[:18] *= np.linspace(0, 1, 18)
        track[-400:] *= np.linspace(1, 0, 400)
    out = AUDIO / (name + ".wav")
    out.parent.mkdir(parents=True, exist_ok=True)
    wavfile.write(out, RATE, np.rint(track * 32767).astype("<i2"))


def knock(hz, length=.35, metal=False):
    """An impulse exciting the inharmonic modes of a solid object."""
    t = time(length)
    sound = air(t, 410, 5100) * 1.26 * np.exp(-t / .0048)
    ratios = (1, 2.68, 4.17, 6.35) if metal else (1, 1.56, 2.47, 4.12, 7.3)
    for i, ratio in enumerate(ratios):
        f = hz * ratio * uniform(.964, 1.036)
        if f < RATE * .4:
            decay = length / (4 + i * .8) if metal else length / (7 + i * 2)
            sound += .69 * np.sin(TAU * f * t) * np.exp(-t / decay) / (1 + .41 * i)
    sound += air(t, 94, 590) * .82 * np.exp(-t / (length / 13))
    return sound * -np.expm1(-t / .00045)


def creak(length, hz):
    # Stick-slip motion interrupted by short pauses as a plank or hinge flexes.
    t = time(length)
    phase = np.cumsum(hz * (.48 + drift(t, 11) * .26 + drift(t, 34) * .19)) / RATE
    pulses = np.diff(np.floor(phase), prepend=0) * uniform(.1, 1, len(t))
    slip = signal.fftconvolve(pulses, knock(hz * 2.16, .064))[:len(t)]
    stress = (.56 + .46 * drift(t, 17)) ** 1.5
    return (unit(slip) + .22 * air(t, 420, 2260)) * stress * np.sin(np.pi * t / length)


def scrape(length, lo, hi):
    t = time(length)
    shape = np.sin(np.pi * t / length) * (.62 + .52 * drift(t, 64))
    return shape * (air(t, lo, hi) + .2 * air(t, 3100, 6500))


def grit(track, at, duration, count, level):
    for _ in range(count):
        add(track, at + uniform(0, duration), knock(uniform(320, 2100), uniform(.024, .095)),
            level * uniform(.18, 1))


def footstep(kind, take):
    x = silence(.47)
    running = kind == "run"
    heel = .032 + uniform(0, .017)
    add(x, 0, scrape(.084, 215, 1310), .24)
    toe = heel + (uniform(.026, .041) if running else uniform(.046, .082))
    t = time(.3)
    for start, gain in ((heel, 1), (toe, uniform(.21, .54))):
        tap = air(t, 63, 203) + .54 * air(t, 260, 850) + .27 * air(t, 1200, 3500)
        add(x, start, tap * envelope(t, .004, uniform(.019, .038)), gain)
        add(x, start, knock(uniform(75, 114), .22), .46 * gain)
    if kind == "stair":
        add(x, heel, knock(uniform(126, 174)), 1.2)
        add(x, toe, creak(.26, (248, 317, 213, 380)[take]), uniform(.19, .54))
    elif kind == "ladder":
        add(x, heel, knock(434, .32, True), .62)
        add(x, toe, knock(723, .19, True), .38)
    else:
        grit(x, heel, toe + .06, rng.integers(7, 15), uniform(.065, .154))
    add(x, toe * .8, scrape(uniform(.12, .24), 310, 1830), uniform(.13, .29))
    return x


def door(kind):
    x = silence(.96)
    if kind == "close":
        add(x, 0, creak(.31, 269), .38)
        add(x, .23, knock(85, .46), 1.15)
        add(x, .242, knock(183), .68)
        add(x, .16, scrape(.27, 137, 1300), .31)
        add(x, .281, knock(627, .18, True), .26)
        add(x, .32, knock(398, .14, True), .11)
    else:
        add(x, .009, knock(418, .16, True), .42)
        add(x, .069, knock(197, .13), .78)
        add(x, .09, knock(124, .26), .4)
        add(x, .112, creak(.31 if kind == "peek" else .66, uniform(157, 271)), .62)
        add(x, .08, scrape(.45, 190, 920), .24)
    return x


def foley():
    for kind, peak in (("walk", -6.5), ("run", -4), ("stair", -5), ("ladder", -5)):
        for i in range(4):
            name = "step_" + kind + ("_%d" % (i + 1) if i else "")
            save("sfx/" + name, room(footstep(kind, i), .43, .17), uniform(peak - 1, peak + 1))
    for kind in ("open", "peek", "close"):
        save("sfx/door_" + kind, room(door(kind), .64, .21), -8 if kind == "peek" else -5)

    x = silence(1.45)
    for at, gain in ((.02, .83), (.236, .72), (.58, 1)):
        add(x, at, knock(121, .47), gain)
        add(x, at + .004, knock(214, .21), .63 * gain)
    save("sfx/front_door_knock", room(x, .73, .31), -2)
    for i in range(3):
        suffix = "_%d" % (i + 1) if i else ""
        x = silence(.76)
        add(x, .025, knock(147), 1)
        add(x, .026, knock(456, .24, True), .48)
        add(x, .036, knock(102), .65)
        grit(x, .08, .16, 7, .12)
        if i != 1:
            add(x, uniform(.25, .34), knock(148), .71)
        save("sfx/build_hammer" + suffix, room(x, .45, .19), -3)
        x = silence(.8)
        add(x, .005, knock(126), .48)
        add(x, .02, scrape(.31, 140, 680), .44)
        add(x, .065, creak(.28, 235), .37)
        add(x, .31, knock(146), .68)
        grit(x, .2, .28, 12, .23)
        add(x, .33, scrape(.21, 810, 3520), .31)
        save("sfx/cabinet_search" + suffix, room(x, .47, .17), -6)
        x = silence(.77)
        add(x, .01, scrape(uniform(.21, .35), 135, 537), .63)
        grit(x, .04, .39, 54, .48)
        for _ in range(7):
            add(x, uniform(.03, .41), knock(uniform(102, 314), .18), uniform(.29, .62))
        save("sfx/rubble_hand" + suffix, room(x, .44, .17))

        x = silence(.38)
        add(x, .01, scrape(.22, 510, 2380), .59)
        grit(x, .01, .14, 29, .23)
        add(x, uniform(.126, .17), scrape(.14, 1320, 4700), .4)
        add(x, .225, knock(236, .095), .39)
        save("sfx/ui_paper" + suffix, x, -8)
    x = silence(.16)
    add(x, .004, knock(538, .047))
    add(x, .013, scrape(.07, 1240, 3900), .58)
    add(x, .018, knock(238, .087), .83)
    save("sfx/ui_click", x, -9)


def air_bed(seconds, bands):
    """Continuous outside weather. Centre bass, wider upper frequencies."""
    t = time(seconds + 2)
    track = np.zeros((len(t), 2))
    gust = 1 + drift(t, .61) * .37 + drift(t, .18) * .38
    for lo, hi, level, width in bands:
        shared = air(t, lo, hi)
        mod = level * (1 + drift(t, .35) * .44 + drift(t, 2.7) * .11)
        for ch in range(2):
            track[:, ch] += mod * (shared + width * air(t, lo, hi))
    track *= gust[:, None]
    # Equal power overlap of independent noise across the loop boundary.
    n = 2 * RATE
    phase = np.linspace(0, np.pi / 2, n)[:, None]
    track[:n] = track[:n] * np.sin(phase) + track[-n:] * np.cos(phase)
    return track[:-n]


def weather(kind, seconds):
    night = kind == "night_rain"
    cold = kind == "cold_wave"
    bands = [(54, 124, .53, .32), (120, 332, .46, .57), (430, 1240, .19, .87)]
    if night:
        bands += [(800, 3550, .28, 1.45), (3000, 6700, .08, 1.5)]
    if cold:
        bands += [(198, 224, .21, .52), (641, 696, .13, .65), (860, 2320, .29, .9)]
    track = air_bed(seconds, bands)
    # Air leaking around loose windowpanes.
    for _ in range(9 if cold else 4):
        t = time(uniform(2, 6))
        hz = uniform(298, 679) * (1 + .07 * drift(t, 1.9))
        whistle = air(t, 8, 34) * np.sin(TAU * np.cumsum(hz) / RATE)
        add(track, uniform(0, seconds), whistle * np.sin(np.pi * t / t[-1]) ** 2,
            .44 if cold else .21, uniform(-.8, .8))
    for at in (uniform(5, 11), uniform(21, 27)):
        # Low city rumble reaching the house in staggered reflections.
        for echo in (0, .35, .77, 1.58):
            t = time(5)
            roll = air(t, 32, 94) + .36 * air(t, 135, 225) + .16 * air(t, 340, 740)
            add(track, at + echo, roll * envelope(t, .081, .69),
                uniform(1.9, 3.2) / (1 + echo * 2), uniform(-.45, .45))
    if night:
        for _ in range(2300):
            t = time(uniform(.012, .046))
            drop = air(t, 1230, 6300) * envelope(t, .0008, .004)
            add(track, uniform(0, seconds), drop, uniform(.18, .92), uniform(-1, 1))
        for _ in range(42):
            t = time(.125)
            splash = np.sin(TAU * uniform(410, 1560) * t * (1 + 3 * t))
            add(track, uniform(0, seconds), splash * envelope(t, .0009, .012), .89, uniform(-.8, .8))
    else:
        for _ in range(8):
            at, side = uniform(0, seconds), uniform(-.92, .92)
            add(track, at, creak(uniform(.38, 1.42), uniform(95, 261)), 1.17, side)
            for _ in range(4):
                add(track, at + uniform(.26, .96), knock(uniform(75, 328)), .83, side)
    for ch in range(2):
        track[:, ch] = room(track[:, ch], 1.72, .19)
    save("ambience/amb_" + kind, track, -4, -22 if cold else (-25 if night else -23))


def fire():
    track = air_bed(17, [(68, 153, .4, .25), (230, 580, .27, .55), (2100, 5500, .1, .96)])
    for _ in range(680):
        t = time(uniform(.02, .1))
        snap = (air(t, 350, 1220) + air(t, 1730, 5600)) * envelope(t, .0003, uniform(.001, .009))
        add(track, uniform(0, 17), snap, .31 + 3.5 * uniform() ** 4, uniform(-.58, .58))
    save("ambience/amb_fire_crackle", track, -3, -20)


def string_note(midi, piano):
    """Damped partials with slight stiffness and paired strings on the upright."""
    t = time(5.5 if piano else 4.25)
    f = 440 * 2 ** ((midi - 69 + uniform(-.035, .035)) / 12)
    decay = uniform(1.1, 1.48) if piano else uniform(.68, .91)
    phase = TAU * f * (t - .00049 * np.exp(-24 * t))
    x = np.zeros_like(t)
    contact = uniform(.115, .18) if piano else uniform(.16, .29)
    for n in range(1, min(18, int(4800 / f))):
        stiffness = .00014 if piano else .000038
        theta = n * (1 + stiffness * n ** 2) * phase
        wave = np.sin(theta)
        if piano:
            wave = .61 * wave + .39 * np.sin(theta * 1.00176)
        weight = np.sin(np.pi * contact * n) / n ** (1.69 if piano else 1.35)
        x += weight * wave * np.exp(-t * (.84 + n * .18 + n ** 2 * .018) / decay)
    x *= -np.expm1(-t / (.005 if piano else .002))
    # Wood resonance, felt key noise and nail/finger contact.
    add(x, 0, knock(uniform(96, 122), .21), .051 if piano else .072)
    add(x, 0, scrape(.064, 647, 2450), .026)
    return x / np.sqrt(np.mean(x[:RATE] ** 2))


def bow(midi, length):
    """Roomy low bowed strings under each phrase, with small bow changes."""
    t = time(length)
    f = 440 * 2 ** ((midi - 69) / 12)
    x = np.zeros_like(t)
    for detune in (.998, 1.0023):
        frequency = f * detune * (1 + drift(t, 3.7) * .004)
        phase = TAU * np.cumsum(frequency) / RATE
        for n in range(1, 11):
            x += np.sin(phase * n + uniform(0, TAU)) * (1 + .19 * drift(t, 4)) / n ** 1.08
    x += air(t, 690, 1560) * .094
    return unit(x) * np.sin(np.pi * t / length) ** 1.32 * (1 + .12 * drift(t, 3))


# Each row holds eight slow pulses. Blank notes are deliberate rests.
DAY = (
    (38, 45, 53, 64, 62, None, 57, None),
    (34, None, 53, 57, None, 65, 64, None),
    (41, 48, None, 57, 60, None, 55, 53),
    (33, None, 52, None, None, None, None, None),
    (38, 45, 53, 64, 62, 69, None, 67),
    (36, 48, None, 64, None, 60, None, None),
    (34, None, 50, 53, 57, None, 53, 52),
    (33, 45, 50, None, 52, None, None, None),
)
NIGHT = (
    (38, None, None, None, None, None, 45, None),
    (None, None, 51, None, 50, None, None, None),
    (34, None, None, None, 53, None, None, 52),
    (None, None, None, None, None, None, None, None),
    (38, None, None, 45, None, None, 57, None),
    (None, None, 58, None, None, None, None, None),
    (39, None, None, None, 46, None, 50, None),
    (None, None, None, None, None, None, None, None),
)
ENDING = (
    (38, 50, 57, None, 65, 64, 62, None),
    (36, None, 55, 64, None, 60, None, None),
    (34, 41, 53, None, 57, None, 60, None),
    (41, None, 57, None, None, None, None, None),
    (43, 50, 58, None, 65, 64, 62, 60),
    (36, None, 55, 60, None, 64, None, 67),
    (34, 41, None, 65, None, 62, None, None),
    (38, 45, 53, None, 64, None, None, None),
)


def score(name, notes, seconds, bass):
    x = np.zeros((seconds * RATE, 2))
    bar = seconds / len(notes)
    night = name == "night_tension"
    for row, chord in enumerate(notes):
        start = row * bar + .45
        if bass[row]:
            add(x, start - .91, bow(bass[row], bar * 1.24), .64 if night else .32, uniform(-.28, .28))
        for beat, note in enumerate(chord):
            if not note:
                continue
            at = start + (beat / 8) * bar + uniform(-.056, .056)
            gain = uniform(.72, 1.15) * (1 if beat in (0, 3, 4) else .81)
            if name == "day_shelter" and beat == 0:
                add(x, at - .16, scrape(.13, 1125, 2710), .058, -.32)
            add(x, at, string_note(note, name != "day_shelter"), gain, (note - 52) / 58)
        if night:
            # Uneven, muted soundboard taps. Leave space between pairs.
            for at in (0, .36, 2.82, 3.29):
                add(x, start + at + uniform(-.039, .039), knock(64, .57), uniform(.22, .51))
    for ch in range(2):
        x[:, ch] = room(x[:, ch], 4.1 if night else 3.5, .56 if night else .38)
    save("music/bgm_" + name, x, -2, -17.5 if night else -18)


def domestic_sounds():
    t = time(1.4)
    # Tuning hiss and squeal disappear together as the dial catches a station.
    dial = np.interp(t, [0, .12, .29, .75, .92, 1.1, 1.4], [.7, 1, .24, .85, .08, .23, 0])
    x = (air(t, 385, 2700) + .28 * air(t, 2280, 5500)) * dial * (.78 + .3 * drift(t, 38))
    x += np.sin(TAU * np.cumsum(854 + drift(t, 1.8) * 535) / RATE) * .41 * dial
    add(x, .014, knock(492, .14))
    add(x, .64, knock(514, .16))
    save("sfx/radio_static", x, -7)

    x = silence(1.06)
    add(x, .01, scrape(.18, 810, 2660))
    add(x, .095, scrape(.51, 107, 438), 1.22)
    add(x, .18, scrape(.78, 328, 940), .46)
    grit(x, .16, .41, 32, .31)
    save("sfx/fire_ignite", room(x, .45, .17), -6)
    x = silence(.95)
    add(x, .012, scrape(.87, 1820, 5470))
    add(x, .01, knock(321, .3, True), .48)
    for _ in range(116):
        t = time(.05)
        bubble = air(t, 765, 4170) * np.exp(-t / .0042)
        add(x, uniform(.06, .79), bubble, uniform(.21, .92))
    save("sfx/cook_sizzle", x, -7)

    x = silence(1.1)
    add(x, .045, scrape(.76, 1030, 4170), 1.15)
    for _ in range(142):
        t = time(.11)
        drop = np.sin(TAU * uniform(374, 1900) * t * (1 + 4 * t))
        add(x, uniform(.038, .75), drop * envelope(t, .0015, .016), uniform(.18, .61))
    add(x, .75, knock(179, .26, True), .43)
    save("sfx/water_collect", room(x, .41, .16), -6)

    x = silence(.64)
    add(x, .017, scrape(.23, 137, 750), .57)
    add(x, .098, scrape(.42, 228, 1960), .41)
    add(x, .127, knock(73, .23), .45)
    save("sfx/hide_shadow", room(x, .37, .14), -7)
    x = silence(.68)
    add(x, .008, scrape(.27, 185, 630))
    add(x, .163, knock(134, .27))
    for at in (.18, .22, .254):
        add(x, at, knock(uniform(1260, 1670), .28, True), uniform(.38, .74))
    save("sfx/barter_deal", room(x, .32, .13), -6)

    # Short tense chord, distinct from both the rain and the footfall sounds.
    t = time(1.26)
    x = (bow(50, 1.26) + .67 * bow(51, 1.26)) * np.exp(-3.7 * t)
    add(x, .018, scrape(.16, 214, 1280), .31)
    add(x, .092, knock(84, .41), .31)
    save("sfx/npc_alert", room(x, .66, .25), -5)


if __name__ == "__main__":
    foley()
    weather("day_overcast", 37)
    weather("cold_wave", 31)
    weather("night_rain", 41)
    fire()
    score("day_shelter", DAY, 56, (38, 41, None, 33, 38, 40, 41, 45))
    score("night_tension", NIGHT, 48, (38, 38, 41, 40, 38, None, 39, 38))
    score("epilogue", ENDING, 52, (None, 36, 34, 41, 43, 40, 41, 38))
    domestic_sounds()
