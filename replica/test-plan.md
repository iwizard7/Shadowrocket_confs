# Test plan: Permute 3 clone (native macOS app)

Build: e673336 → fixed on HEAD  Date: 2026-10-26  Env: local, seed data, ffmpeg 8 @ /opt/homebrew
Run: `replica/app/scripts/test.sh` — **30 tests, 6 suites, all passing** after the fix loop.

Adaptation note: the clone is a native SwiftUI app, not a web app — there is no
dev server or DOM, so Playwright/axe do not apply. Automated coverage runs as
Swift Testing specs in `replica/app/Tests/PermuteKitTests/` (see
`replica/e2e/README.md`), driven by `replica/app/scripts/test.sh`. Visual and
interaction cases are rendered headlessly (`RenderScreens`) or listed as manual.

| case | flow | type | steps | expected | auto | result |
| --- | --- | --- | --- | --- | --- | --- |
| F01-H1 | F01 batch to MP4 | happy | add 3 videos (auto target), wait | routed to Video group, ≤2 run at once, all reach done, history 3 entries | swift e2e | pass |
| F01-H2 | F01 | happy | add mixed video+audio+image+pdf in one drop | each type routed to its group; pdf refused with notice; no crash | swift | pass (after BUG-002 fix) |
| F01-E1 | F01 | edge: name collision | convert same-stem source twice | output renamed `name 2.ext`, source never overwritten | swift | pass |
| F01-E2 | F01 | edge: unsupported file | add .pdf to Automatic | notice shown, queue unchanged | swift | pass |
| F01-E3 | F01 | edge: cancel mid-run | start long conversion, cancel | ffmpeg process dies, card canceled, **no partial output file left** | swift | pass (after BUG-004 fix) |
| F01-E4 | F01 | edge: pause/resume | start conversion, pause, resume | SIGSTOP/SIGCONT, conversion completes after resume | swift | pass |
| F01-E5 | F01 | edge: remove mid-run | start conversion, remove card | card gone, process killed, output-name reservation freed (next same-name output not spuriously renamed) | swift | pass (after BUG-005 fix) |
| F01-E6 | F01 | edge: emoji/accents + 200-char name | convert `🎬 vídeo café <150 chars>.mov` | converts, done, no crash | swift e2e | pass |
| F01-E7 | F01 | edge: clear finished | 1 done + 1 waiting, clear finished | only done removed, waiting intact, counts update | swift | pass |
| F01-N1 | F01 | negative: ffmpeg missing | launch without ffmpeg | notice explains, no silent stall | manual | pending (manual) |
| F02-H1 | F02 explicit group + customization | happy | drop to Video, S02 → Restrict Size, convert | output resolution scaled (ffprobe 160px), card done | swift e2e | pass |
| F02-H2 | F02 | happy | change group format in S02 to mkv | new conversion writes `.mkv` | swift | pass |
| F02-E1 | F02 | edge: toggle off | toggle Restrict Size on then off | customization removed, args have no `-vf` | swift | pass |
| F02-E2 | F02 | edge: remove all | S02 → Remove all files | group's cards gone, group survives | swift | pass |
| F02-E3 | F02 | edge: customization on images | Restrict Size on Images group | image still converts (scale valid), no error card | swift e2e | pass (after BUG-002 fix) |
| F03-H1 | F03 preset | happy | add custom preset in S04 | row appears with name/category/format | swift | pass |
| F03-H2 | F03 preset | happy | apply preset to group → convert | group format becomes preset format, output uses it | swift | pass (after BUG-003 fix) |
| F03-E1 | F03 | edge: delete own preset | delete custom preset | row removed | swift | pass |
| F03-E2 | F03 | edge: builtin protection | try to delete builtin preset | no delete control (shows `built in`) | render | pass (S04 verified) |
| F03-E3 | F03 | edge: delete while in use | preset applied to group, then delete preset | group keeps its format, no crash | swift | pass (after BUG-003 fix) |
| F03-E4 | F03 | edge: per-file override | set S05 format to mkv on one file of an mp4 group | that file converts to `.mkv` | swift | pass (after BUG-001 fix) |
| F04-H1 | F04 add to existing group | happy | populated queue, add 2 more videos to Video target | same group reused (no duplicate), count 4, both convert | swift | pass |
| F04-H2 | F04 | happy | create new group from overlay | group added with default format | swift | pass |
| F04-N1 | F04 | negative: wrong type to explicit group | drop .jpg onto Video target | error card with reason, not silently converted | swift | pass |
| M1 | F01 | manual: real drag from Finder | drag 2 files onto window | S03 overlay appears, target highlights, drop routes | manual | pending (manual) |
| M2 | F01 | manual: live status bar | during conversion | counters, global progress, ETA update live | manual | pending (manual) |
| M3 | all | manual: keyboard only | ⌘O add files, ⌘K clear finished | panel opens / queue clears, focus not trapped | manual | pending (manual) |
| M4 | all | manual: VoiceOver | navigate S01 cards + buttons | every control has a label (spot-check list below) | manual | pending (manual) |
| M5 | all | manual: narrow window | resize to 520×420 | no overlap/clipping | manual | pending (manual) |
| M6 | all | visual: 6 rendered screens vs reference | render S01–S06, eyeball vs recon states | all states present, no placeholder/artifact | render | pass (all 6 re-verified) |
| M7 | all | visual: a11y contrast | design tokens contrast.py | 0 AA failures | auto (done at design) | pass |

## Edge-case checklist coverage

empty input → M6 (S01 empty state rendered); very long input → F01-E6; emoji
and accents → F01-E6; two tabs at once / back button / refresh / offline /
expired session / second user → N/A (single-user offline desktop app); time
zones → N/A (local timestamps); mobile width → M5 (window min size); keyboard
only → M3; screen reader labels → M4. Slow network → N/A (local ffmpeg).

## Manual / VoiceOver label spot-check (M4)

Cards: `"<name>, <type>, <status>"`; pause `Pause/Resume <name>`; remove
`Remove <name> from queue`; reveal `Reveal <name> in Finder`; drop targets
`<title> group drop target`; status bar `"<n> conversions, <n> finished"`.

## Bugs found: 5 (S2 ×2, S3 ×2, S4 ×1) — all fixed, see `bugs.md`
