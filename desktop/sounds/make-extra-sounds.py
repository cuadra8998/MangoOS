#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The MangoOS sound theme's sounds for macOS's functions.

Each is made to sound like macOS Tahoe's: the same kind of sound, at the
same pitches, with the same length and loudness envelope (measured in 10 ms
steps) and the same spectrum. They are synthesized here from scratch: notes
built from many overtones that each fade on their own, sung by two slightly
detuned voices; crumples and rattles built from thousands of tiny resonant
crackles; clicks from ringing parts; air from turbulent noise. All in
stereo, in a short room. No Apple audio is used or sampled. Original work,
GPL-3.0-or-later like the rest of the theme.

Standard library only, plus ffmpeg for the room and the Ogg Vorbis files.
Run from anywhere: python3 make-extra-sounds.py [NAME...]
"""
import array, math, os, random, subprocess, sys, tempfile, wave, zlib

SR = 48000
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "MangoOS", "stereo")
TAU = 2 * math.pi


def db(x):
    return 10 ** (x / 20)


# ---- Envelopes: callables of time (s from the sound's start) -> amplitude ----

class Env:
    """Loudness through points (t, dB): a smooth monotone curve through them
    (in dB), silent before the first point and after the last."""

    def __init__(self, *points):
        self.p = [(float(t), float(d)) for t, d in points]
        self.start, self.end = self.p[0][0], self.p[-1][0]
        t = [q[0] for q in self.p]
        d = [q[1] for q in self.p]
        n = len(t)
        h = [t[i + 1] - t[i] for i in range(n - 1)]
        s = [(d[i + 1] - d[i]) / h[i] for i in range(n - 1)]
        m = [0.0] * n                       # Fritsch-Carlson slopes: no overshoot
        if n > 1:
            m[0], m[-1] = s[0], s[-1]
        for i in range(1, n - 1):
            m[i] = 0.0 if s[i - 1] * s[i] <= 0 else 3 * (h[i - 1] + h[i]) / ((2 * h[i] + h[i - 1]) / s[i - 1] + (h[i] + 2 * h[i - 1]) / s[i])
        self.t, self.d, self.h, self.m = t, d, h, m

    def __call__(self, x):
        t = self.t
        if x < t[0] or x >= t[-1]:
            return 0.0
        lo, hi = 0, len(t) - 1
        while hi - lo > 1:
            mid = (lo + hi) // 2
            if t[mid] <= x:
                lo = mid
            else:
                hi = mid
        h = self.h[lo]
        u = (x - t[lo]) / h
        h00 = (1 + 2 * u) * (1 - u) ** 2
        h10 = u * (1 - u) ** 2
        h01 = u * u * (3 - 2 * u)
        h11 = u * u * (u - 1)
        return db(h00 * self.d[lo] + h10 * h * self.m[lo] + h01 * self.d[lo + 1] + h11 * h * self.m[lo + 1])

    def at(self, dt, dg=0.0):
        """The same curve, dt s later and dg dB louder."""
        return Env(*[(t + dt, d + dg) for t, d in self.p])


class Fn:
    """amplitude = fn(t - start) between start and end."""

    def __init__(self, start, end, fn):
        self.start, self.end, self.fn = start, end, fn

    def __call__(self, x):
        return self.fn(x - self.start) if self.start <= x < self.end else 0.0


def strike(t0, attack=0.002, k=30.0, level=0.0, hold=0.0, end=None):
    """A struck note: a quick rise, an optional hold, then an exponential fall."""
    g = db(level)
    end = end if end is not None else t0 + attack + hold + 9.0 / k
    def f(u):
        if u < attack:
            return g * math.sin(0.5 * math.pi * u / attack) ** 2
        return g * math.exp(-k * max(0.0, u - attack - hold))
    return Fn(t0, end, f)


# ---- Filters -------------------------------------------------------------------

class Biquad:
    """RBJ cookbook filters: lp, hp, bp (constant peak), peak (gain dB)."""

    def __init__(self, kind, f, q=0.707, gain=0.0):
        self.kind, self.q, self.gain = kind, q, gain
        self.z1 = self.z2 = 0.0
        self.set(f)

    def set(self, f):
        w = TAU * min(f, SR * 0.45) / SR
        c, s = math.cos(w), math.sin(w)
        a = s / (2 * self.q)
        k = self.kind
        if k == "lp":
            b0, b1, b2, a0, a1, a2 = (1 - c) / 2, 1 - c, (1 - c) / 2, 1 + a, -2 * c, 1 - a
        elif k == "hp":
            b0, b1, b2, a0, a1, a2 = (1 + c) / 2, -(1 + c), (1 + c) / 2, 1 + a, -2 * c, 1 - a
        elif k == "bp":
            b0, b1, b2, a0, a1, a2 = a, 0.0, -a, 1 + a, -2 * c, 1 - a
        else:  # peak
            A = 10 ** (self.gain / 40)
            b0, b1, b2, a0, a1, a2 = 1 + a * A, -2 * c, 1 - a * A, 1 + a / A, -2 * c, 1 - a / A
        self.b = (b0 / a0, b1 / a0, b2 / a0)
        self.a = (a1 / a0, a2 / a0)

    def run(self, x):
        b0, b1, b2 = self.b
        a1, a2 = self.a
        z1, z2 = self.z1, self.z2
        out = [0.0] * len(x)
        for i, v in enumerate(x):
            y = b0 * v + z1
            z1 = b1 * v - a1 * y + z2
            z2 = b2 * v - a2 * y
            out[i] = y
        self.z1, self.z2 = z1, z2
        return out


def chain(x, filters):
    for f in filters:
        x = f.run(x)
    return x


# ---- A sound: stereo buffers and the ways to fill them ---------------------------

def seed_of(*parts):
    """A fixed seed from these values, the same on every run."""
    return zlib.crc32(repr(parts).encode())


def pan_gains(p):
    a = (max(-1.0, min(1.0, p)) + 1) * math.pi / 4
    return math.cos(a) * math.sqrt(2), math.sin(a) * math.sqrt(2)


class Sound:
    def __init__(self, name, dur, room=0.0, rt=0.35, eq=None):
        self.name, self.dur, self.room, self.rt, self.eq = name, dur, room, rt, eq
        self.n = int(dur * SR)
        self.L = [0.0] * self.n
        self.R = [0.0] * self.n

    def span(self, env):
        a = max(0, int(env.start * SR))
        b = min(self.n, int(math.ceil(env.end * SR)))
        return a, b

    def curve(self, env, a, b, step=16):
        vals = [env((a + i) / SR) for i in range(0, b - a + step + 1, step)]
        out = [0.0] * (b - a)
        for i in range(b - a):
            j, r = divmod(i, step)
            out[i] = vals[j] + (vals[j + 1] - vals[j]) * r / step
        return out

    def add(self, a, buf, pan=0.0, gain=1.0):
        gl, gr = pan_gains(pan)
        gl *= gain
        gr *= gain
        L, R = self.L, self.R
        for i, v in enumerate(buf):
            j = a + i
            if j >= self.n:
                break
            L[j] += v * gl
            R[j] += v * gr

    def tone(self, f, env, level=0.0, pan=0.0, timbre=((1, 1.0, 0.0),), voices=1, cents=3.0, glide=None, seed=0):
        """A note at f Hz under env: partials (ratio, amplitude, extra decay
        per second), sung by `voices` voices spread over +-cents and a
        little across the stereo field (voices beat, so one unless the sound
        wavers anyway). glide(u) multiplies the frequency
        u s after the note starts."""
        a, b = self.span(env)
        if b <= a:
            return
        amp = self.curve(env, a, b)
        rng = random.Random(seed_of(self.name, f, env.start, seed))
        t0 = env.start
        for v in range(voices):
            off = 0.0 if voices == 1 else cents * (2 * v / (voices - 1) - 1)
            vpan = pan + (0.0 if voices == 1 else 0.22 * (2 * v / (voices - 1) - 1))
            g = db(level) / voices
            for ratio, pa, k in timbre:
                fr = f * ratio * 2 ** (off / 1200)
                if fr >= SR * 0.45:
                    continue
                ph = rng.random() * TAU if ratio != 1 else 0.0
                w = TAU * fr / SR
                buf = [0.0] * (b - a)
                for i in range(b - a):
                    u = (a + i) / SR - t0
                    if glide:
                        ph += w * glide(u)
                    else:
                        ph += w
                    e = amp[i] * (math.exp(-k * max(u, 0.0)) if k else 1.0)
                    buf[i] = e * math.sin(ph)
                self.add(a, buf, vpan, g * pa)

    def noise(self, env, level=0.0, filters=lambda: [], width=0.6, sweep=None, flutter=0.0, seed=0):
        """Noise under env through fresh filters per channel; width mixes in
        independent noise per side. sweep(u) retunes the first filter;
        flutter adds slow turbulence."""
        a, b = self.span(env)
        if b <= a:
            return
        amp = self.curve(env, a, b)
        rng = random.Random(seed_of(self.name, env.start, seed))
        n = b - a
        common = [rng.uniform(-1, 1) for _ in range(n)]
        turb = None
        if flutter:
            slow = Biquad("lp", 35, 0.7)
            raw = slow.run([rng.uniform(-1, 1) for _ in range(n)])
            peak = max(abs(v) for v in raw) or 1
            turb = [1 + flutter * v / peak for v in raw]
        for side, p in ((0, -1.0), (1, 1.0)):
            own = [rng.uniform(-1, 1) for _ in range(n)]
            x = [(1 - width) * c + width * o for c, o in zip(common, own)]
            fl = filters()
            if sweep and fl:
                first, rest = fl[0], fl[1:]
                y = []
                for s in range(0, n, 64):
                    first.set(sweep((a + s) / SR - env.start))
                    y += first.run(x[s:s + 64])
                x = chain(y, rest)
            else:
                x = chain(x, fl)
            buf = [x[i] * amp[i] * (turb[i] if turb else 1.0) for i in range(n)]
            self.add(a, buf, p, db(level) * 0.7)

    def crackle(self, t0, t1, rate, env, freq, decay=(0.0005, 0.0025), spread=0.7, level=0.0, seed=0):
        """Crumpling: tiny resonant crackles (a ringing grain each) at rate(t)
        per second, loud as env(t), pitched by freq(t, rng)."""
        rng = random.Random(seed_of(self.name, t0, seed))
        t = t0
        g = db(level)
        while True:
            r = rate(t)
            t += rng.expovariate(max(r, 1.0))
            if t >= t1:
                break
            e = env(t)
            if r < 1 or e <= 0:
                continue
            amp = g * e * math.exp(rng.gauss(0, 0.7)) / math.sqrt(max(r, 1.0) / 1000)
            f = freq(t, rng)
            tau = rng.uniform(*decay)
            m = int(tau * 7 * SR)
            ph = rng.random() * TAU
            w = TAU * f / SR
            buf = [amp * math.exp(-i / (tau * SR)) * math.sin(ph + w * i) for i in range(m)]
            self.add(int(t * SR), buf, rng.uniform(-spread, spread))

    def click(self, t, level=0.0, modes=((2000, 0.006, 1.0),), pan=0.0, snap=0.5, seed=0):
        """A mechanical click: ringing parts (f, decay s, amplitude) set off
        at once, with a short snap of noise."""
        rng = random.Random(seed_of(self.name, t, seed))
        g = db(level)
        m = int(max(d for _, d, _ in modes) * 7 * SR)
        buf = [0.0] * m
        for f, d, amp in modes:
            ph = rng.random() * TAU
            w = TAU * f * (1 + rng.uniform(-0.01, 0.01)) / SR
            for i in range(m):
                buf[i] += amp * math.exp(-i / (d * SR)) * math.sin(ph + w * i)
        for i in range(min(m, int(0.0015 * SR))):
            buf[i] += snap * rng.uniform(-1, 1) * (1 - i / (0.0015 * SR))
        self.add(int(t * SR), buf, pan, g * 0.5)

    def tick(self, t, level=-30.0, f=6000, pan=0.0):
        """The tiny transient at a note's start."""
        self.click(t, level, ((f, 0.0012, 1.0), (f * 1.6, 0.0008, 0.5)), pan, snap=0.3)


