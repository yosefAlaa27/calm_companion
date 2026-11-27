import math
import os
import struct
import wave

SAMPLE_RATE = 44100


def generate_chime(path: str) -> None:
    duration = 0.6
    n_samples = int(SAMPLE_RATE * duration)
    with wave.open(path, 'w') as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        frames = bytearray()
        for i in range(n_samples):
            t = i / SAMPLE_RATE
            decay = math.exp(-5.5 * t)
            sample = 0.65 * math.sin(2 * math.pi * 587.33 * t) + 0.35 * math.sin(
                2 * math.pi * 1174.66 * t
            )
            val = int(max(-32767, min(32767, 16000 * decay * sample)))
            frames += struct.pack('<h', val)
        wf.writeframes(frames)


def generate_all_done(path: str) -> None:
    notes = [523.25, 659.25, 783.99, 1046.50]  # C5, E5, G5, C6
    note_dur = 0.25
    n_note = int(SAMPLE_RATE * note_dur)
    with wave.open(path, 'w') as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        frames = bytearray()
        for idx, freq in enumerate(notes):
            for i in range(n_note):
                t = i / SAMPLE_RATE
                env = math.sin(math.pi * (i / n_note)) ** 0.6
                if idx == len(notes) - 1:
                    env *= math.exp(-3.0 * t)
                sample = 0.75 * math.sin(2 * math.pi * freq * t) + 0.25 * math.sin(
                    2 * math.pi * (freq * 2) * t
                )
                val = int(max(-32767, min(32767, 15000 * env * sample)))
                frames += struct.pack('<h', val)
        wf.writeframes(frames)


if __name__ == '__main__':
    out_dir = os.path.join(os.path.dirname(__file__), '..', 'assets', 'sounds')
    os.makedirs(out_dir, exist_ok=True)
    chime_path = os.path.join(out_dir, 'chime.wav')
    all_done_path = os.path.join(out_dir, 'all_done.wav')
    generate_chime(chime_path)
    generate_all_done(all_done_path)
    print(f'chime.wav: {os.path.getsize(chime_path)} bytes')
    print(f'all_done.wav: {os.path.getsize(all_done_path)} bytes')
