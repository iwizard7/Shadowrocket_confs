# Components — Permute 3 clone (macOS)

Specs derived from `replica/recon.md` components table + `replica/screens/` (measured, not copied: own icons via open set, own copy). Tokens only — no raw hex. Platform: SwiftUI; a11y notes use macOS `accessibility*` APIs (VoiceOver), phrased with web analogues where the pattern is shared.

Global: focus ring = 2px `accent` (`:focus-visible` / `focusable`), radius `sm`, offset 2. Every interactive element is reachable by Tab, has an `accessibilityLabel`, and responds to Space/Return.

---

## Button
- variants: primary (Convert/Start), secondary (border on surface), ghost (icon-only), danger (remove, clear)
- sizes: sm 28px, md 32px, lg 40px
- states: default, hover (surface-header), active (pressed down 1px / 4% darken), focus-visible (accent ring), disabled (text-muted at 40%, not-interactive), loading (spinner keeps the label for VoiceOver: "Converting…")
- tokens: bg accent, text accent-fg, radius md, font sm/600 (macOS control weight)
- a11y: real button role, label announces action + target ("Start converting 4 files"), loading state = `accessibilityValue "busy"`
- used on: S01 (convert, pause), S03 (drop targets), S04 (add preset), all overlays

## File card
- variants: video, audio (waveform placeholder instead of frame), image
- states: waiting (dimmed thumbnail, clock affordance), converting (progress bar + pause + % + ETA), paused (frozen bar, resume), completed (check + "Done" + reveal), error (danger tint strip + reason, retry), hover (show ×), focus-visible, empty-group (no cards → dashed "Drop files here")
- tokens: bg surface, radius sm, border hairline, shadow card; title font xs/600 text; meta line xs text-muted
- a11y: card is one element ("Cat, video, converting, 62%"); progress exposed as value 0–100; × labeled "Remove Cat from queue"
- used on: S01, S06

## Group header
- variants: with format chip + dropdown (Video/Images/Audio), collapsed / expanded
- states: default, hover, menu-open, focus-visible, drag-target (accent outline while dragging files over)
- tokens: bg surface-header, radius sm top, text sm/600, chip = dropdown (below)
- a11y: header is a disclosure button ("Video group, output MP4, 4 files"); gear = "Group settings"
- used on: S01, S02 (popover anchor), S03 (created group)

## Dropdown (format / preset / destination)
- variants: compact (group header, 24px), standard (32px)
- states: closed, hover, open (menu above/below, flips to fit), focus-visible (accent ring), disabled, checkmark on current value
- tokens: border-input 1px, radius sm, bg surface, menu = popover styling
- a11y: `accessibilityRole "menu button"` + `accessibilityExpanded`; arrows navigate, Return selects, Esc closes and restores focus to trigger
- used on: S01, S02, S05

## Popover menu (group customizations, add-preset menu)
- variants: action list, checkable list, submenu (Stitch/Restrict Size/Remove All; category → presets)
- states: open, item-hover, item-disabled, destructive-item (danger), submenu-open, closing (fast fade)
- tokens: bg surface-header, radius lg, shadow pop, padding 4px, item height 28px, font sm
- a11y: acts as `menu`; type-ahead jumps to item; Esc closes; role of item announced (checkbox when checkable)
- used on: S02, S04, S05

## Progress bar
- variants: determinate per-file, indeterminate (marquee, unknown duration), group aggregate, global status-bar
- states: running (accent fill), paused (fill at 40% opacity), complete (success), error (danger segment), zero (invisible)
- tokens: track bg = bg at 100%, fill accent, height 4px (card) / 3px (status), radius pill
- a11y: not a separate element — the owning card/header exposes `accessibilityValue "62%";` updates throttled to 1/sec so VoiceOver isn't spammed
- used on: S01, S06

## Drop overlay (Add to Group)
- variants: full-window (Automatic / Video / Images / Audio / Create New Group), per-group ("add to this group")
- states: drag-enter (blur backdrop + buttons), target-hover (button = accent tint), drag-exit (fade 120ms), invalid-drag (targets disabled + "Unsupported file" hint)
- tokens: backdrop = bg at 70% + blur; buttons radius lg, font base/600
- a11y: keyboard equivalent: files added via File → Add…; overlay itself is not focus-trapped (drag-only affordance)
- used on: S03

## Preset row
- variants: builtin (lock icon, not deletable), custom
- states: default, selected, hover, focus-visible, editing (inline rename), deleting (confirm), empty list ("No presets yet — + to create")
- tokens: bg transparent → surface hover, checkmark accent, name sm, meta xs text-muted
- a11y: row = button ("Apply preset AppleTV 4K"); builtin announced as "built in, cannot delete"
- used on: S04

## Status bar / footer toolbar
- variants: group footer (play, count, list-mode), window status (global count, progress, history, help)
- states: idle, running (aggregate progress + elapsed), all-done (success count), error-count present (danger count)
- tokens: bg surface-header, text xs text-muted, icons ghost 24px
- a11y: count is live region ("8 conversions, 3 finished"); history button labeled "Conversion history"
- used on: S01, S06

## Empty state (window, group, history, presets)
- variants: window ("Drop media here to start"), group ("This group is empty"), history ("Nothing converted yet"), error ("ffmpeg missing — locate it in Settings")
- tokens: centered, icon 32px text-muted, line 1 base text-muted, optional primary action
- a11y: static text; if error, `accessibilityLivePolite` announcement on appearance
- used on: S01 (empty), S04 (empty), history view

## Alert (disk space, unsupported file, permission denied)
- variants: inline card strip (single file), modal (batch-blocking: no disk space, output folder revoked)
- states: info (warning), error (danger), recoverable (action buttons), dismissed
- tokens: icon + text; modal = system alert styling, radius lg, shadow pop
- a11y: modal = `accessibilityModal`, focus starts on primary action; errors read immediately (`livePolite`)
- used on: F01 edges (disk, collisions are silent renames — no alert), settings