# ---- Rendering: the room, the level, the file ---------------------------------------

def write_wav(path, L, R):
    a = array.array("i")
    for l, r in zip(L, R):
        a.append(int(max(-1.0, min(1.0, l)) * 2147483000))
        a.append(int(max(-1.0, min(1.0, r)) * 2147483000))
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(4)
        w.setframerate(SR)
        w.writeframes(a.tobytes())


def read_wav(path):
    with wave.open(path) as w:
        a = array.array("i", w.readframes(w.getnframes()))
    return [v / 2147483648 for v in a[0::2]], [v / 2147483648 for v in a[1::2]]


def room_ir(path, rt):
    """A small bright room: a few early reflections, then a diffuse tail that
    darkens as it dies away; decorrelated left and right."""
    rng = random.Random(7)
    n = int(rt * 1.3 * SR)
    chans = []
    for side in range(2):
        x = [0.0] * n
        lp = 0.0
        for i in range(n):
            t = i / SR
            cut = 0.75 - 0.6 * min(t / rt, 1)        # one-pole: brighter early
            lp += cut * (rng.uniform(-1, 1) - lp)
            x[i] = lp * math.exp(-6.9 * t / rt) * min(t / 0.004, 1)
        for d, g in ((0.0071, 0.5), (0.0113, 0.4), (0.0173, 0.3), (0.0231, 0.25)):
            j = int((d + side * 0.0009) * SR)
            x[j] += g * (1 if rng.random() > 0.5 else -1)
        e = math.sqrt(sum(v * v for v in x)) or 1
        chans.append([v / e for v in x])
    write_wav(path, chans[0], chans[1])


