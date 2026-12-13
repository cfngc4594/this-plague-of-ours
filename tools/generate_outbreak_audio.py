#!/usr/bin/env python3
"""Synthesize Beiling's stairwell cues. Run on its own with NumPy + SciPy."""
import numpy as np
from scipy import signal

from generate_audio import (
    RATE, TAU, add, air, creak, drift, envelope, grit, knock, room,
    save, scrape, silence, time, uniform, unit,
)


def take(name, track, peak, number=1, tail=.56, wet=.22):
    suffix = "" if number == 1 else f"_{number}"
    save(f"sfx/{name}{suffix}", room(track, tail, wet), peak)


def slam():
    # Low body resonance with a much shorter rattle from the latch.
    t = time(.64)
    f = uniform(64, 86) + 53 * np.exp(-t / .029)
    x = np.sin(TAU * np.cumsum(f) / RATE) * envelope(t, .002, .095)
    x += .45 * air(t, 95, 290) * envelope(t, .004, .065)
    add(x, .005, knock(uniform(109, 147), .48), .63)
    for at in [.032, .057, uniform(.082, .105)]:
        add(x, at, knock(uniform(332, 584), .19, True), .11)
    add(x, .08, creak(.23, uniform(135, 202)), .18)
    return x


def boards():
    x = silence(1.46)
    add(x, 0, slam(), .86)
    add(x, .013, creak(.27, 314), .64)
    for i in range(12):
        at = uniform(.03, .24)
        add(x, at, knock(uniform(310, 1150), uniform(.08, .25)), uniform(.12, .46))
    grit(x, .07, .63, 55, .122)
    add(x, .21, scrape(.51, 310, 3900), .49)
    for at, hz, gain in [(.27, 104, .98), (.41, 78, .89), (.66, 163, .41), (.82, 248, .19)]:
        add(x, at, knock(hz), gain)
    return x


def clock():
    # Two detuned bells, with a winding ratchet that can be heard before the ring.
    x = silence(.52)
    for at in np.arange(0, .28, .037):
        add(x, at, knock(uniform(1060, 1240), .061, True), .27)
    add(x, .29, knock(413, .17, True), .53)
    take("clock_set", x, -9, wet=.12)
    x = silence(1.19)
    t = time(.48)
    for i in range(11):
        at = i * .059 + uniform(.002, .007)
        bell = np.zeros_like(t)
        for n, weight in ((1, .9), (1.32, .4), (2.79, .23), (4.13, .1)):
            freq = (1075 if i % 2 else 1254) * n
            bell += weight * np.sin(TAU * freq * t) * envelope(t, .001, .126 / n)
        add(x, at, bell, uniform(.7, 1))
        add(x, at, knock(841, .075, True), .12)
    take("clock_ring", x, -7, wet=.19)


def voice(number):
    # A strained, uneven call. Filter a breathy pulse train through broad
    # vowel resonances. There are no recorded voices or sampled dialogue.
    t = time(.92)
    f = np.interp(t, [0, .12, .24, .55, .9], [61, 106, 159, 98, 66])
    f *= (1 if number == 1 else .81) * (1 + drift(t, 27) * .12 + drift(t, 122) * .1)
    phase = np.cumsum(f) / RATE
    source = np.diff(np.floor(phase), prepend=0) * (1 + drift(t, 65) * .8)
    source += .075 * air(t, 260, 4800)
    pulse = np.sin(np.pi * t / t[-1]) ** 1.47 * (.86 + drift(t, 19) * .24)
    vowel = np.zeros_like(t)
    for hz, bw, gain in [(510, 130, 1), (1170, 239, .63), (2110, 320, .36), (3120, 475, .14)]:
        b, a = signal.iirpeak(hz, hz / bw, fs=RATE)
        vowel += gain * unit(signal.lfilter(b, a, source))
    growl = .48 * np.sin(np.pi * phase) + .56 * air(t, 78, 310)
    voice = np.tanh((vowel + growl) * .93) + .21 * air(t, 1700, 3800)
    x = silence(1.48)
    add(x, 0, scrape(.22, 320, 2030), .35)
    add(x, .053, voice * pulse)
    add(x, .65, scrape(.39, 206, 1623), .19)
    take("infected_call", x, -5, number, tail=.89, wet=.29)


def drag():
    x = silence(.51)
    add(x, .012, knock(uniform(74, 104), .26), .57)
    add(x, .009, scrape(.085, 104, 651), .84)
    add(x, .058, scrape(uniform(.19, .34), 211, 2380), .36)
    grit(x, .07, .25, 10, .052)
    return x


def street():
    x = silence(2.18)
    for j, at in enumerate((0, .48, .85, 1.48)):
        add(x, at, drag(), .2 + j * .13)
        add(x, at, scrape(.28, 1520, 3310), .12)
    t = time(2.12)
    pitch = 69 + 5 * drift(t, 3)
    pad = np.sin(TAU * np.cumsum(pitch) / RATE) + .51 * np.sin(TAU * 144 * t)
    add(x, 0, pad * np.sin(np.pi * t / t[-1]), .127)
    take("street_warning", x, -4, tail=.97, wet=.35)


if __name__ == "__main__":
    for i in range(1, 4):
        take("door_batter", slam(), -2.5, i, wet=.32)
        take("step_drag", drag(), -7, i)
    take("door_breach", boards(), -2, tail=.83, wet=.37)
    for i in range(1, 3):
        voice(i)
    street()
    clock()
    cloth = silence(.75)
    add(cloth, 0, scrape(.18, 230, 1550))
    add(cloth, .08, knock(102, .28), .68)
    add(cloth, .21, drag(), .87)
    take("evade", cloth, -4)
