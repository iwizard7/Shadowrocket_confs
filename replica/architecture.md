# Architecture: Rebuild of Permute 3's core (macOS media converter clone)

Based on: `replica/recon.md` (6 screens, 4 flows, 6 entities) and `replica/features.csv` (9 must, 8 should, 7 could, 7 skip).
Platform: macOS desktop app — this is **not** a web app, so the default web stack is replaced below. No accounts, no backend, no server: everything is local file processing (see recon: original has no user data to sync).

## Stack

| layer | choice | why |
| --- | --- | --- |
| platform | macOS 13+, Swift 5.10, SwiftUI (+ AppKit drop helpers) | native drag-and-drop, thumbnails, and window behaviour are the product; cross-platform frameworks would fight the OS |
| app architecture | MVVM + async/await, one `ConversionEngine` actor | a single actor serialises the queue — solves pause/resume/cancel races without locks |
| conversion engine | bundled static `ffmpeg` binary spawned via `Process`, VideoToolbox flags for HEVC | boring, battle-tested, parses progress from stderr (`-progress pipe:1`); **license risk:** ship an LGPL build or make the user point to their own ffmpeg — decide before first release |
| image fast path | Core Image / ImageIO for image-only converts | avoids spawning ffmpeg for the trivial JPEG→PNG case |
| local database | SQLite via GRDB (migrations in `replica/schema.sql`) | one file in `Application Support`, GRDB gives typed migrations + observation for SwiftUI |
| files | user-chosen output folder (security-scoped bookmarks) | original's "alongside source" option needs bookmark persistence |
| jobs / scheduling | in-app queue while running; `launchd` + local notifications for scheduled conversions | scheduling is a could-have — no server cron on a desktop |
| payments | none in v1 (features.csv: licensing = skip) | revisit in `/replica-launch` if selling at all |
| distribution | notarised Developer ID DMG (App Store later) | fastest path to a working clone; Sparkle auto-update skipped per matrix |
| auth / email / hosting | — | not applicable: single-user local app |

One process, one database, no microservices. The clone needs the original's features, not its architecture.

## Schema

Tables: 6 core (+1 key-value `settings`). Access rules: not applicable in the RLS sense — single-user local app; the data layer is the only writer (repository pattern in `Database`), and file access goes through security-scoped bookmarks. Full SQL: `replica/schema.sql`.

Hard constraints the recon found, solved in SQL (not UI):

- **Output collisions** (F01 edge): `history_entries.output_path` is `unique` where status = done — the engine must rename (`name 2.ext`) before insert, never overwrite.
- **One file in one group only**: `media_files.group_id` is `not null` + FK; moving between groups is an update, not a second row.
- **State machine**: `check (state in ('waiting','running','paused','done','error','canceled'))` — a card can never render an unknown state.
- **Restart recovery**: any row with `state in ('running','paused')` on app launch is reset to `waiting` (transactional, in GRDB migrate step) — a crash mid-conversion must not leave zombies.

Enum values and status lists from S01/S06 card states.

## API

No HTTP — this is the in-process service surface. Each operation maps to a recon flow; callers are SwiftUI views only.

| method | does | who | input | output | flow |
| --- | --- | --- | --- | --- | --- |
| `Queue.add(paths, targetGroupID?)` | classify files, create cards | UI drop handler (S03) | `[URL]`, group? | `[MediaFile]` | F01, F02, F04 |
| `Queue.start/pause/resume/cancel(fileID \| groupID)` | control conversions | card controls (S01) | id | new state | F01 |
| `Queue.clearFinished()` | remove done cards | footer (S01) | — | count | F01 |
| `Group.create(name, mediaType)` / `.update` / `.delete` | manage groups | S02/S03 | fields | Group | F02, F04 |
| `Group.applyCustomization(kind, params)` | stitch / restrict size / … | popover (S02) | kind, jsonb params | Customization | F02 |
| `Preset.create/list/apply/delete` | presets | S04 | fields | Preset | F03 |
| `File.setOverride(fileID, overrides)` | per-card format | S05 | jsonb | MediaFile | F03 |
| `Convert.run(fileID)` | spawn ffmpeg, parse progress | engine actor | id | progress events | F01 |
| `History.list()` / `.reveal(fileID)` | history + Finder reveal | footer clock, S06 magnifier | filter | rows | F01 |
| `Scheduler.create(trigger, groupIDs)` | scheduled runs | (S07+) | trigger | Schedule | could-have |
| `Settings.get/set(key, value)` | destination, bookmarks, appearance | prefs window | kv | value | should-have |

