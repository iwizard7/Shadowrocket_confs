# e2e tests — native-app adaptation

The replica-test skill's default is Playwright specs against a local dev
server. This clone is a **native macOS SwiftUI app** — no dev server, no DOM,
no roles/labels to select against. Running Playwright here would test nothing.

Automated end-to-end coverage therefore lives where the app's real seams are:

| Playwright concept | this project |
| --- | --- |
| spec per flow | `app/Tests/PermuteKitTests/FlowF0*Tests.swift` (one suite per recon flow F01–F04) |
| `getByRole` selectors | public `AppModel` API — the same methods the buttons call |
| local dev server + seed data | real `ffmpeg`/`ffprobe` conversions on generated media in temp dirs |
| console-error / 5xx fail | tests assert state `!= .error` and check `errorReason` |
| axe accessibility scan | `design/contrast.py` (0 AA failures) + accessibility labels asserted in the manual M4 checklist |

Run everything:

```sh
replica/app/scripts/test.sh
```

Interaction cases that need a real window (drag from Finder, VoiceOver,
keyboard, resize) are `manual` rows in `replica/test-plan.md`.
