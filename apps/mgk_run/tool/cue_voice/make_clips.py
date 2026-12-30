"""Records the clips Run's cues are spoken from.

The list of clips comes from the app (`CueClips.toRecord`, written out by
`test/voice/cue_clips_test.dart`), so what is recorded here and what the app
asks for cannot drift. See README.md beside this file for how to run it.

Three steps, each picking up where an earlier run stopped:

  1. speak   every sentence on the list is spoken once by the voice, levelled,
             and cut where its commas are into the clips it carries;
  2. encode  each clip becomes MP3 frames and nothing else (no header, no tag,
             every frame standing alone), so the app can join clips by putting
             their bytes end to end;
  3. pack    the clips are gathered into a few hundred files with an index of
             where each one sits.

Usage:
  python make_clips.py <clips.json> <model.onnx> <voices.bin> <work dir> <out dir>
                       [--only N] [--skip-speaking]
"""

import argparse
import hashlib
import json
import os
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

import numpy as np
import soundfile as sf

VOICE = "bm_fable"
LANGUAGE = "en-gb"
RATE = 24000

# MPEG-2 Layer III at 24 kHz and 32 kbps: 576 samples and exactly 96 bytes a
# frame, which is what lets the app cut and join on any clip's edge.
BITRATE = "32k"
FRAME_BYTES = 96

# The pause between two sentences, which comes to 0.3 s as heard: the encoder
# adds about 0.07 s of its own at every join (measured), and that alone is the
# pause inside a sentence.
PAUSE_SECONDS = 0.17

# How loud the voice is made: the level of its spoken parts, and the peak no
# clip may pass.
LEVEL = 0.09
PEAK = 0.95

PACK_BYTES = 400 * 1024


