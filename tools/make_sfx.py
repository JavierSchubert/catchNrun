#!/usr/bin/env python3
"""Writes the synthesised match sounds to assets/audio/sfx/*.wav (docs/ui_audio.README.md, 3.3).

Everything is made here from noise and sine waves, so no sound needs a licence.
Needs numpy. Run from anywhere: python3 tools/make_sfx.py
"""

import wave
from pathlib import Path

import numpy as np

RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "assets" / "audio" / "sfx"
rng = np.random.default_rng(7)


def seconds(length):
    return np.arange(int(RATE * length)) / RATE


def decay(t, half_life):
    return 0.5 ** (t / half_life)


def attack(t, length):
    return np.clip(t / length, 0.0, 1.0)


def sweep(t, start, end, bend=1.0):
    """Sine whose pitch glides from start to end Hz."""
    share = (t / t[-1]) ** bend
    return np.sin(2 * np.pi * np.cumsum(start + (end - start) * share) / RATE)


def noise(t, low, high):
    """White noise between low and high Hz."""
    spectrum = np.fft.rfft(rng.standard_normal(len(t)))
    freq = np.fft.rfftfreq(len(t), 1 / RATE)
    spectrum *= 1 / (1 + (freq / high) ** 6) * (1 - 1 / (1 + (freq / max(low, 1)) ** 6))
    out = np.fft.irfft(spectrum, len(t))
    return out / np.abs(out).max()


def mix(length, *parts):
    """Adds (start second, samples) parts on one track."""
    out = np.zeros(int(RATE * length))
    for start, samples in parts:
        at = int(RATE * start)
        part = samples[: len(out) - at]
        out[at : at + len(part)] += part
    return out


def bell(freq, length, half_life):
    t = seconds(length)
    tone = sum(
        gain * np.sin(2 * np.pi * freq * ratio * t) * decay(t, half_life / ratio)
        for ratio, gain in ((1, 1.0), (2.0, 0.4), (3.01, 0.2), (4.2, 0.1))
    )
    return tone * attack(t, 0.004)


def horn(freq, length):
    t = seconds(length)
    vibrato = 2 * np.pi * freq * t + 0.6 * np.sin(2 * np.pi * 4.5 * t)
    tone = sum(np.sin(n * vibrato) / n**1.4 for n in range(1, 9))
    return tone * attack(t, 0.09) * np.clip((length - t) / 0.35, 0, 1)


def blade_swing():
    t = seconds(0.18)
    return noise(t, 900, 5200) * np.sin(np.pi * t / t[-1]) ** 2


def stone_hit():
    t = seconds(0.22)
    return noise(t, 200, 3000) * decay(t, 0.022) + 0.9 * sweep(t, 190, 70) * decay(t, 0.04)


def tower_shot():
    t = seconds(0.24)
    return sweep(t, 1500, 320, 0.5) * decay(t, 0.05) + 0.35 * noise(t, 1500, 7000) * decay(t, 0.02)


def collapse():
    t = seconds(1.1)
    rumble = noise(t, 40, 700) * decay(t, 0.2) + 0.7 * sweep(t, 110, 38) * decay(t, 0.18)
    stones = [
        (at, 0.5 * noise(seconds(0.12), 400, 2600) * decay(seconds(0.12), 0.02))
        for at in (0.08, 0.17, 0.29, 0.38, 0.52, 0.69)
    ]
    return mix(1.1, (0, rumble), *stones)


def build_done():
    return mix(0.6, (0, bell(523, 0.5, 0.09)), (0.09, bell(784, 0.5, 0.12)))


def level_up():
    return mix(0.95, *((i * 0.08, bell(f, 0.6, 0.13)) for i, f in enumerate((523, 659, 784, 1047))))


def skill_cast():
    t = seconds(0.45)
    return sweep(t, 220, 900, 1.6) * np.sin(np.pi * t / t[-1]) + 0.5 * noise(t, 600, 4000) * decay(t, 0.09)


def runner_hurt():
    t = seconds(0.3)
    return np.tanh(3 * sweep(t, 420, 130)) * decay(t, 0.07) + 0.5 * noise(t, 200, 1800) * decay(t, 0.03)


def jump():
    t = seconds(0.26)
    return sweep(t, 260, 620, 0.7) * np.sin(np.pi * t / t[-1])


def alarm():
    pulse = seconds(0.17)
    tone = np.tanh(2.2 * np.sin(2 * np.pi * 740 * pulse)) * np.sin(np.pi * pulse / pulse[-1]) ** 0.5
    low = np.tanh(2.2 * np.sin(2 * np.pi * 555 * pulse)) * np.sin(np.pi * pulse / pulse[-1]) ** 0.5
    return mix(0.8, (0, tone), (0.18, low), (0.4, tone), (0.58, low))


def heartbeat():
    t = seconds(0.2)
    beat = sweep(t, 78, 42) * decay(t, 0.05) * attack(t, 0.006)
    return mix(0.45, (0, beat), (0.2, 0.7 * beat))


def hunter_horn():
    return mix(2.1, (0, horn(110, 0.8)), (0, 0.6 * horn(165, 0.8)), (0.7, horn(87, 1.35)), (0.7, 0.6 * horn(131, 1.35)))


def tick():
    t = seconds(0.07)
    return np.sin(2 * np.pi * 1050 * t) * decay(t, 0.012)


def victory():
    notes = ((0, 523), (0.13, 659), (0.26, 784), (0.42, 1047), (0.42, 784), (0.42, 659))
    return mix(1.7, *((at, bell(f, 1.2, 0.28)) for at, f in notes))


def defeat():
    return mix(1.7, *((at, bell(f, 1.2, 0.3)) for at, f in ((0, 392), (0.22, 349), (0.46, 262), (0.46, 311))))


# name -> (sound, peak level): loud ones are rare, quiet ones repeat all the time.
SOUNDS = {
    "blade_swing": (blade_swing, 0.3),
    "stone_hit": (stone_hit, 0.6),
    "tower_shot": (tower_shot, 0.4),
    "collapse": (collapse, 0.85),
    "build_done": (build_done, 0.45),
    "level_up": (level_up, 0.5),
    "skill_cast": (skill_cast, 0.5),
    "runner_hurt": (runner_hurt, 0.7),
    "jump": (jump, 0.4),
    "alarm": (alarm, 0.55),
    "heartbeat": (heartbeat, 0.9),
    "hunter_horn": (hunter_horn, 0.8),
    "tick": (tick, 0.4),
    "victory": (victory, 0.6),
    "defeat": (defeat, 0.6),
}


def main():
    for name, (make, level) in SOUNDS.items():
        samples = make()
        fade = min(len(samples), int(RATE * 0.012))
        samples[-fade:] *= np.linspace(1, 0, fade)
        samples = samples / np.abs(samples).max() * level
        path = OUT / f"{name}.wav"
        with wave.open(str(path), "wb") as file:
            file.setnchannels(1)
            file.setsampwidth(2)
            file.setframerate(RATE)
            file.writeframes((samples * 32767).astype("<i2").tobytes())
        print(f"{path.name}: {len(samples) / RATE:.2f} s")


if __name__ == "__main__":
    main()