def loudness(L, R):
    """The loudest 10 ms (RMS of the mono mix), in dB."""
    hop = SR // 100
    best = 1e-9
    for s in range(0, len(L) - hop, hop):
        e = sum(((L[i] + R[i]) / 2) ** 2 for i in range(s, s + hop)) / hop
        best = max(best, e)
    return 10 * math.log10(best)


def render(snd, target):
    """Room, then level the loudest 10 ms to `target` dB, then Vorbis."""
    tmp = tempfile.mkdtemp(prefix="mangoos-snd-")
    dry, ir, wet = (os.path.join(tmp, n) for n in ("dry.wav", "ir.wav", "wet.wav"))
    fade = int(0.012 * SR)
    for i in range(fade):                                   # no click at the end
        g = i / fade
        snd.L[snd.n - 1 - i] *= g
        snd.R[snd.n - 1 - i] *= g
    peak = max(max(abs(v) for v in snd.L), max(abs(v) for v in snd.R)) or 1
    pad = int(snd.rt * 0.6 * SR) if snd.room else 0
    write_wav(dry, [v / peak * 0.25 for v in snd.L] + [0.0] * pad, [v / peak * 0.25 for v in snd.R] + [0.0] * pad)
    eq = "anull"
    if snd.eq:      # per-octave gains (dB) at 125, 375, 750 ... 12000 and 20000 Hz
        f = (125, 375, 750, 1500, 3000, 6000, 12000, 20000)
        pts = [(0, snd.eq[0])] + list(zip(f, snd.eq)) + [(24000, snd.eq[-1])]
        eq = "firequalizer=zero_phase=on:gain_entry='" + ";".join(f"entry({a},{g})" for a, g in pts) + "'"
    if snd.room:
        room_ir(ir, snd.rt)
        graph = (f"[0:a]{eq},asplit[d][x];[x][1:a]afir=dry=1:wet=1:gtype=none:irnorm=-1[r];"
                 f"[d][r]amix=inputs=2:weights='1 {snd.room}':normalize=0")
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", dry, "-i", ir, "-filter_complex", graph, "-c:a", "pcm_s32le", wet], check=True)
    else:
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", dry, "-af", eq, "-c:a", "pcm_s32le", wet], check=True)
    L, R = read_wav(wet)
    # Trim the room's tail where it falls below -70 dB of the peak.
    top = max(max(abs(v) for v in L), max(abs(v) for v in R)) or 1
    end = len(L)
    while end > snd.n and max(abs(L[end - 1]), abs(R[end - 1])) < top * db(-70):
        end -= 1
    L, R = L[:end], R[:end]
    g = db(target - loudness(L, R))
    L = [v * g for v in L]
    R = [v * g for v in R]
    peak = max(max(abs(v) for v in L), max(abs(v) for v in R))
    if peak > db(-1):                                       # never clip
        s = db(-1) / peak
        L = [v * s for v in L]
        R = [v * s for v in R]
    tail = int(0.01 * SR)
    for i in range(min(tail, len(L))):
        L[-1 - i] *= i / tail
        R[-1 - i] *= i / tail
    write_wav(dry, L, R)
    out = getattr(snd, "out", None) or os.path.join(OUT, snd.name + ".oga")
    codec = ["-c:a", "pcm_s16le"] if out.endswith(".wav") else ["-c:a", "libvorbis", "-q:a", "8"]
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", dry] + codec + [out], check=True)
    for f in os.listdir(tmp):
        os.remove(os.path.join(tmp, f))
    os.rmdir(tmp)
    print(f"  {snd.name:28s} {len(L) / SR:.2f} s, peak {20 * math.log10(max(peak, 1e-9) * (s if peak > db(-1) else 1)):.1f} dB")


# ---- Timbres -----------------------------------------------------------------------

