"""رنّة سند الخفيفة: نغمتان (مي٥ ثم سي٥) بجرسٍ يخفت — تُكتب chime.wav (٢٫٢ ث، أحادي ٤٤١٠٠ هرتز)."""
import wave

import numpy as np

SR = 44100
TOTAL = 2.2


def bell(f0: float, t0: float) -> np.ndarray:
    t = np.arange(int(TOTAL * SR)) / SR
    tt = np.clip(t - t0, 0, None)
    on = (t >= t0).astype(float)
    s = np.zeros_like(t)
    for k, a, dec in [(1, 1, 1), (2.0, 0.35, 1.6), (3.01, 0.15, 2.4), (4.2, 0.06, 3.5)]:
        s += a * np.sin(2 * np.pi * f0 * k * tt) * np.exp(-tt * 3.2 * dec)
    return s * on * (1 - np.exp(-tt * 400))


y = bell(659.25, 0.02) * 0.9 + bell(987.77, 0.32) * 0.7
y[-int(0.3 * SR):] *= np.linspace(1, 0, int(0.3 * SR))
y = y / np.max(np.abs(y)) * 0.45
with wave.open('chime.wav', 'wb') as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((y * 32767).astype(np.int16).tobytes())
