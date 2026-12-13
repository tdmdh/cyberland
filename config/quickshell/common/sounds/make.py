# Writes the UI sounds (Sfx.qml). Stdlib only; run again after editing.
#   order.wav  a short high tick: an order went in
#   arm.wav    two low falling notes: something destructive is armed
import math, os, struct, wave

os.chdir(os.path.dirname(os.path.abspath(__file__)))   # the files live beside this script

RATE = 48000

def write(name, samples):
    with wave.open(name, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in samples))

def tone(freq, ms, tau_ms, amp, harm=0.0):
    n = int(RATE * ms / 1000)
    out = []
    for i in range(n):
        t = i / RATE
        env = min(1, i / (RATE * 0.001)) * math.exp(-t * 1000 / tau_ms)   # 1ms attack, exp decay
        s = math.sin(2 * math.pi * freq * t) + harm * math.sin(2 * math.pi * 3 * freq * t)
        out.append(amp * env * s / (1 + harm))
    return out

write("order.wav", [a + b for a, b in zip(tone(2600, 32, 6, 0.45), tone(1300, 32, 8, 0.25))])
gap = [0.0] * int(RATE * 0.012)
write("arm.wav", tone(330, 70, 30, 0.5, 0.3) + gap + tone(247, 90, 40, 0.5, 0.3))

if __name__ == "__main__":
    for f in ("order.wav", "arm.wav"):
        with wave.open(f) as w:
            assert w.getframerate() == RATE and w.getnframes() > 0, f
    print("ok")
