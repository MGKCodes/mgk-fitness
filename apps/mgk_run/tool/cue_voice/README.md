# The voice Run's cues are spoken in

Run speaks its cues from short clips that ship with the app
(`assets/voice/fable`). This folder is how those clips are made. Nothing here
runs on a phone, and the app has no speech model in it.

## Where the voice comes from

The clips are made by [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M)
(version 1.0), an open speech model with Apache 2.0 weights, in its British
voice `bm_fable`. The owner chose it by ear on 30 December 2026 from Kokoro's
eight British voices. It is a made voice, not a recording of a person.

Kokoro's model card says its training audio was permissive or public domain,
plus synthetic audio, and credits two Creative Commons sets (Koniwa and SIWIS)
that its Japanese and French voices come from. Neither is listed for
`bm_fable`. The card says nothing about who owns audio made with the model.

## What is recorded

The app decides, not this folder: `CueClips.toRecord()` in
`lib/src/features/voice/domain/cue_clips.dart` lists every clip (about 4,500)
with the sentence it is cut from. A line the app speaks is joined from them,
and a line with anything in it that has no clip is said by the phone's own
voice instead.

A clip that sits mid-sentence is cut from a sentence with a comma where the
app will join, so it carries on rather than falls: "Hold five oh four" comes
from "Hold five oh four, to five oh four." The cut is made where the model
says the comma began.

## Making the clips again

Needed only if `toRecord()` changes (the test
"the clips that ship are the clips on the list" fails when it has).

1. Python 3.10 or later, and `ffmpeg` on the path. Then:
   `pip install kokoro-onnx soundfile numpy`
2. Download `kokoro-v1.0.onnx` (about 325 MB) and `voices-v1.0.bin` (about
   28 MB) from the kokoro-onnx project's releases
   (`github.com/thewh1teagle/kokoro-onnx`, release `model-files-v1.1`). Keep
   them out of the repository.
3. Write the list out, from `apps/mgk_run`:
   `CUE_CLIPS_OUT=/somewhere/clips.json flutter test test/voice/cue_clips_test.dart`
4. Make the clips (about 80 minutes on a desktop PC; it can be stopped and
   started again):
   `python tool/cue_voice/make_clips.py /somewhere/clips.json kokoro-v1.0.onnx voices-v1.0.bin /somewhere/work assets/voice/fable`
5. Run `flutter test test/voice`. Then listen to some: the tests check that
   every line can be made and is whole MP3 frames, not how it sounds.

`/somewhere/work/report.jsonl` has a row for each clip: how long it is, its
peak, and how loud the voice was where it was cut (near nothing is right).

## The format

MP3, MPEG-2 Layer III, 24 kHz, mono, 32 kbps, with no header or tag and the
bit reservoir off. Every frame is then 96 bytes and stands alone, so the app
joins clips by putting their bytes end to end (`clip_voice.dart`) and plays
the result as one sound. The encoder leaves about 0.07 seconds of quiet at
each join, which is the pause inside a sentence; a clip of silence makes the
longer pause between sentences.

`index.json` says where each clip is: `[file, first byte, length]`.