Webhooks in/out: **none** (no server, no third parties).
Jobs: `conversion-runner` (long-lived actor, one ffmpeg process per slot, max 2 concurrent), `scheduler-tick` (launchd hourly — checks due `schedules`, enqueues groups), `queue-recovery` (on launch, resets orphaned `running` rows).

## The parts that bite

- **ffmpeg progress parsing & cancellation**: stderr is free-form; use `-progress pipe:1 -nostats` key=value output, parse `out_time_us` for percent/ETA; cancellation = `SIGTERM` to child then `SIGKILL` after 2s, and mark row `canceled` in the same transaction.
- **Mixed-type drops into one group** (F01 edge): capability check before enqueue — if a file lacks the group's target codec, either auto-move it to a matching group (Automatic) or card → `error` with reason; never fail at spawn time.
- **Group customization composition**: `stitch` + `restrict size` + per-file override must reduce to one ffmpeg arg list deterministically — one pure function `buildArgs(file, group, customizations, overrides)`, unit-tested, with the override winning last.
- **Output collisions** (above): rename before write, record final path; two files with the same source basename are the common case (screenshots).
- **Pause semantics**: SIGSTOP/SIGCONT on the child gives true pause; otherwise "pause" = cancel-and-remember-position (`out_time_us`) and resume from `-ss` — pick SIGSTOP first, it's simpler and matches S01's pause button.
- **Thumbnails off the main thread**: generate 512px thumbs async (VideoToolbox/ImageIO), cache in DB blob or sidecar; S01 renders a full grid — main-thread generation will drop frames on big drops.
- **Long paths / unicode filenames**: pass args via `Process.arguments` array, never a shell string (macOS + Russian filenames from the recon environment).
- **Disk space**: check `volumeAvailableCapacity` before batch start; fail fast with one alert, not N file errors.
- **Scheduling without a server**: local notifications need permission; if denied, schedule silently does nothing — degrade to "disabled" state in UI rather than pretending it's on.

## Build order

1. **Vertical slice (proves the stack):** S01 minimal window + S03 drop overlay → `Queue.add` → `Convert.run` with ffmpeg on one MP4 → progress bar → S06 reveal in Finder. Tables: `groups`, `media_files`. Routes: `Queue.add`, `Queue.start`, `Convert.run`. Ugly is fine; this de-risks ffmpeg entirely.
2. **Must-haves** (`features.csv`, by area):
   - queue: batch add, auto-type classification, card states (waiting/converting/done/error), remove/cancel — S01, S02 header, S03, S06; tables: rest of `media_files` states
   - formats: video/audio/image format matrix + per-group chip — `groups.output_format`
   - output: destination picker + collision renaming — `history_entries`
3. **Should-haves:** presets (S04, `presets`), group customizations (S02, `customizations`), pause/resume, per-file override (S05), device presets, history view (footer clock), destination bookmarks, clear-finished.
4. **Could-haves:** crop/trim editor (S07), scheduling (`schedules` + launchd), Shortcuts/URL scheme, hardware HEVC flag, PDF workshop module, dark-mode polish, DVD/ISO (only if demand survives `/replica-entrepreneur`).
5. **Fixes from replica-entrepreneur**, once it has run — insert by priority here.

Each milestone ships with its S-IDs verified against `replica/screens/` reference shots (layout re-designed, not copied — `/replica-design` follows).
