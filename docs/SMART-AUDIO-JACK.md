# Smart Audio Jack

Smart Audio Jack extends the existing MiniAudio, native PipeWire volume controls,
application mixer and SettingsStore. It is disabled by default. Device icons may
be enabled independently. No hardware operation runs at shell startup.

## Architecture and files

- `services/AudioJackService.qml`: one shared singleton, native default nodes,
  event-driven route snapshots, requested mode, transient verified override,
  authorization/busy/error states and bounded post-apply source discovery.
- `scripts/rusticq-audio-jack.py`: read-only HDA discovery, `pactl subscribe`
  events, route classification, unprivileged headphone routing and client;
  the same self-contained file is installed as the fixed privileged helper.
- `components/Audio.qml`: route-specific device icon and small mute/override badge
  within the existing icon slot. Percentage, clean mode and layout sizing remain.
- `components/AudioJackControls.qml`: themed segmented modes, genuine microphone
  peak segments, capture/mute/override/connection states and reapply action.
- `modules/main/MiniAudio.qml`: shared compact popup and full settings, retaining
  volume, independent device selection, speaker test and application mixer.
- `modules/settings/pages/HardwareAudioJackSettings.qml`: hardware profile editor,
  verified override capture, preferences, restore and diagnostics.
- `config/SettingsStore.qml`, `services/qmldir`: persistence and singleton registry.
- `packaging/polkit/org.rusticq.audio-jack.policy`: active-session admin authorization.
- `tools/test_audio_jack.py`, `tools/test_audio_jack_ui.py`: mock transactions and
  offscreen frontend checks. No test reconfigures physical hardware.

Detected hardware, active routes, requested mode and verified application are
separate states. Saved mode never proves an applied override. A source existing,
a running capture stream, an unmuted microphone and a nonzero signal are distinct.
No peak monitoring is added to the bar. MiniAudio samples its existing native
PwNodePeakMonitor only while visible; silence makes no connection assertion.

## Dependencies and install

Quickshell 0.3.1 APIs, Python 3, PipeWire, WirePlumber, pipewire-pulse and `pactl`
(Arch: `libpulse`) are required for route discovery. Native volume/mixer controls
still work without pactl; device classification falls back to generic audio.
Hardware operations additionally require PolicyKit/pkexec, a graphical agent,
ALSA HDA runtime reconfiguration (`CONFIG_SND_HDA_RECONFIG`) and readable codec
proc data. hdajackretask (`alsa-tools`) is optional for initially capturing a
known working configuration.

For the identified ALC897, click **Force Mic** in RusticQ. This explicit click
also enables Smart Audio Jack. If the helper is missing, administrator dialogs
install the helper and policy through the root-owned `/usr/bin/install`, followed
by authorization for the hardware operation. The source Python client remains
unprivileged. Cancelling setup stops before retasking. Initial setup may show
more than one authentication dialog. No installation occurs at startup.

Alternatively, install manually from the repository root:

```sh
sudo install -d -o root -g root -m 755 /usr/libexec
sudo install -o root -g root -m 755 scripts/rusticq-audio-jack.py /usr/libexec/rusticq-audio-jack
sudo install -o root -g root -m 644 packaging/polkit/org.rusticq.audio-jack.policy /usr/share/polkit-1/actions/org.rusticq.audio-jack.policy
```

The shell runs as the desktop user. Only the installed root-owned helper runs
privileged, under an isolated Python interpreter. The client verifies ownership
and permissions of the helper and its ancestors. Requests contain only a codec
identity, a discovered input pin, a verified microphone configuration and a
boolean jack hint. Arbitrary paths, commands and additional request fields are
rejected. There is no sudoers modification or password persistence.

This development session cannot write `/usr` or perform root installation.
Installing the above files and exercising PolicyKit must be done in the desktop
session. No helper was installed or physical codec changed during development.

## Configure the ALC897 / pin 0x19 profile

The observed ALC897 has vendor `0x10ec0897`, subsystem `0x10431603`. Its initial
pin 0x19 is `0x411111f0`, an unconnected BIOS pin, **not** a working microphone
configuration. The screenshot's simple **Microphone** selection corresponds to
hdajackretask's official `simple_typical_pins` preset `0x03a19020`. RusticQ exposes
that direct preset only for vendor `0x10ec0897`, subsystem `0x10431603`, supported
runtime reconfiguration and pin 0x19 with microphone VREF capability. It resolves
the actual codec identity at runtime and applies `jack_detect = no`.

For this hardware, reload the source and click **Force Mic** directly. There is
no preliminary capture/save requirement. If the codec is busy, enable **Allow
brief WirePlumber pause** and retry. The override still requires authorization
and post-reconfiguration readback; microphone operation needs a live speech test.

For another codec or a custom profile, use the manual editor:

1. In hdajackretask, select the ALC897, override pin **0x19** as **Microphone**,
   choose hint **jack_detect = no**, and use **Apply Now**, as in your known
   workaround. Verify the microphone by speaking.
2. Open RusticQ Audio Settings → **Hardware Audio Jack**. Enable Smart Audio Jack,
   select that codec, leave pin **0x19**, and choose **Jack detection: Disabled**.
3. Click **Refresh**, then **Capture working override**. It reads the effective
   configuration of the selected microphone pin. Alternatively paste the exact
   value obtained after Apply Now. Click **Save profile for this hardware**.
