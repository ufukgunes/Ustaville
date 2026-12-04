"""Oyunun geçici seslerini ve fon müziğini sentezler (yalnızca geliştirme aracı, ağ kullanmaz).

Kullanım: python tools/make_sfx.py

game/audio/ altına 22 kHz mono WAV dosyaları yazar (bgm.wav: döngüye uygun fon müziği). Sesler yumuşak ve kısadır;
"yanlış" sesi ve gerçekçi yıkım sesi yoktur (CLAUDE.md §6, §8.4). Gerçek sesler
hazır olunca aynı adla game/audio/ altına konur ve bunların yerini alır.
Rastgelelik sabit tohumludur: her çalıştırmada aynı dosyalar çıkar.
"""
import math
import pathlib
import random
import struct
import wave

RATE = 22050
PEAK = 0.45
OUT = pathlib.Path(__file__).resolve().parents[1] / "game" / "audio"


def tone(freqs, seconds, attack=0.005, decay=None, vibrato=0.0, harmonics=(1.0,)):
    """Frekansı `freqs` noktaları arasında kayan ses. decay=None: düz, sonda kısa sönüm."""
    n = int(RATE * seconds)
    out, phase = [], 0.0
    for i in range(n):
        t = i / n
        pos = t * (len(freqs) - 1)
        k = min(int(pos), len(freqs) - 2) if len(freqs) > 1 else 0
        f = freqs[k] + (freqs[k + 1] - freqs[k]) * (pos - k) if len(freqs) > 1 else freqs[0]
        f *= 1.0 + vibrato * math.sin(2 * math.pi * 7.0 * i / RATE)
        phase += 2 * math.pi * f / RATE
        s = sum(a * math.sin(phase * (h + 1)) for h, a in enumerate(harmonics)) / sum(harmonics)
        env = min(1.0, i / (RATE * attack))
        env *= math.exp(-t * decay) if decay else min(1.0, (n - i) / (RATE * 0.02))
        out.append(s * env)
    return out


def noise(seconds, smooth, swell=True):
    """Yumuşatılmış gürültü: hışırtı / rüzgâr."""
    rng = random.Random(7)
    n = int(RATE * seconds)
    out, acc = [], 0.0
    for i in range(n):
        acc += (rng.uniform(-1, 1) - acc) / smooth
        t = i / n
        out.append(acc * (math.sin(math.pi * t) if swell else math.exp(-t * 6)) * 3.0)
    return out


def silence(seconds):
    return [0.0] * int(RATE * seconds)


def mix(*tracks):
    n = max(len(t) for t in tracks)
    return [sum(t[i] for t in tracks if i < len(t)) for i in range(n)]


def seq(*parts):
    return [s for part in parts for s in part]


SOUNDS = {
    # Genel dokunuşlar
    "tap": tone([660], 0.07, decay=6),
    "pop": tone([900, 320], 0.09, decay=4),
    "snap": seq(tone([1200], 0.03, decay=5), tone([820], 0.06, decay=5)),
    "click": tone([1500], 0.03, decay=5),
    "turn": tone([500, 720], 0.08, decay=3),
    "stretch": tone([400, 520], 0.07, decay=3),
    "thunk": tone([170, 120], 0.14, decay=5, harmonics=(1.0, 0.4)),
    "ding": tone([1046], 0.6, decay=5, harmonics=(1.0, 0.3, 0.15)),
    # Komik hatalar (ceza sesi değil)
    "boing": tone([200, 420, 260, 360, 300], 0.45, decay=3, harmonics=(1.0, 0.5)),
    "zap": mix(noise(0.16, 2, swell=False), tone([1800, 900], 0.16, decay=5, harmonics=(1.0, 0.6, 0.4))),
    "meow_grumpy": tone([330, 430, 240], 0.5, decay=1.5, vibrato=0.04, harmonics=(1.0, 0.7, 0.5, 0.3)),
    "whoosh": noise(0.6, 14),
    "rumble": [s * (0.6 + 0.4 * math.sin(2 * math.pi * 8 * i / RATE))
               for i, s in enumerate(tone([70, 95, 70], 1.2, attack=0.1, harmonics=(1.0, 0.5)))],
    # Ödüller
    "sparkle": seq(*[tone([f], 0.07, decay=3) for f in (880, 1108, 1318, 1760)]),
    "lights_on": mix(tone([523], 0.4, decay=4), seq(silence(0.08), tone([659], 0.32, decay=4)),
                     seq(silence(0.16), tone([784], 0.3, decay=4))),
    "party": seq(*[tone([f], 0.09, decay=2, harmonics=(1.0, 0.4)) for f in (523, 659, 784, 1046, 784, 1046, 1318)]),
    "stamp": mix(tone([130, 80], 0.2, decay=5, harmonics=(1.0, 0.5)), tone([900], 0.03, decay=5)),
    "build": seq(*[seq(tone([150 + 30 * k, 110], 0.09, decay=4, harmonics=(1.0, 0.5)), silence(0.07)) for k in range(4)],
                 tone([523, 784], 0.25, decay=3)),
    # Karakterler
    "meow": tone([520, 820, 460], 0.4, decay=1.5, vibrato=0.03, harmonics=(1.0, 0.5, 0.25)),
    "giggle": seq(*[seq(tone([f], 0.06, decay=3), silence(0.03)) for f in (700, 900, 760, 960, 820)]),
    "wheee": tone([600, 1400, 1300, 500], 0.9, decay=0.8, vibrato=0.02),
    "apprentice_hey": seq(tone([480, 520], 0.12, decay=2, harmonics=(1.0, 0.5)), silence(0.04),
                          tone([700, 760], 0.2, decay=2, harmonics=(1.0, 0.5))),
}