PURE = ((1, 1.0, 0), (2, 0.012, 20), (3, 0.006, 35))           # a sine, just warm
SOFT = ((1, 1.0, 0), (2, 0.05, 18), (3, 0.025, 30), (4, 0.01, 45))
GLASS = ((1, 1.0, 0), (2.76, 0.12, 25), (5.4, 0.05, 45), (8.93, 0.02, 70))
MALLET = ((1, 1.0, 0), (3.93, 0.2, 40), (9.6, 0.06, 90))
PLUCKED = ((1, 1.0, 0), (2, 0.35, 12), (3, 0.18, 22), (4, 0.09, 35), (5, 0.05, 50))


def log_freq(lo, hi):
    return lambda t, rng: lo * (hi / lo) ** rng.random()


# ---- The sounds ----------------------------------------------------------------------
# Target levels: Tahoe's loudest 10 ms as measured, +3 dB.

SOUNDS = {}


def sound(target):
    def reg(fn):
        SOUNDS[fn.__name__.replace("_", "-")] = (fn, target)
        return fn
    return reg


@sound(-10)
def mangoos_recording_start(name):
    # Tahoe's dictation start: one pure C5, fading faster as it goes.
    s = Sound(name, 0.4)
    s.tone(524, Fn(0, 0.38, lambda u: min(u / 0.008, 1) * math.exp(-11.5 * u - 27.6 * u * u)), timbre=((1, 1, 0), (2, 0.012, 10), (4, 0.009, 0)))
    s.tick(0, -34, 5200)
    return s


@sound(-9)
def mangoos_recording_stop(name):
    # Tahoe's dictation end: one pure G5, fading faster as it goes.
    s = Sound(name, 0.4)
    s.tone(784, Fn(0, 0.38, lambda u: min(u / 0.008, 1) * math.exp(-12 * u - 30 * u * u)), timbre=((1, 1, 0), (2, 0.01, 10), (4, 0.007, 0)))
    s.tick(0, -34, 6200)
    return s


@sound(-10)
def mangoos_localdrop_invite(name):
    # AirDrop's: four blips on one note (934 Hz), 115 ms apart, softer each time.
    s = Sound(name, 0.55)
    for i, (t, lvl, hold, k) in enumerate(((0, 0, 0.065, 69), (0.113, -1.9, 0.055, 69), (0.228, -4.4, 0.06, 69), (0.343, -8.9, 0.1, 75))):
        s.tone(934, strike(t, 0.005, k, lvl, hold, end=(t + 0.113 if i < 3 else 0.55)), timbre=((1, 1, 0), (2, 0.018, 0), (3, 0.006, 0)), pan=(-0.08, 0.08, -0.05, 0.05)[i])
        s.tick(t, lvl - 32, 7000)
    return s


@sound(-10)
def message_new_email(name):
    # Tahoe's "Email Received": a plucked F#4 handing over to the F#5 above,
    # which holds and rings out.
    s = Sound(name, 0.8)
    s.tone(736, Fn(0, 0.8, lambda u: min(u / 0.08, 1) ** 1.5 * math.exp(-8.5 * max(u - 0.18, 0))), timbre=((1, 1, 0), (2, 0.056, 3), (3, 0.14, 2), (5, 0.013, 6)))
    s.tone(368, Fn(0, 0.8, lambda u: min(u / 0.02, 1) * (0.8 * math.exp(-30 * u) + 0.2 * math.exp(-6 * u))), level=5, timbre=((1, 1, 0), (3, 0.35, 10), (5, 0.35, 20), (8, 0.15, 30)))
    s.tick(0, -30, 4500)
    return s


@sound(-10)
def power_plug(name):
    # Tahoe's "Charging": a soft A5 that peaks at 70 ms, then the A4 below
    # swells in, holds and rings out.
    s = Sound(name, 0.68)
    s.tone(880, Fn(0, 0.5, lambda u: (u / 0.07) ** 2 * math.exp(2 * (1 - u / 0.07)) if u < 0.07 else math.exp(-15 * (u - 0.07))), timbre=SOFT)
    s.tone(440, Env((0.05, -40), (0.12, -16), (0.16, -6), (0.19, 0), (0.25, 0), (0.29, -6), (0.34, -13), (0.40, -17), (0.55, -25), (0.6, -32), (0.66, -60)), level=-3.4, timbre=SOFT)
    return s


@sound(-13)
def mangoos_file_copy(name):
    # Tahoe's "File Copy / Move": a 40 ms rush of air into a low E over C that
    # swells, steps down at 0.25 s and 0.45 s and fades.
    s = Sound(name, 0.88)
    s.noise(Env((0, -30), (0.03, -15), (0.045, -13), (0.055, -45)), level=22, filters=lambda: [Biquad("bp", 700, 0.45), Biquad("lp", 9000), Biquad("lp", 14000)],
            sweep=lambda u: 900 + 4000 * u / 0.05, width=0.8)
    main = Env((0.04, -3), (0.05, -3), (0.07, -7), (0.09, -6), (0.19, 0), (0.23, 0), (0.27, -7), (0.41, -9), (0.47, -18), (0.66, -19), (0.69, -29), (0.83, -35), (0.87, -70))
    s.tone(329.6, main, timbre=((1, 1, 0), (2, 0.02, 4), (3, 0.06, 2), (5, 0.018, 6)))
    s.tone(130.8, Fn(0.04, 0.87, lambda u: main(u + 0.04) * math.exp(-2.3 * max(u - 0.11, 0) - 6 * max(u - 0.36, 0))), level=-4, timbre=SOFT)
    return s


def shutter_part(s, t, level):
    s.click(t, level, ((1950, 0.012, 1.0), (1870, 0.010, 0.7), (2400, 0.007, 0.5), (700, 0.008, 0.45), (4400, 0.005, 0.2), (6600, 0.0035, 0.2), (9300, 0.0025, 0.2), (1270, 0.008, 0.35)), snap=0.8)