def main():
    args = arguments()
    with open(args.clips, encoding="utf-8") as f:
        clips = json.load(f)
    if args.only:
        clips = clips[:: max(1, len(clips) // args.only)]
    os.makedirs(os.path.join(args.work, "wav"), exist_ok=True)
    os.makedirs(os.path.join(args.work, "mp3"), exist_ok=True)

    if not args.skip_speaking:
        speak(clips, args)
    encode(clips, args)
    pack(clips, args)


def arguments():
    p = argparse.ArgumentParser()
    p.add_argument("clips")
    p.add_argument("model")
    p.add_argument("voices")
    p.add_argument("work")
    p.add_argument("out")
    p.add_argument("--only", type=int, default=0, help="about this many clips, spread over the list")
    p.add_argument("--skip-speaking", action="store_true")
    return p.parse_args()


def file_for(name):
    """A clip is named by its words; its file by a hash of them."""
    return hashlib.sha1(name.encode("utf-8")).hexdigest()[:16]


# ---- 1. speak ---------------------------------------------------------------


def speak(clips, args):
    from kokoro_onnx import Kokoro

    by_sentence = {}
    for clip in clips:
        by_sentence.setdefault(clip["said"], []).append(clip)
    todo = [
        (said, wanted)
        for said, wanted in by_sentence.items()
        if not all(os.path.exists(wav_path(args, c["name"])) for c in wanted)
    ]
    print(f"speak: {len(todo)} of {len(by_sentence)} sentences to say", flush=True)
    if not todo:
        return

    kokoro = Kokoro(args.model, args.voices)
    report_path = os.path.join(args.work, "report.jsonl")
    began = time.time()
    with open(report_path, "a", encoding="utf-8") as report:
        for done, (said, wanted) in enumerate(todo, 1):
            samples, rate, spoken = kokoro.create_timed(
                said, voice=VOICE, speed=1.0, lang=LANGUAGE
            )
            assert rate == RATE and spoken, f"no timings for {said!r}"
            x = levelled(samples.astype(np.float32))
            parts = cut(x, spoken)
            if len(parts) != said.count(",") + 1:
                report.write(json.dumps({"said": said, "wrong": "commas", "found": len(parts)}) + "\n")
                print(f"  NOT CUT: {said!r} gave {len(parts)} parts", flush=True)
                continue
            for clip in wanted:
                audio, edge = parts[clip["part"]]
                audio = faded(audio)
                sf.write(wav_path(args, clip["name"]), audio, RATE, subtype="PCM_16")
                report.write(
                    json.dumps(
                        {
                            "name": clip["name"],
                            "seconds": round(len(audio) / RATE, 3),
                            "peak": round(float(np.max(np.abs(audio))), 3),
                            # How loud it was where it was cut: near nothing
                            # means the cut fell in a gap, as it should.
                            "edge": round(edge, 4),
                        }
                    )
                    + "\n"
                )
            if done % 100 == 0 or done == len(todo):
                each = (time.time() - began) / done
                left = each * (len(todo) - done) / 60
                print(f"  {done}/{len(todo)}  {each:.2f}s each, {left:.0f} min left", flush=True)


def wav_path(args, name):
    return os.path.join(args.work, "wav", file_for(name) + ".wav")


def mp3_path(args, name):
    return os.path.join(args.work, "mp3", file_for(name) + ".mp3")


def levelled(x):
    """The sentence at one loudness, whatever the voice made of it."""
    env = envelope(x)
    voiced = x[env > 0.02]
    if len(voiced) == 0:
        return x
    gain = LEVEL / float(np.sqrt(np.mean(voiced**2)))
    gain = min(max(gain, 0.5), 2.5)
    peak = float(np.max(np.abs(x))) * gain
    if peak > PEAK:
        gain *= PEAK / peak
    return x * gain


def cut(x, spoken):
    """The sentence cut at its commas: [(audio, loudness at the cut)].

    Each part starts just before its first sound and stops just after the
    comma begins, by the voice's own account of when it said what.
    """
    env = envelope(x)
    sounds = [i for i, t in enumerate(spoken) if t.phoneme.strip() and t.phoneme not in ",."]
    commas = [i for i, t in enumerate(spoken) if t.phoneme == ","]
    parts = []
    begin = 0
    for stop in commas + [None]:
        first = next((i for i in sounds if i >= begin), None)
        if first is None:
            return []
        a = int(RATE * max(0.0, spoken[first].start - 0.015))
        if stop is None:
            b = len(x)
            edge = 0.0
        else:
            b = min(len(x), int(RATE * (spoken[stop].start + 0.02)))
            edge = float(env[min(b, len(env) - 1)])
            begin = stop + 1
        parts.append((trimmed(x[a:b]), edge))
    return parts


def trimmed(x, floor=0.008, keep=0.02):
    """Without the silence after its last sound."""
    env = envelope(x)
    loud = np.nonzero(env > floor)[0]
    if len(loud) == 0:
        return x
    return x[: min(len(x), loud[-1] + int(RATE * keep))]


def envelope(x, win=0.010):
    n = int(RATE * win)
    pad = np.pad(np.abs(x), (n // 2, n - n // 2 - 1), mode="edge")
    return np.convolve(pad, np.ones(n) / n, mode="valid")


def faded(x, ms=4):
    n = min(int(RATE * ms / 1000), len(x) // 2)
    y = x.copy()
    y[:n] *= np.linspace(0, 1, n)
    y[-n:] *= np.linspace(1, 0, n)
    return y


# ---- 2. encode --------------------------------------------------------------


def encode(clips, args):
    silence = os.path.join(args.work, "wav", "pause.wav")
    sf.write(silence, np.zeros(int(RATE * PAUSE_SECONDS), dtype=np.float32), RATE, subtype="PCM_16")
    jobs = [(silence, os.path.join(args.work, "mp3", "pause.mp3"))]
    missing = 0
    for clip in clips:
        wav, mp3 = wav_path(args, clip["name"]), mp3_path(args, clip["name"])
        if not os.path.exists(wav):
            missing += 1
        elif not os.path.exists(mp3) or os.path.getmtime(mp3) < os.path.getmtime(wav):
            jobs.append((wav, mp3))
    if missing:
        sys.exit(f"encode: {missing} clips were never spoken; see report.jsonl")
    print(f"encode: {len(jobs)} clips to encode", flush=True)
    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(lambda job: to_mp3(*job), jobs))


def to_mp3(wav, mp3):
    subprocess.run(
        [
            "ffmpeg", "-nostdin", "-loglevel", "error", "-y", "-i", wav,
            "-ac", "1", "-ar", str(RATE),
            "-c:a", "libmp3lame", "-b:a", BITRATE,
            # Frames and nothing else, each one standing alone.
            "-reservoir", "0", "-write_xing", "0", "-id3v2_version", "0",
            "-f", "mp3", mp3,
        ],
        check=True,
    )  # fmt: skip


# ---- 3. pack ----------------------------------------------------------------


def pack(clips, args):
    os.makedirs(args.out, exist_ok=True)
    for old in os.listdir(args.out):
        if old.endswith(".mp3") or old == "index.json":
            os.remove(os.path.join(args.out, old))

    packs = []
    current = bytearray()
    index = {}

    def close():
        nonlocal current
        if current:
            name = f"{len(packs):03d}.mp3"
            with open(os.path.join(args.out, name), "wb") as f:
                f.write(current)
            packs.append(name)
            current = bytearray()

    def add(path):
        nonlocal current
        with open(path, "rb") as f:
            data = f.read()
        assert data[:1] == b"\xff" and len(data) % FRAME_BYTES == 0, f"not bare frames: {path}"
        if current and len(current) + len(data) > PACK_BYTES:
            close()
        place = [len(packs), len(current), len(data)]
        current += data
        return place

    pause = add(os.path.join(args.work, "mp3", "pause.mp3"))
    for clip in clips:
        index[clip["name"]] = add(mp3_path(args, clip["name"]))
    close()

    with open(os.path.join(args.out, "index.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(
            {"voice": VOICE, "packs": packs, "pause": pause, "clips": index},
            f,
            ensure_ascii=False,
            separators=(",", ":"),
        )
    total = sum(os.path.getsize(os.path.join(args.out, p)) for p in packs)
    print(f"pack: {len(index)} clips in {len(packs)} files, {total / 1e6:.1f} MB", flush=True)


if __name__ == "__main__":
    main()
