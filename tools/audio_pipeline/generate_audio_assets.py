#!/usr/bin/env python3
"""
Elite Reimagined — Symphonic Orchestral Audio Pipeline.
Composes rich, authentic multi-stem orchestral movements and renders them
via FluidSynth using the GeneralUser GS orchestral SoundFont (orchestra.sf2).
Produces 100% sample-accurate, seamlessly loopable 44.1kHz 16-bit stereo WAV stems.
"""

from __future__ import annotations

import math
import os
import pathlib
import shutil
import subprocess
import wave
from dataclasses import dataclass

import mido
import numpy as np

SAMPLE_RATE = 44100
PPQ = 480  # Ticks per quarter note

ROOT_DIR = pathlib.Path(__file__).resolve().parents[2]
MUSIC_DIR = ROOT_DIR / "assets" / "audio" / "music"
SFX_DIR = ROOT_DIR / "assets" / "audio" / "sfx"
SF2_PATH = ROOT_DIR / "tools" / "audio_pipeline" / ".soundfonts" / "orchestra.sf2"
TMP_DIR = ROOT_DIR / "tools" / "audio_pipeline" / ".tmp"

# General MIDI Orchestral Program Numbers
GM_STRINGS_1 = 48    # String Ensemble 1 (Violins / Violas)
GM_STRINGS_2 = 49    # String Ensemble 2 (Slow Warm Strings)
GM_CELLO = 42        # Cello
GM_CONTRABASS = 43   # Contrabass
GM_HARP = 46         # Orchestral Concert Harp
GM_FLUTE = 73        # Solo Concert Flute
GM_OBOE = 68         # Oboe
GM_CLARINET = 71     # Clarinet
GM_FRENCH_HORN = 60  # French Horn
GM_TRUMPET = 56      # Trumpet
GM_TIMPANI = 47      # Timpani
GM_TUBULAR_BELLS = 14# Tubular Bells / Chimes
GM_PIZZICATO = 45    # Pizzicato Strings


@dataclass
class NoteEvent:
    channel: int
    pitch: int
    start_beat: float
    duration_beats: float
    velocity: int