@sound(-14)
def screen_capture(name):
    # Tahoe's shutter: a click with a short buzz after it, a second (loudest)
    # click, a spring rattle that grows for 0.15 s, the last click, a fall.
    s = Sound(name, 0.48, room=0.05, rt=0.3, eq=(4, 2, 8, 3, 0, -5, 6, 0))
    shutter_part(s, 0.0, -1)
    shutter_part(s, 0.04, -9)
    shutter_part(s, 0.07, -11)
    shutter_part(s, 0.08, 1)
    shutter_part(s, 0.29, -1)
    buzz = Env((0.004, -14), (0.012, -8), (0.03, -7), (0.07, -14), (0.075, -30), (0.085, -8), (0.1, -13), (0.13, -25), (0.14, -17), (0.2, -13), (0.25, -10), (0.27, -15), (0.29, -9), (0.31, -15), (0.33, -22), (0.38, -40), (0.47, -46), (0.48, -70))
    s.crackle(0.0, 0.48, lambda t: 1400, buzz, lambda t, r: (1900 if r.random() < 0.75 else 4400) * r.uniform(0.92, 1.08) if r.random() < 0.7 else r.uniform(600, 9000), decay=(0.0008, 0.003), spread=0.3, level=-4)
    return s


def crumple_freq(bright):
    def f(t, rng):
        b = bright(t)
        lo, hi = 250 + 900 * b, 3000 + 6000 * b
        return lo * (hi / lo) ** (rng.random() ** (1.3 - 0.6 * b))
    return f


@sound(-12)
def mangoos_move_to_trash(name):
    # Tahoe's "File Trash": a crinkle that holds 60 ms, drops, crackles once
    # more at 0.18 s and trails off, over a soft papery thud.
    s = Sound(name, 0.31, room=0.05, rt=0.25, eq=(12, 7, 4, -6, -5, -4, 3, -40))
    env = Env((0, -1), (0.01, -5), (0.06, -5), (0.07, -16), (0.15, -31), (0.16, -30), (0.175, -21), (0.195, -27), (0.24, -36), (0.31, -42))
    s.crackle(0, 0.31, lambda t: 2600 if t < 0.07 else 900, env, crumple_freq(lambda t: 0.8 if t < 0.09 else 0.35), level=0)
    s.noise(env.at(0, -12), filters=lambda: [Biquad("bp", 3500, 0.5)], width=0.9)
    for f, k, lvl in ((351, 30, -9), (160, 26, -16), (518, 34, -14)):
        s.tone(f, strike(0, 0.002, k, lvl), timbre=PURE, voices=1)
    return s


@sound(-13)
def trash_empty(name):
    # Tahoe's "Empty Trash": a crumple that swells for 0.1 s and falls to a
    # steady rustle, stopping short at 0.45 s; bright, dark, then brighter.
    s = Sound(name, 0.47, room=0.05, rt=0.25, eq=(14, 11, 7, -1, -5, -6, 6, -40))
    env = Env((0, -20), (0.09, 0), (0.11, 0), (0.2, -14), (0.31, -28), (0.44, -27), (0.452, -70))
    bright = Env((0, 0), (0.05, 0), (0.12, -14), (0.3, -4), (0.47, -4))
    s.crackle(0, 0.452, lambda t: 2200, env, crumple_freq(lambda t: bright(t)), level=0, spread=0.85)
    s.noise(env.at(0, -14), filters=lambda: [Biquad("bp", 1200, 0.4)], width=0.9)
    return s


@sound(-10)
def mangoos_dock_poof(name):
    # Tahoe's "Remove from Dock": a fluttering puff of air around 650 Hz that
    # sinks a little as it dies away.
    s = Sound(name, 0.33, eq=(0, 1, 1, -4, -6, -3, 0, 0))
    env = Env((0, -16), (0.01, -5), (0.04, 0), (0.07, -1), (0.1, -5), (0.14, -12), (0.2, -22), (0.23, -30), (0.28, -34), (0.3, -50), (0.33, -75))
    s.noise(env, filters=lambda: [Biquad("bp", 640, 1.1), Biquad("lp", 1900), Biquad("hp", 220)],
            sweep=lambda u: 680 - 160 * min(u / 0.3, 1), width=0.7, flutter=0.45)
    return s


@sound(-8)
def audio_volume_change(name):
    # The volume pop: a drop of water, a quick falling plink.
    s = Sound(name, 0.14)
    s.tone(1100, strike(0, 0.002, 55, 0, end=0.14), timbre=((1, 1, 0), (2, 0.08, 40), (3, 0.03, 60)), glide=lambda u: 1 - 4.5 * min(u, 0.12), voices=1)
    s.tick(0, -28, 5000)
    return s


@sound(-9)
def device_added(name):
    # A disk appears: a small plink up.
    s = Sound(name, 0.32)
    s.tone(1760, strike(0, 0.002, 16), timbre=((1, 1, 0), (2.01, 0.35, 8), (3.02, 0.12, 16), (4.1, 0.04, 30)))
    s.tick(0, -30, 7000)
    return s


@sound(-9)
def device_removed(name):
    # A disk goes away: a small plink down.
    s = Sound(name, 0.32)
    s.tone(1318.5, strike(0, 0.002, 16), timbre=((1, 1, 0), (2.01, 0.35, 8), (3.02, 0.12, 16), (4.1, 0.04, 30)))
    s.tick(0, -30, 6000)
    return s


@sound(-9)
def mangoos_alert_tink(name):
    # Tink: a tiny tap on metal (MangoOS's first default alert).
    s = Sound(name, 0.34)
    for f, k, lvl in ((2637, 26, 0), (4181, 38, -4.4), (6893, 60, -11), (9420, 80, -20)):
        s.tone(f, strike(0, 0.0015, k, lvl), timbre=PURE, cents=2)
    s.click(0, -12, ((8000, 0.001, 1.0), (11000, 0.0007, 0.6)), snap=0.6)
    return s


# ---- Tahoe's alert sounds ----

