#!/usr/bin/env python3
"""Synthesize short, original cues for the Beiling bite clock. NumPy + SciPy."""
import numpy as np
from scipy import signal

from generate_audio import RATE, TAU, add, air, drift, envelope, knock, scrape, silence, time, uniform, unit
from generate_outbreak_audio import take


def impact():
    # Sleeve under tension, loose threads parting, then a short shuffle.
    x = silence(.77)
    t = time(.23)
    add(x, .005, air(t, 420, 4000) * envelope(t, .014, .09), .6)
    for start in np.arange(.042, .15, .008):
        add(x, start, knock(uniform(520, 1100), .05), uniform(.025, .09))
    add(x, .059, knock(114, .44), .68)
    add(x, .15, scrape(.28, 102, 1800), .42)
    take("bite", x, -6, wet=.17)


def pulse():
    x = silence(1.79)
    for start, pitch, gain in [(0, 77, .73), (.16, 103, .47), (.72, 81, 1), (.88, 119, .51)]:
        t = time(.46)
        phase = TAU * np.cumsum(pitch*(.84 + .53*np.exp(-t/.04))) / RATE
        beat = .83*np.sin(phase) + .4*np.sin(2.03*phase) + .31*air(t, 65, 195)
        add(x, start, beat * envelope(t, .011, .067), gain)
    t = time(1.28)
    add(x, .18, air(t, 400, 1350)*np.sin(t/1.28*np.pi)**2, .053)
    take("bite_pulse", x, -8, wet=.11)


def turning():
    # Cloth hits the ground, then a breath catches and resolves into a
    # rough shifted vowel. The pauses follow the 96-frame skeletal clip.
    x = silence(3.12)
    add(x, .09, scrape(.31, 360, 3150), .24)
    add(x, .62, scrape(.57, 110, 1630), .43)
    add(x, .97, knock(99, .46), .34)
    add(x, 1.06, knock(189, .29), .16)
    t = time(1.41)
    hz = np.interp(t, [0, .15, .31, .51, .92, 1.38], [162, 134, 73, 90, 77, 51])
    phase = np.cumsum(hz * (1 + .09*drift(t, 40))) / RATE
    breath = air(t, 220, 2950)
    pulses = np.diff(np.floor(phase), prepend=0) + .034*breath
    vowel = np.zeros_like(t)
    for center, band, strength in [(392, 120, .75), (761, 153, .44), (1620, 321, .22)]:
        b, a = signal.iirpeak(center, center/band, fs=RATE)
        vowel += strength*unit(signal.lfilter(b, a, pulses))
    tone = np.tanh(.82*vowel + .32*np.sin(TAU*phase) + .20*breath)
    gain = np.interp(t, [0, .08, .25, .32, .57, .89, 1.30, 1.40],
                     [0, .39, .17, .03, .72, .69, .09, 0])
    add(x, 1.34, tone * gain * (1 + drift(t, 18)*.31))
    add(x, 2.36, scrape(.52, 157, 2030), .20)
    take("turn_breath", x, -5, tail=.95, wet=.32)


def release():
    x = silence(1.12)
    add(x, 0, knock(1078, .116, True), .23)
    add(x, .078, knock(674, .193, True), .34)
    t = time(.69)
    add(x, .13, air(t, 620, 4850) * envelope(t, .026, .17), .19)
    for start, hz in [(.13, 524), (.34, 784)]:
        add(x, start, np.sin(TAU*hz*t) * envelope(t, .011, .14), .21)
    take("blocker_open", x, -8, wet=.18)


if __name__ == "__main__":
    impact()
    pulse()
    turning()
    release()
