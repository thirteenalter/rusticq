# Smart Audio Jack — 2026-12-01

Add optional per-codec runtime microphone profiles, Auto/Headphone/Force Mic,
manual reapply, guarded event-based reconnect and a root-owned PolicyKit helper.
The shared audio popup uses route-aware icons, themed segmented actions and
real microphone peak segments. Existing volume, mute, independent device choices,
application mixer and speaker test remain available. Preferences survive restart;
hardware application and connected state are not persisted as truth.

See [architecture, installation, ALC897 pin 0x19 setup, recovery and limitations](../docs/SMART-AUDIO-JACK.md).
No boot override is installed. Hardware retasking and PolicyKit authorization need
live validation after installing the helper; no microphone repair is claimed from
mock/offscreen tests.

## Codec selection refresh fix

Keep the editor's selected codec by hardware identity before saving a profile.
Refresh and reordered discovery results retain that selection and draft fields.
An unplugged codec remains unselected until it returns instead of switching to
HDMI. New editors prefer an input-capable codec when no selection is saved.
Offscreen regression checks cover repeated refresh, reordered results and hotplug.

## Direct ALC897 Force Mic

Force Mic is available even before enabling the feature or saving a profile on
the identified ALC897 (vendor 10ec0897, subsystem 10431603). It validates pin 0x19
and microphone VREF support, then uses the official hdajackretask Microphone
preset 0x03a19020 with jack_detect=no. An explicit click enables the feature and,
if needed, installs the root-owned helper/policy through native install with
PolicyKit authorization before retasking. Cancellation aborts setup. No root
installation or retask is triggered by startup or device discovery.

## Reapply recovery and installed helper updates

Explicit reapply repairs reset/externally modified managed fields while retaining
its original backup and unrelated current overrides. Restore retains conflict
protection. Equivalent boolean hints are accepted. A failed reapply keeps the
original journal, and a busy codec rejected before mutation no longer produces a
misleading rollback failure. Force Mic detects and updates an older installed
helper with administrator authorization; the popup offers a pause-and-retry action
for a busy codec.