@sound(-5)
def mangoos_alert_boop(name):
    # Boop: a 20 ms F5 blip.
    s = Sound(name, 0.07)
    s.tone(699, Env((0, -8), (0.002, 0), (0.01, -1), (0.02, -12), (0.03, -31), (0.04, -50), (0.05, -75)), timbre=PURE)
    return s


@sound(-10)
def mangoos_alert_breeze(name):
    # Breeze: a G4 that rings, a D5 swelling under it into a B4; the B4 and
    # D5 linger quietly as the G4 fades.
    s = Sound(name, 0.92)
    s.tone(390, Env((0, -22), (0.01, -12), (0.02, -5), (0.03, -2), (0.05, 0), (0.1, -1), (0.14, -6), (0.2, -16), (0.24, -17), (0.28, -15), (0.33, -15), (0.4, -21), (0.55, -26), (0.66, -27), (0.87, -39), (0.92, -70)), timbre=SOFT)
    s.tone(594, Env((0.06, -40), (0.13, -10), (0.15, -30), (0.17, -36), (0.35, -36), (0.42, -38), (0.45, -34), (0.51, -34), (0.55, -42), (0.92, -64)), timbre=SOFT, pan=0.15)
    s.tone(497, Env((0.145, -30), (0.16, -6), (0.2, -9), (0.22, -13), (0.25, -28), (0.4, -28), (0.55, -35), (0.92, -58)), timbre=SOFT, pan=-0.15)
    return s


@sound(-6)
def mangoos_alert_bubble(name):
    # Bubble: pops, high and low by turns, each quieter, the high ones
    # sliding down a little.
    s = Sound(name, 0.26)
    for t, f, lvl, slide, p in ((0, 669, 0, 0.12, 0.1), (0, 495, -3, 0, -0.1), (0.06, 685, -4.4, 0.18, 0.15), (0.092, 499, -9, 0, -0.15),
                                (0.132, 690, -15, 0.14, 0.15), (0.172, 495, -30, 0, -0.1), (0.202, 690, -30, 0.12, 0.1)):
        s.tone(f, strike(t, 0.002, 120, lvl, end=min(t + 0.07, 0.26)), timbre=((1, 1, 0), (2, 0.04, 80)), pan=p, voices=1,
               glide=(lambda u, sl=slide: 1 - sl * min(u / 0.04, 1)))
    return s


@sound(-11)
def mangoos_alert_crystal(name):
    # Crystal: a G4 with glassy high partials that sparkle and fade, one of
    # them shimmering at 5 Hz.
    s = Sound(name, 0.78)
    env = Env((0, -12), (0.01, -8), (0.03, -4), (0.05, -1), (0.06, 0), (0.11, -1), (0.15, -4), (0.19, -9), (0.25, -13), (0.3, -13), (0.37, -18), (0.46, -19), (0.5, -24), (0.6, -29), (0.65, -34), (0.72, -38), (0.78, -70))
    s.tone(392, env, timbre=PURE)
    for f, lvl in ((3136, -15.4), (3141, -15.4), (2346, -18.4)):
        s.tone(f, env, level=lvl, timbre=PURE, voices=1, pan=0.2 if f > 3000 else -0.2)
    for f, k, lvl, p in ((10990, 60, 1.6, 0.3), (2343, 50, -4.4, -0.25), (5862, 40, -6, 0.2), (14660, 25, -12, -0.3), (7812, 5, -24, 0.1)):
        s.tone(f, Fn(0, 0.78, lambda u, k=k: min(u / 0.025, 1) * math.exp(-k * u)), level=lvl, timbre=PURE, voices=1, pan=p)
    return s


@sound(-9)
def mangoos_alert_funky(name):
    # Funky: three plucked bass notes, 158, 320 and 400 Hz, each with a
    # bright edge two octaves up, cut off at 0.26 s.
    s = Sound(name, 0.46)
    edge = lambda t0, k: Fn(t0, 0.46, lambda u: math.exp(-k * u))
    s.tone(158, Env((0, -3), (0.003, 0), (0.03, -5), (0.06, -6), (0.08, -9), (0.11, -17), (0.15, -40), (0.16, -75)), timbre=((1, 1, 0), (4.03, 1.4, 60), (2.43, 0.2, 60), (2, 0.1, 30)))
    s.tone(320, Env((0.06, -30), (0.065, -8), (0.07, 0), (0.1, -2), (0.13, -4), (0.15, -9), (0.16, -40), (0.17, -75)), timbre=((1, 1, 0), (3.97, 1.0, 77), (2, 0.08, 30)))
    s.tone(400, Env((0.15, -40), (0.157, -8), (0.17, -6), (0.21, -6), (0.23, -8), (0.25, -14), (0.26, -22), (0.27, -36), (0.4, -38), (0.46, -70)), timbre=((1, 1, 0), (4, 0.05, 77), (2.44, 0.12, 77), (2, 0.06, 30)))
    return s


@sound(-7)
def mangoos_alert_heroine(name):
    # Heroine: three soft grace notes, louder each time, into a B3 / E4 /
    # B4 / E5 chord; the low notes die first, the E5 swells once more.
    s = Sound(name, 0.76)
    for t, lvl in ((0, -23), (0.06, -17.7), (0.12, -12)):
        e = strike(t, 0.003, 30, lvl, end=t + 0.12)
        s.tone(300, e, timbre=((1, 1, 0), (2, 0.2, 0), (7.6, 0.5, 60), (7.03, 0.25, 60)))
    main = Env((0.18, -30), (0.19, -10), (0.195, 0), (0.245, -6), (0.275, -11), (0.315, -16), (0.375, -19), (0.415, -24), (0.445, -29), (0.515, -27), (0.6, -34), (0.65, -40), (0.71, -43), (0.76, -70))
    low = Fn(0.18, 0.76, lambda u: main(u + 0.18) * math.exp(-10 * max(u - 0.015, 0)))
    s.tone(247, low, timbre=SOFT, pan=-0.15)
    s.tone(320, low, level=-4.4, timbre=SOFT, pan=-0.05)
    s.tone(500, main, level=-4.4, timbre=SOFT, pan=0.1)
    s.tone(645, Env((0.185, -30), (0.195, -7), (0.265, -8), (0.315, -22), (0.415, -30), (0.475, -23), (0.515, -24), (0.6, -37), (0.71, -45), (0.76, -70)), timbre=SOFT, pan=0.2)
    return s


