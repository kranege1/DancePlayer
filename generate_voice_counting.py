import asyncio
import os
import subprocess
import wave
import struct
import lameenc
import edge_tts

VOICE_DIR = "DancePlayer/Resources/Audio/Voice"
TMP_DIR = "/tmp/dp_voice_neural"

os.makedirs(VOICE_DIR, exist_ok=True)
os.makedirs(TMP_DIR, exist_ok=True)

# Using ultra-realistic clear neural voice for counting
NEURAL_VOICE_COUNT = "en-US-ChristopherNeural"

# Voice counting items with rate parameters:
# - Beat 1 gets emphasis ("One!", volume/pitch/attack)
# - "Slow" gets a slower rate (-25%) so it lasts noticeably longer (2 beats)
# - "Quick" gets a fast, crisp rate (+22%) (1 beat)
# - "Ah" and "And" get fast rates (+30%) (fractional beats)
# - Numbers get rhythmic rate (+15%)
VOICE_ITEMS = [
    # filename, spoken_text, rate_pct, pitch
    ("count_1_accent.mp3", "One!", "+5%", "+3Hz"),      # Emphasized Beat 1 downbeat
    ("count_1.mp3", "One", "+15%", "+0Hz"),              # Standard Beat 1
    ("count_2.mp3", "Two", "+15%", "+0Hz"),
    ("count_3.mp3", "Three", "+15%", "+0Hz"),
    ("count_4.mp3", "Four", "+15%", "+0Hz"),
    ("count_5.mp3", "Five", "+15%", "+0Hz"),
    ("count_6.mp3", "Six", "+15%", "+0Hz"),
    ("count_7.mp3", "Seven", "+15%", "+0Hz"),
    ("count_8.mp3", "Eight", "+15%", "+0Hz"),
    ("count_and.mp3", "And", "+28%", "+0Hz"),
    ("count_a.mp3", "Ah", "+32%", "+0Hz"),
    ("count_slow.mp3", "Slow", "-28%", "-1Hz"),          # Extended duration for 2-beat "Slow"
    ("count_quick.mp3", "Quick", "+25%", "+1Hz"),        # Crisp short 1-beat "Quick"
    ("count_cha.mp3", "Cha", "+25%", "+0Hz"),            # For "Cha-Cha-Cha" counting
]

def trim_silence_wav(wav_path, threshold=800, lead_sec=0.005, tail_sec=0.040):
    with wave.open(wav_path, 'rb') as w:
        nch = w.getnchannels()
        sampwidth = w.getsampwidth()
        rate = w.getframerate()
        nframes = w.getnframes()
        data = w.readframes(nframes)

    samples = struct.unpack('<' + str(nframes * nch) + 'h', data)
    first_i = 0
    last_i = len(samples) - 1

    for i, s in enumerate(samples):
        if abs(s) > threshold:
            first_i = i
            break

    for i in range(len(samples) - 1, -1, -1):
        if abs(samples[i]) > threshold:
            last_i = i
            break

    start_f = max(0, (first_i // nch) - int(rate * lead_sec))
    end_f = min(nframes, (last_i // nch) + int(rate * tail_sec))

    trimmed_samples = samples[start_f * nch : end_f * nch]
    trimmed_bytes = struct.pack('<' + str(len(trimmed_samples)) + 'h', *trimmed_samples)

    trimmed_wav = wav_path.replace(".wav", "_trimmed.wav")
    with wave.open(trimmed_wav, 'wb') as w:
        w.setnchannels(nch)
        w.setsampwidth(sampwidth)
        w.setframerate(rate)
        w.writeframes(trimmed_bytes)

    return trimmed_wav, rate, nch, trimmed_bytes

def encode_mp3(raw_bytes, rate, nch, out_path, bitrate=128):
    enc = lameenc.Encoder()
    enc.set_bit_rate(bitrate)
    enc.set_in_sample_rate(rate)
    enc.set_channels(nch)
    enc.set_quality(2)

    mp3_data = enc.encode(raw_bytes) + enc.flush()
    with open(out_path, 'wb') as f:
        f.write(mp3_data)

async def generate_voice_item(filename, spoken_text, rate_pct, pitch):
    base_name = os.path.splitext(filename)[0]
    raw_mp3 = os.path.join(TMP_DIR, f"{base_name}_raw.mp3")
    raw_wav = os.path.join(TMP_DIR, f"{base_name}_raw.wav")
    out_mp3 = os.path.join(VOICE_DIR, filename)

    comm = edge_tts.Communicate(spoken_text, NEURAL_VOICE_COUNT, rate=rate_pct, pitch=pitch)
    await comm.save(raw_mp3)

    cmd = ["afconvert", "-f", "WAVE", "-d", "LEI16@44100", raw_mp3, raw_wav]
    subprocess.run(cmd, check=True)

    # Allow Slow to retain more natural tail decay
    tail = 0.080 if "slow" in filename else 0.035
    _, rate, nch, trimmed_bytes = trim_silence_wav(raw_wav, tail_sec=tail)
    encode_mp3(trimmed_bytes, rate, nch, out_mp3)
    print(f"Generated {filename}: '{spoken_text}' (rate={rate_pct})")

async def main():
    print("=== Generating Enhanced Dance Counting Audio Assets ===")
    for filename, text, rate, pitch in VOICE_ITEMS:
        await generate_voice_item(filename, text, rate, pitch)
    print("=== Finished Generating Voice Counting Samples ===")

if __name__ == "__main__":
    asyncio.run(main())
