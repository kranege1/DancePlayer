#!/usr/bin/env python3
"""
Inspect all MP3 songs in iCloud DanceMusic folder and display their ID3 POPM star ratings.
"""

import os
import glob
from pathlib import Path

# Common iCloud path
ICLOUD_PATH = Path.home() / "Library" / "Mobile Documents" / "com~apple~CloudDocs" / "DanceMusic"

def get_star_rating(file_path: str):
    """
    Parses ID3v2 POPM frame directly to extract the rating byte and map to stars (0-5).
    """
    try:
        with open(file_path, "rb") as f:
            header = f.read(10)
            if len(header) < 10 or header[:3] != b"ID3":
                return None
            
            # Synchsafe integer calculation for ID3 tag size
            tag_size = (
                ((header[6] & 0x7F) << 21) |
                ((header[7] & 0x7F) << 14) |
                ((header[8] & 0x7F) << 7) |
                (header[9] & 0x7F)
            )
            
            tag_data = f.read(min(tag_size, 128 * 1024))
            
            # Search for POPM frame
            popm_idx = tag_data.find(b"POPM")
            if popm_idx != -1 and popm_idx + 10 < len(tag_data):
                frame_header = tag_data[popm_idx : popm_idx + 10]
                # ID3v2.3 4-byte frame size
                frame_size = int.from_bytes(frame_header[4:8], "big")
                frame_data = tag_data[popm_idx + 10 : popm_idx + 10 + frame_size]
                
                # POPM format: email\0 + rating_byte + counter (optional)
                null_pos = frame_data.find(b"\x00")
                if null_pos != -1 and null_pos + 1 < len(frame_data):
                    rating_byte = frame_data[null_pos + 1]
                    
                    # Windows Explorer / Windows Media Player standard mapping:
                    if rating_byte >= 224:
                        stars = 5
                    elif rating_byte >= 160:
                        stars = 4
                    elif rating_byte >= 96:
                        stars = 3
                    elif rating_byte >= 32:
                        stars = 2
                    elif rating_byte >= 1:
                        stars = 1
                    else:
                        stars = 0
                    
                    return stars, rating_byte
    except Exception:
        pass
    return None

def main():
    if not ICLOUD_PATH.exists():
        print(f"Error: Path not found: {ICLOUD_PATH}")
        return

    mp3_files = sorted(glob.glob(f"{ICLOUD_PATH}/**/*.mp3", recursive=True))
    if not mp3_files:
        print(f"No .mp3 files found in {ICLOUD_PATH}")
        return

    print("=" * 90)
    print(f"{'DANCE SONG':<65} | {'RATING':<10} | {'RAW BYTE'}")
    print("=" * 90)

    summary = {0: 0, 1: 0, 2: 0, 3: 0, 4: 0, 5: 0, "no_tag": 0}

    for file_path in mp3_files:
        filename = Path(file_path).name
        # Shorten filename if too long for display
        display_name = filename if len(filename) <= 63 else filename[:60] + "..."
        
        result = get_star_rating(file_path)
        if result:
            stars, byte_val = result
            star_str = "★" * stars + "☆" * (5 - stars)
            byte_hex = f"0x{byte_val:02X} ({byte_val})"
            summary[stars] += 1
            print(f"{display_name:<65} | {star_str} | {byte_hex}")
        else:
            summary["no_tag"] += 1
            print(f"{display_name:<65} | [No Rating] | -")

    print("=" * 90)
    print(f"Total songs inspected: {len(mp3_files)}")
    print("Summary of ratings:")
    for s in range(5, -1, -1):
        print(f"  {'★' * s + '☆' * (5 - s)} ({s} stars): {summary[s]} songs")
    if summary["no_tag"] > 0:
        print(f"  No rating tag: {summary['no_tag']} songs")
    print("=" * 90)

if __name__ == "__main__":
    main()