@sound(-7)
def mangoos_alert_jump(name):
    # Jump: a tick, a little knock, then a short boing that bends up to 507 Hz.
    s = Sound(name, 0.14)
    s.click(0, -10, ((2400, 0.0015, 1.0), (3900, 0.001, 0.7), (3100, 0.0012, 0.5)), snap=0.6)
    s.click(0.03, -2, ((1474, 0.011, 1.0), (1235, 0.009, 0.3), (2045, 0.008, 0.3), (2626, 0.006, 0.2), (381, 0.011, 0.5), (191, 0.011, 0.5)), snap=0.2)
    s.tone(507, Env((0.055, -40), (0.06, -3), (0.07, 0), (0.075, -2), (0.08, -16), (0.09, -28), (0.1, -38), (0.11, -55), (0.12, -75)), timbre=SOFT,
           glide=lambda u: 1 - 0.112 * math.exp(-u / 0.008))
    return s


@sound(-7)
def mangoos_alert_pebble(name):
    # Pebble: a stone's clack, a pause, then three falling drops (497, 240 and
    # 186 Hz) with a hiss as two of them land, the last the longest.
    s = Sound(name, 0.62)
    clack = Env((0, -1), (0.03, -3), (0.04, -7), (0.05, -14), (0.07, -26), (0.09, -40), (0.1, -75))
    for f, lvl in ((655, 0), (870, -0.9), (335, -5.2)):
        s.tone(f, clack, level=lvl, timbre=MALLET, voices=1)
    s.tone(428, Env((0.01, -30), (0.04, -5), (0.06, -10), (0.07, -16), (0.09, -30), (0.12, -45), (0.13, -75)), timbre=PURE, voices=1)
    s.tone(213, Env((0.03, -20), (0.06, -10), (0.08, -14), (0.1, -17), (0.13, -21), (0.15, -25), (0.16, -41), (0.17, -75)), timbre=PURE, voices=1)
    s.tone(497, Env((0.212, -30), (0.219, -4), (0.227, -6), (0.237, -14), (0.247, -19), (0.257, -24), (0.267, -31), (0.277, -50), (0.282, -75)), timbre=((1, 1, 0), (3.17, 0.2, 150), (4.82, 0.1, 150), (6.19, 0.05, 150)))
    s.tone(240, Env((0.274, -40), (0.282, -6), (0.292, -3), (0.302, -6), (0.312, -10), (0.322, -13), (0.332, -15), (0.342, -17), (0.357, -25), (0.372, -75)), timbre=SOFT)
    s.tone(186, Env((0.355, -30), (0.362, 0), (0.372, 0), (0.382, -3), (0.392, -6), (0.412, -10), (0.432, -11), (0.452, -14), (0.462, -17), (0.482, -22), (0.512, -31), (0.532, -36), (0.552, -42), (0.582, -55), (0.6, -75)), timbre=SOFT)
    for t, lvl in ((0.274, -18), (0.355, -24)):
        s.noise(Env((t, -40), (t + 0.003, 0), (t + 0.015, -30), (t + 0.02, -60)), level=lvl, filters=lambda: [Biquad("hp", 8000), Biquad("peak", 11500, 2, 6)])
    return s


@sound(-9)
def mangoos_alert_pluck(name):
    # Pluck: a quick pluck up from 536 to 790 Hz with a soft thud, echoing
    # three times, each further away.
    s = Sound(name, 0.4)
    s.tone(536, Env((0, -10), (0.003, -2), (0.012, -2), (0.022, -4), (0.03, -10), (0.04, -40), (0.05, -75)), level=-2, timbre=PLUCKED[:3])
    one = Env((0, -60), (0.005, -10), (0.01, 0), (0.02, -4), (0.03, -19), (0.045, -24), (0.055, -43), (0.07, -75))
    for t, lvl, p in ((0.02, 0, 0), (0.115, -14, -0.35), (0.21, -21, 0.35), (0.305, -32, -0.2)):
        s.tone(790, one.at(t), level=lvl, timbre=((1, 1, 0), (2, 0.12, 40), (3, 0.05, 60)), pan=p)
        s.tone(160, one.at(t), level=lvl - 20, timbre=PURE, voices=1, pan=p)
    s.tone(140, strike(0, 0.002, 60, -15), timbre=PURE, voices=1)
    s.tone(248, strike(0, 0.002, 60, -16), timbre=PURE, voices=1)
    return s


@sound(-8)
def mangoos_alert_sonar(name):
    # Sonar: a low ping and a higher one, then a hollow 522 Hz tone pulsing
    # four times, fading, as if from further off each time.
    s = Sound(name, 0.58, room=0.04, rt=0.4)
    s.tone(264, Env((0, -10), (0.01, -4), (0.02, -1), (0.03, -5), (0.04, -11), (0.05, -20), (0.06, -22), (0.1, -41), (0.2, -57), (0.21, -75)), timbre=PURE)
    s.tone(657, Env((0.062, -40), (0.072, -6), (0.082, 0), (0.092, -4), (0.102, -23), (0.112, -40), (0.122, -75)), timbre=PURE)
    pulse = Env((0, -40), (0.005, 0), (0.015, -3), (0.03, -5), (0.045, -8), (0.06, -12), (0.068, -16), (0.072, -60))
    hollow = ((1, 1, 0), (3, 0.32, 0), (5, 0.18, 0), (7, 0.06, 0))
    for t, lvl, p in ((0.225, -2, 0), (0.295, -3, -0.15), (0.365, -12, 0.15), (0.445, -15, -0.1)):
        e = pulse.at(t, lvl) if t < 0.4 else Env(*[(t + a, lvl + d) for a, d in ((0, -40), (0.005, 0), (0.015, -3), (0.03, -5), (0.045, -8), (0.06, -12), (0.07, -16), (0.08, -22), (0.1, -35), (0.11, -75))])
        s.tone(522, e, timbre=hollow, pan=p)
    return s


