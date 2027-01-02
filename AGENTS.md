# PhotoViewer Agent Guidelines

Shared instructions for coding agents (Codex, Antigravity) working in this repository.

## Build, Test & App Relaunch

- **Toolchain & Concurrency:** Swift 6 (`swift-tools-version: 6.0`), macOS 15+ (`Package.swift`). Keep strict concurrency clean: mark new value types/enums shared across actors or tasks as `Sendable`.
- **Verification:** Run both `swift test` and `./scripts/build_app.sh` after code changes.
- **Relaunching the local app bundle:** After UI changes (or when asked to rebuild and open the app), restart the built bundle (`build/` is gitignored):
  ```bash
  (pkill -x PhotoViewerApp || true) && ./scripts/build_app.sh && open build/PhotoViewer.app
  ```

## Keyboard Shortcuts & EN/RU Layout Independence

- **Physical key codes:** Handle single-key viewer shortcuts through `KeyboardMonitor` (`NSEvent.addLocalMonitorForEvents`) using physical macOS `ViewerKeyCode` values in `Sources/PhotoViewerApp/KeyboardMonitor.swift` so shortcuts work identically on English and Russian keyboard layouts. Leave `Command` / `Control` / `Option` menu shortcuts to SwiftUI `.commands`.
- **Enter / Return handling:** Always accept both `ViewerKeyCode.keyReturn` (`36`) and `ViewerKeyCode.keypadEnter` (`76`) for non-trash confirmation actions (e.g., Edit Mode export).
- **Modal interception:** Intercept active modal dialogs (e.g., `activeTrashConfirmation`) at the very top of `ViewerViewModel.handleKeyEvent(_:)`, before popover or edit-mode branches. For `activeTrashConfirmation`, route `ViewerKeyCode.space` (`49`, ignoring `isARepeat`) to confirm and `Escape` to dismiss, and consume all other keys (including `Return`/`keypadEnter`, `←`/`→`, `P`/`X`, `E`, zoom reset on `Esc`, etc.) so they cannot trigger unintended actions behind or inside the open dialog.

## macOS SwiftUI Dialog & Sheet Conventions

- **Destructive dialogs with custom confirm hotkey:** Do **not** use `.confirmationDialog` with `role: .destructive` when a custom confirmation shortcut (such as `Space` or `Return`) is required — on macOS it bridges to `NSAlert`, where `role: .destructive` conflicts with `.keyboardShortcut(...)`. Instead, use a compact `.sheet(item:)` styled like `SessionSummaryView` with `.buttonStyle(.borderedProminent)` + `.tint(red)` + `.keyboardShortcut(.space, modifiers: [])` on confirm (for trash confirmation, so `Return`/`Enter` is not treated as confirm) and `.keyboardShortcut(.cancelAction)` on cancel (plus a re-entrancy guard like `isTrashing` for file-mutating actions).
- **Separate `.sheet` modifiers:** Never attach two `.sheet(...)` modifiers to the exact same SwiftUI view node. Place them on distinct container levels (for example, one on the inner `ZStack` and another on an outer `Group`).

## Localization & Shortcut Hints

- Keep all user-facing strings, tooltips, menu titles, and dialog copy (Russian + English) in `Sources/PhotoViewerApp/AppStrings.swift`.
- Surface hotkey hints directly in button labels and tooltips: use `KeyboardLayoutResolver` (`keys.*`) for letter shortcuts, `Пробел` / `Space` for the trash confirmation badge, and `↩` / `Esc` for other modal/edit dialog buttons.
