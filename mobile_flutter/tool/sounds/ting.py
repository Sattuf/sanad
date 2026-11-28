"""طنّة سند: ضربة واحدة قصيرة (مي٦) تخفت سريعاً — تُكتب ting.wav (٠٫٥٥ ث، أحادي ٤٤١٠٠ هرتز)."""
import wave

import numpy as np

SR = 44100
t = np.arange(int(0.55 * SR)) / SR
f0, decay, t0 = 1318.5, 9.0, 0.005
tt = np.clip(t - t0, 0, None)
y = np.sin(2 * np.pi * f0 * tt) + 0.25 * np.sin(2 * np.pi * f0 * 2.76 * tt) * np.exp(-tt * 8) + 0.1 * np.sin(2 * np.pi * f0 * 5.4 * tt) * np.exp(-tt * 20)
y *= np.exp(-tt * decay) * (1 - np.exp(-tt * 800)) * (t >= t0)
y[-int(0.05 * SR):] *= np.linspace(1, 0, int(0.05 * SR))
y = y / np.max(np.abs(y)) * 0.5
with wave.open('ting.wav', 'wb') as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((y * 32767).astype(np.int16).tobytes())
