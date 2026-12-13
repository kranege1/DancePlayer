import asyncio
import os
import subprocess
import wave
import struct
import lameenc
import edge_tts

VOICE_DIR = "DancePlayer/Resources/Audio/Voice"
ANNOUNCEMENT_DIR = "DancePlayer/Resources/Audio/Announcements"
TMP_DIR = "/tmp/dp_audio_neural"

os.makedirs(VOICE_DIR, exist_ok=True)
os.makedirs(ANNOUNCEMENT_DIR, exist_ok=True)
os.makedirs(TMP_DIR, exist_ok=True)

# Using ultra-realistic neural voice (Christopher / Guy for tournament MC authority)
NEURAL_VOICE_MC = "en-US-ChristopherNeural"
NEURAL_VOICE_COUNT = "en-US-ChristopherNeural"

# 1. Rhythmic Counting Voice Prompts
COUNTING_ITEMS = [
    ("count_1.mp3", "One"),
    ("count_2.mp3", "Two"),
    ("count_3.mp3", "Three"),
    ("count_4.mp3", "Four"),
    ("count_5.mp3", "Five"),
    ("count_6.mp3", "Six"),
    ("count_7.mp3", "Seven"),
    ("count_8.mp3", "Eight"),
    ("count_and.mp3", "And"),
    ("count_a.mp3", "Ah"),
    ("count_slow.mp3", "Slow"),
    ("count_quick.mp3", "Quick"),
]

# 2. Base Dance Announcements
DANCE_ANNOUNCEMENTS = [
    ("announce_waltz.mp3", "Slow Waltz"),
    ("announce_tango.mp3", "Tango"),
    ("announce_viennese_waltz.mp3", "Viennese Waltz"),
    ("announce_foxtrot.mp3", "Slow Foxtrot"),
    ("announce_quickstep.mp3", "Quickstep"),
    ("announce_samba.mp3", "Samba"),
    ("announce_chacha.mp3", "Cha Cha Cha"),
    ("announce_rumba.mp3", "Rumba"),
    ("announce_paso_doble.mp3", "Paso Doble"),
    ("announce_jive.mp3", "Jive"),
    ("announce_discofox.mp3", "Discofox"),
    ("announce_salsa.mp3", "Salsa"),
    ("announce_bachata.mp3", "Bachata"),
    ("announce_west_coast_swing.mp3", "West Coast Swing"),
]

# 3. Heat Announcements ("Heat", "Heat 1", "Heat 2", etc.)
HEAT_ANNOUNCEMENTS = [
    ("announce_heat.mp3", "Heat"),
] + [(f"announce_heat_{i}.mp3", f"Heat {i}") for i in range(1, 9)]

# 4. Dance + Heat Combinations ("Samba Heat 1", "Cha Cha Cha Heat 1", etc.)
COMMON_DANCES_FOR_HEATS = [
    ("samba", "Samba"),
    ("chacha", "Cha Cha Cha"),
    ("rumba", "Rumba"),
    ("paso_doble", "Paso Doble"),
    ("jive", "Jive"),
    ("waltz", "Slow Waltz"),
    ("tango", "Tango"),
    ("viennese_waltz", "Viennese Waltz"),
    ("foxtrot", "Slow Foxtrot"),
    ("quickstep", "Quickstep")
]

DANCE_HEAT_COMBINATIONS = []
for dance_key, dance_name in COMMON_DANCES_FOR_HEATS:
    for heat_num in range(1, 6):
        filename = f"announce_{dance_key}_heat_{heat_num}.mp3"
        spoken = f"{dance_name}, Heat {heat_num}"
        DANCE_HEAT_COMBINATIONS.append((filename, spoken))

def trim_silence_wav(wav_path, threshold=1000):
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

    start_f = max(0, (first_i // nch) - int(rate * 0.006))
    end_f = min(nframes, (last_i // nch) + int(rate * 0.025))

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

async def generate_item(spoken_text, voice, out_mp3_path, rate_pct="+0%"):
    base_name = os.path.splitext(os.path.basename(out_mp3_path))[0]
    raw_mp3 = os.path.join(TMP_DIR, f"{base_name}_raw.mp3")
    raw_wav = os.path.join(TMP_DIR, f"{base_name}_raw.wav")

    comm = edge_tts.Communicate(spoken_text, voice, rate=rate_pct)
    await comm.save(raw_mp3)

    # Convert to 44.1kHz WAV via afconvert for precise silence trimming
    cmd = ["afconvert", "-f", "WAVE", "-d", "LEI16@44100", raw_mp3, raw_wav]
    subprocess.run(cmd, check=True)

    _, rate, nch, trimmed_bytes = trim_silence_wav(raw_wav)
    encode_mp3(trimmed_bytes, rate, nch, out_mp3_path)
    print(f"Done: {os.path.basename(out_mp3_path)} -> '{spoken_text}'")

async def main():
    print("=== Generating Ultra-Realistic Neural Counting MP3s ===")
    for filename, spoken in COUNTING_ITEMS:
        out_path = os.path.join(VOICE_DIR, filename)
        await generate_item(spoken, NEURAL_VOICE_COUNT, out_path, rate_pct="+18%")

    print("\n=== Generating Ultra-Realistic Dance Announcements ===")
    for filename, spoken in DANCE_ANNOUNCEMENTS:
        out_path = os.path.join(ANNOUNCEMENT_DIR, filename)
        await generate_item(spoken, NEURAL_VOICE_MC, out_path, rate_pct="-3%")

    print("\n=== Generating Heat Announcements ===")
    for filename, spoken in HEAT_ANNOUNCEMENTS:
        out_path = os.path.join(ANNOUNCEMENT_DIR, filename)
        await generate_item(spoken, NEURAL_VOICE_MC, out_path, rate_pct="-2%")

    print("\n=== Generating Dance + Heat Combined Announcements ===")
    for filename, spoken in DANCE_HEAT_COMBINATIONS:
        out_path = os.path.join(ANNOUNCEMENT_DIR, filename)
        await generate_item(spoken, NEURAL_VOICE_MC, out_path, rate_pct="-2%")

    print("\n=== All Audio Assets Generated with Studio Neural Quality! ===")

if __name__ == "__main__":
    asyncio.run(main())
