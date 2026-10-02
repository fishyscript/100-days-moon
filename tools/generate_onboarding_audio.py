"""Generate the original onboarding V3 source WAVs using only deterministic synthesis."""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path


SAMPLE_RATE = 44_100
OUTPUT_DIR = Path(__file__).resolve().parents[1] / "assets" / "audio" / "onboarding_v3"


def _write_wav(name: str, samples: list[float]) -> None:
    peak = max(1.0, max(abs(sample) for sample in samples) / 0.92)
    payload = bytearray()
    for sample in samples:
        clamped = max(-1.0, min(1.0, sample / peak))
        payload.extend(struct.pack("<h", round(clamped * 32767)))

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUTPUT_DIR / name), "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(SAMPLE_RATE)
        output.writeframes(payload)


def _fade(t: float, duration: float, fade_in: float, fade_out: float) -> float:
    return min(1.0, t / fade_in, (duration - t) / fade_out)


def emergency_alarm() -> list[float]:
    duration = 3.0
    count = round(duration * SAMPLE_RATE)
    samples: list[float] = []
    for index in range(count):
        t = index / SAMPLE_RATE
        # Every oscillator and modulation completes an integer cycle count over
        # three seconds, so the authored clip loops without an edge click.
        sweep = 0.5 + 0.5 * math.sin(2 * math.pi * 2 * t / duration - math.pi / 2)
        low = math.sin(2 * math.pi * 196 * t)
        high = math.sin(2 * math.pi * 294 * t)
        body = math.sin(2 * math.pi * 98 * t)
        pulse = 0.72 + 0.28 * math.sin(2 * math.pi * 4 * t / duration) ** 2
        samples.append((low * (1 - sweep) + high * sweep) * 0.34 * pulse + body * 0.07)
    return samples


def objective_ping() -> list[float]:
    duration = 0.36
    count = round(duration * SAMPLE_RATE)
    samples: list[float] = []
    for index in range(count):
        t = index / SAMPLE_RATE
        progress = t / duration
        phase = 2 * math.pi * (720 * t + 0.5 * 760 * t * progress)
        attack = 1 - math.exp(-t / 0.004)
        envelope = attack * math.exp(-t / 0.105) * _fade(t, duration, 0.003, 0.025)
        shimmer = math.sin(phase * 2.01 + 0.35) * 0.17
        samples.append((math.sin(phase) + shimmer) * envelope * 0.72)
    return samples


def radio_interference() -> list[float]:
    duration = 0.64
    count = round(duration * SAMPLE_RATE)
    random_source = random.Random(100_003)
    samples: list[float] = []
    previous_noise = 0.0
    filtered = 0.0
    for index in range(count):
        t = index / SAMPLE_RATE
        raw = random_source.uniform(-1, 1)
        high_pass = raw - previous_noise
        previous_noise = raw
        filtered += 0.22 * (high_pass - filtered)
        gate = 0.2 + 0.8 * max(0.0, math.sin(2 * math.pi * 17 * t + 0.6)) ** 3
        carrier = math.sin(2 * math.pi * (1_870 + 180 * math.sin(2 * math.pi * 7 * t)) * t)
        envelope = _fade(t, duration, 0.018, 0.045)
        samples.append((filtered * 0.7 * gate + carrier * 0.12) * envelope)
    return samples


def alien_screech() -> list[float]:
    duration = 1.55
    count = round(duration * SAMPLE_RATE)
    random_source = random.Random(200_003)
    samples: list[float] = []
    phase = 0.0
    smoothed_noise = 0.0
    for index in range(count):
        t = index / SAMPLE_RATE
        progress = t / duration
        frequency = 230 + 1_320 * math.sin(math.pi * min(1.0, progress * 0.92)) ** 1.7
        frequency += 115 * math.sin(2 * math.pi * 13 * t) * (0.35 + progress)
        phase += 2 * math.pi * frequency / SAMPLE_RATE
        smoothed_noise += 0.08 * (random_source.uniform(-1, 1) - smoothed_noise)
        rasp = math.sin(phase + 2.4 * math.sin(phase * 0.19))
        harmonic = math.sin(phase * 1.51 + 0.7) * 0.31
        envelope = (1 - math.exp(-t / 0.045)) * (1 - progress) ** 0.42
        envelope *= _fade(t, duration, 0.015, 0.09)
        samples.append((rasp * 0.62 + harmonic + smoothed_noise * 0.22) * envelope)
    return samples


def main() -> None:
    _write_wav("emergency_alarm_loop.wav", emergency_alarm())
    _write_wav("motion_objective_ping.wav", objective_ping())
    _write_wav("radio_interference_burst.wav", radio_interference())
    _write_wav("alien_screech.wav", alien_screech())


if __name__ == "__main__":
    main()
