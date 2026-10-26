# Bugs — Permute 3 clone

Build under test: e673336  Date: 2026-10-26  Env: macOS arm64, ffmpeg 8 (homebrew)
Evidence: failing Swift Testing specs run via `replica/app/scripts/test.sh`.

### BUG-001: Per-file format override (S05) is ignored by the conversion

- Severity: S2
- Flow / case: F03 / F03-E4
- Screen: S05
- Build: e673336  Device: macOS 26 arm64

Steps
1. Add a file to a group whose format is MP4.
2. Open S05, set "Convert to" → MKV.
3. Let the conversion run.

Expected: that file is written as `.mkv` — the override wins for one file.
Actual: `…/clip 2.mp4` — group format used; `overrides["format"]` never read.
Evidence: failing test `FlowF03Tests.e4_perFileFormatOverrideIsHonored`
(`S05 override must win over group format, wrote …/clip 2.mp4`).
Suspected cause: `AppModel.start()` names the output from `group.outputFormat` only.
Status: fixed in f2464f4

### BUG-002: Image files fail with "Couldn't read this file." — image conversion broken

- Severity: S2
- Flow / case: F01 / F01-H2, F02 / F02-E3
- Screen: S01
- Build: e673336  Device: macOS 26 arm64

Steps
1. Drop a `.jpg` (or any still image) onto the window / Automatic target.
2. Watch the card.

Expected: converts to the group format (PNG by default), card reaches Done.
Actual: error card "Couldn't read this file." — every image, every time.
Evidence: failing tests `FlowF02Tests.e3_restrictSizeOnImageStillConverts`,
`FlowF01Tests.h2_mixedDropRoutesEachTypeAndRefusesUnsupported`
(`errorReason: "Couldn't read this file."`).
Suspected cause: `FFmpeg.duration(of:)` requires a positive format duration;
stills report no duration → throws `unreadableSource` before ffmpeg is launched.
Status: fixed in f2464f4

### BUG-003: Saved presets cannot be applied — S04 is decorative

- Severity: S3 (workaround: set the format manually in S02/S05)
- Flow / case: F03 / F03-H2
- Screen: S04
- Build: e673336  Device: macOS 26 arm64

Steps
1. Create a preset in S04 (name + format).
2. Try to use it on a group or file.

Expected: applying the preset sets the target's format/params.
Actual: no control anywhere applies a preset; only create/delete exist.
Evidence: no `applyPreset` API or UI action exists (grep), so spec F03-H2 cannot
even compile against the current model — added first in the fix commit.
Suspected cause: feature stopped at storage during build (documented gap in build-log.md).
Status: fixed in f2464f4

### BUG-004: Cancelled conversion leaves its output file on disk

- Severity: S3 (workaround: delete the file by hand)
- Flow / case: F01 / F01-E3
- Screen: S01
- Build: e673336  Device: macOS 26 arm64

Steps
1. Start a long conversion, wait until ffmpeg is writing output.
2. Cancel it (or remove the card with ×).

Expected: no output file for a conversion the user cancelled.
Actual: the (partial/finished) output stays in the folder.
Evidence: failing test `FlowF01Tests.e3_cancelMidRunLeavesNoOutput`
(`cancel must not leave a partial/finished output on disk`).
Suspected cause: `AppModel.finish()`'s cancelled branch frees the reservation but
never deletes the file; the cancel-before-session path never reaches `finish()` at all.
Status: fixed in f2464f4

### BUG-005: Removing a file mid-run leaks its output-name reservation → spurious " 2" rename

- Severity: S4 (cosmetic: next same-stem output gets a wrong suffix)
- Flow / case: F01 / F01-E5
- Screen: S01
- Build: e673336  Device: macOS 26 arm64

Steps
1. Convert `clip.mov` (would write `clip.mp4`), remove the card mid-run.
2. Convert `clip.mkv` in the same folder.

Expected: `clip.mp4` (first output was cancelled and cleaned).
Actual: `clip 2.mp4` — reservation (and/or leftover file from BUG-004) still counted as taken.
Evidence: failing test `FlowF01Tests.e5_removeMidRunFreesTheOutputName`.
Suspected cause: `finish()` returns on missing file index *before* freeing
`reservedOutputs` (and before deleting the file).
Status: fixed in f2464f4

---

## To check (not reproduced)

- Double-adding the same path twice: clone queues both (second output renamed) —
  original's dedup behaviour unknown, not verifiable clean-room.
- Pause ETA briefly recalculated from resume time (rate resets) — cosmetic, not asserted.
- Whether original deletes partial output on cancel or leaves it (we chose delete).
