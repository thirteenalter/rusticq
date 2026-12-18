# Native shortcut recording

RusticQ Settings → Shortcuts and the independent Hyprland Settings → Keyboard
Shortcuts use the same `ShortcutRecorder` in both the action editor and the
existing-binding replacement editor.

1. Click **Record**.
2. Press the desired key or combination, then release the non-modifier key.
3. Confirm the detected combination and select its action.
4. Use the existing Apply/backup confirmation when ready.

Volume up records `XF86AudioRaiseVolume`; microphone mute records
`XF86AudioMicMute`; touchpad toggle records `XF86TouchpadToggle`. F1–F35,
navigation, punctuation, numpad digits, and SUPER/CTRL/ALT/SHIFT combinations
are supported. Friendly labels accompany media keys. The optional media-key
chooser fills the same field without requiring the user to type an XF86 name.

Fn is often handled before a keyboard event reaches applications. Press the
actual Fn + media-key combination. No guessed `FN` modifier or fabricated scan
code is saved if no usable event arrives. Escape cancels; SUPER + Escape can
still be recorded. Recording also ends on focus loss, component removal or a
15-second timeout. Cancelling preserves the previous combination.

Only one recorder can be active across the two windows. The transient owner is
in `Store`, not persistent settings. While recording, local settings shortcuts
such as Ctrl+F and Ctrl+W are disabled and shortcut-override events are accepted.
The native [Quickshell 0.3.1 ShortcutInhibitor](https://quickshell.org/docs/v0.3.1/types/Quickshell.Wayland/ShortcutInhibitor/)
requests delivery of compositor-bound combinations to the focused settings
window. The compositor can refuse or revoke this request. The UI reports when
keyboard access is unavailable; the media-key chooser remains usable. No
root access, evdev reader, global key logger or package installation is used.

The existing integration backend accepts unmodified media keys and validates
extended symbols with the system libxkbcommon, preserving canonical XKB names.
Legacy combination formatting remains compatible. Unknown symbols and command
syntax are rejected. Recording only edits the field: it does not write
Hyprland configuration, change hardware, or skip backup/restore confirmation.

## Source and validation

- `components/ShortcutKeys.js`: Qt event-to-XKB mapping and media-key labels.
- `components/ShortcutRecorder.qml`: capture, focus, cancellation and chooser.
- `SettingsShortcutsPage.qml`: shared editor integration.
- `Store.qml` and the two window components: single owner and local shortcut guards.
- `rustiq-desktop-integration.py`: validated media/extended keys through the
  existing snapshot, apply and restore backend.

`tools/test_shortcut_recorder.py` sends actual Qt key events, tests cancellation,
single ownership, button behavior and timeout, and validates supported and
invalid XKB symbols. The two settings UI suites exercise the real editors,
including recording Ctrl+F/Ctrl+W without searching or closing their windows.
`test_shortcut_full_backup.py` verifies a bare media key through backup, generated
Lua and exact restoration in an isolated HOME. No host binding is changed.

Tests run offscreen on the installed Quickshell 0.3.2. Actual keyboard firmware,
Wayland inhibitor grants and compositor policy still need a native session.
The source baseline remains Quickshell 0.3.1 / Qt 6.
