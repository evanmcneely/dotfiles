# Command validation

Checked on 2026-11-12 with the installed Hex 3.3.0 on macOS. This records direct CLI tests, not an agent benchmark. Recheck local help after a Hex update.

## Executed successfully

- `hex --version` and `hex annotate --help`.
- `hex annotate status --json`: returned idle state and the last capture.
- `hex annotate list --limit 1`, with and without `--json`: returned a saved capture.
- `hex annotate show CAPTURE`, with and without `--json`: returned metadata, transcript, counts and media paths. Tested capture name, absolute bundle path, and explicit `latest` (JSON).
- `hex annotate route CAPTURE`, with and without `--json`: returned a routing explanation without sending.
- `hex capture show CAPTURE --json`: confirmed the compatibility alias.
- Read the saved `summary.md`, `scrawl.json` and `contact-sheet.png`. The bundle still uses the Scrawl format, including transcript timestamps, mark geometry, keyframe files and `videoOffsetMs`.
- Extracted one PNG and eight PNGs over a two-second interval with the `ffmpeg` recipes in `media.md`; checked the image output. Raw video lacked the ink visible in the saved contact sheet.

All media tests wrote to a new directory under the session's approved temporary directory, not to the capture bundle.

## Help checked; action deliberately not executed

- `hex annotate send --help`: requires `CAPTURE`, accepts `--to`, `--always` and `--json`. No capture was sent and no routing rule was created. Delivery success is therefore **not** runtime-verified.
- `hex annotate show --help`, `list --help` and `route --help`: confirmed explicit capture arguments where required. `route --ask-jev` exists but was not used.

## Old assumptions removed

- No `scrawl` executable was on PATH and no standalone Scrawl app was installed.
- `hex annotate skill` was rejected as an unknown subcommand. Annotation help lists no `zoom`, `inspect`, `frames` or `export` command.
- The app bundle contains `scrawl-helper`, but its `skill` command failed. Its `frames MOVIE --out-dir DIR --at 3000,4000,5000` command ran successfully but emitted `.rgba` files, not PNGs. Do not document it as a usable replacement for Scrawl's frame reader.
- The old standalone app's annotated export, clipboard-send flags, automatic zoom, mark-isolation commands and seven-day retention policy were not verified in Hex and are no longer promised.
