#!/usr/bin/env python3
"""Grimwarden audio builder: rich multi-layered foley SFX + the
gothic BGM loop, rendered procedurally (numpy) and encoded to
.ogg with ffmpeg. Kenney's CC0 packs are the intended drop-in
source, but kenney.nl is bot-walled (HTTP 403) from the build
environment, so per the brief's fallback clause every cue here is
an original multi-layer synthesis, released CC0 (see
assets/audio/LICENSE_KENNEY_CC0.txt). Re-running is deterministic
(fixed seeds). Output: assets/audio/<cue>.ogg + bgm_stage1.ogg.

NOTE: the files currently shipped in assets/audio/ are the
project owner's own pack (grimwarden_audio_pack.zip, 2026-11-30),
which replaced this generator's output 1:1. Only re-run this
script to regenerate the synthesized fallback set intentionally.
"""
import math
import os
import subprocess
import sys

import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
rng = np.random.default_rng(20261130)


def t_axis(dur):
    return np.arange(int(dur * SR)) / SR


def tone(dur, f0, f1=None, vol=0.5, decay=12.0, delay=0.0, harm=()):
    """Gliding sine with exponential decay + optional harmonics."""
    n = int(dur * SR)
    t = np.arange(n) / SR
    if f1 is None:
        f1 = f0
    phase = 2 * np.pi * (f0 * t + (f1 - f0) * t * t / (2 * dur))
    env = np.exp(-decay * t)
    y = np.sin(phase) * env
    for h, g in harm:
        y += g * np.sin(phase * h) * np.exp(-decay * 1.4 * t)
    return place(y * vol, delay)


def place(y, delay):
    d = int(delay * SR)
    if d <= 0:
        return y
    return np.concatenate([np.zeros(d), y])


def noise(dur, vol=0.5, smooth=0.0, decay=9.0, delay=0.0, hp=False):
    n = int(dur * SR)
    w = rng.standard_normal(n)
    if smooth > 0:
        a = smooth
        y = np.empty(n)
        last = 0.0
        for i in range(n):
            last = a * w[i] + (1 - a) * last if not hp else last
            y[i] = last if not hp else w[i] - last
        w = y
    t = np.arange(n) / SR
    return place(w * np.exp(-decay * t) * vol, delay)


def mixdown(*segs):
    """Sum segments of differing lengths (zero-padded to longest)."""
    n = max(s.size for s in segs)
    out = np.zeros(n)
    for s in segs:
        out[:s.size] += s
    return out


def bursts(dur, times, vol=0.6, smooth=0.55, base_decay=26.0):
    """Cluster of short filtered-noise knocks (bone / stone crunch)."""
    out = np.zeros(int(dur * SR))
    for t0, v, dec in times:
        seg = noise(0.09, vol * v, smooth=smooth, decay=dec)
        i = int(t0 * SR)
        out[i:i + seg.size] += seg[:out.size - i]
    return out


def clang(dur, base, vol, drop=1.0):
    """Inharmonic metallic partial stack."""
    out = np.zeros(int(dur * SR))
    for ratio, g, dec in [(1.0, 1.0, 16), (1.5, 0.65, 20), (2.0, 0.45, 24),
                          (2.67, 0.3, 28), (3.36, 0.18, 34)]:
        seg = tone(dur, base * ratio, base * ratio * drop, vol * g, dec)
        out[:seg.size] += seg[:out.size]
    nz = noise(0.03, vol * 0.7, smooth=0.1, decay=40)
    out[:nz.size] += nz
    return out


def finish(buf, name, peak=0.9):
    """Trim, normalize, write WAV, encode OGG, report size."""
    idx = np.nonzero(np.abs(buf) > 0.004)[0]
    if idx.size:
        lo = max(0, idx[0] - int(0.004 * SR))
        hi = min(buf.size, idx[-1] + int(0.01 * SR))
        buf = buf[lo:hi]
    m = np.max(np.abs(buf))
    if m > 0:
        buf = buf / m * peak
    wav = os.path.join("/tmp", name + ".wav")
    ogg = os.path.join(OUT, name + ".ogg")
    data = (np.clip(buf, -1, 1) * 32767).astype("<i2")
    with open(wav, "wb") as f:
        f.write(b"RIFF" + (36 + data.nbytes).to_bytes(4, "little") + b"WAVEfmt ")
        f.write((16).to_bytes(4, "little") + (1).to_bytes(2, "little")
                + (1).to_bytes(2, "little") + SR.to_bytes(4, "little")
                + (SR * 2).to_bytes(4, "little") + (2).to_bytes(2, "little")
                + (16).to_bytes(2, "little") + b"data" + data.nbytes.to_bytes(4, "little"))
        f.write(data.tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav,
                    "-c:a", "libvorbis", "-q:a", "5", ogg], check=True)
    os.remove(wav)
    print(f"  {name}.ogg  {os.path.getsize(ogg)} B  {buf.size / SR:.2f}s")


