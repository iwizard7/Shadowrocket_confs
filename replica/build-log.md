# Build log — Permute 3 clone (`replica/app`)

Screenshots: `replica/clone-screens/S01…S06`. Tests: `replica/app/scripts/test.sh`.
App bundle: `replica/app/scripts/build-app.sh` → `dist/MediaConverter.app`.

## Environment constraints and workarounds

This machine has **CommandLineTools only — no Xcode** (`xcodebuild` unavailable),
so everything goes through SwiftPM + a hand-assembled `.app` bundle.

1. **No `SwiftUIMacros` plugin** → `@State` does not compile.
   `@StateObject` / `@ObservedObject` / `@Environment` / `@Binding` work fine.
   All view state moved into ObservableObject boxes
   (`ObservableBox<T>`, `MainUIState` in `MainWindow.swift`).
2. **No `XCTest`** → tests use **Swift Testing**, and SPM on plain CLT does not
   auto-load the macro plugin, so `scripts/test.sh` passes the toolchain copy
   explicitly: `-load-resolved-plugin …/plugins/testing/libTestingMacros.dylib##TestingMacros`.
3. **Codesign fails inside the repo** ("resource fork, Finder information…"):
   a file-sync agent stamps `com.apple.FinderInfo` xattrs on build products
   under the project. Fix: `--scratch-path` under
   `/private/var/folders/…/T/opencode/app-build`, outside the repo. Both scripts
   do this; plain `swift build`/`swift test` in the repo will hit the codesign error.
4. **`Tokens.Type` renamed `Tokens.Typography`** — `Type` collides with metatype syntax.

## ImageRenderer limits (probed, not guessed)

Screenshots are produced headlessly by `swift run RenderScreens <dir>` — no GUI
launch, no screen-capture permissions. A probe render established what
`ImageRenderer` can draw:

| view type | result |
|---|---|
| `ScrollView` | renders **empty** |
| `List`, `Menu` | renders yellow "prohibited" placeholder |
| `.onDrop` modifier | draws a stray yellow backing rectangle |
| VStack, LazyVGrid, Popover content, Buttons, Sheets | fine |

Consequences:

- `MainWindow` has a **`renderMode` seam**: the renderer passes `true`, which
  swaps only the container (`ScrollView`→plain, `.onDrop` stripped). Every card,
  token, state and layout below is the shipped code.
- **`List` and `Menu` were replaced permanently** with pure SwiftUI:
  presets/history are `VStack` rows, the format picker is `FormatDropdownRow`
  (inline expand), the "+" in S04 is a plain button. These are also what runs
  in the real app — the workaround and the product are the same code.
- Sheets pin content to the top of their fixed frame
  (`.frame(…, alignment: .top)`) because a bare `VStack` centers itself.

## Verified state

- **10/10 tests** (`Engine` 8: buildArgs ordering, override-wins, progress
  parsing, collision naming, classification; `Vertical slice` 2: real ffmpeg
  conversion end-to-end `add → pump → done + history`, plus refusal of
  unsupported drops with a notice).
- **6/6 screens rendered and visually checked**: S01 queue (done/running/waiting
  states), S02 group popover, S03 drop overlay, S04 presets, S05 file detail,
  S06 all finished.
- **`.app` bundle assembles and ad-hoc signs** (`build-app.sh release`).
- A real bug was caught by the tests: `-ss` was placed after `-i` (slow full
  decode); now fast-seek before `-i`, accurate `-to` after.

## Known gaps (disclosed, not hidden)

- **Sheets don't scroll** (plain `VStack` — ImageRenderer seam); presets/history
  fit, but a long list would clip.
- **No thumbnails**: cards show a placeholder glyph / checkmark circle instead
  of frame previews.
- **Card meta line** shows `type · name`, not codec/resolution — ffprobe
  metadata probe not wired yet (`FFmpeg.duration` exists, richer probe pending).
- **Presets display but don't apply**: S04 lists and adds presets; "load preset
  onto group" is not wired.
- **Stitch toggle** in S02 stores the customization but no concatenation pass exists.
- **Per-file format override** is stored in `overrides["format"]` but
  `buildArgs`/naming currently consume only group format (size/codec/trim
  overrides do apply).
- **Output destination** is always alongside source (collision-renamed);
  no folder picker.
- **Dark only** — tokens are the dark palette; system-appearance switching not implemented.
- **S02/S05 dropdowns are inline expanders**, not native menus (same ImageRenderer seam).

## Useful commands

```sh
replica/app/scripts/test.sh            # 10 tests, works on CLT-only
replica/app/scripts/build-app.sh       # release .app → dist/
swift run --scratch-path … RenderScreens ../clone-screens   # regenerate screenshots
```
