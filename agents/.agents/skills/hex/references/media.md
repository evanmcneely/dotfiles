# Inspect media without the standalone Scrawl CLI

These recipes need `python3` and `ffmpeg` on PATH. If either is unavailable, use the saved annotated frames and transcript; do not install software without permission. Hex's internal `scrawl-helper` is not a drop-in replacement for `scrawl zoom` or `scrawl export`.

## Resolve the moment and video path

Read `scrawl.json` first:

- To find a spoken phrase, search `transcript.segments[]` or `transcript.words[]`. Their `t0` and `t1` values are capture-relative milliseconds.
- To find a mark, use its `marks[]` entry's `t0`, `t1`, `frame`, `description` and geometry. Read the annotated `frame` to see its ink.
- Keyframes use capture-relative `t` in milliseconds.
- The video can start later than the capture. Convert capture time to video time with `max(0, capture_ms - videoOffsetMs)`. Use zero when the offset is absent. Do not seek past the end of the actual video.

Set the bundle and a capture-relative start time in seconds. The example uses four seconds; replace it with the moment being investigated. Keep these variables in the same shell invocation as the extraction commands, or set them again in a later invocation.

```sh
bundle="/path/to/capture.scrawl"
capture_seconds=4
video=$(python3 -c 'import json, pathlib, sys; b=pathlib.Path(sys.argv[1]); print(b / json.loads((b/"scrawl.json").read_text())["video"])' "$bundle")
video_seconds=$(python3 -c 'import json, pathlib, sys; m=json.loads((pathlib.Path(sys.argv[1])/"scrawl.json").read_text()); print(max(0, float(sys.argv[2])-m.get("videoOffsetMs", 0)/1000))' "$bundle" "$capture_seconds")
out=$(mktemp -d "${TMPDIR:-/tmp/}scrawl-review.XXXXXX")
```

Use the session's approved temporary directory as the `mktemp` parent when required. Check that `video` exists; a missing file or `.media-pending` means extraction cannot proceed yet.

## Extract a full-screen PNG

```sh
ffmpeg -hide_banner -loglevel error -n -ss "$video_seconds" -i "$video" \
  -frames:v 1 -update 1 "$out/moment.png"
```

Open the resulting PNG. It is a raw full-screen frame, not a newly annotated or automatically cropped keyframe. For the ink, compare it with the saved `frames/` or `frames-full/` image. Inspect a crop of the PNG with available image-reading tools if needed.

## Inspect motion across two seconds

Choose `capture_seconds` just before the activity, then recalculate `video_seconds` as above.

```sh
ffmpeg -hide_banner -loglevel error -n -ss "$video_seconds" -i "$video" \
  -t 2 -vf fps=4 "$out/frame-%02d.png"
```

This produces up to eight PNGs, limited by the remaining video. Open them in order. These filenames are extraction sequence numbers, not the keyframe numbers in `summary.md`. They sample the requested interval at four frames per second. There is no automatic contact sheet, isolated mark overlay, or phrase-search command in this fallback.

## Export limitations

The existing video can be shared or copied when the user requests it, but it may be silent and omit ink. Hex's public annotation CLI has no verified equivalent of Scrawl's annotated export with burned-in ink, clicks and automatic zoom. Do not advertise that feature or invoke the internal helper with guessed arguments.

If the user specifically needs a narrated raw MP4, first inspect the video/audio streams and their timing. Simply combining `recording.mp4` with `audio.wav` can misalign narration when `videoOffsetMs` is nonzero. That is a separate conversion task, not a verified annotated-export command in this skill.