def sfx():
    print("SFX:")
    finish(mixdown(noise(0.16, 0.5, 0.3, 10), tone(0.1, 900, 280, 0.16, 26)), "swing")
    finish(mixdown(noise(0.24, 0.55, 0.35, 8), tone(0.2, 300, 90, 0.3, 12),
           noise(0.3, 0.2, 0.2, 5, delay=0.05)), "heavy_swing")
    finish(mixdown(bursts(0.3, [(0, 1.0, 30), (0.03, 0.6, 34), (0.07, 0.4, 38)]),
           tone(0.12, 185, 90, 0.7, 22)), "hit_bone")
    finish(mixdown(tone(0.28, 112, 52, 0.95, 13), noise(0.15, 0.5, 0.6, 12),
           tone(0.06, 1800, 1500, 0.12, 30)), "hit_heavy")
    finish(clang(0.3, 1244, 0.5), "shield_clang")
    finish(mixdown(clang(0.55, 1244, 0.5, drop=0.72), noise(0.35, 0.6, 0.35, 7, delay=0.02),
           tone(0.3, 220, 60, 0.6, 12, delay=0.05)), "shield_break")
    finish(mixdown(clang(0.26, 2093, 0.45), noise(0.04, 0.4, 0.08, 30)), "parry")
    finish(tone(0.2, 250, 680, 0.6, 11, harm=((2, 0.3),)), "plunge_bounce")
    am = np.sin(2 * np.pi * 11 * t_axis(0.4)) * 0.5 + 0.5
    throw_buf = mixdown(noise(0.4, 0.4, 0.3, 5) * am[:int(0.4 * SR)],
           tone(0.2, 300, 940, 0.25, 12), tone(0.14, 1244, 1244, 0.13, 22, delay=0.02))
    finish(throw_buf, "shield_throw")
    finish(mixdown(noise(0.32, 0.45, 0.25, 7), clang(0.2, 880, 0.3, drop=0.4)), "armor_strip")
    finish(mixdown(tone(0.22, 523, 523, 0.4, 9, harm=((2, 0.25),)),
           tone(0.22, 659, 659, 0.4, 9, delay=0.07, harm=((2, 0.25),)),
           tone(0.3, 784, 784, 0.45, 8, delay=0.14, harm=((2, 0.25),))), "armor_upgrade")
    finish(mixdown(bursts(0.45, [(0, 1.0, 20), (0.05, 0.7, 24), (0.12, 0.5, 26), (0.2, 0.3, 30)]),
           tone(0.25, 140, 65, 0.6, 12)), "grave_break")
    finish(mixdown(tone(0.6, 62, 29, 1.0, 7), noise(0.45, 0.55, 0.75, 6),
           bursts(0.3, [(0, 0.8, 22), (0.06, 0.5, 26)])), "warden_slam")
    bell = np.zeros(int(0.8 * SR))
    for ratio, g, dec in [(0.5, 0.5, 5), (1.0, 1.0, 6), (1.19, 0.6, 7),
                          (1.5, 0.4, 8), (2.0, 0.45, 9), (2.66, 0.22, 11)]:
        seg = tone(0.8, 1568 * ratio, 1568 * ratio, 0.4 * g, dec)
        bell[:seg.size] += seg[:bell.size]
    finish(bell, "bell_chime")
    finish(mixdown(tone(0.12, 988, 988, 0.35, 16, harm=((3, 0.2),)),
           tone(0.18, 1319, 1319, 0.35, 13, delay=0.05, harm=((3, 0.2),))), "pickup")
    finish(mixdown(noise(0.26, 0.5, 0.3, 9), bursts(0.26, [(0.02, 0.5, 40), (0.09, 0.4, 40)]),
           tone(0.18, 700, 200, 0.2, 14)), "enemy_attack")
    finish(mixdown(bursts(0.55, [(0, 1.0, 26), (0.06, 0.8, 28), (0.13, 0.65, 30),
                         (0.21, 0.5, 32), (0.3, 0.35, 34)]),
           tone(0.4, 160, 55, 0.65, 9, delay=0.02)), "enemy_die")
    finish(mixdown(tone(0.34, 280, 880, 0.35, 6, harm=((2, 0.2),)),
           tone(0.24, 560, 1250, 0.2, 7, delay=0.06),
           noise(0.18, 0.3, 0.4, 10, delay=0.16)), "spitter_cast")
    finish(mixdown(tone(0.42, 2100, 1250, 0.4, 5, harm=((1.5, 0.3),)),
           tone(0.3, 1500, 900, 0.3, 6, delay=0.13),
           noise(0.3, 0.22, 0.15, 8)), "crow_swoop")
    finish(mixdown(noise(0.1, 0.55, 0.7, 26), tone(0.09, 95, 60, 0.5, 30)), "footstep")
    finish(mixdown(noise(0.17, 0.3, 0.3, 9), tone(0.15, 300, 640, 0.16, 10)), "jump")
    finish(mixdown(noise(0.15, 0.6, 0.65, 16), tone(0.15, 82, 45, 0.8, 18),
           bursts(0.12, [(0.01, 0.4, 40)])), "land")
    finish(mixdown(noise(0.28, 0.42, 0.45, 7), tone(0.2, 500, 240, 0.1, 10)), "dodge")
    finish(tone(0.07, 1250, 1250, 0.25, 25, harm=((2, 0.2),)), "ui_focus")
    finish(mixdown(tone(0.08, 880, 880, 0.28, 20),
           tone(0.12, 1319, 1319, 0.28, 16, delay=0.05)), "ui_confirm")
    finish(tone(0.11, 620, 440, 0.26, 18), "ui_back")


