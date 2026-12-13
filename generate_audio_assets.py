import os
import subprocess
import wave
import struct
import lameenc

VOICE_DIR = "DancePlayer/Resources/Audio/Voice"
ANNOUNCEMENT_DIR = "DancePlayer/Resources/Audio/Announcements"
TMP_DIR = "/tmp/dp_audio_gen"

os.makedirs(VOICE_DIR, exist_ok=True)
os.makedirs(ANNOUNCEMENT_DIR, exist_ok=True)
os.makedirs(TMP_DIR, exist_ok=True)

# 1. Rhythmic Counting Voice Prompts
# Tokens used in ballroom & latin counting:
# Numbers: 1, 2, 3, 4, 5, 6, 7, 8
# Syncopated & Latin / Standard tokens: and (&), a, slow (S), quick (Q)
COUNTING_ITEMS = [
    ("count_1.mp3", "1", "One"),
    ("count_2.mp3", "2", "Two"),
    ("count_3.mp3", "3", "Three"),
    ("count_4.mp3", "4", "Four"),
    ("count_5.mp3", "5", "Five"),
    ("count_6.mp3", "6", "Six"),
    ("count_7.mp3", "7", "Seven"),
    ("count_8.mp3", "8", "Eight"),
    ("count_and.mp3", "&", "And"),
    ("count_a.mp3", "a", "Ah"),
    ("count_slow.mp3", "S", "Slow"),
    ("count_quick.mp3", "Q", "Quick"),
]

# 2. Dance Announcements
# Standard, Latin, and Social dances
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

def trim_silence(wav_path, threshold=1200):
    with wave.open(wav_path, 'rb') as w:
        nchannels = w.getnchannels()
        sampwidth = w.getsampwidth()
        framerate = w.getframerate()
        nframes = w.getnframes()
        data = w.readframes(nframes)

    samples = struct.unpack('<' + str(nframes * nchannels) + 'h', data)
    first_idx = 0
    last_idx = len(samples) - 1

    for i, s in enumerate(samples):
        if abs(s) > threshold:
            first_idx = i
            break

    for i in range(len(samples) - 1, -1, -1):
        if abs(samples[i]) > threshold:
            last_idx = i
            break

    start_frame = max(0, (first_idx // nchannels) - int(framerate * 0.008))
    end_frame = min(nframes, (last_idx // nchannels) + int(framerate * 0.025))

    trimmed_samples = samples[start_frame * nchannels : end_frame * nchannels]
    trimmed_bytes = struct.pack('<' + str(len(trimmed_samples)) + 'h', *trimmed_samples)

    trimmed_wav_path = wav_path.replace(".wav", "_trimmed.wav")
    with wave.open(trimmed_wav_path, 'wb') as w:
        w.setnchannels(nchannels)
        w.setsampwidth(sampwidth)
        w.setframerate(framerate)
        w.writeframes(trimmed_bytes)

    return trimmed_wav_path, framerate, nchannels, trimmed_bytes

def convert_to_mp3(raw_bytes, framerate, nchannels, output_mp3_path, bitrate=128):
    encoder = lameenc.Encoder()
    encoder.set_bit_rate(bitrate)
    encoder.set_in_sample_rate(framerate)
    encoder.set_channels(nchannels)
    encoder.set_quality(2)

    mp3_data = encoder.encode(raw_bytes) + encoder.flush()
    with open(output_mp3_path, 'wb') as f:
        f.write(mp3_data)
    print(f"Generated {output_mp3_path} ({len(mp3_data)} bytes)")

def generate_voice_item(filename, spoken_text, out_dir, rate=210):
    base = os.path.splitext(filename)[0]
    aiff_path = os.path.join(TMP_DIR, f"{base}.aiff")
    wav_path = os.path.join(TMP_DIR, f"{base}.wav")
    out_mp3 = os.path.join(out_dir, filename)

    # Use Ava (Premium) for voice quality; specify speaking rate
    cmd_say = ["say", "-v", "Ava (Premium)", "-r", str(rate), spoken_text, "-o", aiff_path]
    subprocess.run(cmd_say, check=True)

    cmd_conv = ["afconvert", "-f", "WAVE", "-d", "LEI16@44100", aiff_path, wav_path]
    subprocess.run(cmd_conv, check=True)

    _, framerate, nchannels, trimmed_bytes = trim_silence(wav_path)
    convert_to_mp3(trimmed_bytes, framerate, nchannels, out_mp3)

print("--- Generating Counting MP3s ---")
for filename, token, spoken in COUNTING_ITEMS:
    generate_voice_item(filename, spoken, VOICE_DIR, rate=225)

print("\n--- Generating Dance Announcement MP3s ---")
for filename, spoken in DANCE_ANNOUNCEMENTS:
    generate_voice_item(filename, spoken, ANNOUNCEMENT_DIR, rate=180)

print("\nAll audio generated successfully!")
