pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../config"

Singleton {
    id: root
    property var hardware: ({codecs: [], sinks: [], sources: [], helper: false})
    property string requestedMode: SettingsStore.audioJack.remember ? SettingsStore.audioJack.mode : SettingsStore.audioJack.defaultMode
    property bool hardwareVerified: false
    readonly property bool applied: hardwareVerified && !!codec && codec.pins[profile.pin] === profile.config && codec.detectionDisabled === (profile.hint === "no")
    property bool pauseAllowed: false
    property string message: ""
    property string operation: ""
    property string outputNameBeforeApply: ""
    property bool busy: worker.running || settle.running || routing.running
    readonly property var profile: SettingsStore.audioJack.profiles[SettingsStore.audioJack.selected] || ({})
    readonly property var codec: hardware.codecs.find(c => c.id === profile.codec) || null
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var outputRoute: hardware.sinks.find(n => sink && n.name === sink.name) || ({})
    readonly property var inputRoute: hardware.sources.find(n => source && n.name === source.name) || ({})
    readonly property bool detectionAvailable: !!codec && !codec.detectionDisabled && profile.hint !== "no" && !!externalPort
    readonly property var externalPort: (inputRoute.ports || []).find(p => /(?:headset|analog-input-mic)/.test(p.name) && ["yes", "no"].indexOf(p.availability || p.available) >= 0) || null
    readonly property string connection: detectionAvailable ? ((externalPort.availability || externalPort.available) === "yes" ? "Jack connected" : "Jack disconnected") : "Detection unavailable — manual mode"
    readonly property bool externalInput: !!source && /(?:headset|analog-input-mic)/.test(inputRoute.active_port || "")
    readonly property bool microphoneInUse: inputRoute.state === "RUNNING"
    readonly property string deviceKind: outputRoute.kind || "audio"
    readonly property string deviceIcon: !sink ? "\ue814" : busy ? "\ue863" : deviceKind === "headset" || (deviceKind === "headphone" && externalInput) ? "\ue310" : deviceKind === "headphone" ? "\uf01f" : deviceKind === "bluetooth" ? "\ue1a1" : deviceKind === "hdmi" ? "\ue30a" : deviceKind === "usb" ? "\ue1e0" : "\ue050"
    readonly property var directCodec: hardware.codecs.find(c => !!c.directProfile) || null
    readonly property bool canForce: !!profile.config || !!directCodec
    readonly property bool canApply: SettingsStore.audioJack.enabled && !!codec && codec.supported && !!profile.config && hardware.helper
    property string previousConnection: ""
    PwObjectTracker { objects: [root.sink, root.source] }

    function accept(value) {
        if (!value.ok) { message = value.error; return; }
        hardware = value.result;
        const now = connection;
        if (previousConnection === "Jack disconnected" && now === "Jack connected" && detectionAvailable && SettingsStore.audioJack.autoReapply && requestedMode === "force" && !busy) run("force");
        previousConnection = now;
    }
    function refresh() { if (!query.running) query.running = true; }
    function selectHeadphone() {
        if (!routing.running) routing.running = true;
    }
    function run(mode) {
        if (busy) return;
        if (mode === "force") {
            if (!profile.config && directCodec) {
                const profiles = Object.assign({}, SettingsStore.audioJack.profiles);
                profiles[directCodec.id] = directCodec.directProfile;
                SettingsStore.setAudioJack("profiles", profiles);
                SettingsStore.setAudioJack("selected", directCodec.id);
            }
            if (!profile.config) { message = "No supported direct microphone profile. Configure your codec in Hardware Audio Jack."; return; }
            SettingsStore.setAudioJack("enabled", true);
        }
        requestedMode = mode;
        SettingsStore.setAudioJack("mode", mode);
        if (mode !== "force" && !profile.config) { if (mode === "headphone") selectHeadphone(); return; }
        operation = mode === "force" ? "apply" : "restore";
        if (mode === "force") outputNameBeforeApply = sink ? sink.name : "";
        message = "Waiting for authorization and hardware readback…";
        worker.command = ["python3", Quickshell.shellPath("scripts/rusticq-audio-jack.py"), "client-" + operation + (operation === "apply" && hardware.helperCurrent !== true ? "-install" : "") + (root.pauseAllowed ? "-paused" : "")];
        worker.running = true;
    }
    Process {
        id: watcher
        running: SettingsStore.audioJack.dynamicIcon || SettingsStore.audioJack.enabled
        command: ["python3", Quickshell.shellPath("scripts/rusticq-audio-jack.py"), "watch"]
        stdout: SplitParser { onRead: data => { try { root.accept(JSON.parse(data)); } catch (e) { root.message = "Invalid audio discovery response"; } } }
    }
    Process {
        id: routing
        command: ["python3", Quickshell.shellPath("scripts/rusticq-audio-jack.py"), "headphone"]
        stdout: StdioCollector { onStreamFinished: { try { const value=JSON.parse(text); root.message=value.ok?value.result.message:value.error; root.refresh(); } catch(e) { root.message="Audio routing failed"; } } }
    }
    Process {
        id: query
        command: ["python3", Quickshell.shellPath("scripts/rusticq-audio-jack.py"), "status"]
        stdout: StdioCollector { onStreamFinished: { try { root.accept(JSON.parse(text)); } catch (e) {} } }
    }
    Process {
        id: worker
        stdinEnabled: true
        onStarted: { write(JSON.stringify(root.profile) + "\n"); stdinEnabled = false; }
        stdout: StdioCollector { onStreamFinished: {
            try {
                const value = JSON.parse(text);
                if (!value.ok) { root.message = value.error; return; }
                root.hardwareVerified = value.result.applied;
                root.message = value.result.message;
                root.refresh();
                if (root.hardwareVerified) { settle.attempts = 0; settle.start(); }
                else if (root.requestedMode === "headphone") root.selectHeadphone();
            } catch (e) { root.message = "Authorization cancelled or invalid helper response"; }
        } }
        onExited: (code, status) => { stdinEnabled = true; if (code !== 0 && root.message.indexOf("Waiting") === 0) root.message = "Authorization cancelled or hardware helper failed"; }
    }
    // Bounded route discovery after reconfiguration, never periodic retasking.
    Timer {
        id: settle; interval: 600; repeat: true; property int attempts: 0
        onTriggered: {
            root.refresh(); attempts++;
            const output = Pipewire.nodes.values.find(n => n.isSink && !n.isStream && n.name === root.outputNameBeforeApply);
            if (output && Pipewire.defaultAudioSink !== output) Pipewire.preferredDefaultAudioSink = output;
            const route = root.hardware.sources.find(n => /(?:headset|analog-input-mic)/.test(n.active_port || "") && String((n.properties || {})["alsa.card"]) === String(root.codec ? root.codec.target.match(/C(\d+)D/)[1] : "-1"));
            const node = route ? Pipewire.nodes.values.find(n => n.name === route.name && !n.isSink && !n.isStream) : null;
            if (node) { Pipewire.preferredDefaultAudioSource = node; root.message = "Hardware override verified; external microphone route selected. Signal depends on speech."; stop(); }
            else if (attempts >= 8) { root.message = "Hardware override verified; external microphone source unavailable. Check Advanced routing."; stop(); }
        }
    }
}