def note(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def place(track, start, samples, gain):
    """`samples`'ı `track` içine `start` saniyeden itibaren ekler (döngü başına sarar)."""
    i0 = int(start * RATE)
    for i, s in enumerate(samples):
        track[(i0 + i) % len(track)] += s * gain


def bgm():
    """Fon müziği: yumuşak, neşeli, kesintisiz dönen 8 ölçü (C - Am - F - G, iki kez).

    Marimbaya benzer kısa notalar ve yumuşak bas. Notaların kuyruğu döngü sonunu
    aşarsa başa sarılır, böylece döngü noktasında tık sesi olmaz.
    """
    bpm = 104
    beat = 60 / bpm
    bars = 8
    track = [0.0] * int(RATE * beat * 4 * bars)
    chords = [(48, [60, 64, 67]), (45, [57, 60, 64]), (41, [57, 60, 65]), (43, [55, 59, 62])]
    # Her ölçü için 8 sekizlik; None = es. İkinci yarıda melodi biraz değişir.
    melody = [
        [72, None, 76, 74, 72, None, 67, None],
        [69, None, 72, None, 76, 74, 72, None],
        [77, None, 76, 74, 72, None, 69, None],
        [71, None, 74, None, 79, None, None, None],
        [72, 74, 76, None, 79, None, 76, None],
        [76, None, 74, 72, 69, None, 72, None],
        [77, 76, 74, None, 72, None, 69, 72],
        [74, None, 71, None, 67, None, None, None],
    ]
    mallet = (1.0, 0.0, 0.25, 0.0, 0.08)  # tek harmonikler: tahta tınısı
    for bar in range(bars):
        root, chord = chords[bar % 4]
        t0 = bar * 4 * beat
        place(track, t0, tone([note(root)], beat * 1.8, attack=0.02, decay=2.5, harmonics=(1.0, 0.3)), 0.55)
        place(track, t0 + 2 * beat, tone([note(root + 7)], beat * 1.8, attack=0.02, decay=2.5, harmonics=(1.0, 0.3)), 0.45)
        for k in (1, 3):  # yumuşak akor vuruşları
            for m in chord:
                place(track, t0 + k * beat, tone([note(m)], beat * 0.9, attack=0.01, decay=5, harmonics=mallet), 0.12)
        for k, m in enumerate(melody[bar]):
            if m is not None:
                place(track, t0 + k * beat / 2, tone([note(m)], beat * 1.2, attack=0.004, decay=4.5, harmonics=mallet), 0.38)
    return track


def write(name, samples, peak):
    top = max(abs(s) for s in samples) or 1.0
    frames = b"".join(struct.pack("<h", int(s / top * peak * 32767)) for s in samples)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(frames)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name, samples in SOUNDS.items():
        write(name, samples, PEAK)
    # Döngü ayarı game/audio/bgm.wav.import içindedir (edit/loop_mode=2).
    write("bgm", bgm(), 0.6)
    print(f"{len(SOUNDS)} ses ve fon müziği yazıldı: {OUT}")


if __name__ == "__main__":
    main()
