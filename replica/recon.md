# Recon map: Permute 3 (macOS)

Scope: the core loop — drag-and-drop media conversion (video/audio/images) with per-group formats and presets, on the desktop
For: a developer building their own clean-room version (no Permute code, assets, or copy)
Date: 2026-10-26

## Sources

| # | source | URL | notes |
| --- | --- | --- | --- |
| 1 | App Store listing (CA) | https://apps.apple.com/ca/app/permute-3/id1444998321 | price $19.99, v3.14.8, final release 2026-05-26, macOS 11+, 63.9 MB, universal; description + changelog + 6 official screenshots |
| 2 | Marketing site (Wayback) | https://web.archive.org/web/20260109050112/https://software.charliemonroe.net/permute/ | direct fetch failed (transport error); archived copy has features, pricing, FAQ |
| 3 | Release notes (Wayback) | https://web.archive.org/web/20260928141610/https://software.charliemonroe.net/trial/permute/v3/rnotes.html | full 3.0–3.14.8 changelog: Workshop, groups, scheduling, crop/trim, presets, Shortcuts |
| 4 | Support pages (Wayback) | https://web.archive.org/web/2026/https://software.charliemonroe.net/support/ | help docs are in-app only; used index pages via archive |
| 5 | Screenshots (saved) | replica/screens/appstore_01…06.jpg | official App Store shots, reference only, never ship in the clone |

## Core loop

Drop a batch of media files into the window, pick (or let it auto-pick) a format group, hit convert, and get the converted files back — one drag from Finder to a finished output.

## Screens

| ID | screen | route / how to reach | purpose | key components | states seen |
| --- | --- | --- | --- | --- | --- |
| S01 | Main window, conversion queue | app launch | holds groups of files awaiting/during/after conversion | window title bar; per-group header (`Video — MP4`); grid of file cards; footer toolbar (list mode, history/clock, help); status bar (`8 Conversions`) | empty (implied), converting (progress bar, pause btn, %, ETA), completed (checkmark, `Completed.`, reveal magnifier), waiting (dimmed card, clock), mixed groups |
| S02 | Group customization popover | click a group header (e.g. `+ Add`) | apply one customization to a whole group | popover with actions: `Stitch together`, `Restrict Size`, `Remove All`; submenus for format/resolution | open/closed |
| S03 | Add-to-Group drop overlay | drag files over the window | route dropped files into Automatic / Video / Images / Audio, or create a new group | blurred full-window overlay; 4 large buttons; `+ Create New Group` footer button; live drag ghost | drag-over, idle |
| S04 | Presets editor | menu → Presets | save/reuse named conversion presets | preset list; `+` add button with menu (category → preset items); per-preset settings (format/quality/etc.); edit/delete | empty (no presets), populated |
| S05 | Per-file settings | on a file card (settings control) | override format/options for one file | format dropdown; destination/output options; quality knobs | open/closed |
| S06 | Completion / reveal | after conversion finishes | confirm output and jump to it in Finder | checkmark overlay, `Completed.` label, magnifier (reveal in Finder), remove (×) | finished, removed |

(Additional surfaces seen only in text, not screens: crop/trim editor, scheduling panel, history view, Shortcuts/URL automation — candidates for S07+ once built.)

## Flows

```
F01 Convert a batch of videos to MP4
    S01 (empty) -> drag from Finder -> S03 (drop overlay: Automatic/Video/...) -> S01 (queue, group Video — MP4)
    -> click convert -> S01 (cards: progress %, ETA, pause) -> S06 (Completed + reveal in Finder)
    happy path clicks: 0 clicks beyond the drag (auto-convert), 1 if explicit start
    edge: mixed file types in one drag; output name collisions; unsupported container; cancel mid-run; pause/resume

F02 Convert with an explicit group + customization
    S01 -> S03 (choose Video) -> S02 (Restrict Size / format) -> S01 -> convert -> S06
    happy path clicks: 3
    edge: customization invalid for some files in group; remove-all resets

F03 Reuse a saved preset
    S04 (create preset: format + quality) -> S01 (apply preset to group/file via S05) -> convert -> S06
    happy path clicks: 4
    edge: preset references missing format; delete preset while in use

F04 Add files to an existing group
    S01 (populated) -> S02/S03 (`+ Add to Group`: Automatic / Video / Images / Audio / Create New Group) -> convert
    happy path clicks: 2
    edge: group has incompatible mixed sources
```