class StemBuilder:
    """Constructs a MIDI track for an individual orchestral stem."""

    def __init__(self, bpm: float, beats_per_bar: int, bar_count: int):
        self.bpm = bpm
        self.beats_per_bar = beats_per_bar
        self.bar_count = bar_count
        self.total_beats = beats_per_bar * bar_count
        self.events: list[NoteEvent] = []
        self.channel_configs: dict[int, dict[str, int]] = {}

    def setup_channel(self, ch: int, program: int, pan: int = 64, volume: int = 100, reverb: int = 85, chorus: int = 20):
        self.channel_configs[ch] = {
            "program": program,
            "pan": pan,
            "volume": volume,
            "reverb": reverb,
            "chorus": chorus,
        }

    def add_note(self, ch: int, pitch: int, start_beat: float, dur_beats: float, vel: int):
        p = max(21, min(108, int(pitch)))
        v = max(10, min(127, int(vel)))
        self.events.append(NoteEvent(ch, p, start_beat, dur_beats, v))

    def add_chord(self, ch: int, pitches: list[int], start_beat: float, dur_beats: float, vel: int):
        for p in pitches:
            self.add_note(ch, p, start_beat, dur_beats, vel)

    def render_to_wav(self, output_wav: pathlib.Path, is_loop: bool = True):
        TMP_DIR.mkdir(parents=True, exist_ok=True)
        mid_path = TMP_DIR / f"{output_wav.stem}.mid"
        raw_wav = TMP_DIR / f"{output_wav.stem}_raw.wav"

        # Build MIDI file
        mid = mido.MidiFile(ticks_per_beat=PPQ)
        meta_track = mido.MidiTrack()
        mid.tracks.append(meta_track)
        meta_track.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(self.bpm), time=0))
        meta_track.append(mido.MetaMessage("time_signature", numerator=self.beats_per_bar, denominator=4, time=0))

        # Separate tracks per channel
        by_ch: dict[int, list[tuple[int, mido.Message]]] = {ch: [] for ch in self.channel_configs}

        for ch, cfg in self.channel_configs.items():
            by_ch[ch].append((0, mido.Message("program_change", channel=ch, program=cfg["program"], time=0)))
            by_ch[ch].append((0, mido.Message("control_change", channel=ch, control=10, value=cfg["pan"], time=0)))
            by_ch[ch].append((0, mido.Message("control_change", channel=ch, control=7, value=cfg["volume"], time=0)))
            by_ch[ch].append((0, mido.Message("control_change", channel=ch, control=91, value=cfg["reverb"], time=0)))
            by_ch[ch].append((0, mido.Message("control_change", channel=ch, control=93, value=cfg["chorus"], time=0)))
            by_ch[ch].append((0, mido.Message("control_change", channel=ch, control=11, value=110, time=0)))

        for ev in self.events:
            if ev.channel not in by_ch:
                continue
            t0 = int(round(ev.start_beat * PPQ))
            t1 = int(round((ev.start_beat + ev.duration_beats) * PPQ))
            if t1 <= t0:
                t1 = t0 + 10
            by_ch[ev.channel].append((t0, mido.Message("note_on", channel=ev.channel, note=ev.pitch, velocity=ev.velocity, time=0)))
            by_ch[ev.channel].append((t1, mido.Message("note_off", channel=ev.channel, note=ev.pitch, velocity=0, time=0)))

        # Extra tail beats for natural acoustic decay
        render_beats = self.total_beats + (self.beats_per_bar * 2 if is_loop else 2)

        for ch in sorted(by_ch):
            trk = mido.MidiTrack()
            mid.tracks.append(trk)
            msgs = sorted(by_ch[ch], key=lambda x: (x[0], 0 if x[1].type == "note_off" else 1))
            prev_tick = 0
            for tick, msg in msgs:
                delta = max(0, tick - prev_tick)
                trk.append(msg.copy(time=delta))
                prev_tick = tick
            end_tick = max(prev_tick, int(round(render_beats * PPQ)))
            trk.append(mido.MetaMessage("end_of_track", time=max(0, end_tick - prev_tick)))

        mid.save(mid_path)

        # Render with FluidSynth
        cmd_fs = [
            "fluidsynth",
            "-ni",
            "-r", str(SAMPLE_RATE),
            "-g", "1.0",
            "-o", "synth.reverb.active=yes",
            "-o", "synth.chorus.active=yes",
            "-F", str(raw_wav),
            str(SF2_PATH),
            str(mid_path),
        ]
        subprocess.run(cmd_fs, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        # Read rendered samples
        with wave.open(str(raw_wav), "rb") as wf:
            n_ch = wf.getnchannels()
            n_frames = wf.getnframes()
            raw_bytes = wf.readframes(n_frames)

        samples = np.frombuffer(raw_bytes, dtype=np.int16).astype(np.float32) / 32768.0
        samples = samples.reshape(-1, n_ch)

        # Seamless loop folding (overlap-add reverb tail)
        loop_samples = int(round((self.total_beats * 60.0 / self.bpm) * SAMPLE_RATE))
        if is_loop and len(samples) > loop_samples:
            body = samples[:loop_samples].copy()
            tail = samples[loop_samples:]
            add_len = min(len(tail), len(body))
            fade = np.linspace(1.0, 0.0, add_len, dtype=np.float32)[:, None]
            body[:add_len] += tail[:add_len] * fade
            samples = body
        elif not is_loop:
            # Gentle fade out at end
            fade_len = int(0.2 * SAMPLE_RATE)
            if len(samples) > fade_len:
                samples[-fade_len:] *= np.linspace(1.0, 0.0, fade_len)[:, None]

        # Normalize headroom to -1.0 dB
        peak = float(np.max(np.abs(samples)))
        if peak > 1e-4:
            samples = samples * (0.89 / peak)

        # Write clean WAV
        output_wav.parent.mkdir(parents=True, exist_ok=True)
        pcm = np.clip(samples * 32767.0, -32768, 32767).astype(np.int16)
        with wave.open(str(output_wav), "wb") as wf:
            wf.setnchannels(n_ch)
            wf.setsampwidth(2)
            wf.setframerate(SAMPLE_RATE)
            wf.writeframes(pcm.tobytes())

        mid_path.unlink(missing_ok=True)
        raw_wav.unlink(missing_ok=True)

        # Encode pristine OGG Vorbis stem if oggenc is available
        out_ogg = output_wav.with_suffix(".ogg")
        oggenc = shutil.which("oggenc") or ("/opt/homebrew/bin/oggenc" if pathlib.Path("/opt/homebrew/bin/oggenc").exists() else None)
        if oggenc:
            subprocess.run([oggenc, "-Q", "-q", "6", "-o", str(out_ogg), str(output_wav)], check=True)
            output_wav.unlink(missing_ok=True)
            print(f"  [Rendered OGG] {out_ogg.name} ({len(samples)/SAMPLE_RATE:.1f}s)")
        else:
            print(f"  [Rendered WAV] {output_wav.name} ({len(samples)/SAMPLE_RATE:.1f}s)")


# ==============================================================================
# Movement 1: Docked ("Station Sanctuary" — 60 BPM, 4/4, 64 bars, 256.0s)
# Serene, noble symphonic adagio across 4 expansive movements in G major / E minor.
# Zero mechanical arpeggio loops; expressive orchestral phrasing.
# ==============================================================================
def render_docked():
    print("Composing Docked Movement (Station Sanctuary — 64-Bar Symphonic Suite)...")
    bpm = 60.0
    bpb = 4
    bars = 64

    # 64-bar sprawling harmonic progression across 4 movements:
    # Mov I (bars 0-15): Station Sanctuary Awakening (G maj - Em - C - D)
    # Mov II (bars 16-31): The Orbital Citadel (G - Bm - Em - Cmaj7 - Am7 - D7)
    # Mov III (bars 32-47): The Grand Concourse (Cmaj7 - D - Bm7 - Em - Am7 - D7 - G)
    # Mov IV (bars 48-63): Starlight Haven (G - Em7 - Cmaj7 - Dsus4 - D - G)
    chords_64 = [
        # --- Mov I: Sanctuary Awakening (0-15) ---
        ([55, 59, 62, 67], [43, 47]),  # G maj (G2, B2)
        ([55, 59, 62, 67], [43, 47]),  # G maj
        ([52, 55, 59, 64], [40, 47]),  # E min (E2, B2)
        ([52, 55, 59, 64], [40, 47]),  # E min
        ([48, 52, 55, 60], [36, 43]),  # C maj (C2, G2)
        ([48, 52, 55, 60], [36, 43]),  # C maj
        ([50, 54, 57, 62], [38, 45]),  # D maj (D2, A2)
        ([50, 54, 57, 62], [38, 45]),  # D maj
        ([55, 59, 62, 67], [43, 47]),  # G maj
        ([55, 59, 62, 67], [43, 47]),  # G maj
        ([52, 55, 59, 64], [40, 47]),  # E min
        ([52, 55, 59, 64], [40, 47]),  # E min
        ([48, 52, 55, 60], [36, 43]),  # C maj
        ([45, 48, 52, 57], [33, 40]),  # A min (A1, E2)
        ([50, 54, 57, 62], [38, 45]),  # D maj
        ([50, 54, 57, 60], [38, 45]),  # D7

        # --- Mov II: The Orbital Citadel (16-31) ---
        ([55, 59, 62, 67], [43, 47]),  # G maj
        ([47, 50, 54, 59], [35, 42]),  # B min (B1, F#2)
        ([52, 55, 59, 64], [40, 47]),  # E min
        ([48, 52, 55, 59], [36, 43]),  # Cmaj7
        ([45, 48, 52, 55], [33, 40]),  # Am7
        ([50, 54, 57, 60], [38, 45]),  # D7
        ([55, 59, 62, 67], [43, 47]),  # G maj
        ([55, 59, 62, 67], [43, 47]),  # G maj
        ([48, 52, 55, 59], [36, 43]),  # Cmaj7
        ([50, 54, 57, 62], [38, 45]),  # D maj
        ([47, 50, 54, 57], [35, 42]),  # Bm7
        ([52, 55, 59, 64], [40, 47]),  # E min
        ([45, 48, 52, 55], [33, 40]),  # Am7
        ([45, 48, 52, 55], [33, 40]),  # Am7
        ([50, 54, 57, 60], [38, 45]),  # D7
        ([55, 59, 62, 67], [43, 47]),  # G maj

        # --- Mov III: The Grand Concourse (32-47) ---
        ([48, 52, 55, 59], [36, 43]),  # Cmaj7
        ([48, 52, 55, 59], [36, 43]),  # Cmaj7
        ([50, 54, 57, 62], [38, 45]),  # D maj
        ([50, 54, 57, 62], [38, 45]),  # D maj
        ([47, 50, 54, 57], [35, 42]),  # Bm7
        ([52, 55, 59, 64], [40, 47]),  # E min
        ([45, 48, 52, 55], [33, 40]),  # Am7
        ([50, 54, 57, 60], [38, 45]),  # D7
        ([55, 59, 62, 67], [43, 47]),  # G maj
        ([52, 55, 59, 62], [40, 47]),  # Em7
        ([48, 52, 55, 59], [36, 43]),  # Cmaj7
        ([45, 48, 52, 55], [33, 40]),  # Am7
        ([50, 54, 57, 62], [38, 45]),  # D maj
        ([50, 54, 57, 60], [38, 45]),  # D7
        ([55, 59, 62, 67], [43, 47]),  # G maj
        ([55, 59, 62, 67], [43, 47]),  # G maj

        # --- Mov IV: Starlight Haven (48-63) ---
        ([55, 59, 62, 67], [43, 47]),  # G maj
        ([52, 55, 59, 62], [40, 47]),  # Em7
        ([48, 52, 55, 59], [36, 43]),  # Cmaj7
        ([50, 55, 57, 62], [38, 45]),  # Dsus4
        ([50, 54, 57, 62], [38, 45]),  # D maj
        ([55, 59, 62, 67], [43, 47]),  # G maj
        ([48, 52, 55, 59], [36, 43]),  # Cmaj7
        ([50, 54, 57, 60], [38, 45]),  # D7
        ([55, 59, 62, 67], [43, 47]),  # G maj
        ([52, 55, 59, 64], [40, 47]),  # E min
        ([45, 48, 52, 55], [33, 40]),  # Am7
        ([50, 54, 57, 62], [38, 45]),  # D maj
        ([48, 52, 55, 59], [36, 43]),  # Cmaj7
        ([50, 54, 57, 60], [38, 45]),  # D7
        ([55, 59, 62, 67], [43, 47]),  # G maj
        ([55, 59, 62, 67], [43, 47]),  # G maj
    ]

    # 1. Strings Stem: Full warm string orchestra (Violins, Violas, Cellos, Basses)
    s_b = StemBuilder(bpm, bpb, bars)
    s_b.setup_channel(0, GM_STRINGS_1, pan=40, volume=105)
    s_b.setup_channel(1, GM_STRINGS_2, pan=88, volume=95)
    s_b.setup_channel(2, GM_CELLO, pan=96, volume=100)
    s_b.setup_channel(3, GM_CONTRABASS, pan=105, volume=90)

    for i, (upper, bass) in enumerate(chords_64):
        beat = i * 4.0
        # Legato violins / violas playing rich harmonies
        s_b.add_chord(0, upper[1:], beat, 3.95, 80)
        s_b.add_note(1, upper[0], beat, 3.95, 76)
        s_b.add_note(2, bass[1], beat, 3.95, 84)
        s_b.add_note(3, bass[0], beat, 3.95, 78)
        # Lyrical violin lead on alternate measures
        if i % 4 == 1:
            s_b.add_note(0, upper[-1] + 12, beat + 1.0, 2.8, 86)
        elif i % 4 == 3:
            s_b.add_note(0, upper[-2] + 12, beat + 1.5, 2.2, 84)

    s_b.render_to_wav(MUSIC_DIR / "docked_strings.wav")

    # 2. Winds Stem: Concert Flute melody & sparse Concert Harp color (NO repetitive loops)
    w_b = StemBuilder(bpm, bpb, bars)
    w_b.setup_channel(0, GM_HARP, pan=30, volume=94)
    w_b.setup_channel(1, GM_FLUTE, pan=60, volume=102)

    # Solo singing flute with expressive rests between phrases
    flute_phrases = [
        # (beat, pitch, dur)
        (4.0, 71, 2.5), (7.0, 74, 1.8), (12.0, 76, 2.8), (15.0, 74, 1.5),
        (24.0, 71, 2.0), (27.0, 69, 2.0), (30.0, 67, 3.2),
        (68.0, 74, 2.5), (71.0, 76, 2.0), (76.0, 79, 3.0), (80.0, 78, 2.0),
        (92.0, 74, 2.2), (95.0, 72, 2.0), (98.0, 71, 3.5),
        (132.0, 71, 2.5), (135.0, 74, 2.0), (140.0, 76, 3.0),
        (156.0, 74, 2.0), (158.0, 72, 2.0), (160.0, 71, 3.8),
        (196.0, 74, 2.5), (200.0, 76, 2.5), (204.0, 79, 3.5),
        (220.0, 76, 2.0), (222.0, 74, 2.0), (224.0, 71, 4.0),
    ]
    for b, p, d in flute_phrases:
        w_b.add_note(1, p, b, d, 82)

    # Harp plays ONLY delicate rolled chords on phrase entrances (bars 0, 16, 32, 48)
    for bar_idx in [0, 16, 32, 48]:
        b = bar_idx * 4.0
        c_notes = chords_64[bar_idx][0]
        for step, p in enumerate(c_notes):
            w_b.add_note(0, p + 12, b + step * 0.35, 2.5, 72)

    w_b.render_to_wav(MUSIC_DIR / "docked_winds.wav")

    # 3. Brass Stem: Warm, noble French Horn chorale
    b_b = StemBuilder(bpm, bpb, bars)
    b_b.setup_channel(0, GM_FRENCH_HORN, pan=50, volume=96, reverb=90)

    for i in range(bars):
        if i % 4 == 0:
            beat = i * 4.0
            upper = chords_64[i][0]
            bass = chords_64[i][1]
            b_b.add_note(0, bass[1] + 12, beat, 7.5, 74)
            b_b.add_note(0, upper[1], beat, 7.5, 70)

    b_b.render_to_wav(MUSIC_DIR / "docked_brass.wav")

    # 4. Percussion Stem: Soft tubular chimes on major 16-bar movement transitions only
    p_b = StemBuilder(bpm, bpb, bars)
    p_b.setup_channel(0, GM_TUBULAR_BELLS, pan=75, volume=80, reverb=95)

    for bar_idx in [0, 16, 32, 48]:
        p_b.add_note(0, 79, bar_idx * 4.0, 4.0, 68)  # G5 chime

    p_b.render_to_wav(MUSIC_DIR / "docked_percussion.wav")


# ==============================================================================
# Movement 2: Approach ("The Blue Danube" Waltz, Op. 314 — 138 BPM, 3/4, 64 bars)
# Authentic Johann Strauss II waltz suite for docking maneuvers.
# ==============================================================================
def render_approach():
    print("Composing Approach Movement (The Blue Danube Waltz — Full 64-Bar Suite)...")
    bpm = 138.0
    bpb = 3  # 3/4 waltz time
    bars = 64

    s_b = StemBuilder(bpm, bpb, bars)
    s_b.setup_channel(0, GM_STRINGS_1, pan=38, volume=108)
    s_b.setup_channel(1, GM_CELLO, pan=95, volume=104)
    s_b.setup_channel(2, GM_PIZZICATO, pan=50, volume=95)

    # Johann Strauss II: Full Waltz Suite in D major
    # Part 1: Theme 1A (Measures 0-15)
    # Part 2: Theme 1A Variation & Lyrical Continuation (Measures 16-31)
    # Part 3: Theme 1B Cascading Waltz Arches (Measures 32-47)
    # Part 4: Waltz No. 2 Grand Suite & Finale (Measures 48-63)
    melody_notes = [
        # --- Part 1: Theme 1A (bars 0-15) ---
        (0.0, 62, 0.9), (1.0, 66, 0.9), (2.0, 69, 0.9), (3.0, 81, 1.8), (5.0, 81, 0.9),
        (6.0, 62, 0.9), (7.0, 66, 0.9), (8.0, 69, 0.9), (9.0, 78, 1.8), (11.0, 78, 0.9),
        (12.0, 62, 0.9), (13.0, 66, 0.9), (14.0, 69, 0.9), (15.0, 74, 1.8), (17.0, 74, 0.9),
        (18.0, 61, 0.9), (19.0, 64, 0.9), (20.0, 69, 0.9), (21.0, 79, 1.8), (23.0, 79, 0.9),
        (24.0, 61, 0.9), (25.0, 64, 0.9), (26.0, 69, 0.9), (27.0, 79, 1.8), (29.0, 79, 0.9),
        (30.0, 61, 0.9), (31.0, 64, 0.9), (32.0, 69, 0.9), (33.0, 76, 1.8), (35.0, 76, 0.9),
        (36.0, 61, 0.9), (37.0, 64, 0.9), (38.0, 69, 0.9), (39.0, 73, 1.8), (41.0, 73, 0.9),
        (42.0, 62, 0.9), (43.0, 66, 0.9), (44.0, 69, 0.9), (45.0, 74, 2.8),

        # --- Part 2: Theme 1A Variation & Continuation (bars 16-31) ---
        (48.0, 62, 0.9), (49.0, 66, 0.9), (50.0, 69, 0.9), (51.0, 81, 1.8), (53.0, 81, 0.9),
        (54.0, 62, 0.9), (55.0, 66, 0.9), (56.0, 69, 0.9), (57.0, 86, 1.8), (59.0, 85, 0.9),
        (60.0, 83, 1.4), (62.0, 81, 1.4), (63.0, 79, 0.9), (64.0, 78, 0.9), (65.0, 76, 0.9),
        (66.0, 74, 1.8), (68.0, 76, 0.9), (69.0, 78, 1.8), (71.0, 81, 0.9),
        (72.0, 61, 0.9), (73.0, 64, 0.9), (74.0, 69, 0.9), (75.0, 83, 1.8), (77.0, 81, 0.9),
        (78.0, 79, 1.4), (80.0, 78, 1.4), (81.0, 76, 0.9), (82.0, 74, 0.9), (83.0, 73, 0.9),
        (84.0, 74, 1.8), (86.0, 78, 0.9), (87.0, 81, 1.8), (89.0, 86, 0.9),
        (90.0, 62, 0.9), (91.0, 66, 0.9), (92.0, 69, 0.9), (93.0, 74, 2.8),

        # --- Part 3: Theme 1B Cascading Waltz Arches (bars 32-47) ---
        (96.0, 78, 0.9), (97.0, 80, 0.9), (98.0, 81, 0.9), (99.0, 90, 1.8), (101.0, 88, 0.9),
        (102.0, 76, 0.9), (103.0, 78, 0.9), (104.0, 79, 0.9), (105.0, 88, 1.8), (107.0, 86, 0.9),
        (108.0, 74, 0.9), (109.0, 76, 0.9), (110.0, 78, 0.9), (111.0, 86, 1.8), (113.0, 85, 0.9),
        (114.0, 71, 0.9), (115.0, 73, 0.9), (116.0, 74, 0.9), (117.0, 83, 1.8), (119.0, 81, 0.9),
        (120.0, 68, 0.9), (121.0, 71, 0.9), (122.0, 76, 0.9), (123.0, 80, 1.8), (125.0, 83, 0.9),
        (126.0, 69, 0.9), (127.0, 73, 0.9), (128.0, 76, 0.9), (129.0, 81, 1.8), (131.0, 85, 0.9),
        (132.0, 71, 0.9), (133.0, 74, 0.9), (134.0, 78, 0.9), (135.0, 83, 1.8), (137.0, 86, 0.9),
        (138.0, 73, 0.9), (139.0, 76, 0.9), (140.0, 79, 0.9), (141.0, 81, 2.8),

        # --- Part 4: Waltz No. 2 Grand Suite & Cadence (bars 48-63) ---
        (144.0, 81, 0.9), (145.0, 90, 1.4), (146.0, 88, 0.9), (147.0, 86, 1.8), (149.0, 85, 0.9),
        (150.0, 83, 0.9), (151.0, 91, 1.4), (152.0, 90, 0.9), (153.0, 88, 1.8), (155.0, 86, 0.9),
        (156.0, 85, 0.9), (157.0, 93, 1.4), (158.0, 91, 0.9), (159.0, 90, 1.8), (161.0, 88, 0.9),
        (162.0, 90, 0.9), (163.0, 86, 0.9), (164.0, 81, 0.9), (165.0, 74, 2.8),
        (168.0, 86, 0.9), (169.0, 90, 0.9), (170.0, 93, 0.9), (171.0, 95, 1.8), (173.0, 93, 0.9),
        (174.0, 91, 0.9), (175.0, 88, 0.9), (176.0, 85, 0.9), (177.0, 86, 1.8), (179.0, 81, 0.9),
        (180.0, 78, 0.9), (181.0, 81, 0.9), (182.0, 86, 0.9), (183.0, 88, 1.8), (185.0, 85, 0.9),
        (186.0, 86, 0.9), (187.0, 81, 0.9), (188.0, 74, 0.9), (189.0, 74, 2.8),
    ]

    for b, p, d in melody_notes:
        s_b.add_note(0, p, b, d, 92)

    # Harmonic root schedule for the 64 measures
    # D major (50), A major (45), G major (43), E minor (40), B minor (47)
    roots_64 = [
        # 0-15: Theme 1A
        50, 50, 50, 50, 50, 50, 45, 45,
        45, 45, 45, 45, 45, 45, 50, 50,
        # 16-31: Theme 1A Var
        50, 50, 50, 50, 43, 43, 50, 50,
        45, 45, 45, 45, 50, 50, 50, 50,
        # 32-47: Theme 1B
        50, 50, 43, 43, 40, 40, 45, 45,
        40, 40, 45, 45, 47, 47, 45, 45,
        # 48-63: Waltz No. 2
        45, 45, 50, 50, 45, 45, 50, 50,
        50, 50, 43, 43, 45, 45, 50, 50,
    ]

    # Viennese waltz accompaniment (Bass on 1, pizz on 2 & 3)
    for m in range(bars):
        beat = m * 3.0
        root = roots_64[m]
        # Cello bass on beat 1
        s_b.add_note(1, root, beat, 1.4, 94)
        # Pizz offbeat chords on beats 2 and 3
        chord = [root + 16, root + 19, root + 24] if root in [50, 43] else [root + 16, root + 19, root + 23]
        s_b.add_chord(2, chord, beat + 1.0, 0.7, 78)
        s_b.add_chord(2, chord, beat + 2.0, 0.7, 78)

    s_b.render_to_wav(MUSIC_DIR / "approach_strings.wav")

    # 2. Winds: Flute singing melody & Concert Harp glissandi
    w_b = StemBuilder(bpm, bpb, bars)
    w_b.setup_channel(0, GM_FLUTE, pan=58, volume=105)
    w_b.setup_channel(1, GM_HARP, pan=28, volume=96)

    for b, p, d in melody_notes:
        w_b.add_note(0, p, b, d, 86)

    # Harp sweeps at structural cadences
    cadence_bars = [15, 31, 47, 63]
    for cb in cadence_bars:
        c_beat = cb * 3.0
        for i, p in enumerate([62, 66, 69, 74, 78, 81, 86]):
            w_b.add_note(1, p, c_beat + i * 0.25, 0.8, 84)

    w_b.render_to_wav(MUSIC_DIR / "approach_winds.wav")

    # 3. Brass: French Horn warm chorale on phrase openings
    b_b = StemBuilder(bpm, bpb, bars)
    b_b.setup_channel(0, GM_FRENCH_HORN, pan=48, volume=98)

    for m in range(bars):
        if m % 2 == 0:
            beat = m * 3.0
            root = roots_64[m]
            b_b.add_note(0, root + 12, beat, 4.5, 76)

    b_b.render_to_wav(MUSIC_DIR / "approach_brass.wav")

    # 4. Percussion: Timpani downbeats on major structural cadences only
    p_b = StemBuilder(bpm, bpb, bars)
    p_b.setup_channel(0, GM_TIMPANI, pan=68, volume=96)

    # Accent phrase starts & cadences (bars 0, 16, 32, 48, 56, 60, 63)
    timpani_bars = [0, 8, 16, 24, 32, 40, 48, 56, 60, 62, 63]
    for m in timpani_bars:
        beat = m * 3.0
        root = roots_64[m]
        p_b.add_note(0, root, beat, 1.2, 85)

    p_b.render_to_wav(MUSIC_DIR / "approach_percussion.wav")


# ==============================================================================
# Movement 3: Cruise ("Deep Space Drift" — 60 BPM, 4/4, 64 bars, 256.0s)
# Vast, majestic, continuous symphonic deep space in 4 sprawling movements.
# Zero repetitive beats; pure cosmic orchestral serenity.
# ==============================================================================
def render_cruise():
    print("Composing Cruise Movement (Deep Space Drift — 64-Bar Symphonic Suite)...")
    bpm = 60.0
    bpb = 4
    bars = 64

    # 64-bar sprawling chord progression across 4 movements (16 bars each):
    # Mov I (bars 0-15): Deep Interstellar Drift (D minor modal)
    # Mov II (bars 16-31): The Outer Rim (F major / Bb major lyrical)
    # Mov III (bars 32-47): Galactic Horizon (G minor / D minor contemplative)
    # Mov IV (bars 48-63): Frontier Core Transit (Noble French Horn chorale)
    chords_64 = [
        # --- Movement I (0-15) ---
        ([50, 57, 62, 65], 38),  # Dm (D2)
        ([50, 57, 60, 65], 38),  # Dm7
        ([46, 53, 57, 62], 34),  # Bbmaj7 (Bb1)
        ([46, 53, 55, 62], 34),  # Bb6
        ([43, 50, 55, 58], 31),  # Gm (G1)
        ([43, 50, 53, 58], 31),  # Gm7
        ([45, 52, 57, 62], 33),  # Asus4 (A1)
        ([45, 52, 57, 61], 33),  # A7
        ([50, 57, 62, 65], 38),  # Dm
        ([50, 57, 62, 69], 38),  # Dm9
        ([53, 57, 60, 64], 41),  # Fmaj7 (F2)
        ([53, 57, 59, 65], 41),  # F6
        ([48, 55, 59, 64], 36),  # Cmaj7 (C2)
        ([48, 55, 57, 64], 36),  # C6
        ([45, 52, 55, 62], 33),  # A7sus4
        ([45, 52, 57, 61], 33),  # A7

        # --- Movement II (16-31) ---
        ([46, 53, 57, 62], 34),  # Bbmaj7
        ([53, 57, 60, 64], 41),  # Fmaj7
        ([43, 50, 53, 58], 31),  # Gm7
        ([50, 57, 60, 65], 38),  # Dm7
        ([51, 55, 58, 62], 39),  # Ebmaj7 (Eb2)
        ([46, 53, 57, 62], 34),  # Bbmaj7
        ([48, 53, 55, 60], 36),  # Csus4
        ([48, 52, 55, 60], 36),  # C
        ([53, 57, 60, 64], 41),  # Fmaj7
        ([45, 52, 55, 60], 33),  # Am7
        ([46, 53, 57, 62], 34),  # Bbmaj7
        ([50, 57, 62, 65], 38),  # Dm
        ([43, 50, 53, 58], 31),  # Gm7
        ([48, 52, 55, 58], 36),  # C7
        ([53, 57, 60, 64], 41),  # Fmaj7
        ([45, 52, 57, 61], 33),  # A7

        # --- Movement III (32-47) ---
        ([50, 57, 62, 65], 38),  # Dm
        ([43, 50, 53, 58], 31),  # Gm7
        ([48, 52, 55, 58], 36),  # C7
        ([53, 57, 60, 64], 41),  # Fmaj7
        ([46, 53, 57, 62], 34),  # Bbmaj7
        ([40, 46, 49, 55], 28),  # Edim7 (E1)
        ([45, 52, 55, 62], 33),  # A7sus4
        ([45, 52, 57, 61], 33),  # A7
        ([50, 57, 62, 69], 38),  # Dm9
        ([46, 53, 57, 62], 34),  # Bbmaj7
        ([43, 50, 55, 62], 31),  # Gm9
        ([50, 57, 62, 65], 38),  # Dm
        ([46, 53, 57, 62], 34),  # Bbmaj7
        ([48, 52, 55, 60], 36),  # C
        ([50, 57, 62, 65], 38),  # Dm
        ([50, 55, 57, 62], 38),  # Dsus4

        # --- Movement IV (48-63) ---
        ([50, 57, 62, 65], 38),  # Dm
        ([48, 57, 62, 65], 36),  # Dm/C
        ([46, 53, 57, 62], 34),  # Bbmaj7
        ([43, 50, 53, 58], 31),  # Gm7
        ([40, 46, 50, 55], 28),  # Em7b5
        ([45, 52, 57, 61], 33),  # A7
        ([50, 57, 62, 65], 38),  # Dm
        ([48, 57, 62, 65], 36),  # Dm/C
        ([46, 53, 57, 62], 34),  # Bbmaj7
        ([45, 53, 57, 60], 33),  # F/A
        ([43, 50, 53, 58], 31),  # Gm7
        ([41, 50, 57, 62], 29),  # Dm/F
        ([51, 55, 58, 62], 39),  # Ebmaj7
        ([45, 52, 55, 62], 33),  # A7sus4
        ([45, 52, 57, 61], 33),  # A7
        ([50, 57, 62, 65], 38),  # Dm
    ]

    # 1. Strings: Expansive legato string orchestra & soaring lyrical violin lines
    s_b = StemBuilder(bpm, bpb, bars)
    s_b.setup_channel(0, GM_STRINGS_1, pan=38, volume=104)
    s_b.setup_channel(1, GM_CELLO, pan=96, volume=100)
    s_b.setup_channel(2, GM_CONTRABASS, pan=105, volume=94)

    for i, (upper, bass) in enumerate(chords_64):
        beat = i * 4.0
        s_b.add_chord(0, upper, beat, 3.95, 78)
        s_b.add_note(1, bass + 12, beat, 3.95, 84)
        s_b.add_note(2, bass, beat, 3.95, 80)
        # Soaring high solo violin on second halves of phrases
        if i % 2 == 1:
            s_b.add_note(0, upper[-1] + 12, beat, 3.8, 84)

    s_b.render_to_wav(MUSIC_DIR / "cruise_strings.wav")

    # 2. Winds: Concert Flute singing motifs & sparse Concert Harp color (NO repetitive loops)
    w_b = StemBuilder(bpm, bpb, bars)
    w_b.setup_channel(0, GM_HARP, pan=28, volume=94)
    w_b.setup_channel(1, GM_FLUTE, pan=62, volume=100)

    # Flute lyrical melodies spaced out with natural breathing room
    for i in range(bars):
        beat = i * 4.0
        upper = chords_64[i][0]
        if i % 8 == 1:
            w_b.add_note(1, upper[-1] + 12, beat + 0.5, 3.2, 82)
            w_b.add_note(1, upper[-2] + 12, beat + 4.0, 2.5, 78)
        elif i % 8 == 5:
            w_b.add_note(1, upper[1] + 12, beat + 1.0, 2.8, 80)
            w_b.add_note(1, upper[0] + 12, beat + 4.0, 3.5, 76)

    # Delicate harp glissandi on 16-bar phrase boundaries only (bars 0, 16, 32, 48)
    for bar_idx in [0, 16, 32, 48]:
        b = bar_idx * 4.0
        for step, p in enumerate([chords_64[bar_idx][0][0], chords_64[bar_idx][0][1], chords_64[bar_idx][0][2], chords_64[bar_idx][0][3]]):
            w_b.add_note(0, p + 12, b + step * 0.4, 2.0, 70)

    w_b.render_to_wav(MUSIC_DIR / "cruise_winds.wav")

    # 3. Brass: Warm, noble French Horns
    b_b = StemBuilder(bpm, bpb, bars)
    b_b.setup_channel(0, GM_FRENCH_HORN, pan=48, volume=96)

    for i, (upper, bass) in enumerate(chords_64):
        beat = i * 4.0
        if i % 2 == 0:
            b_b.add_note(0, bass + 12, beat, 7.8, 74)
            b_b.add_note(0, upper[1], beat, 7.8, 70)

    b_b.render_to_wav(MUSIC_DIR / "cruise_brass.wav")

    # 4. Percussion: ZERO repetitive beat!
    # Only distant, soft tubular bells on movement boundaries (bars 0, 32, 48)
    p_b = StemBuilder(bpm, bpb, bars)
    p_b.setup_channel(0, GM_TUBULAR_BELLS, pan=72, volume=82, reverb=95)

    p_b.add_note(0, 62, 0.0, 4.0, 70)    # D4 chime at start
    p_b.add_note(0, 65, 128.0, 4.0, 68)  # F4 chime at bar 32
    p_b.add_note(0, 62, 192.0, 4.0, 72)  # D4 chime at bar 48

    p_b.render_to_wav(MUSIC_DIR / "cruise_percussion.wav")


# ==============================================================================
# Movement 4: Combat ("Skirmish at Lave" — 124 BPM, 4/4, 32 bars, 62.0s)
# High-energy dramatic orchestral battle theme across 4 dynamic combat movements.
# ==============================================================================
def render_combat():
    print("Composing Combat Movement (Skirmish at Lave — 32-Bar Battle Suite)...")
    bpm = 124.0
    bpb = 4
    bars = 32

    # Roots for the 32 bars across 4 phrases (8 bars each):
    # Phase 1 (0-7): Dm (50) - Dm - Dm - Dm - Bb (46) - Bb - A (45) - A
    # Phase 2 (8-15): Gm (43) - Gm - Dm (50) - Dm - Bb (46) - C (48) - Dm (50) - Dm
    # Phase 3 (16-23): F (41) - F - C (48) - C - Dm (50) - Dm - A (45) - A
    # Phase 4 (24-31): Dm (50) - Gm (43) - Bb (46) - C (48) - Dm (50) - A (45) - Dm (50) - Dm
    roots_32 = [
        50, 50, 50, 50, 46, 46, 45, 45,
        43, 43, 50, 50, 46, 48, 50, 50,
        41, 41, 48, 48, 50, 50, 45, 45,
        50, 43, 46, 48, 50, 45, 50, 50,
    ]

    # 1. Strings: Rhythmic driving 16th-note staccato ostinato
    s_b = StemBuilder(bpm, bpb, bars)
    s_b.setup_channel(0, GM_STRINGS_1, pan=38, volume=112)
    s_b.setup_channel(1, GM_CELLO, pan=96, volume=108)

    for m in range(bars):
        b_base = m * 4.0
        pitch = roots_32[m]
        for step in range(16):
            s_b.add_note(1, pitch, b_base + step * 0.25, 0.20, 96 if step % 4 == 0 else 80)
            if step in [0, 6, 10, 12]:
                s_b.add_note(0, pitch + 24, b_base + step * 0.25, 0.35, 104)

    s_b.render_to_wav(MUSIC_DIR / "combat_strings.wav")

    # 2. Winds: High dramatic flute runs on alternating phrases
    w_b = StemBuilder(bpm, bpb, bars)
    w_b.setup_channel(0, GM_FLUTE, pan=58, volume=106)
    for m in range(bars):
        b_base = m * 4.0
        pitch = roots_32[m]
        if m % 4 == 1:
            for i, p in enumerate([pitch + 24, pitch + 27, pitch + 31, pitch + 36, pitch + 35, pitch + 31]):
                w_b.add_note(0, p, b_base + i * 0.35, 0.3, 94)
        elif m % 4 == 3:
            for i, p in enumerate([pitch + 36, pitch + 33, pitch + 31, pitch + 27]):
                w_b.add_note(0, p, b_base + 1.0 + i * 0.35, 0.3, 92)

    w_b.render_to_wav(MUSIC_DIR / "combat_winds.wav")

    # 3. Brass: Heavy stabs and French Horn fanfares
    b_b = StemBuilder(bpm, bpb, bars)
    b_b.setup_channel(0, GM_FRENCH_HORN, pan=45, volume=110)
    b_b.setup_channel(1, GM_TRUMPET, pan=75, volume=108)

    for m in range(bars):
        b_base = m * 4.0
        pitch = roots_32[m]
        # French Horn accent chords
        if m % 2 == 0:
            b_b.add_chord(0, [pitch + 12, pitch + 19], b_base, 1.2, 106)
        else:
            b_b.add_chord(1, [pitch + 24, pitch + 28], b_base + 2.0, 0.8, 104)

    b_b.render_to_wav(MUSIC_DIR / "combat_brass.wav")

    # 4. Percussion: Timpani battle rhythm
    p_b = StemBuilder(bpm, bpb, bars)
    p_b.setup_channel(0, GM_TIMPANI, pan=68, volume=115)

    for m in range(bars):
        b_base = m * 4.0
        pitch = roots_32[m]
        p_b.add_note(0, pitch, b_base, 0.4, 114)
        if m % 4 == 3:
            p_b.add_note(0, pitch, b_base + 2.0, 0.3, 105)
            p_b.add_note(0, pitch, b_base + 3.0, 0.3, 110)

    p_b.render_to_wav(MUSIC_DIR / "combat_percussion.wav")


# ==============================================================================
# Movement 5: Thargoid ("Alien Dread" — 110 BPM, 8 bars, 17.5s)
# Eerie, dissonant string clusters and alien tension.
# ==============================================================================
def render_thargoid():
    print("Composing Thargoid Movement (Alien Dread)...")
    bpm = 110.0
    bpb = 4
    bars = 8

    # Diminished / chromatic alien clusters
    s_b = StemBuilder(bpm, bpb, bars)
    s_b.setup_channel(0, GM_STRINGS_2, pan=40, volume=105)
    s_b.setup_channel(1, GM_CELLO, pan=95, volume=100)

    for m in range(bars):
        b = m * 4.0
        # Dissonant tritone chord (B, F, G#)
        s_b.add_chord(0, [59, 65, 68], b, 3.9, 85)
        s_b.add_note(1, 35, b, 3.9, 90)

    s_b.render_to_wav(MUSIC_DIR / "thargoid_strings.wav")

    w_b = StemBuilder(bpm, bpb, bars)
    w_b.setup_channel(0, GM_OBOE, pan=60, volume=100)
    for m in range(bars):
        b = m * 4.0
        if m % 2 == 0:
            w_b.add_note(0, 68, b + 1.0, 2.5, 88)

    w_b.render_to_wav(MUSIC_DIR / "thargoid_winds.wav")

    b_b = StemBuilder(bpm, bpb, bars)
    b_b.setup_channel(0, GM_FRENCH_HORN, pan=48, volume=102)
    for m in range(bars):
        b = m * 4.0
        b_b.add_note(0, 47, b, 3.8, 86)

    b_b.render_to_wav(MUSIC_DIR / "thargoid_brass.wav")

    p_b = StemBuilder(bpm, bpb, bars)
    p_b.setup_channel(0, GM_TIMPANI, pan=68, volume=105)
    for m in range(bars):
        b = m * 4.0
        p_b.add_note(0, 47, b, 1.2, 95)
        p_b.add_note(0, 47, b + 2.0, 0.8, 85)

    p_b.render_to_wav(MUSIC_DIR / "thargoid_percussion.wav")


# ==============================================================================
# Movement 6: Hyperspace ("Witchspace Transit" — 96 BPM, 16 bars, 40.0s)
# Majestic 16-bar symphonic transit suite: ascending quartal entry, conduit surge,
# high-speed serenity, and triumphant Picardy cadence. Sample-accurate loop.
# ==============================================================================
def render_hyperspace():
    print("Composing Hyperspace Movement (Witchspace Transit — 16-Bar Symphonic Suite)...")
    bpm = 96.0
    bpb = 4
    bars = 16

    chords_16 = [
        ([50, 57, 62, 65, 69], 38),   # 0: Dm9
        ([50, 57, 62, 65, 69], 38),   # 1: Dm9
        ([43, 50, 55, 58, 65], 34),   # 2: Gm7
        ([43, 50, 55, 58, 65], 34),   # 3: Gm7
        ([48, 55, 58, 62, 64], 36),   # 4: C9
        ([48, 55, 58, 62, 64], 36),   # 5: C9
        ([41, 48, 53, 57, 64], 33),   # 6: Fmaj7
        ([41, 48, 53, 57, 64], 33),   # 7: Fmaj7
        ([46, 53, 57, 62, 65], 35),   # 8: Bbmaj7
        ([46, 53, 57, 62, 65], 35),   # 9: Bbmaj7
        ([52, 58, 62, 67, 70], 36),   # 10: Em7b5
        ([45, 52, 57, 62, 67], 37),   # 11: A7sus4
        ([45, 52, 57, 61, 67], 37),   # 12: A7
        ([50, 57, 62, 67, 72], 38),   # 13: Dsus4
        ([50, 57, 62, 66, 69], 38),   # 14: D major
        ([50, 57, 62, 66, 74], 38),   # 15: D major (Picardy resolve)
    ]

    # 1. Strings: Full rich strings (Violins, Violas, Celli)
    s_b = StemBuilder(bpm, bpb, bars)
    s_b.setup_channel(0, GM_STRINGS_1, pan=45, volume=112)
    s_b.setup_channel(1, GM_CELLO, pan=72, volume=108)

    for m in range(bars):
        beat = m * 4.0
        notes, bass = chords_16[m]
        s_b.add_chord(0, notes, beat, 3.9, 82 + (m % 4) * 4)
        s_b.add_note(1, bass, beat, 3.9, 88)
        if m in [4, 5, 6, 7, 12, 13, 14, 15]:
            lead_pitch = notes[-1] + 12
            s_b.add_note(0, lead_pitch, beat + 1.0, 1.8, 92)
            s_b.add_note(0, lead_pitch + 2, beat + 3.0, 0.9, 88)

    s_b.render_to_wav(MUSIC_DIR / "hyperspace_strings.wav", is_loop=True)

    # 2. Woodwinds & Concert Harp
    w_b = StemBuilder(bpm, bpb, bars)
    w_b.setup_channel(0, GM_HARP, pan=28, volume=106)
    w_b.setup_channel(1, GM_FLUTE, pan=65, volume=100)

    for m in range(bars):
        beat = m * 4.0
        notes, _ = chords_16[m]
        for step in range(8):
            p = notes[step % len(notes)] + (12 if step >= len(notes) else 0)
            w_b.add_note(0, p, beat + step * 0.5, 0.8, 76 + step * 2)

        if m % 2 == 0:
            top_note = notes[-1] + 12
            w_b.add_note(1, top_note, beat + 0.5, 3.2, 85)

    w_b.render_to_wav(MUSIC_DIR / "hyperspace_winds.wav", is_loop=True)

    # 3. Brass: French Horns & Trumpet Fanfares
    b_b = StemBuilder(bpm, bpb, bars)
    b_b.setup_channel(0, GM_FRENCH_HORN, pan=48, volume=104)
    b_b.setup_channel(1, GM_TRUMPET, pan=75, volume=110)

    for m in range(bars):
        beat = m * 4.0
        notes, _ = chords_16[m]
        if m >= 2:
            horn_note = notes[1]
            b_b.add_note(0, horn_note, beat, 3.8, 84 + (m % 4) * 3)

        if m in [7, 11, 14, 15]:
            t_note = notes[-1]
            b_b.add_note(1, t_note, beat + 1.0, 1.8, 98)
            b_b.add_note(1, t_note + 5, beat + 3.0, 0.9, 104)

    b_b.render_to_wav(MUSIC_DIR / "hyperspace_brass.wav", is_loop=True)

    # 4. Percussion: Timpani
    p_b = StemBuilder(bpm, bpb, bars)
    p_b.setup_channel(0, GM_TIMPANI, pan=68, volume=110)

    timpani_bars = [0, 2, 4, 6, 8, 10, 12, 13, 14, 15]
    for m in timpani_bars:
        beat = m * 4.0
        notes, bass = chords_16[m]
        p_b.add_note(0, bass, beat, 1.5, 88 + (m // 4) * 6)
        if m in [7, 11, 15]:
            p_b.add_note(0, bass, beat + 2.0, 0.45, 92)
            p_b.add_note(0, bass, beat + 2.5, 0.45, 96)
            p_b.add_note(0, bass, beat + 3.0, 0.95, 105)

    p_b.render_to_wav(MUSIC_DIR / "hyperspace_percussion.wav", is_loop=True)


# ==============================================================================
# Authentic Sci-Fi Sound Effects (SFX)
# High-fidelity synthesis using filtered noise, resonant decay, and tuned impact
# ==============================================================================
def write_sfx_wav(path: pathlib.Path, samples_l: np.ndarray, samples_r: np.ndarray):
    peak = float(np.max(np.abs(np.concatenate([samples_l, samples_r]))))
    if peak > 1e-4:
        samples_l = samples_l * (0.88 / peak)
        samples_r = samples_r * (0.88 / peak)
    pcm_l = np.clip(samples_l * 32767.0, -32768, 32767).astype(np.int16)
    pcm_r = np.clip(samples_r * 32767.0, -32768, 32767).astype(np.int16)
    interleaved = np.empty((len(pcm_l) * 2,), dtype=np.int16)
    interleaved[0::2] = pcm_l
    interleaved[1::2] = pcm_r
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(interleaved.tobytes())
    print(f"  [SFX] {path.name} ({len(pcm_l)/SAMPLE_RATE:.2f}s)")


def render_sfx():
    print("Generating Authentic Sci-Fi Sound Effects...")
    SFX_DIR.mkdir(parents=True, exist_ok=True)

    # 1. Laser Pulse (0.16s: punchy acoustic transient + rapid linear sweep)
    dur = 0.16
    n = int(dur * SAMPLE_RATE)
    t = np.linspace(0.0, dur, n, endpoint=False)
    freq = np.linspace(950.0, 160.0, n)
    phase = 2.0 * np.pi * np.cumsum(freq) / SAMPLE_RATE
    env = np.exp(-18.0 * t)
    laser = np.sin(phase) * env
    write_sfx_wav(SFX_DIR / "laser_pulse.wav", laser, laser)

    # 2. Missile Launch (0.65s: rocket thruster roar & ignition whoosh)
    dur = 0.65
    n = int(dur * SAMPLE_RATE)
    t = np.linspace(0.0, dur, n, endpoint=False)
    rng = np.random.default_rng(42)
    noise = rng.standard_normal(n)
    # Bandpass filter rocket roar
    env = np.sin(np.pi * np.clip(t / dur, 0.0, 1.0)) ** 0.5
    rumble = np.sin(2.0 * np.pi * 75.0 * t) * 0.4
    missile = (noise * 0.6 + rumble) * env
    write_sfx_wav(SFX_DIR / "missile_launch.wav", missile, missile)

    # 3. Shield Impact (0.35s: resonant deflector thud)
    dur = 0.35
    n = int(dur * SAMPLE_RATE)
    t = np.linspace(0.0, dur, n, endpoint=False)
    env = np.exp(-12.0 * t)
    sub = np.sin(2.0 * np.pi * 90.0 * t) * 0.6
    ring = np.sin(2.0 * np.pi * 320.0 * t) * 0.4
    shield = (sub + ring) * env
    write_sfx_wav(SFX_DIR / "shield_impact.wav", shield, shield)

    # 4. Hull Hit (0.28s: metallic impact)
    dur = 0.28
    n = int(dur * SAMPLE_RATE)
    t = np.linspace(0.0, dur, n, endpoint=False)
    env = np.exp(-16.0 * t)
    rng = np.random.default_rng(99)
    noise = rng.standard_normal(n) * 0.5
    clang = (np.sin(2.0 * np.pi * 180.0 * t) + np.sin(2.0 * np.pi * 420.0 * t) * 0.5) * 0.5
    hull = (noise + clang) * env
    write_sfx_wav(SFX_DIR / "hull_hit.wav", hull, hull)

    # 5. Docking Chime (0.8s: crystal acoustic chime chord)
    dur = 0.8
    n = int(dur * SAMPLE_RATE)
    t = np.linspace(0.0, dur, n, endpoint=False)
    env = np.exp(-4.5 * t)
    # C5, E5, G5, C6 major chord
    chime = (
        np.sin(2.0 * np.pi * 523.25 * t) * 0.40
        + np.sin(2.0 * np.pi * 659.25 * t) * 0.30
        + np.sin(2.0 * np.pi * 783.99 * t) * 0.20
        + np.sin(2.0 * np.pi * 1046.50 * t) * 0.15
    ) * env
    write_sfx_wav(SFX_DIR / "docking_chime.wav", chime, chime)

    # 6. Alert Klaxon (0.55s: modern clean two-tone naval siren)
    dur = 0.55
    n = int(dur * SAMPLE_RATE)
    t = np.linspace(0.0, dur, n, endpoint=False)
    freq = np.where((t * 6.0).astype(int) % 2 == 0, 720.0, 540.0)
    phase = 2.0 * np.pi * np.cumsum(freq) / SAMPLE_RATE
    klaxon = np.sin(phase) * 0.6 + np.sin(phase * 2.0) * 0.2
    write_sfx_wav(SFX_DIR / "alert_klaxon.wav", klaxon, klaxon)

    # 7. Engine Hum (2.0s: deep resonant sub-bass warp hum)
    dur = 2.0
    n = int(dur * SAMPLE_RATE)
    t = np.linspace(0.0, dur, n, endpoint=False)
    hum = (
        np.sin(2.0 * np.pi * 50.0 * t) * 0.50
        + np.sin(2.0 * np.pi * 100.0 * t) * 0.25
        + np.sin(2.0 * np.pi * 150.0 * t) * 0.12
    ) * 0.6
    write_sfx_wav(SFX_DIR / "engine_hum.wav", hum, hum)

    # 8. Hyperspace Charge (3.5s: ascending resonant sub-bass hyperdrive spool-up)
    dur = 3.5
    n = int(dur * SAMPLE_RATE)
    t = np.linspace(0.0, dur, n, endpoint=False)
    freq = 60.0 * np.exp(np.log(680.0 / 60.0) * (t / dur))
    phase = 2.0 * np.pi * np.cumsum(freq) / SAMPLE_RATE
    env = (t / dur) ** 1.5
    pulse = np.sin(2.0 * np.pi * 8.0 * t) * 0.25 + 0.75
    charge = (np.sin(phase) * 0.7 + np.sin(phase * 2.0) * 0.2) * env * pulse
    write_sfx_wav(SFX_DIR / "hyperspace_charge.wav", charge, charge)

    # 9. Hyperspace Exit (2.0s: resonant sub-bass warp emergence shockwave)
    dur = 2.0
    n = int(dur * SAMPLE_RATE)
    t = np.linspace(0.0, dur, n, endpoint=False)
    env = np.exp(-3.5 * t)
    sub = np.sin(2.0 * np.pi * 48.0 * t) * 0.8
    rng = np.random.default_rng(184)
    noise = rng.standard_normal(n) * np.exp(-6.0 * t) * 0.4
    exit_sfx = (sub + noise) * env
    write_sfx_wav(SFX_DIR / "hyperspace_exit.wav", exit_sfx, exit_sfx)


def render_gameover():
    print("Composing Game Over Movement (Elegy for Jameson — 16-Bar Minor Lament)...")
    bpm = 44.0
    bpb = 4
    bars = 16

    # Sad G-minor variation of the Docked G-major main theme (Gm -> Eb -> Cm7 -> Dsus4 -> D7 -> Gm)
    chords_16 = [
        ([55, 58, 62, 67], [43, 50]),  # Gm (G2, D3)
        ([55, 58, 62, 67], [43, 50]),  # Gm
        ([51, 55, 58, 63], [39, 46]),  # Eb maj (Eb2, Bb2)
        ([51, 55, 58, 63], [39, 46]),  # Eb maj
        ([48, 51, 55, 58], [36, 43]),  # Cm7 (C2, G2)
        ([48, 51, 55, 60], [36, 43]),  # Cm
        ([50, 55, 57, 62], [38, 45]),  # Dsus4 (D2, A2)
        ([50, 54, 57, 60], [38, 45]),  # D7
        ([55, 58, 62, 67], [43, 50]),  # Gm
        ([53, 58, 62, 65], [41, 48]),  # Gm/F
        ([51, 55, 58, 63], [39, 46]),  # Ebmaj7
        ([48, 51, 55, 58], [36, 43]),  # Cm7
        ([45, 48, 51, 55], [33, 40]),  # Am7b5
        ([50, 54, 57, 60], [38, 45]),  # D7
        ([55, 58, 62, 67], [43, 50]),  # Gm
        ([55, 58, 62, 67], [43, 50]),  # Gm
    ]

    # 1. Strings: Slow warm strings + weeping solo cello lament
    s_b = StemBuilder(bpm, bpb, bars)
    s_b.setup_channel(0, GM_STRINGS_2, pan=42, volume=96, reverb=95)
    s_b.setup_channel(1, GM_CELLO, pan=74, volume=102, reverb=92)
    s_b.setup_channel(2, GM_CONTRABASS, pan=96, volume=86, reverb=90)

    cello_lament = [
        (0.0, 67, 3.8, 78), (4.0, 65, 2.0, 74), (6.0, 63, 1.8, 70),
        (8.0, 62, 3.8, 74), (12.0, 58, 3.8, 68),
        (16.0, 60, 3.8, 72), (20.0, 58, 2.0, 68), (22.0, 55, 1.8, 66),
        (24.0, 57, 3.8, 70), (28.0, 54, 3.8, 64),
        (32.0, 67, 3.8, 78), (36.0, 65, 3.8, 74),
        (40.0, 63, 3.8, 72), (44.0, 60, 3.8, 68),
        (48.0, 58, 3.8, 66), (52.0, 57, 3.8, 64),
        (56.0, 55, 7.6, 62),
    ]
    for i, (upper, bass) in enumerate(chords_16):
        beat = i * 4.0
        s_b.add_chord(0, upper, beat, 3.95, 64)
        s_b.add_note(2, bass[0], beat, 3.95, 68)
    for b_start, pitch, dur, vel in cello_lament:
        s_b.add_note(1, pitch, b_start, dur, vel)
    s_b.render_to_wav(MUSIC_DIR / "gameover_strings.wav")

    # 2. Winds: Lonely oboe / flute & sparse harp arpeggio
    w_b = StemBuilder(bpm, bpb, bars)
    w_b.setup_channel(0, GM_HARP, pan=30, volume=84, reverb=95)
    w_b.setup_channel(1, GM_OBOE, pan=66, volume=92, reverb=95)
    for bar_idx in [0, 8]:
        b = bar_idx * 4.0
        for step, p in enumerate(chords_16[bar_idx][0]):
            w_b.add_note(0, p + 12, b + step * 0.65, 2.4, 58)
    oboe_notes = [
        (4.5, 70, 3.2, 70), (12.5, 67, 3.2, 66),
        (20.5, 67, 3.2, 68), (28.5, 66, 3.2, 62),
        (36.5, 70, 3.2, 70), (44.5, 67, 3.2, 64),
        (52.5, 66, 3.2, 60), (56.5, 67, 7.0, 58),
    ]
    for b_start, pitch, dur, vel in oboe_notes:
        w_b.add_note(1, pitch, b_start, dur, vel)
    w_b.render_to_wav(MUSIC_DIR / "gameover_winds.wav")

    # 3. Brass: Soft muted French Horn pedal harmonies
    b_b = StemBuilder(bpm, bpb, bars)
    b_b.setup_channel(0, GM_FRENCH_HORN, pan=52, volume=82, reverb=95)
    for i, (upper, bass) in enumerate(chords_16):
        if i % 2 == 0:
            beat = i * 4.0
            b_b.add_note(0, bass[1], beat, 7.6, 56)
            b_b.add_note(0, upper[1], beat, 7.6, 52)
    b_b.render_to_wav(MUSIC_DIR / "gameover_brass.wav")

    # 4. Percussion: Distant funeral tubular bell toll on bars 0 and 8
    p_b = StemBuilder(bpm, bpb, bars)
    p_b.setup_channel(0, GM_TUBULAR_BELLS, pan=70, volume=74, reverb=98)
    p_b.add_note(0, 55, 0.0, 6.0, 62)   # Low G3 bell
    p_b.add_note(0, 55, 32.0, 6.0, 58)  # Low G3 bell at bar 8
    p_b.render_to_wav(MUSIC_DIR / "gameover_percussion.wav")


def main():
    import sys
    if "--only-gameover" in sys.argv:
        render_gameover()
        return
    print("=" * 65)
    print("Elite Reimagined — Symphonic Orchestral Audio Pipeline")
    print(f"SoundFont: {SF2_PATH}")
    print("=" * 65)

    render_docked()
    render_approach()
    render_cruise()
    render_combat()
    render_thargoid()
    render_hyperspace()
    render_sfx()

    print("=" * 65)
    print("All symphonic orchestral stems and SFX generated successfully!")
    print("=" * 65)


if __name__ == "__main__":
    main()
