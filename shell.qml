import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import "config"
import "components"
import "modules/main"
import "modules/bar"
import "modules/ai"
import "modules/settings"
import "modules/hyprsettings"
import "modules/power"
import "services"

// Satu bar untuk setiap monitor, satu sidebar sesuai monitor yang diklik.
ShellRoot {
    id: root
    Component.onCompleted: GlassService.initialize()
    // Resolve keyboard shortcuts from Hyprland focus, not Quickshell.screens[0].
    // A workspace is displayed by its monitor, so focusing workspace 2 on DP-2
    // opens every overlay on DP-2 without spawning a second Quickshell process.
    function focusedScreen() {
        const focused = Hyprland.focusedMonitor || (Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.monitor : null);
        const name = focused ? focused.name : "";
        for (let i = 0; i < Quickshell.screens.length; i++) {
            if (Quickshell.screens[i].name === name) return Quickshell.screens[i];
        }
        // Only an initialization/unplugged-monitor fallback; never hardcode primary in the successful case.
        return Store.launcherScreen || Store.sidebarScreen || (Quickshell.screens.length ? Quickshell.screens[0] : null);
    }
    function dispatchShortcut(action) {
        const screen = focusedScreen();
        const screenName = screen ? screen.name : "";
        if (action.indexOf("media-") === 0) {
            const player = Mpris.players.values.find(item => item.isPlaying) || Mpris.players.values[0] || null;
            if (!player) return;
            if (action === "media-play-pause" && player.canTogglePlaying) player.togglePlaying();
            if (action === "media-next" && player.canGoNext) player.next();
            if (action === "media-previous" && player.canGoPrevious) player.previous();
            return;
        }
        if (action === "record-toggle") { ScreenRecorder.action("toggle"); return; }
        if (action === "app-editor") {
            Quickshell.execDetached(["sh", Quickshell.shellPath("scripts/rustiq-menu-action.sh"), "app-editor"]);
            return;
        }
        if (action.indexOf("osd-") === 0) {
            const osdAction = action.substring(4);
            if (["volume-up", "volume-down", "volume-mute", "microphone-mute", "brightness-up", "brightness-down", "keyboard-up", "keyboard-down", "touchpad-toggle", "touchpad-on", "touchpad-off"].indexOf(osdAction) >= 0)
                Store.osdControlRequested(osdAction);
            return;
        }
        if (action === "bar-toggle") { SettingsStore.toggleBar(); return; }
        if (action === "bar-show") { SettingsStore.setBarVisible(true); return; }
        if (action === "bar-hide") { SettingsStore.setBarVisible(false); return; }
        if (action === "bar-hide-completely") { SettingsStore.toggleBarCompletely(); return; }
        if (action === "bar-menu") { Store.shortcutBarRequested("menu-default", screenName); return; }
        if (action === "bar-quick-modes") { Store.shortcutBarRequested("quick-modes", screenName); return; }
        if (action === "bar-network") {
            Store.shortcutBarRequested(WifiService.ethernetConnected ? "ethernet" : "wifi", screenName); return;
        }
        if (action === "power") { Store.togglePowerMenu(screen); return; }
        if (action === "lock") { Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/rusticq-native-lock.py"), "start"]); return; }
        if (action === "launcher") { Store.toggleLauncher(screen); return; }
        if (action === "quick") { Store.toggleQuick(screen); return; }
        if (action === "ai") { Store.toggleAi(screen); return; }
        if (action === "monitor") { Store.monitorScreen = screen; Store.systemMonitorVisible = !Store.systemMonitorVisible; return; }
        if (action === "hypr-settings") { Store.openHyprSettings("overview", screen); return; }
        if (action === "settings-compositor" && !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")) { Store.openHyprSettings("overview", screen); return; }
        if (action === "settings") { Store.showSettings("home", screen); return; }
        if (action.indexOf("settings-") === 0) {
            const tab = action.substring(9);
            if (["home", "ui", "system", "wifi", "bluetooth", "audio", "power", "clock", "appearance", "bar", "modules", "widgets", "notes", "dock", "launcher", "display", "compositor", "os", "hardware", "apps", "storage", "updates", "shortcuts", "integration", "ai", "about"].indexOf(tab) >= 0)
                Store.showSettings(tab, screen);
            return;
        }
        if (action.indexOf("popup-") === 0) {
            const popup = action.substring(6);
            if (["wifi", "ethernet", "bluetooth", "battery", "audio", "weather", "time", "date", "task", "notifications"].indexOf(popup) >= 0)
                Store.shortcutBarRequested(popup, screenName);
            return;
        }
        if (action.indexOf("menu-") === 0) {
            const menu = action.substring(5);
            if (["file", "edit", "view", "share", "shell", "tools"].indexOf(menu) >= 0)
                Store.shortcutBarRequested("menu-" + menu, screenName);
            return;
        }
        if (action.indexOf("mode-") === 0) {
            const mode = action.substring(5);
            if (["awake", "silent", "gaming", "night", "mic"].indexOf(mode) >= 0)
                QuickModesService.toggle(mode);
            return;
        }
        if (/^workspace-(10|[1-9])$/.test(action)) {
            const ws = Number(action.substring(10));
            Hyprland.dispatch(Hyprland.usingLua
                ? "hl.dsp.focus({ workspace = " + ws + ", on_current_monitor = true })"
                : "workspace " + ws);
            return;
        }
        // Exact existing ContextMenu subactions, not arbitrary shell commands.
        if (action.indexOf("item-file-") === 0 || action === "item-shell-terminal") {
            const id = action.substring(5);
            if (["file-home", "file-downloads", "file-config", "shell-terminal"].indexOf(id) >= 0)
                Quickshell.execDetached(["sh", Quickshell.shellPath("scripts/rustiq-menu-action.sh"), id]);
            return;
        }
        if (action === "item-shell-power") { Store.togglePowerMenu(screen); return; }
        if (action === "item-shell-monitor") { Store.monitorScreen = screen; Store.systemMonitorVisible = true; return; }
        if (action === "item-tools-settings") { Store.showSettings("home", screen); return; }
        if (action === "item-tools-region") {
            Quickshell.execDetached(["sh", Quickshell.shellPath("scripts/rustiq-capture.sh"), "region"]); return;
        }
        if (action.indexOf("item-view-") === 0) {
            const mode = action.substring(10);
            if (["compact", "clean-compact", "separated", "professional", "simple"].indexOf(mode) >= 0) {
                SettingsStore.barMode = mode;
                SettingsStore.save();
            }
            return;
        }
        if (action.indexOf("item-share-") === 0) {
            const id = action.substring(11);
            if (["start-screen", "start-region", "start-audio", "stop", "portal-check", "record-folder"].indexOf(id) >= 0) {
                ScreenRecorder.action(id === "record-folder" ? "folder" : id);
            } else if (["full", "region", "folder"].indexOf(id) >= 0) {
                Quickshell.execDetached(["sh", Quickshell.shellPath("scripts/rustiq-capture.sh"), id]);
            }
            return;
        }
        if (action === "dock-files" || action === "dock-browser") {
            Quickshell.execDetached(["sh", Quickshell.shellPath("scripts/rustiq-menu-action.sh"), action]);
            return;
        }
    }
    // Keep older, saved RC4 shortcuts functioning alongside v3's dispatch action.
    IpcHandler {
        target: "rusticq"
        function reload(): bool { ShellReload.requestReload(); return true; }
        function settings(): void { root.dispatchShortcut("settings"); }
        function launcher(): void { root.dispatchShortcut("launcher"); }
        function quick(): void { root.dispatchShortcut("quick"); }
        function ai(): void { root.dispatchShortcut("ai"); }
        function monitor(): void { root.dispatchShortcut("monitor"); }
        function power(): void { root.dispatchShortcut("power"); }
        function lock(): void { root.dispatchShortcut("lock"); }
        function dispatch(action: string): void { root.dispatchShortcut(action); }
    }

    Variants {
        model: Quickshell.screens

        Bar {
            required property var modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens
        BarRecoveryHandle { required property var modelData; screen: modelData }
    }

    // Recover the saved wallpaper after each login, independently of which
    // RusticQ source tree is running (DEV or installed shell). The CLI profile
    // is stored in ~/.config/rusticq, not in the ephemeral Wayland runtime dir.
    Process {
        id: wallpaperStartup
        stdout: StdioCollector { onStreamFinished: {
            try {
                const result = JSON.parse(this.text.trim());
                if (!result.ok) console.warn("Wallpaper startup: " + result.message);
            } catch(e) { console.warn("Wallpaper restore response invalid: " + String(e)); }
        } }
    }
    Timer {
        interval: 1900; repeat: false; running: true
        onTriggered: {
            const args = ["python3", Quickshell.shellPath("scripts/rusticq-wallpaper.py"), "--restore"];
            // Migrate an explicitly enabled pre-patch SettingsStore preference
            // on the first startup. New configs use the shared profile instead.
            if (SettingsStore.wallpaperAutoRestore && SettingsStore.wallpaperBackend === "swaybg"
                    && SettingsStore.wallpaperPath.length) {
                args.push(SettingsStore.wallpaperPath, "--mode", SettingsStore.wallpaperFitMode);
                if (SettingsStore.wallpaperReplaceOnRestore) args.push("--replace-conflicts");
            }
            wallpaperStartup.exec(args);
        }
    }

    // Omarchy Quattro's default Polkit agent lives INSIDE omarchy-shell. When
    // RusticQ replaces that shell, it must own the native Polkit service or
    // GUI elevation is left without an authentication agent.
    NativePolkitAgent {}
    // One native audio/hardware observer and one unfocused popup per monitor.
    SystemOsdController {}
    Variants {
        model: Quickshell.screens
        SystemOsd { required property var modelData; screen: modelData }
    }

    // One server for the whole shell. Toast is rendered once, independent of monitors.
    NotificationToasts {}
    KeepAwakeSurface {}

    Variants {
        model: Quickshell.screens
        RecordingIndicator { required property var modelData; screen: modelData }
    }

    Variants {
        model: Quickshell.screens
        DesktopWidgets { required property var modelData; screen: modelData }
    }
    Variants {
        model: Quickshell.screens
        RusticDock { required property var modelData; screen: modelData }
    }
    MotionLoader {
        id: launcherLoader
        property bool warmed: false
        shown: Store.launcherVisible
        keepLoaded: warmed && !SettingsStore.lowMemoryShellMode
        onShownChanged: if (shown) warmed = true
        property Connections memoryPolicy: Connections {
            target: SettingsStore
            function onLowMemoryShellModeChanged() { if (SettingsStore.lowMemoryShellMode) launcherLoader.warmed = false; }
        }
        LauncherOverlay { screen: Store.launcherScreen }
    }
    MotionLoader {
        shown: Store.taskViewVisible
        TaskViewWindow {}
    }
    MotionLoader {
        shown: Store.systemMonitorVisible
        SystemMonitorWindow {}
    }

    // Keep the AI window instantiated while hidden to preserve active threads
    // and avoid interrupting its in-flight cloud request on presentation changes.
    // Optional: unload only the hidden AI window, not chat/session services.
    // Opt-in because closing it can cancel active replies or unsent drafts.
    MotionLoader {
        shown: Store.aiVisible
        keepLoaded: !SettingsStore.lowMemoryShellMode
        AiWrapper {
            screen: Store.aiScreen
        }
    }

    MotionLoader {
        shown: Store.settingsVisible
        SettingsWindow {}
    }
    MotionLoader {
        shown: Store.hyprSettingsVisible
        HyprSettingsWindow {}
    }
    MotionLoader {
        shown: Store.deviceSettingsVisible
        DeviceSettingsWindow {}
    }
    MotionLoader {
        shown: Store.powerMenuVisible
        PowerMenu {}
    }
    // Keep the QR owner alive while hidden so its cleanup process can finish.
    WifiShareOverlay {}
    // Persistent confirmation window: avoids LazyLoader teardown racing the
    // second-stage authorization window when focus changes under Hyprland.
    PackageConfirmationWindow {}
    // No fake intermediate authorization overlay. Package confirmation goes
    // directly to the real, independent Polkit agent above.
    MotionLoader {
        shown: Store.shortcutConfirmVisible
        ShortcutBackupConfirmationWindow {}
    }


    MotionLoader {
        shown: Store.sidebarVisible
        BarWrapper {
            screen: Store.sidebarScreen
        }
    }
}