## Components

| component | variants | states | used on |
| --- | --- | --- | --- |
| File card | video, audio, image | waiting, converting (progress+%), completed (checkmark), error (implied), hover-remove | S01 |
| Group header | title + output format chip, `+ Add` | collapsed/expanded, active | S01 |
| Footer toolbar | list view, history, help | default, active, disabled | S01 |
| Status bar | conversion counter, global progress, elapsed | idle, running, done | S01 |
| Drop overlay | Automatic, Video, Images, Audio, Create New Group | drag-over, idle | S03 |
| Popover menu | action list, submenu, destructive | open, hover, disabled | S02, S04 |
| Preset row | name, format, quality, gear | default, selected, editing | S04 |
| Progress bar | per-file, per-group, global | determinate, indeterminate, paused | S01 |
| Format dropdown | video/audio/image formats | closed, open, checkmark on current | S02, S05 |
| Buttons | primary (convert), ghost, icon (pause, reveal, ×) | default, hover, disabled, loading | all |

## Inferred data model

```
Group        id, name, mediaType (video|audio|image|auto), outputFormat, customizations[], order
             evidence: S01 headers `Video — MP4`, S02 popover, S03 add-to-group
             confidence: high

MediaFile    id, groupId, sourcePath, thumbPath, state (waiting|running|paused|done|error),
             progressPct, etaSeconds, outputPath, overrides{}
             evidence: S01 cards, S06 completion
             confidence: high

Preset       id, name, category, format, qualityOptions{}, builtin: bool
             evidence: S04 presets editor + add menu, release notes (presets, 3.x)
             confidence: high

Customization  groupId, kind (stitch|restrictSize|crop|trim|...), params{}
             evidence: S02 popover (Stitch together, Restrict Size), release notes
             confidence: medium

Schedule     id, trigger (time/watch folder), groupIds[], enabled
             evidence: release notes (scheduling in 3.x), not screenshotted
             confidence: medium

HistoryEntry fileId, sourcePath, outputPath, finishedAt, presetId
             evidence: footer history/clock icon in S01
             confidence: medium
```

Relationships: Group 1-n MediaFile; Group n-1 Preset; Group 1-n Customization; MediaFile 1-n HistoryEntry (via conversion run); Schedule n-m Group.

## Feature matrix

See `features.csv`. Must: 9, should: 8, could: 7, skip: 7.

## Out of scope (cannot or should not be cloned)

- Permute's name, logo, screenshots, marketing copy, and UI pixel-art — clean-room only; own branding via `/replica-brand`
- Charlie Monroe licensing/activation server (3 activations, trial mechanics) — clones skip DRM
- App Store distribution mechanics and the App Store–vs–direct-features differences ("App Store Limitations" article)
- DVD/ISO disc authoring (legacy optical output) — likely cut or deferred
- Workshop niche modules beyond core (Text to Speech, OCR, Color replacement) unless chosen later
- Bundled third-party encoder licenses (ffmpeg-related redistribution questions) — architect must pick legally clean stack

## Size

Screens 6 (4 more implied: crop/trim, scheduling, history, settings), flows 4, entities 6. Hard parts: batch conversion engine with per-file progress/pause, format matrix + capability detection per file, group-level customizations (stitch, restrict size), thumbnails for mixed media. Size: M–L (single-window app, no backend, but real media-processing core).