SR2 = 44100


def mf(midi):
    return 440.0 * 2.0 ** ((midi - 69) / 12.0)


def pluck_st(dur, midi, vol, tau=0.15):
    n = int(dur * SR2)
    t = np.arange(n) / SR2
    f = mf(midi)
    y = np.zeros(n)
    for h, g in [(1, 1.0), (2, 0.55), (3, 0.3), (4, 0.16), (5, 0.08)]:
        y += g * np.sin(2 * np.pi * f * h * t)
    return y * np.exp(-t / tau) * vol


def add_st(buf, seg, at, pan=0.0):
    i = int(at * SR2)
    if i >= buf.shape[1]:
        return
    seg = seg[:buf.shape[1] - i]
    lg = math.cos((pan + 1) * math.pi / 4)
    rg = math.sin((pan + 1) * math.pi / 4)
    buf[0, i:i + seg.size] += seg * lg
    buf[1, i:i + seg.size] += seg * rg


def bgm():
    """16 bars @ 100 BPM = 38.4 s seamless loop. Renders 17 bars and
    replaces bar 1 with bar 17 (bar 17 == bar 1 + bar 16's decay
    tails), which is exactly what a real loop plays at the join."""
    print("BGM:")
    beat, bar = 0.6, 2.4
    bars_n = 17
    total = int(bar * SR2) * bars_n
    mix = np.zeros((2, total))
    harp = np.zeros((2, total))
    prog = [("Dm", 50, [50, 53, 57]), ("Dm", 50, [50, 53, 57]),
            ("Bb", 46, [46, 50, 53]), ("A", 45, [45, 49, 52]),
            ("Dm", 50, [50, 53, 57]), ("Dm", 50, [50, 53, 57]),
            ("Gm", 43, [43, 47, 50]), ("A", 45, [45, 49, 52])]
    arp_pat = [0, 2, 1, 3, 2, 3, 1, 2]
    for b in range(bars_n):
        name, root, chord = prog[b % 8]
        t0 = b * bar
        pool = chord + [chord[0] + 12]
        for s in range(8):
            note = pool[arp_pat[s]] + (12 if (b % 2 == 1 and s in (3, 7)) else 0)
            add_st(harp, pluck_st(pluck_dur := 0.34, note, 0.15, tau=0.13),
                   t0 + s * 0.3, pan=(-0.3 if s % 2 == 0 else 0.3))
        # Organ: sustained chord + pedal root, slight overlap.
        for m in chord + [chord[0] + 12]:
            n = int((bar + 0.3) * SR2)
            t = np.arange(n) / SR2
            env = np.minimum(1.0, t / 0.14) * np.exp(-np.maximum(0.0, t - bar) / 0.12)
            seg = (np.sin(2 * np.pi * mf(m) * t) + 0.4 * np.sin(4 * np.pi * mf(m) * t)) * env * 0.038
            add_st(mix, seg, t0, pan=0.0)
        n = int((bar + 0.3) * SR2)
        t = np.arange(n) / SR2
        env = np.minimum(1.0, t / 0.14) * np.exp(-np.maximum(0.0, t - bar) / 0.12)
        add_st(mix, np.sin(2 * np.pi * mf(root - 12) * t) * env * 0.06, t0)
        # Bass: bouncy staccato roots.
        for bi, off in enumerate([0, 0, 7, 0]):
            note = root - 12 + off + (12 if (bi == 3 and b % 2 == 1) else 0)
            add_st(mix, pluck_st(0.3, note, 0.20, tau=0.10), t0 + bi * beat, pan=0.0)
        # Timpani on the bar head (+ phrase-end beat 4).
        for at, g in [(t0, 0.5)] + ([(t0 + 3 * beat, 0.32)] if b % 4 == 3 else []):
            n = int(0.7 * SR2)
            t = np.arange(n) / SR2
            f = mf(root - 24)
            ph = 2 * np.pi * f * (1.25 * t - 0.25 * t * t / (2 * 0.7))
            seg = np.sin(ph) * np.exp(-t / 0.22) * g
            add_st(mix, seg, at)
        # Woodblock toks on beats 2 & 4.
        for bi in (1, 3):
            add_st(mix, pluck_st(0.07, 86, 0.05, tau=0.025), t0 + bi * beat, pan=0.1)
        # Distant belfry bell on phrase heads.
        if b % 8 == 0:
            for ratio, g, tau in [(0.5, 0.5, 2.6), (1.0, 1.0, 2.0), (1.19, 0.6, 1.5),
                                  (1.5, 0.4, 1.1), (2.0, 0.45, 0.8), (2.66, 0.2, 0.5)]:
                n = int(3.2 * SR2)
                t = np.arange(n) / SR2
                seg = np.sin(2 * np.pi * mf(74) * ratio * t) * np.exp(-t / tau) * 0.045 * g
                add_st(mix, seg, t0, pan=-0.15)
    # Dotted-8th feedback echo on the harp bus (block-exact).
    d = int(0.45 * SR2)
    echo = harp.copy()
    for start in range(d, total, d):
        end = min(start + d, total)
        echo[:, start:end] += 0.28 * echo[:, start - d:end - d]
    mix += harp + echo * 0.35
    bar_len = int(bar * SR2)
    loop = mix[:, :bar_len * 16].copy()
    loop[:, :bar_len] = mix[:, bar_len * 16:bar_len * 17]
    loop = np.tanh(loop * 1.15)
    loop /= np.max(np.abs(loop)) / 0.88
    wav = "/tmp/bgm_stage1.wav"
    data = (np.clip(loop, -1, 1) * 32767).astype("<i2")
    inter = np.empty((data.shape[1], 2), dtype="<i2")
    inter[:, 0] = data[0]
    inter[:, 1] = data[1]
    with open(wav, "wb") as f:
        f.write(b"RIFF" + (36 + inter.nbytes).to_bytes(4, "little") + b"WAVEfmt ")
        f.write((16).to_bytes(4, "little") + (1).to_bytes(2, "little")
                + (2).to_bytes(2, "little") + SR2.to_bytes(4, "little")
                + (SR2 * 4).to_bytes(4, "little") + (4).to_bytes(2, "little")
                + (16).to_bytes(2, "little") + b"data" + inter.nbytes.to_bytes(4, "little"))
        f.write(inter.tobytes())
    ogg = os.path.join(OUT, "bgm_stage1.ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav,
                    "-c:a", "libvorbis", "-q:a", "4", ogg], check=True)
    os.remove(wav)
    print(f"  bgm_stage1.ogg  {os.path.getsize(ogg)} B  {loop.shape[1] / SR2:.1f}s")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    sfx()
    bgm()