4. To establish a pristine baseline for restore, capture/save the profile, then
   reboot to clear hdajackretask's runtime override before first applying it with
   RusticQ. If you have a boot override installed, remove it with hdajackretask
   first. RusticQ restores the baseline at its first apply, which otherwise could
   already include your hdajackretask workaround.
5. Select **Force Mic** or **Reapply microphone fix** and authorize PolicyKit.
   If WirePlumber holds the codec, close audio apps and explicitly enable
   **Allow brief WirePlumber pause**. This temporarily stops only that user
   service and starts it again in a finally block, including authorization failure.
   PipeWire and arbitrary applications are never killed.

The helper resolves the current ALSA indices from the stable controller/codec
identity; indices are never saved as identity. Input capability is checked in
codec proc data. Profiles are stored per device in normal settings. They cannot
silently be reused on another codec. Restore an applied profile before editing it.

## Modes, events and verification

**Auto** restores RusticQ's managed pin/hint and leaves default routing to the
system. It does not undo unrelated hdajackretask or other users' modifications.
**Headphone** restores the microphone override, chooses an available headphone
port and preserves the user's input choice. **Force Mic** applies the saved
profile, reconfigures the codec and verifies both stored state and the effective
codec pin default before reporting hardware success. The source is discovered
for up to eight bounded attempts; absent external input produces a separate
routing warning, not a claim that the microphone works. It selects a microphone
only on the selected ALSA card with an active external microphone port.

`jack_detect = no` disables the codec's detection and automatic switching. The
UI says **Detection unavailable — manual mode**, and reconnect reapply is disabled.
With detection enabled, reconnect is accepted only from an explicit yes/no
external-input port availability transition. Unknown availability never triggers
retasking. Auto-reapply defaults off; volume, peak changes and source existence
do not trigger it. No periodic retask timer exists. Reapply always takes the
same authorization and verification path as Force Mic.

Before mutation the helper stores a root-private journal under
`/run/rusticq-audio-jack`. Operations are locked across shell instances. Restore
removes the owned pin/hint while retaining current unrelated pins, hints, verbs
and model. An external change to the owned fields causes a conflict error.
Reconfiguration failure attempts to reconstruct the exact prior state. Rollback
failure retains the journal and reports an explicit recovery error.

## Test, restore and uninstall

```sh
python3 -B tools/test_audio_jack.py
python3 -B tools/test_audio_jack_ui.py
python3 -B tools/test_audio_peak.py
python3 -B tools/check-bar-modes.py
python3 -B scripts/rusticq-audio-jack.py status
```

On real hardware verify speaker/headphone/USB/Bluetooth/HDMI output, independent
input selection, volume/mute, the application mixer, Force Mic with speech,
unplug/replug and manual reapply. Check Auto restores pin/hint, cancellation,
busy-codec errors and WirePlumber restart. Repeat with glass off, Aether/RAGE,
all bar modes and monitors. Read the diagnostics rather than interpreting silence
as a broken microphone.

Use **Restore original hardware configuration** before uninstalling. It is also
available after disabling the feature. Close applications if the codec is busy.
After successful restore:

```sh
sudo rm -- /usr/share/polkit-1/actions/org.rusticq.audio-jack.policy /usr/libexec/rusticq-audio-jack
```

Disable Smart Audio Jack in settings. Do not delete the root journal during a
failed rollback; retain it for diagnosis. A reboot clears runtime modifications
and `/run` journals; this feature creates no boot firmware/modprobe override.
If a service restart fails, start `wireplumber.service` from the user session and
inspect `systemctl --user status wireplumber.service`.

## Limits and upstream references

Physical jack presence is unknown when the driver does not expose trustworthy
port availability. USB/Bluetooth devices are classified/routed but never HDA
retasked. Custom session managers are not stopped. Hotplug identity is based on
controller sysfs topology plus codec vendor/subsystem/address, not ALSA index.
A controller moving to another physical topology requires a new profile.
Effective pin readback and source selection cannot prove acoustic signal quality.
There has been no physical retask, root authorization, live reconnect or complete
multi-monitor/theme regression test in this sandbox. The installed runtime is
Quickshell 0.3.2; the 0.3.1 baseline is retained but not freshly runtime tested.

Upstream behavior was checked against the official
[hdajackretask runtime implementation](https://github.com/alsa-project/alsa-tools/blob/master/hdajackretask/apply-changes.c),
[kernel HDA reconfiguration documentation](https://www.kernel.org/doc/html/latest/sound/hd-audio/notes.html#hd-audio-reconfiguration)
and [kernel sysfs implementation](https://github.com/torvalds/linux/blob/v6.12/sound/pci/hda/hda_sysfs.c).
RusticQ uses the documented pin/hints/reconfig interface; it does not run the
upstream temporary privileged shell script.

## Reapply after a reset or another retask tool

Explicit Force Mic / Reapply may rewrite its selected pin and `jack_detect` when
these fields have reset or been modified by hdajackretask. It retains the original
RusticQ backup and preserves other current pins/hints. Restore still refuses to
overwrite externally changed owned fields. Boolean hint spellings are compared
semantically (`no`, `false`, `0`). A failed reapply retains an existing backup.
A rejected initial codec reset is reported as busy/permission failure without
claiming that a rollback failed before any modification occurred.

Force Mic compares the installed helper with the current bundled helper and
requests administrator installation of the current version when needed. Reloading
QML alone cannot change an old installed helper. For a busy codec the popup offers
**Pause WirePlumber and retry**, which explicitly enables the temporary user
service pause for that operation. Root authorization and physical microphone
verification still occur in the desktop session.