@sound(-10)
def mangoos_alert_sonumi(name):
    # Sonumi: a bright high flick, then a G5 with A#5 that holds, an E5
    # joining, dropping away at 0.21 s to a soft tail.
    s = Sound(name, 0.42)
    flick = Env((0, -10), (0.003, -7), (0.025, -9), (0.035, -13), (0.045, -23), (0.055, -38), (0.06, -75))
    for f, lvl, p in ((1560, 0, 0.1), (1313, -1.9, -0.1), (1859, -6.9, 0.2), (1106, -13, -0.2)):
        s.tone(f, flick, level=lvl, timbre=PURE, voices=1, pan=p)
    main = Env((0.05, -30), (0.06, -18), (0.065, 0), (0.115, -2), (0.165, -6), (0.195, -8), (0.205, -12), (0.215, -24), (0.225, -31), (0.315, -33), (0.385, -43), (0.42, -75))
    s.tone(784, main, timbre=SOFT)
    s.tone(931, main, level=-8, timbre=SOFT, pan=0.15)
    s.tone(656, Env((0.115, -40), (0.125, -5), (0.145, -20), (0.185, -11), (0.205, -9), (0.215, -26), (0.225, -33), (0.315, -35), (0.385, -45), (0.42, -75)), timbre=SOFT, pan=-0.15)
    return s


@sound(-9)
def mangoos_alert_submerge(name):
    # Submerge: an E5 that wobbles and hands over to the E4 below, the two
    # surging in turn as if under water.
    s = Sound(name, 0.74, room=0.04, rt=0.4)
    s.tone(324, Env((0.075, -40), (0.085, -5), (0.095, -2), (0.115, -6), (0.135, -5), (0.155, -15), (0.175, -10), (0.195, -5), (0.215, -7), (0.235, -10), (0.265, -12), (0.295, -16), (0.315, -23), (0.335, -15), (0.355, -18), (0.385, -24), (0.415, -18), (0.445, -16), (0.465, -17), (0.495, -23), (0.515, -28), (0.545, -36), (0.565, -45), (0.585, -38), (0.615, -34), (0.645, -34), (0.665, -38), (0.695, -44), (0.74, -75)), timbre=SOFT)
    s.tone(650, Env((0, -2), (0.005, 0), (0.015, -1), (0.02, -10), (0.03, -9), (0.04, -4), (0.06, -7), (0.07, -6), (0.08, -8), (0.1, -17), (0.12, -13), (0.14, -12), (0.16, -8), (0.17, -8), (0.2, -16), (0.23, -26), (0.28, -28), (0.3, -26), (0.32, -36), (0.36, -36), (0.44, -43), (0.5, -50), (0.55, -43), (0.6, -50), (0.74, -75)), timbre=SOFT)
    return s


# ---- The startup chime ----

@sound(-10)
def startup_chime(name):
    # Tahoe's startup sound: an F major chord (F1 F2 C3 F3 A3 C4, tuned a little
    # sharp, as measured), each note with a full series of overtones, the
    # upper ones in a light chorus; it swells in at once, holds for two seconds while
    # the overtones mellow, then dies away. Played at power-on by the
    # mangoos-startup-chime service (aplay), so a WAV, not in the theme.
    s = Sound(name, 3.3, room=0.08, rt=0.6, eq=(7, 2, 0, 0, 0, 0, 0, 0))
    s.out = os.path.join(HERE, "..", "startup-chime", "startup-chime.wav")
    env = Env((0, -14), (0.012, 0), (0.06, -2), (0.3, -3), (0.6, -3.5), (1.0, -4), (1.5, -4.5), (1.9, -7), (2.1, -11),
              (2.3, -17), (2.5, -27), (2.66, -37), (2.86, -47), (3.1, -60), (3.3, -90))
    def series(f, ns):      # overtones: -6 dB an octave, steeper past the 12th; the high ones mellow first
        return tuple((n, db(-6 * math.log2(n) - 12 * max(0.0, math.log2(n / 12))), 0.26 * math.log2(n))
                     for n in ns if f * n < 6000)
    s.tone(44, env, level=-3, timbre=series(44, (1, 2, 3)))   # F1 under it all, for weight
    for f, lvl, p in ((88, 0, -0.1), (132, -3, 0.15), (176, -7, -0.2), (221, -6, 0.2), (264, -7, 0.05)):
        s.tone(f, env, level=lvl, timbre=series(f, (1, 2)), pan=p)
        s.tone(f, env, level=lvl, timbre=series(f, range(3, 41)), voices=2, cents=4, pan=p)
    return s


# Same sound, more names.
COPIES = {
    "screen-capture": ["camera-shutter"],
    "mangoos-move-to-trash": ["mangoos-dock-drag-to-trash"],
    "audio-volume-change": ["button-pressed"],
    # The default alert, for every beep and warning: Pebble.
    "mangoos-alert-pebble": ["bell", "bell-window-system", "theme-demo", "dialog-warning", "dialog-warning-auth", "dialog-error", "dialog-error-serious",
             "dialog-error-critical", "dialog-information", "dialog-question", "window-attention", "window-question", "completion-fail"],
}


def main():
    want = set(sys.argv[1:])
    os.makedirs(OUT, exist_ok=True)
    for name, (fn, target) in SOUNDS.items():
        if want and name not in want:
            continue
        render(fn(name), target)
        for copy in COPIES.get(name, []):
            with open(os.path.join(OUT, name + ".oga"), "rb") as a, open(os.path.join(OUT, copy + ".oga"), "wb") as b:
                b.write(a.read())
    print("MangoOS sounds written to", OUT)


if __name__ == "__main__":
    main()
