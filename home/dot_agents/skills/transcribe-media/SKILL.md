---
name: transcribe-media
description: >-
  Transcribe a local video or audio file (.mp4, .mov, .m4a, .mp3, .wav)
  with whisper-cli, and sample its frames when the picture carries the
  content. Use when the user includes a video or a recording as input to
  a task, points at a media path, or asks what was said in one.
allowed-tools: Bash(mise exec:*), Bash(whisper-cli:*), Bash(ls:*), Bash(file:*), Read, Write
---

# Transcribe media

Turn a media file the user hands you into text you can work from. The user
supplies a path and nothing else; run every command yourself.

## Environment

Check for `whisper-cli` and the model file first. Use `mise exec` for FFmpeg.

| Need | Invocation |
|---|---|
| ffprobe / ffmpeg | `mise exec ffmpeg@latest -- ffprobe …` |
| transcription | `whisper-cli` (on `PATH`) |
| model | `~/.cache/ggml-large-v3-turbo.bin` |

## Steps

**1. Probe before anything else.** Duration decides foreground vs background;
the stream list tells you whether there is audio to transcribe at all.

```bash
mise exec ffmpeg@latest -- ffprobe -v error \
  -show_entries format=duration -show_entries stream=codec_type,codec_name,width,height \
  -of default=nw=1 "$SRC" | cat
```

**2. Transcribe.** `whisper-cli` reads 16 kHz mono PCM only, so convert first.
Run the pair in the background once duration exceeds 10 minutes; below that it
finishes in under a minute on this machine.

```bash
TRANSCRIPT_DIR="$(mktemp -d)"
BASE="$TRANSCRIPT_DIR/$(basename "${SRC%.*}")"
mise exec ffmpeg@latest -- ffmpeg -v error -i "$SRC" -ar 16000 -ac 1 -c:a pcm_s16le -y "$BASE.wav"
whisper-cli -m ~/.cache/ggml-large-v3-turbo.bin -f "$BASE.wav" -otxt -ovtt -of "$BASE" -pp 2>&1 | tail -5
```

`-otxt` gives prose, `-ovtt` gives the same text with timestamps. Cite a moment
from the VTT; quote from the txt.

**3. Read the picture only when the audio leaves the task unexplained** — a
screen recording, a whiteboard, a diagram the speaker refers to. Sample **one**
mid-file frame and Read it before extracting more. A phone video is often a
pocket recording whose every frame is an out-of-focus tabletop, and one frame is
enough to learn that and stop.

```bash
mise exec ffmpeg@latest -- ffmpeg -v error -ss "$MID" -i "$SRC" -frames:v 1 -vf scale=1280:-1 -y .context/frame.jpg
```

**4. Save the transcript.** Use the destination the user provides. Otherwise,
write it under `.context/`. Title it `YYYY-MM-DD - <what it is> - transcript`.
Include the source path, duration, recording date, model, and any decisions or
action items above the transcript. Report the saved path or link.

**5. Report what bears on the task.** Quote the lines that matter and say what
they change. The transcript file is the full record, so chat carries the
finding, not the transcript.

## Gotchas

- `mise exec` prints a `mise WARN missing: …` block for unrelated uninstalled
  tools. It is noise; the command still ran.
- Feeding `whisper-cli` an `.mp4` or `.m4a` directly fails. Step 2's conversion
  flags are the fix.
- Append `| cat` to any command that might page.
