# RusticQ — Native System OSD

One transient, non-focusable Wayland OSD is shown on the monitor focused by Hyprland. It uses RusticQ's existing Theme and Fonts and does not register a notification server or grab the keyboard.

## Automatic triggers

- **Speaker volume or speaker mute/unmute:** native Quickshell `PwObjectTracker` + PipeWire audio property change signals. External `wpctl`, media keys and UI controls are reflected if they change the default audio sink.
- **Microphone mute/unmute:** native PipeWire default source property changes.
- **Screen brightness:** a single unprivileged watcher reads `/sys/class/backlight/*/{brightness,max_brightness}` (approx. every 600 ms) and announces changes; does not need `brightnessctl` for observation.
- **Keyboard backlight:** same watcher reads `kbd_backlight`/`keyboard_backlight` LED sysfs values.
- **Touchpad enabled/disabled:** RusticQ actions show their confirmed result. The same watcher also observes Omarchy's `~/.local/state/omarchy/toggles/hypr/touchpad-disabled-name` marker and RusticQ's runtime touchpad status file. Existing Omarchy touchpad shortcuts therefore produce the same popup. Observation only reads files; it never calls `hyprctl` repeatedly or disables generic mice. Arbitrary tools that change device state without these markers are not claimed to be observable.

The watcher remains available in a Hyprland session for touchpad status even on machines without backlight LEDs. Outside Hyprland, it exits if no supported hardware or status source exists. Startup status is used as a baseline and does not create a popup.

The OSD hides after 1.65 seconds, does not alter workspace geometry, and has no independent input/focus grab. Its input region is empty, allowing clicks to reach applications underneath. Initial PipeWire state is suppressed during a short 1.5 s grace period to avoid an unsolicited startup popup. Identical results from the control and watcher paths are briefly deduplicated.

The shared `components/SystemOsdContent.qml` presentation uses a 48px icon, clear title, right-aligned value/status, thin level track, and real keyboard-light stages. Trackpad and microphone use explicit enabled/muted status rather than fabricated percentages. Material, typography, color and motion follow RusticQ's existing Theme and Fonts.

## Controls

Settings → Modules → **System OSD** offers an enabled switch and **Preview OSD** button. The preference `osdEnabled` is written to the existing `user-settings.json`, not to another config file.

You can assign these actions in Settings → Shortcuts (no default Omarchy keys are silently overwritten):

| Shortcut action | Meaning |
| --- | --- |
| `osd-volume-up` / `osd-volume-down` | Change output by 5% |
| `osd-volume-mute` | Speaker mute / unmute |
| `osd-microphone-mute` | Microphone mute / unmute |
| `osd-brightness-up` / `osd-brightness-down` | Screen backlight adjustment (5% step) |
| `osd-keyboard-up` / `osd-keyboard-down` | Keyboard backlight adjustment (at least 1 hardware unit) |
| `osd-touchpad-toggle` | Toggle only a detected touchpad; never disables external USB mice |

Custom actions also work with the existing IPC dispatcher:

```bash
qs ipc call rusticq dispatch osd-touchpad-toggle
qs ipc call rusticq dispatch osd-brightness-up
```

Existing Omarchy volume and brightness binds **can remain untouched**: OSD observes their effects. RustiсQ does not make new default keybinds or edit the system's Hyprland defaults. If a key is not bound on your device, assign it yourself in Settings → Shortcuts.

## Dependencies & graceful fallback

- Quickshell 0.3.1 PipeWire service and PipeWire running: required for native audio OSD.
- `/sys/class/backlight/` or `/sys/class/leds/*kbd_backlight`: needed for automatic screen/keyboard brightness observation.
- `brightnessctl`: needed **only when RusticQ itself adjusts brightness**. Your regular Fn keys may still work without it.
- `hyprctl`: needed for touchpad controls. It reads the device inventory, selects only a named touchpad/trackpad, and tries Quattro's Lua `hl.device` API before the classic `device[name]:enabled` keyword. Explicit On/Off is available; the toggle baseline is described below.

No root, sudo, daemon registrations, persistent compositor edits, or automatic disabling of the user's pointer device. For unsupported hardware, the popup shows a concise error. No credentials or user data are collected. The watcher runs only while System OSD is enabled and hardware information is available; there is no claim of a measured RAM improvement without an actual session benchmark.

## Manual test sequence (Hyprland)

1. Launch **one** RusticQ instance with `qs -p .`.
2. Settings → Modules → System OSD → Preview OSD.
3. Press the existing volume up/down/mute Fn keys; observe the audio popup and percent.
4. Press brightness Fn keys; verify values change under `/sys/class/backlight` and the OSD appears.
5. If your keyboard has backlight LEDs, change the keyboard light and verify the OSD.
6. Assign `osd-touchpad-toggle`, activate it, check that USB mouse still works, toggle again immediately to restore the touchpad.
7. Disable **Show system OSD** and verify the overlay stays hidden.

If `qs -p .` reports QML warnings, share the complete error and your `hyprctl -j devices` output (remove any private device IDs if necessary). Full end-to-end Wayland testing is unavailable in the release builder.

## Beta 1 OSD status/three-phase hotfix

This hotfix makes **microphone mute/unmute a status-only indicator** (`MUTED`/`ACTIVE`). Its OSD contains neither the capture volume percentage nor a level bar. Speaker volume and screen brightness continue using percentages.

Keyboard backlight is **Off or up to three real brightness levels**. If the LED device exposes `max_brightness=3`, the OSD shows three discrete segments and `1/3`, `2/3`, or `3/3`. Hardware with larger scales is mapped to three brightness phases when RusticQ changes it; devices supporting only one or two actual stages are reported truthfully as `1/1` or `1/2` rather than fabricating unsupported physical levels. Fn-key changes are also mapped into these discrete phases. `0` is Off (not Phase 1).

Touchpad now has **Enable / Disable / Toggle** controls in Settings → Modules → System OSD, and the three corresponding `osd-touchpad-on`, `osd-touchpad-off`, `osd-touchpad-toggle` shortcut actions. OSD status is shown only after Hyprland accepts the device change. It selects devices explicitly named `touchpad`/`trackpad`, leaving external mice alone. On Omarchy Quattro it uses the `hl.device(...)` command; classic Hyprland can fall back to the `device[name]:enabled` keyword. Device names are quoted and never passed through a shell. Hyprland commonly omits the `enabled` field from its device inventory, so first toggle defaults to the normally enabled state **unless** an Omarchy persisted disable marker or previous RusticQ session state indicates otherwise. Explicit On/Off avoids any ambiguity on first use.

Touchpad state changes made by RusticQ apply to the **running Hyprland session**. They do not rewrite Omarchy's persistent input configuration and may be overridden by Hyprland reload, existing rules, or external touchpad tools. Existing Omarchy toggle bindings can stay in place: marker transitions now reach the OSD. New bindings can use `osd-touchpad-toggle`; `touchpad-on` is also available. Tools that bypass both known status files remain outside automatic observation.

If a touchpad is not detected, the helper reports an error rather than disabling all pointer devices. No sudo, Polkit, or extra daemon is needed. Sample manual test:

```bash
cd ~/dev/quickshell
python3 scripts/rusticq-osd-hardware.py touchpad-off
python3 scripts/rusticq-osd-hardware.py touchpad-on
hyprctl -j devices
```

These are **real touchpad state changes**; have a USB mouse or keyboard available during testing. Restart one Quickshell instance to load updated QML. A test on real hardware is still needed for each laptop's LED and touchpad interface.
