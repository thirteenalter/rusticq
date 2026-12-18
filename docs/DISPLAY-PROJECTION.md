# Display projection

Settings → Displays and the shared display controls now provide:

- **Extend all**: enable connected outputs as independent desktops, arranged
  horizontally with the selected display first.
- **Duplicate selected**: mirror the selected display to the other connected
  outputs, retaining each output's resolution and scale.
- **Only A / B / C …**: keep one connector enabled and disable the others.
  Letters correspond to the displayed connector list, not fixed device names.

Select the source display in the existing display selector before Duplicate.
The display helper validates connector names and mirror targets, forbids mirror
cycles and layouts with no independent active display, and enables the destination
before disabling other outputs. It verifies enabled state and mirror routing from
`hyprctl -j monitors all`. Disabled connectors remain available for Extend and Only
selection. Mirrored/disabled surfaces do not reserve independent preview space.

Changes reuse the existing **Keep / Revert** confirmation and external 15-second
rollback watchdog. The recovery snapshot includes disabled and mirrored outputs.
The first baseline is retained while changes await confirmation. Closing Settings
does not cancel recovery. Changes affect the current session; Export Lua remains
the explicit persistence workflow. No Hyprland configuration is overwritten.

Mirrors with different aspect ratios/resolutions may be scaled by the compositor.
If a connector disappears during configuration, refresh the display list. Physical
hotplug or a compositor failure can prevent complete rollback; the existing
snapshot is retained for recovery. A mode rejected by Hyprland is not reported as
successful merely because the command exited cleanly.

Implementation: `components/DisplayModes.js`, `modules/bar/BarMonitors.qml`, and
`scripts/rustiq-display.py`. Tests: `tools/test_display_projection.py`,
`tools/test_display_projection_ui.py`, and
`tools/test_beta1_live_displays_confirmation.py`. These use mock monitors and an
offscreen UI; physical monitor switching/mirroring has not been verified here.

The implementation follows the official Hyprland
[monitor configuration](https://wiki.hypr.land/configuring/core/monitors/) and
[mirror mode](https://wiki.hypr.land/configuring/core/monitors/modes/) interfaces.
