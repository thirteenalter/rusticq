import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../../config"
import "../../../components"
import ".."

ColumnLayout {
    id: root
    readonly property var settingsTheme: SettingsMaterial.forItem(root)
    width: parent ? parent.width : 680
    spacing: 14
    property var info: ({permanent:false, shortcut_managed:false, compatibility:{}})
    property string message: ""
    property bool lastOk: true
    property bool backupAttempted: false
    property bool backupBusy: false
    property string backupIntegrity: "Not verified yet"
    property string typedConfirmation: ""
    property bool busy: false
    property string pendingAction: ""
    property var integrationInfo: ({state:"not_installed", percent:0, phase:"Checking installed integration", changes:[]})
    property bool showFileReport: true
    readonly property string shellUpdateHelper: Quickshell.shellPath("scripts/rusticq-shell-updates.py")
    property var shellUpdateStatus: ({installed:false, installed_tag:"", state:"idle", progress:0, phase:"", release:{}, changed:[], backups:0})
    property string shellUpdateMessage: ""
    property bool shellUpdateOk: true
    property bool shellUpdateBusy: false
    property string shellUpdateAction: ""
    property string shellUpdateConfirm: ""
    property bool shellFetchInstallPending: false
    property bool shellCheckSucceeded: false
    property string shellCheckedTarget: ""
    property var shellUpdateResult: ({})
    property bool shellUpdateRefreshPending: false
    property int shellMetadataRevision: 0
    property string shellReleaseTag: ""
    property var shellReleaseOptions: []
    property bool shellReleasesBusy: false
    property string shellReleasesError: ""
    property bool shellUpdateRiskAccepted: false
    readonly property var shellSelectedRelease: shellReleaseOptions.find(item => item.tag === shellReleaseTag) || ({})
    readonly property bool shellVersionDanger: !!shellSelectedRelease.danger ||
        (!!shellUpdateStatus.release && (!shellReleaseTag.length || shellUpdateStatus.release.tag === shellReleaseTag) &&
         (!!shellUpdateStatus.release.danger || !!shellUpdateStatus.release.downgrade))
    readonly property bool shellVersionAvailable: !shellReleaseTag.length || shellSelectedRelease.available !== false
    // Prevent an unverified manually typed tag from reusing stale metadata.
    readonly property bool shellReleaseMetadataMatches: !!shellUpdateStatus.release && !!shellUpdateStatus.release.tag &&
        (!shellReleaseTag.length || shellUpdateStatus.release.tag === shellReleaseTag)
    function shellFetchVersions() {
        if (shellReleasesBusy || shellReleaseListProc.running || shellUpdateBusy) return;
        shellReleasesBusy = true;
        shellReleasesError = "";
        shellReleaseListProc.exec(["python3", shellUpdateHelper, "releases"]);
    }
    function selectShellRelease(tag) {
        if (shellUpdateBusy || shellUpdateCheckBusy) return;
        shellReleaseTag = tag;
        shellUpdateAction = "";
        shellUpdateConfirm = "";
        shellUpdateRiskAccepted = false;
        shellUpdateCheck();
    }
    Process {
        id: shellReleaseListProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const data = JSON.parse(this.text.trim());
                if (!data.ok || !Array.isArray(data.releases)) throw Error(data.message || "Release list invalid");
                root.shellReleaseOptions = data.releases;
                root.shellReleasesError = "";
            } catch(e) { root.shellReleasesError = "Could not retrieve versions: " + String(e); }
        } }
        onExited: (code, status) => {
            root.shellReleasesBusy = false;
            if (code !== 0 && !root.shellReleasesError.length)
                root.shellReleasesError = "Could not reach GitHub Releases (exit " + code + "). Retry when online.";
        }
    }
    property bool shellUpdateCheckBusy: false
    property bool shellUpdateCheckedOnce: false
    property string shellUpdateTarget: "dev"
    readonly property bool shellUpdateTargetReady: shellUpdateTarget === "dev" ? !!shellUpdateStatus.dev_ready : !!shellUpdateStatus.installed
    readonly property int shellUpdateTargetBackups: shellUpdateTarget === "dev" ? (shellUpdateStatus.backups_dev || 0) : (shellUpdateStatus.backups_installed || 0)
    Timer {
        id: githubPeriodicCheck
        interval: 3600000
        repeat: true
        running: root.visible
        onTriggered: { root.shellFetchVersions(); root.shellUpdateCheck(); }
    }
    function shellUpdateRefresh() {
        if (shellUpdateStatusProc.running) {
            shellUpdateRefreshPending = true;
            return;
        }
        shellUpdateRefreshPending = false;
        shellUpdateStatusProc.metadataRevision = shellMetadataRevision;
        shellUpdateStatusProc.exec(["python3", shellUpdateHelper, "status"]);
    }
    function shellUpdateCheck() {
        if (shellUpdateBusy || shellUpdateCheckBusy || shellUpdateCheckProc.running) return;
        shellUpdateCheckBusy = true;
        shellCheckSucceeded = false;
        shellCheckedTarget = shellUpdateTarget;
        shellUpdateMessage = "Checking GitHub Releases…";
        const cmd = ["python3", shellUpdateHelper, "check", "--target", shellUpdateTarget];
        if (shellReleaseTag.trim().length > 0) cmd.push("--tag", shellReleaseTag.trim());
        shellUpdateCheckProc.exec(cmd);
    }
    function shellFetchAndInstall() {
        if (!shellUpdateTargetReady || shellUpdateBusy || shellUpdateCheckBusy || shellUpdateCheckProc.running) return;
        shellFetchInstallPending = true;
        shellUpdateRiskAccepted = false;
        shellUpdateAction = "";
        shellUpdateConfirm = "";
        shellUpdateCheck();
    }
    function shellCompleteFetchInstall(code) {
        if (!shellFetchInstallPending) return;
        shellFetchInstallPending = false;
        if (code !== 0 || !shellCheckSucceeded || shellCheckedTarget !== shellUpdateTarget ||
            !shellReleaseMetadataMatches || !shellVersionAvailable || !shellUpdateTargetReady) return;
        // Pin the checked tag so "newest" cannot change between fetch and install.
        shellReleaseTag = shellUpdateStatus.release.tag;
        shellUpdateAction = "update-shell";
        if (shellVersionDanger) {
            shellUpdateMessage = "Release ready. Review the version risk below, then choose Install update.";
            return;
        }
        shellUpdateConfirm = "UPDATE SHELL";
        shellUpdateApply();
    }
    readonly property bool shellInstallReady: !shellUpdateBusy && !shellUpdateCheckBusy && !ShellReload.updating && !ShellReload.pending &&
        (shellUpdateAction === "reapply-local" ? !!shellUpdateStatus.installed && !!shellUpdateStatus.dev_ready :
         shellUpdateAction === "update-shell" ? shellUpdateTargetReady && shellReleaseMetadataMatches && shellVersionAvailable &&
             (!shellVersionDanger || shellUpdateRiskAccepted) :
         shellUpdateAction === "rollback" && shellUpdateTargetReady && shellUpdateTargetBackups > 0 && shellUpdateConfirm === "ROLLBACK SHELL")
    function shellInstallSelected() {
        if (!shellInstallReady) return;
        if (shellUpdateAction === "update-shell") shellReleaseTag = shellUpdateStatus.release.tag;
        if (shellUpdateAction !== "rollback")
            shellUpdateConfirm = shellUpdateAction === "reapply-local" ? "REAPPLY LOCAL" : "UPDATE SHELL";
        shellUpdateApply();
    }
    function shellUpdateApply() {
        if (shellUpdateBusy || ShellReload.updating || ShellReload.pending || shellUpdateAction.length === 0 || shellUpdateActionProc.running) return;
        const phrase = shellUpdateAction === "reapply-local" ? "REAPPLY LOCAL" :
                       shellUpdateAction === "rollback" ? "ROLLBACK SHELL" : "UPDATE SHELL";
        if (shellUpdateConfirm !== phrase) return;
        if (shellUpdateAction === "update-shell" && (!shellReleaseMetadataMatches || !shellVersionAvailable || (shellVersionDanger && !shellUpdateRiskAccepted))) return;
        shellUpdateBusy = true;
        shellUpdateResult = ({});
        SettingsStore.save();
        ShellReload.beginUpdate();
        shellUpdateMessage = "Preparing a verified shell update…";
        const cmd = ["python3", shellUpdateHelper, shellUpdateAction, "--confirm", phrase, "--target", shellUpdateTarget];
        if (shellUpdateAction === "update-shell" && shellReleaseTag.trim().length > 0)
            cmd.push("--tag", shellReleaseTag.trim());
        shellUpdateActionProc.exec(cmd);
    }
    Timer {
        id: shellUpdatePoll
        interval: 800
        repeat: true
        running: root.shellUpdateBusy
        onTriggered: root.shellUpdateRefresh()
    }
    Process {
        id: shellUpdateStatusProc
        property int metadataRevision: 0
        onExited: (code, status) => {
            if (root.shellUpdateRefreshPending) Qt.callLater(root.shellUpdateRefresh);
        }
        stdout: StdioCollector { onStreamFinished: {
            try {
                const result = JSON.parse(this.text);
                if (result.ok === true) {
                    if (shellUpdateStatusProc.metadataRevision !== root.shellMetadataRevision) {
                        result.release = root.shellUpdateStatus.release;
                        result.checked_tag = root.shellUpdateStatus.checked_tag;
                        result.update_available = root.shellUpdateStatus.update_available;
                    }
                    root.shellUpdateStatus = result;
                    if (!root.shellUpdateCheckedOnce && !root.shellUpdateBusy && !root.shellUpdateCheckBusy) {
                        root.shellUpdateCheckedOnce = true;
                        Qt.callLater(root.shellUpdateCheck);
                    }
                }
            } catch (e) { root.shellUpdateMessage = "Update status unreadable: " + e; }
        } }
    }
    Process {
        id: shellUpdateCheckProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const result = JSON.parse(this.text);
                root.shellUpdateOk = result.ok === true;
                root.shellCheckSucceeded = result.ok === true && !!result.release && !!result.release.tag;
                root.shellUpdateMessage = result.message || "No GitHub Release result";
                if (result.release) {
                    root.shellMetadataRevision++;
                    root.shellUpdateStatus = Object.assign({}, root.shellUpdateStatus, {release:result.release, checked_tag:result.release.tag, update_available:result.update_available});
                }
            } catch (e) { root.shellCheckSucceeded = false; root.shellUpdateOk = false; root.shellUpdateMessage = "GitHub response error: " + e; }
        } }
        onExited: (code, status) => {
            root.shellUpdateCheckBusy = false;
            root.shellCompleteFetchInstall(code);
            root.shellUpdateRefresh();
        }
    }
    Process {
        id: shellUpdateActionProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const result = JSON.parse(this.text);
                root.shellUpdateResult = result;
                root.shellUpdateOk = result.ok === true;
                root.shellUpdateMessage = result.message || "Shell updater did not return a message";
            } catch (e) { root.shellUpdateOk = false; root.shellUpdateMessage = "Shell update returned unreadable output: " + e; }
        } }
        onExited: (code, status) => {
            root.shellUpdateBusy = false;
            ShellReload.finishUpdate(code === 0 && root.shellUpdateResult.ok === true,
                root.shellUpdateResult.installed_path || (root.shellUpdateTarget === "dev" ? root.shellUpdateStatus.local_path : root.shellUpdateStatus.installed_path));
            root.shellUpdateConfirm = "";
            root.shellUpdateAction = "";
            root.shellUpdateRefresh();
            Qt.callLater(root.refreshIntegrationProgress);
        }
    }
    function refreshIntegrationProgress() {
        if (!progressProc.running) progressProc.exec(["python3", helper, "integration-progress"]);
    }
    Timer {
        id: integrationPoll
        interval: 650; repeat: true
        running: root.busy
        onTriggered: root.refreshIntegrationProgress()
    }
    Process {
        id: progressProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const result = JSON.parse(this.text.trim());
                if (result && typeof result.percent === "number") root.integrationInfo = result;
            } catch(e) { root.message = "Could not read installation progress: " + String(e); }
        } }
    }
    readonly property string helper: Quickshell.shellPath("scripts/rustiq-desktop-integration.py")
    readonly property string dependencyHelper: Quickshell.shellPath("scripts/rusticq-dependencies.py")
    property var dependencyInfo: ({ok:false, items:[], missing_core:0, missing_optional:0})
    property string dependencyFilter: ""
    property string selectedDependency: ""
    property string dependencyConfirmation: ""
    property string selectedDependencyAction: "install"
    property string dependencyMessage: ""
    property bool dependencyBusy: false
    property bool dependencyLastOk: true

    // Diagnostics and user-initiated JSON snapshots share the existing Settings page.
    // They never run sudo, write Hyprland config or enable background services.
    readonly property string doctorHelper: Quickshell.shellPath("scripts/rusticq-doctor.py")
    readonly property string guardHelper: Quickshell.shellPath("scripts/rusticq-config-guard.py")
    property string doctorSummary: "Not checked yet"
    property string guardSummary: "Not checked yet"
    property string guardMessage: ""
    property bool guardBusy: false
    // Portable user-settings export/import, built on the existing config guard.
    property bool settingsTransferBusy: false
    property string settingsTransferAction: ""
    property string settingsTransferMessage: ""
    property bool settingsTransferOk: true
    property string settingsExportPath: ""
    // Flush the live SettingsStore singleton first, even on first-run defaults.
    Timer { id: settingsExportDelay; interval: 140; repeat: false; onTriggered: root.settingsTransfer("export") }
    property string settingsImportPath: ""
    property var settingsImportPreview: ({})
    property string settingsImportConfirmation: ""
    function settingsTransfer(action) {
        if (settingsTransferBusy || settingsTransferProc.running) return;
        if (action === "import" && (ShellReload.updating || ShellReload.pending)) return;
        if (action === "import" && (!settingsPreviewReady || settingsImportConfirmation !== "IMPORT SETTINGS")) return;
        settingsTransferAction = action;
        settingsTransferMessage = action === "export" ? "Saving settings…" : action === "inspect" ? "Inspecting JSON file…" : "Creating safety snapshot and importing…";
        settingsTransferBusy = true;
        if (action === "import") ShellReload.beginUpdate();
        const cmd = ["python3", guardHelper, action];
        if (action !== "export") cmd.push("--path", settingsImportPath.trim());
        if (action === "import") cmd.push("--confirm", "IMPORT SETTINGS", "--sha256", settingsImportPreview.sha256);
        settingsTransferProc.exec(cmd);
    }
    readonly property bool settingsPreviewReady: !!settingsImportPreview.sha256 &&
        settingsImportPreview.path === settingsImportPath.trim()
    function invalidateSettingsPreview() {
        settingsImportPreview = ({});
        settingsImportConfirmation = "";
    }
    Process {
        id: settingsTransferProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const reply = JSON.parse(this.text.trim());
                root.settingsTransferOk = reply.ok === true;
                if (reply.ok && reply.data) {
                    if (root.settingsTransferAction === "export") {
                        root.settingsExportPath = reply.data.path || "";
                        root.settingsTransferMessage = reply.data.message + " File: " + root.settingsExportPath;
                    } else if (root.settingsTransferAction === "inspect") {
                        // Normalize ~/... paths so the preview matches the chosen file.
                        root.settingsImportPath = reply.data.path || root.settingsImportPath;
                        root.settingsImportPreview = reply.data;
                        root.settingsTransferMessage = "Validated " + reply.data.fields + " settings · " + reply.data.format + ". Type IMPORT SETTINGS to apply.";
                    } else {
                        root.settingsTransferMessage = reply.data.message + (reply.data.backup_id ? " Backup: " + reply.data.backup_id : "");
                        root.invalidateSettingsPreview();
                    }
                } else root.settingsTransferMessage = reply.error || "Settings operation failed.";
            } catch (e) { root.settingsTransferOk = false; root.settingsTransferMessage = "Unexpected settings tool response: " + String(e); }
        } }
        onExited: (code, status) => {
            root.settingsTransferBusy = false;
            if (root.settingsTransferAction === "import")
                ShellReload.finishUpdate(code === 0 && root.settingsTransferOk, Quickshell.shellDir);
            if (code !== 0 && root.settingsTransferMessage.indexOf("…") >= 0) {
                root.settingsTransferOk = false;
                root.settingsTransferMessage = "Settings operation exited with code " + code + ".";
            }
            Qt.callLater(root.refreshSafeTools);
        }
    }
    Process {
        id: settingsFilePickerProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const choice = JSON.parse(this.text.trim());
                if (choice.ok && choice.path) {
                    root.settingsImportPath = choice.path;
                    root.invalidateSettingsPreview();
                    root.settingsTransferMessage = "Selected: " + choice.path;
                } else if (!choice.cancelled) {
                    root.settingsTransferOk = false;
                    root.settingsTransferMessage = choice.message || "File picker unavailable. Paste the JSON path instead.";
                }
            } catch (e) { root.settingsTransferMessage = "File picker could not provide a path. Paste a JSON file path."; }
        } }
    }
    Component.onCompleted: { refresh(); refreshDependencies(); refreshSafeTools(); shellUpdateRefresh(); shellFetchVersions(); }
    Component.onDestruction: {
        if (shellUpdateBusy || (settingsTransferBusy && settingsTransferAction === "import"))
            ShellReload.finishUpdate(false, "");
    }
    function refreshSafeTools() {
        if (!doctorProc.running) doctorProc.exec(["python3", doctorHelper, "status", "--json"]);
        if (!guardStatusProc.running) guardStatusProc.exec(["python3", guardHelper, "status"]);
    }
    function makeConfigBackup() {
        if (guardBusy || snapshotProc.running) return;
        guardBusy = true;
        snapshotProc.exec(["python3", guardHelper, "backup", "--kind", "settings"]);
    }
    function refreshDependencies() {
        if (!dependencyStatusProc.running)
            dependencyStatusProc.exec(["python3", dependencyHelper, "status"]);
    }
    function requestDependencyInstall() {
        if (dependencyBusy || dependencyActionProc.running || selectedDependency.length === 0
            || dependencyConfirmation !== (selectedDependencyAction === "remove" ? "REMOVE " + selectedDependency : "INSTALL")) return;
        dependencyBusy = true;
        dependencyMessage = "Waiting for graphical Polkit authorization and package transaction…";
        dependencyActionProc.exec(["python3", dependencyHelper, "gui", selectedDependency,
                                   "--operation", selectedDependencyAction,
                                   "--confirm", selectedDependencyAction.toUpperCase() + " " + selectedDependency]);
    }
    function refresh() {
        if (!statusProc.running) statusProc.exec(["python3", helper, "status"]);
    }
    function invoke(verb, args) {
        if (busy || actionProc.running) return;
        busy = true;
        pendingAction = verb;
        const cmd = ["python3", helper, verb];
        for (let i = 0; i < args.length; i++) cmd.push(args[i]);
        actionProc.exec(cmd);
        Qt.callLater(root.refreshIntegrationProgress);
    }
    Process {
        id: statusProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(this.text);
                    if (parsed.ok) {
                        root.info = parsed;
                        if (parsed.integration) root.integrationInfo = parsed.integration;
                        if (parsed.compatibility && parsed.compatibility.omarchy_detected && !parsed.permanent && !parsed.omarchy_backup_ready && !root.backupAttempted) {
                            root.backupAttempted = true;
                            root.backupBusy = true;
                            backupProc.exec(["python3", root.helper, "backup-omarchy"]);
                        }
                    }
                } catch (e) { root.message = "Unable to inspect Hyprland configuration: " + e; }
            }
        }
    }
    Process {
        id: backupProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const result = JSON.parse(text);
                root.lastOk = result.ok === true;
                root.message = result.message || "Omarchy backup returned no message";
            } catch (e) {
                root.lastOk = false;
                root.message = "Automatic Omarchy backup failed: " + String(e);
            }
        } }
        onExited: (code, status) => {
            root.backupBusy = false;
            Qt.callLater(root.refresh);
        }
    }
    Process {
        id: verifyBackupProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const report = JSON.parse(this.text);
                root.backupIntegrity = report.ok === true ?
                    ("Verified · " + (report.verification.default_files || 0) + " default files + " + (report.verification.user_files || 0) + " user files") :
                    (report.message || "Integrity check failed");
            } catch (e) { root.backupIntegrity = "Backup verification failed: " + e; }
        } }
    }
    Process {
        id: actionProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(this.text);
                    root.lastOk = result.ok === true;
                    root.message = result.message || "No status was returned";
                    if (result.integration) root.integrationInfo = result.integration;
                } catch (e) {
                    root.lastOk = false;
                    root.message = "Unable to parse integration result: " + String(e);
                }
            }
        }
        onExited: (code, status) => {
            root.busy = false;
            root.typedConfirmation = "";
            Qt.callLater(root.refresh);
            Qt.callLater(root.refreshIntegrationProgress);
        }
    }

    // Dependency changes are separate from permanent Omarchy replacement.
    // Merely opening Settings runs pacman -Q (read-only), never an installer.
    Process {
        id: dependencyStatusProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const result = JSON.parse(this.text);
                if (result.ok === true) root.dependencyInfo = result;
                else {
                    root.dependencyLastOk = false;
                    root.dependencyMessage = result.message || "Dependency scan failed";
                }
            } catch (e) {
                root.dependencyLastOk = false;
                root.dependencyMessage = "Dependency scan failed: " + String(e);
            }
        } }
    }
    Process {
        id: dependencyActionProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const result = JSON.parse(this.text);
                root.dependencyLastOk = result.ok === true;
                root.dependencyMessage = result.message || "No dependency install status returned";
            } catch (e) {
                root.dependencyLastOk = false;
                root.dependencyMessage = "Dependency transaction failed: " + String(e);
            }
        } }
        onExited: (code, status) => {
            root.dependencyBusy = false;
            root.dependencyConfirmation = "";
            Qt.callLater(root.refreshDependencies);
        }
    }

    Process {
        id: doctorProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const r = JSON.parse(this.text);
                root.doctorSummary = r.totals.ok + " OK · " + r.totals.warn + " warnings · " + r.totals.skip + " unavailable";
            } catch (e) { root.doctorSummary = "Could not read Doctor report: " + e; }
        } }
    }
    Process {
        id: guardStatusProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const r = JSON.parse(this.text);
                root.guardSummary = r.ok === true ? ("Settings: " + r.data.settings.status + " · " + r.data.settings.snapshots + " snapshots") : (r.error || "Error");
            } catch (e) { root.guardSummary = "Could not read snapshot status: " + e; }
        } }
    }
    Process {
        id: snapshotProc
        stdout: StdioCollector { onStreamFinished: {
            try {
                const r = JSON.parse(this.text);
                root.guardMessage = r.ok === true ? "Saved settings snapshot " + r.data.id : (r.error || "Backup failed");
            } catch (e) { root.guardMessage = "Backup returned unreadable output: " + e; }
        } }
        onExited: (code, status) => {
            root.guardBusy = false;
            Qt.callLater(root.refreshSafeTools);
        }
    }
    SettingsSection {
        heading: "System Doctor & configuration recovery"
        description: "Read-only system inspection and opt-in snapshots of user-settings.json. No installation, Omarchy changes, or background monitoring."
        symbol: "\ue869"
        GlassLabel { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: "Doctor: " + root.doctorSummary; color: root.settingsTheme.foreground; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
        GlassLabel { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: root.guardSummary; color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 37; radius: root.settingsTheme.glassRadius("card", 10); color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
                GlassLabel { anchors.centerIn: parent; text: "Run diagnostics"; color: root.settingsTheme.foreground; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12) }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.refreshSafeTools() }
            }
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 37; radius: root.settingsTheme.glassRadius("card", 10)
                color: root.settingsTheme.glassColor("card", root.guardBusy ? root.settingsTheme.borderaccent : root.settingsTheme.accent)
                GlassLabel { anchors.centerIn: parent; text: root.guardBusy ? "Creating backup…" : "Backup settings now"; color: root.settingsTheme.background; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12) }
                MouseArea { anchors.fill: parent; enabled: !root.guardBusy; cursorShape: Qt.PointingHandCursor; onClicked: root.makeConfigBackup() }
            }
        }
        GlassLabel { visible: root.guardMessage.length > 0; Layout.fillWidth: true; wrapMode: Text.WordWrap; text: root.guardMessage; color: root.settingsTheme.contentMuted; font.pixelSize: Fonts.scale(12) }
        GlassLabel { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: "For explicit restore: rusticq config list settings, then rusticq config restore settings SNAPSHOT_ID --confirm RESTORE. Valid restored settings reload automatically."; color: root.settingsTheme.contentMuted; font.pixelSize: Fonts.scale(12) }
    }

    SettingsSection {
        heading: "User settings · Save / Load"
        description: "Transfer RusticQ appearance, bar, wallpaper, widgets, dock and shortcut UI preferences to another install. Does not export API keys, app usage, or Omarchy system configuration."
        symbol: "\ue8b8"
        GlassLabel { Layout.fillWidth: true; wrapMode: Text.WordWrap
             text: "Source: user-settings.json of this running RusticQ. Save creates a portable JSON in ~/Documents/RusticQ-Settings. Loading creates a recovery snapshot and automatically reloads the new configuration."
            color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
        RowLayout { Layout.fillWidth: true; spacing: 8
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 39; radius: root.settingsTheme.glassRadius("card", 10)
                color: root.settingsTheme.glassColor("card", root.settingsTransferBusy ? root.settingsTheme.borderaccent : root.settingsTheme.accent)
                GlassLabel { anchors.centerIn: parent; text: root.settingsTransferBusy && root.settingsTransferAction === "export" ? "Saving…" : "Save user settings"; color: root.settingsTheme.background; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12) }
                MouseArea { anchors.fill: parent; enabled: !root.settingsTransferBusy && !settingsExportDelay.running
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: { SettingsStore.save(); settingsExportDelay.restart(); } }
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 39; radius: root.settingsTheme.glassRadius("card", 10); color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
                GlassLabel { anchors.centerIn: parent; text: "Browse settings JSON"; color: root.settingsTheme.foreground; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12) }
                MouseArea { anchors.fill: parent; enabled: !root.settingsTransferBusy && !settingsFilePickerProc.running
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: settingsFilePickerProc.exec(["python3", Quickshell.shellPath("scripts/rusticq-appearance.py"), "pick-settings"]) }
            }
        }
        GlassLabel { Layout.fillWidth: true; visible: root.settingsExportPath.length > 0; wrapMode: Text.WrapAnywhere
            text: "Saved file: " + root.settingsExportPath; color: root.settingsTheme.accent; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 43; radius: root.settingsTheme.glassRadius("card", 10); color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
            TextInput { id: transferImportPath
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                verticalAlignment: TextInput.AlignVCenter; selectByMouse: true; clip: true
                text: root.settingsImportPath
                onTextEdited: { root.settingsImportPath = text; root.invalidateSettingsPreview(); }
                color: root.settingsTheme.foreground; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
                GlassLabel { anchors.verticalCenter: parent.verticalCenter; visible: parent.text.length === 0
                    text: "Path to saved RusticQ .json (paste path or Browse)"; color: root.settingsTheme.contentMuted; font.pixelSize: Fonts.scale(12) }
            }
        }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 37; radius: root.settingsTheme.glassRadius("card", 10)
            color: root.settingsTheme.glassColor("card", root.settingsImportPath.trim().length > 0 && !root.settingsTransferBusy ? root.settingsTheme.surface : root.settingsTheme.borderaccent)
            GlassLabel { anchors.centerIn: parent; text: "Validate & preview import"; color: root.settingsTheme.foreground; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12) }
            MouseArea { anchors.fill: parent; enabled: root.settingsImportPath.trim().length > 0 && !root.settingsTransferBusy
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: root.settingsTransfer("inspect") }
        }
        ColumnLayout { Layout.fillWidth: true; visible: root.settingsPreviewReady; spacing: 7
            GlassLabel { Layout.fillWidth: true; wrapMode: Text.WordWrap
                text: "Validated: " + (root.settingsImportPreview.fields || 0) + " settings · " + (root.settingsImportPreview.format || "JSON") + " · SHA-256 checked before import. Loading replaces this instance's settings file but preserves the current version in Config Recovery backups."
                color: root.settingsTheme.warning; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 39; radius: root.settingsTheme.glassRadius("card", 10); color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
                TextInput { anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter; selectByMouse: true
                    text: root.settingsImportConfirmation; onTextEdited: root.settingsImportConfirmation = text
                    color: root.settingsTheme.foreground; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
                    GlassLabel { visible: parent.text.length === 0; anchors.verticalCenter: parent.verticalCenter
                        text: "Type IMPORT SETTINGS to confirm"; color: root.settingsTheme.contentMuted; font.pixelSize: Fonts.scale(12) } }
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 39; radius: root.settingsTheme.glassRadius("card", 10)
                color: root.settingsTheme.glassColor("card", root.settingsImportConfirmation === "IMPORT SETTINGS" && !root.settingsTransferBusy ? root.settingsTheme.accent : root.settingsTheme.borderaccent)
                GlassLabel { anchors.centerIn: parent; text: "Load user settings"; color: root.settingsTheme.background; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12) }
                MouseArea { anchors.fill: parent
                    enabled: root.settingsPreviewReady && root.settingsImportConfirmation === "IMPORT SETTINGS" && !root.settingsTransferBusy
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: root.settingsTransfer("import") }
            }
        }
        GlassLabel { visible: root.settingsTransferMessage.length > 0; Layout.fillWidth: true; wrapMode: Text.WrapAnywhere
            text: root.settingsTransferMessage
            color: root.settingsTransferOk ? root.settingsTheme.accent : root.settingsTheme.warning; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
        GlassLabel { Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: "After Load succeeds, RusticQ reloads automatically and applies the imported settings."
            color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
    }

    SettingsSection {
        heading: "Required & optional dependencies"
        description: "Manage optional packages inside RusticQ with graphical Polkit authorization. Nothing installs on page load."
        symbol: "\ue869"
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            GlassLabel {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: root.dependencyInfo.ok === true
                    ? ("Core missing: " + root.dependencyInfo.missing_core + "  ·  Optional missing: " + root.dependencyInfo.missing_optional)
                    : "Checking installed packages..."
                color: root.settingsTheme.foreground; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
            }
            Rectangle {
                Layout.preferredWidth: 80; Layout.preferredHeight: 32; radius: root.settingsTheme.glassRadius("card", 9)
                color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
                GlassLabel { anchors.centerIn: parent; text: "Refresh"; color: root.settingsTheme.foreground; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.refreshDependencies() }
            }
        }
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 38; radius: root.settingsTheme.glassRadius("card", 10)
            color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                spacing: 8
                Icon { icon: "\ue8b6"; color: root.settingsTheme.accent; font.pixelSize: Fonts.scale(17) }
                TextInput {
                    Layout.fillWidth: true
                    color: root.settingsTheme.foreground
                    font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
                    text: root.dependencyFilter
                    onTextEdited: root.dependencyFilter = text
                    GlassLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: parent.text.length === 0
                        text: "Filter packages or features..."
                        color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
                    }
                }
            }
        }
        Repeater {
            model: (root.dependencyInfo.items || []).filter(function(item) {
                const q = root.dependencyFilter.toLowerCase().trim();
                return q.length === 0 || (item.name + " " + item.id + " " + item.package + " " + item.description).toLowerCase().indexOf(q) >= 0;
            })
            delegate: Rectangle {
                id: dependencyRow
                required property var modelData
                readonly property bool installed: modelData.installed === true
                readonly property bool selected: root.selectedDependency === modelData.id
                readonly property string searchable: (modelData.name + " " + modelData.id + " " + modelData.description + " " + modelData.package).toLowerCase()
                visible: root.dependencyFilter.trim().length === 0 || searchable.indexOf(root.dependencyFilter.toLowerCase().trim()) >= 0
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? 64 : 0
                radius: root.settingsTheme.glassRadius("card", 11)
                color: root.settingsTheme.glassColor("card", selected ? Qt.alpha(root.settingsTheme.accent, 0.13) : root.settingsTheme.background)
                border.width: root.settingsTheme.glassBorderWidth("card", selected ? 1 : 0)
                border.color: root.settingsTheme.glassBorder("card", root.settingsTheme.accent)
                RowLayout {
                    anchors.fill: parent; anchors.margins: 9; spacing: 10
                    Icon { icon: dependencyRow.installed ? "\ue5ca" : "\ue8b8"; color: dependencyRow.installed ? root.settingsTheme.success : root.settingsTheme.accent; font.pixelSize: Fonts.scale(18) }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 3
                        GlassLabel {
                            text: dependencyRow.modelData.name + "  ·  " + dependencyRow.modelData.package
                            color: root.settingsTheme.foreground; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12)
                            elide: Text.ElideRight; Layout.fillWidth: true
                        }
                        GlassLabel {
                            text: (dependencyRow.modelData.group === "core" ? "CORE · " : "OPTIONAL · ") + dependencyRow.modelData.description
                            color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
                            elide: Text.ElideRight; Layout.fillWidth: true
                        }
                    }
                    GlassLabel {
                        text: dependencyRow.installed ? (dependencyRow.modelData.group === "core" ? "Core · installed" : "Remove") : (dependencyRow.selected ? "Selected" : "Install")
                        color: dependencyRow.installed ? root.settingsTheme.success : root.settingsTheme.accent
                        font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12)
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !root.dependencyBusy && (!dependencyRow.installed || dependencyRow.modelData.group !== "core")
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        root.selectedDependency = dependencyRow.modelData.id;
                        root.selectedDependencyAction = dependencyRow.installed ? "remove" : "install";
                        root.dependencyConfirmation = "";
                    }
                }
            }
        }
        GlassLabel {
            visible: root.selectedDependency.length > 0
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: "Selected: " + root.selectedDependency + " · " + root.selectedDependencyAction.toUpperCase() + ". Confirm the action below, then authorize with graphical Polkit. Pacman's dependency and Omarchy policy checks remain enforced."
            color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
        }
        Rectangle {
            visible: root.selectedDependency.length > 0
            Layout.fillWidth: true; Layout.preferredHeight: visible ? 39 : 0
            radius: root.settingsTheme.glassRadius("card", 10); color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
            TextInput {
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                verticalAlignment: TextInput.AlignVCenter
                text: root.dependencyConfirmation
                onTextEdited: root.dependencyConfirmation = text
                color: root.settingsTheme.foreground; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
                selectByMouse: true
                GlassLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: parent.text.length === 0
                    text: root.selectedDependencyAction === "remove" ? ("Type REMOVE " + root.selectedDependency) : "Type INSTALL to authorize installation"
                    color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
                }
            }
        }
        Rectangle {
            id: dependencyCommit
            visible: root.selectedDependency.length > 0
            Layout.fillWidth: true; Layout.preferredHeight: visible ? 39 : 0
            radius: root.settingsTheme.glassRadius("card", 11)
            readonly property bool canInstall: root.selectedDependency.length > 0 && root.dependencyConfirmation === (root.selectedDependencyAction === "remove" ? "REMOVE " + root.selectedDependency : "INSTALL") && !root.dependencyBusy
            color: root.settingsTheme.glassColor("card", canInstall ? root.settingsTheme.accent : root.settingsTheme.borderaccent)
            GlassLabel {
                anchors.centerIn: parent
                text: root.dependencyBusy ? "Working…" : (root.selectedDependencyAction === "remove" ? "Remove from GUI" : "Install from GUI")
                color: root.settingsTheme.background; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12)
            }
            MouseArea {
                anchors.fill: parent; enabled: dependencyCommit.canInstall
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.requestDependencyInstall()
            }
        }
        GlassLabel {
            visible: root.dependencyMessage.length > 0
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: root.dependencyMessage
            color: root.dependencyLastOk ? root.settingsTheme.success : root.settingsTheme.foreground
            font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
        }
        GlassLabel {
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: "System services (NetworkManager, BlueZ, PipeWire) are not enabled automatically. Quickshell must already run inside a Hyprland session. See docs/DEPENDENCIES.md."
            color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
        }
    }

    SettingsSection {
        heading: "Shell Updates"
        description: "Automatically checks official GitHub Releases. Update ~/dev/quickshell even after restoring Omarchy, or update a permanently installed shell. Each target has separate rollback backups."
        symbol: "\ue869"
        GlassLabel { Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: "Local source: " + ReleaseInfo.tag + " · Automatic checks only fetch release information. Use Install update to review a release, or Fetch & install to check and install in one step."
            color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
        RowLayout { Layout.fillWidth: true; spacing: 8
            Repeater { model: ["dev", "installed"]
                delegate: Rectangle {
                    required property string modelData
                    Layout.fillWidth: true; Layout.preferredHeight: 36; radius: root.settingsTheme.glassRadius("card", 9)
                    color: root.settingsTheme.glassColor("card", root.shellUpdateTarget === modelData ? root.settingsTheme.accent : root.settingsTheme.background)
                    GlassLabel { anchors.centerIn: parent
                        text: modelData === "dev" ? "DEV · ~/dev/quickshell" : "PERMANENT · shell"
                        color: root.shellUpdateTarget === modelData ? root.settingsTheme.background : root.settingsTheme.foreground
                        font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12) }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        enabled: !root.shellUpdateBusy && !root.shellUpdateCheckBusy
                        onClicked: {
                            root.shellUpdateTarget = modelData;
                            root.shellUpdateAction = "";
                            root.shellUpdateConfirm = "";
                            root.shellUpdateRiskAccepted = false;
                            // Re-check against the newly selected target, not the previous target.
                            Qt.callLater(root.shellUpdateCheck);
                        }
                    }
                }
            }
        }
        GlassLabel { Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: root.shellUpdateTarget === "dev"
                ? "Update target: " + (root.shellUpdateStatus.local_path || "~/dev/quickshell") + " · usable without permanent integration."
                : (root.shellUpdateStatus.installed
                   ? "Installed target: " + root.shellUpdateStatus.installed_path
                   : "Permanent shell not installed. Select DEV to update GitHub first, then install permanent when ready.")
            color: root.settingsTheme.foreground; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
        GlassLabel { Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: "Last release for selected target: " + ((root.shellUpdateTarget === "dev" ? root.shellUpdateStatus.dev_tag : root.shellUpdateStatus.installed_tag) || "unknown/local")
                + " · Restore points: " + root.shellUpdateTargetBackups
            color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 8; color: root.settingsTheme.background; radius: 5; clip: true
            Rectangle { height: parent.height; radius: 5; color: root.settingsTheme.accent
                width: parent.width * Math.max(0, Math.min(100, root.shellUpdateStatus.progress || 0)) / 100 }
        }
        GlassLabel { Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: (root.shellUpdateStatus.phase || "Ready") + " · " + (root.shellUpdateStatus.progress || 0) + "%"
            color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
        GlassLabel { Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: "Source: " + (root.shellUpdateStatus.local_path || "~/dev/quickshell") +
                  "   ·   Destination: " + (root.shellUpdateTarget === "dev" ? root.shellUpdateStatus.local_path : root.shellUpdateStatus.installed_path)
            color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
        RowLayout { Layout.fillWidth: true; spacing: 8
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 38; radius: root.settingsTheme.glassRadius("card", 10)
                color: root.settingsTheme.glassColor("card", root.shellUpdateStatus.installed && !root.shellUpdateBusy ? root.settingsTheme.accent : root.settingsTheme.borderaccent)
                GlassLabel { anchors.centerIn: parent; text: "Reapply Local"; color: root.settingsTheme.background; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12) }
                MouseArea { anchors.fill: parent; enabled: root.shellUpdateStatus.installed && root.shellUpdateStatus.dev_ready && !root.shellUpdateBusy && !root.shellUpdateCheckBusy
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: { root.shellUpdateTarget = "installed"; root.shellUpdateAction = "reapply-local"; root.shellUpdateConfirm = ""; } }
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 38; radius: root.settingsTheme.glassRadius("card", 10); color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
                GlassLabel { anchors.centerIn: parent; text: root.shellUpdateCheckBusy ? "Checking…" : "Check GitHub"; color: root.settingsTheme.accent; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12) }
                MouseArea { anchors.fill: parent; enabled: !root.shellUpdateBusy && !root.shellUpdateCheckBusy
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.shellUpdateCheck() }
            }
            Rectangle {
                objectName: "shell-fetch-install"
                Layout.fillWidth: true; Layout.preferredHeight: 38; radius: root.settingsTheme.glassRadius("card", 10)
                color: root.settingsTheme.glassColor("card", root.shellUpdateTargetReady && !root.shellUpdateBusy && !root.shellUpdateCheckBusy ? Qt.alpha(root.settingsTheme.accent, .16) : root.settingsTheme.borderaccent)
                GlassLabel { anchors.centerIn: parent; text: root.shellFetchInstallPending ? "Fetching…" : "Fetch & install"; color: root.settingsTheme.foreground; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12) }
                MouseArea {
                    anchors.fill: parent
                    enabled: root.shellUpdateTargetReady && !root.shellUpdateBusy && !root.shellUpdateCheckBusy
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.shellFetchAndInstall()
                }
            }
        }
        RowLayout { Layout.fillWidth: true; spacing: 8
            GlassLabel { Layout.fillWidth: true; text: "Available GitHub versions"; color: root.settingsTheme.foreground; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12) }
            Rectangle { Layout.preferredWidth: 115; Layout.preferredHeight: 31; radius: root.settingsTheme.glassRadius("card", 9); color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
                GlassLabel { anchors.centerIn: parent; text: root.shellReleasesBusy ? "Fetching…" : "Refresh versions"; color: root.settingsTheme.accent; font.pixelSize: Fonts.scale(12) }
                MouseArea { anchors.fill: parent; enabled: !root.shellReleasesBusy && !root.shellUpdateBusy; cursorShape: Qt.PointingHandCursor
                    onClicked: root.shellFetchVersions() }
            }
        }
        GlassLabel { visible: root.shellReleasesError.length > 0; Layout.fillWidth: true; text: root.shellReleasesError
            wrapMode: Text.WordWrap; color: root.settingsTheme.warning; font.pixelSize: Fonts.scale(12) }
        ListView {
            id: releaseVersionsList
            visible: root.shellReleaseOptions.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? Math.min(198, root.shellReleaseOptions.length * 43 + 4) : 0
            clip: true; spacing: 4; boundsBehavior: Flickable.StopAtBounds
            model: root.shellReleaseOptions
            delegate: Rectangle {
                id: releaseEntry
                required property var modelData
                width: ListView.view.width; height: 39; radius: root.settingsTheme.glassRadius("card", 8)
                readonly property bool chosen: root.shellReleaseTag === modelData.tag
                color: root.settingsTheme.glassColor("card", chosen ? Qt.alpha(root.settingsTheme.accent, .16) : root.settingsTheme.background)
                border.width: root.settingsTheme.glassBorderWidth("card", chosen ? 1 : 0); border.color: root.settingsTheme.glassBorder("card", root.settingsTheme.accent)
                RowLayout { anchors.fill: parent; anchors.leftMargin: 11; anchors.rightMargin: 10; spacing: 9
                    GlassLabel { Layout.fillWidth: true; elide: Text.ElideRight; text: releaseEntry.modelData.title + " (" + releaseEntry.modelData.tag + ")"
                        color: releaseEntry.modelData.available === false ? root.settingsTheme.muted : root.settingsTheme.foreground; font.pixelSize: Fonts.scale(12) }
                    Rectangle { visible: !!releaseEntry.modelData.danger; Layout.preferredWidth: 96; Layout.preferredHeight: 22
                        color: root.settingsTheme.glassColor("card", Qt.alpha(root.settingsTheme.warning, .16)); radius: root.settingsTheme.glassRadius("card", 6); border.color: root.settingsTheme.glassBorder("card", root.settingsTheme.warning); border.width: root.settingsTheme.glassBorderWidth("card", 1)
                        GlassLabel { anchors.centerIn: parent; text: "BETA / RISK"; color: root.settingsTheme.warning; font.pixelSize: Fonts.scale(12) }
                    }
                    GlassLabel { text: releaseEntry.modelData.available === false ? "Unavailable" : releaseEntry.chosen ? "Selected" : "Select";
                        color: releaseEntry.modelData.available === false ? root.settingsTheme.warning : root.settingsTheme.accent; font.pixelSize: Fonts.scale(12) }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    enabled: releaseEntry.modelData.available !== false && !root.shellUpdateBusy && !root.shellUpdateCheckBusy
                    onClicked: root.selectShellRelease(releaseEntry.modelData.tag) }
            }
        }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 38; radius: root.settingsTheme.glassRadius("card", 10); color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
            TextInput { id: updateTagInput; anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                enabled: !root.shellUpdateBusy && !root.shellUpdateCheckBusy
                verticalAlignment: TextInput.AlignVCenter; text: root.shellReleaseTag; onTextEdited: {
                    root.shellReleaseTag = text;
                    root.shellUpdateRiskAccepted = false;
                    root.shellUpdateAction = "";
                    root.shellUpdateConfirm = "";
                }
                color: root.settingsTheme.foreground; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12); selectByMouse: true
                GlassLabel { visible: parent.text.length === 0; anchors.verticalCenter: parent.verticalCenter
                    text: "Release tag (e.g. " + ReleaseInfo.tag + "); blank = newest published release"
                    color: root.settingsTheme.contentMuted; font.pixelSize: Fonts.scale(12) }
            }
        }
        GlassLabel { Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: root.shellUpdateStatus.release && root.shellUpdateStatus.release.tag ?
                  ("GitHub Release: " + root.shellUpdateStatus.release.tag + " · Full asset: " + root.shellUpdateStatus.release.asset +
                    " · Verification: " + (root.shellUpdateStatus.release.source_archive ? "official source ZIP (HTTPS; no published checksum)" : (root.shellUpdateStatus.release.digest || "checksum asset required"))) :
                  "Checking official GitHub Releases… Full ZIPs with checksums are preferred; GitHub source ZIP is the fallback."
            color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
        GlassLabel { visible: root.shellVersionDanger && root.shellReleaseMetadataMatches
            Layout.fillWidth: true; wrapMode: Text.WordWrap; color: root.settingsTheme.warning; font.pixelSize: Fonts.scale(12)
            text: !!root.shellUpdateStatus.release && !!root.shellUpdateStatus.release.downgrade
                ? "DANGER: This is OLDER than the selected installed version (" +
                  (root.shellUpdateTarget === "dev" ? root.shellUpdateStatus.dev_tag : root.shellUpdateStatus.installed_tag) +
                  "). Downgrades may invalidate settings and require rollback."
                : "DANGER: This is a beta/alpha/RC prerelease and may contain regressions. Make sure a rollback snapshot is available." }
        RowLayout { Layout.fillWidth: true; spacing: 8
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 37; radius: root.settingsTheme.glassRadius("card", 10)
                color: root.settingsTheme.glassColor("card", root.shellUpdateTargetReady && root.shellReleaseMetadataMatches && root.shellVersionAvailable ? root.settingsTheme.accent : root.settingsTheme.borderaccent)
                objectName: "shell-review-install"
                GlassLabel { anchors.centerIn: parent; text: "Install update"; color: root.settingsTheme.background; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12) }
                MouseArea { anchors.fill: parent; enabled: root.shellUpdateTargetReady && root.shellReleaseMetadataMatches && root.shellVersionAvailable && !root.shellUpdateBusy && !root.shellUpdateCheckBusy
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: { root.shellUpdateAction = "update-shell"; root.shellUpdateConfirm = ""; } }
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 37; radius: root.settingsTheme.glassRadius("card", 10); color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
                GlassLabel { anchors.centerIn: parent; text: "Rollback Shell"; color: root.settingsTheme.foreground; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12) }
                MouseArea { anchors.fill: parent; enabled: root.shellUpdateTargetReady && root.shellUpdateTargetBackups > 0 && !root.shellUpdateBusy
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: { root.shellUpdateAction = "rollback"; root.shellUpdateConfirm = ""; } }
            }
        }
        ColumnLayout { id: updateConfirmColumn; Layout.fillWidth: true; spacing: 7; visible: root.shellUpdateAction.length > 0
            readonly property string phrase: root.shellUpdateAction === "reapply-local" ? "REAPPLY LOCAL" :
                    root.shellUpdateAction === "rollback" ? "ROLLBACK SHELL" : "UPDATE SHELL"
            GlassLabel { Layout.fillWidth: true; wrapMode: Text.WordWrap
                text: (root.shellUpdateAction === "reapply-local" ? "Install local source" : root.shellUpdateAction === "rollback" ? "Restore previous shell" : "Install " + root.shellUpdateStatus.release.tag) + " → " +
                    (root.shellUpdateTarget === "dev" ? "~/dev/quickshell" : "~/.local/share/rusticq/shell") + ". Original files and user settings are preserved for rollback. The updated shell reloads automatically after installation."
                color: root.settingsTheme.warning; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
            RowLayout { visible: root.shellUpdateAction === "update-shell" && root.shellVersionDanger; Layout.fillWidth: true; spacing: 9
                Rectangle { Layout.preferredWidth: 27; Layout.preferredHeight: 27; radius: root.settingsTheme.glassRadius("card", 7)
                    color: root.settingsTheme.glassColor("card", root.shellUpdateRiskAccepted ? Qt.alpha(root.settingsTheme.accent,.18) : root.settingsTheme.background)
                    border.color: root.settingsTheme.glassBorder("card", root.shellUpdateRiskAccepted ? root.settingsTheme.accent : root.settingsTheme.warning); border.width: root.settingsTheme.glassBorderWidth("card", 1)
                    GlassLabel { anchors.centerIn: parent; text: root.shellUpdateRiskAccepted ? "✓" : "!"; color: root.settingsTheme.warning; font.pixelSize: Fonts.scale(13) }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: root.shellUpdateRiskAccepted = !root.shellUpdateRiskAccepted }
                }
                GlassLabel { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: "I understand the risks of installing a pre-release version and may need to roll back.";
                    color: root.settingsTheme.warning; font.pixelSize: Fonts.scale(12) }
            }
            Rectangle { visible: root.shellUpdateAction === "rollback"; Layout.fillWidth: true; Layout.preferredHeight: 39; radius: root.settingsTheme.glassRadius("card", 10); color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
                TextInput { anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; verticalAlignment: TextInput.AlignVCenter
                    text: root.shellUpdateConfirm; onTextEdited: root.shellUpdateConfirm = text; selectByMouse: true
                    color: root.settingsTheme.foreground; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
                    GlassLabel { anchors.verticalCenter: parent.verticalCenter; visible: parent.text.length === 0
                        text: "Type " + updateConfirmColumn.phrase
                        color: root.settingsTheme.contentMuted; font.pixelSize: Fonts.scale(12) } }
            }
            RowLayout { Layout.fillWidth: true; spacing: 8
                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 38; radius: root.settingsTheme.glassRadius("card", 10); color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
                    GlassLabel { anchors.centerIn: parent; text: "Cancel"; color: root.settingsTheme.foreground; font.pixelSize: Fonts.scale(12) }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.shellUpdateAction = ""; root.shellUpdateConfirm = ""; } }
                }
                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 38; radius: root.settingsTheme.glassRadius("card", 10)
                    objectName: "shell-install-selected"
                    color: root.settingsTheme.glassColor("card", root.shellInstallReady ? root.settingsTheme.accent : root.settingsTheme.borderaccent)
                    GlassLabel { anchors.centerIn: parent; text: root.shellUpdateBusy ? "Installing…" : root.shellUpdateAction === "reapply-local" ? "Install local" : root.shellUpdateAction === "rollback" ? "Confirm rollback" : "Install update"; color: root.settingsTheme.background; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12) }
                    MouseArea { anchors.fill: parent; enabled: root.shellInstallReady
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: root.shellInstallSelected() }
                }
            }
        }
        GlassLabel { visible: root.shellUpdateMessage.length > 0; Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: root.shellUpdateMessage; color: root.shellUpdateOk ? root.settingsTheme.success : root.settingsTheme.warning
            font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
        GlassLabel { visible: ShellReload.message.length > 0; Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: ShellReload.message; color: ShellReload.reloadFailed ? root.settingsTheme.warning : root.settingsTheme.success
            font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
        GlassLabel { Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: "Choose PERMANENT to install GitHub updates into the installed shell. DEV updates ~/dev/quickshell; then Reapply Local → Install local copies it to PERMANENT. Fetch & install follows the selected target. Rollback acts on that target only."
            color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
    }

    SettingsSection {
        heading: "Make RusticQ permanent"
        description: "Only for detected Omarchy Quattro devices. Back up startup and configuration before permanent replacement. New installs include RusticQ Default keyboard shortcuts."
        symbol: "\ue8b8"
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: warningCol.implicitHeight + 25
            color: root.settingsTheme.glassColor("card", Qt.alpha(root.settingsTheme.accent, 0.09))
            radius: root.settingsTheme.glassRadius("card", 11)
            ColumnLayout {
                id: warningCol
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: parent.top; anchors.margins: 12
                spacing: 7
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    Icon { icon: "\ue002"; color: root.settingsTheme.accent; font.pixelSize: Fonts.scale(19) }
                    GlassLabel { text: "Read before replacing Omarchy Shell"; color: root.settingsTheme.foreground; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12); Layout.fillWidth: true }
                }
                GlassLabel {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    text: "This disables the built-in Omarchy Shell after your next login, including Omarchy's bar, overlays and shell-dependent menus/services. RusticQ may not fully replace Omarchy's lock, polkit, or screen sharing components. You retain a backup and an offline revert command."
                    color: root.settingsTheme.foreground; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
                }
                GlassLabel {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    text: "Before activation RusticQ snapshots the original Omarchy default Lua tree plus ~/.config/hypr, ~/.config/omarchy, and ~/.config/quickshell (if present). Private checksummed copies stay available for recovery; revert restores only managed files, preserving other edits. /usr/share/omarchy is never edited."
                    color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: integrationProgressColumn.implicitHeight + 28
            color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
            radius: root.settingsTheme.glassRadius("card", 12)
            ColumnLayout {
                id: integrationProgressColumn
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: parent.top; anchors.margins: 14
                spacing: 9
                RowLayout {
                    Layout.fillWidth: true; spacing: 10
                    GlassLabel {
                        Layout.fillWidth: true
                        text: root.integrationInfo.phase || "Checking integration status…"
                        color: root.integrationInfo.state === "failed" || root.integrationInfo.state === "incomplete" ? root.settingsTheme.warning : root.settingsTheme.foreground
                        font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12)
                        wrapMode: Text.WordWrap
                    }
                    GlassLabel {
                        text: String(root.integrationInfo.percent || 0) + "%"
                        color: root.integrationInfo.state === "failed" ? root.settingsTheme.warning : root.settingsTheme.accent
                        font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(16)
                    }
                }
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 7; radius: 4
                    color: root.settingsTheme.surface; clip: true
                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(100, root.integrationInfo.percent || 0)) / 100
                        height: parent.height; radius: 4
                        color: root.integrationInfo.state === "failed" || root.integrationInfo.state === "incomplete" ? root.settingsTheme.warning : root.settingsTheme.accent
                        Behavior on width { enabled: root.settingsTheme.motionEnabled; NumberAnimation { duration: root.settingsTheme.motionFastDuration; easing.type: Easing.OutCubic } }
                    }
                }
                GlassLabel {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    text: root.integrationInfo.state === "installed"
                        ? "Installation COMPLETE (100%). RusticQ startup is configured for the next login. This does NOT confirm the current session has switched; log out and back in to activate."
                        : root.integrationInfo.state === "restored"
                        ? "Restore COMPLETE (100%). Original Omarchy startup is configured for the next login."
                        : root.integrationInfo.state === "running"
                        ? "Working… Percentage advances only when each installation step finishes."
                        : root.integrationInfo.message || "No permanent integration is running."
                    color: root.integrationInfo.state === "failed" || root.integrationInfo.state === "incomplete" ? root.settingsTheme.warning : root.settingsTheme.muted
                    font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
                }
            }
        }
        Rectangle {
            visible: root.info.permanent === true
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? fileReportColumn.implicitHeight + 26 : 0
            radius: root.settingsTheme.glassRadius("card", 12)
            color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
            ColumnLayout {
                id: fileReportColumn
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: parent.top; anchors.margins: 13
                spacing: 7
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    Icon { icon: "\ue873"; color: root.settingsTheme.accent; font.pixelSize: Fonts.scale(17) }
                    GlassLabel { Layout.fillWidth: true; text: "Integration file changes"; color: root.settingsTheme.foreground; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12) }
                    Rectangle { Layout.preferredWidth: 74; Layout.preferredHeight: 27; radius: root.settingsTheme.glassRadius("card", 8); color: root.settingsTheme.glassColor("card", root.settingsTheme.surface)
                        GlassLabel { anchors.centerIn: parent; text: root.showFileReport ? "Hide paths" : "Show paths"; color: root.settingsTheme.accent; font.pixelSize: Fonts.scale(12) }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.showFileReport = !root.showFileReport }
                    }
                }
                Repeater {
                    model: root.showFileReport ? (root.integrationInfo.changes || []) : []
                    delegate: ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true; spacing: 2
                        RowLayout { Layout.fillWidth: true; spacing: 7
                            GlassLabel { text: modelData.action || "Unknown"; color: modelData.action === "Read only" ? root.settingsTheme.muted : root.settingsTheme.accent; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12); Layout.preferredWidth: 93 }
                            GlassLabel { Layout.fillWidth: true; text: modelData.path || ""; wrapMode: Text.WrapAnywhere; color: root.settingsTheme.foreground; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12) }
                        }
                        GlassLabel { Layout.fillWidth: true; text: modelData.detail || ""; wrapMode: Text.WordWrap; color: root.settingsTheme.contentMuted; font.pixelSize: Fonts.scale(12) }
                        Item { Layout.fillWidth: true; Layout.preferredHeight: root.settingsTheme.sectionGap }
                    }
                }
                GlassLabel { visible: !root.showFileReport; text: "File locations hidden. Select Show paths to inspect all managed paths."; color: root.settingsTheme.contentMuted; font.pixelSize: Fonts.scale(12) }
            }
        }
        GlassLabel {
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: "Backup: " + ((root.info.backup_health && root.info.backup_health.message) || "Checking…")
                + (root.info.backup_health ? " · Default files: " + (root.info.backup_health.defaults || 0) + " · User entries: " + (root.info.backup_health.user_files || 0) : "")
            color: root.settingsTheme.contentMuted; font.pixelSize: Fonts.scale(12)
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 33; radius: root.settingsTheme.glassRadius("card", 9); color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
                GlassLabel { anchors.centerIn: parent; text: root.backupBusy ? "Backing up…" : "Backup default & user configs"; color: root.settingsTheme.foreground; font.pixelSize: Fonts.scale(12) }
                MouseArea { anchors.fill: parent; enabled: !root.backupBusy && root.info.permanent !== true; cursorShape: Qt.PointingHandCursor; onClicked: {
                    root.backupBusy = true;
                    backupProc.exec(["python3", root.helper, "backup-omarchy"]);
                } }
            }
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 33; radius: root.settingsTheme.glassRadius("card", 9); color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
                GlassLabel { anchors.centerIn: parent; text: "Verify backup"; color: root.settingsTheme.foreground; font.pixelSize: Fonts.scale(12) }
                MouseArea { anchors.fill: parent; enabled: !verifyBackupProc.running; cursorShape: Qt.PointingHandCursor; onClicked: verifyBackupProc.exec(["python3", root.helper, "verify-backup"]) }
            }
        }
        GlassLabel { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: root.backupIntegrity; color: root.settingsTheme.contentMuted; font.pixelSize: Fonts.scale(12) }
        GlassLabel {
            Layout.fillWidth: true
            text: root.info.permanent ? "Installation finished · next-login startup ready" : "Not installed permanently"
            color: root.info.permanent ? root.settingsTheme.accent : root.settingsTheme.muted
            font.family: Fonts.poppinsSB.name
            font.pixelSize: Fonts.scale(12)
        }
        GlassLabel {
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: root.info.compatibility && root.info.compatibility.omarchy_detected && root.info.compatibility.launcher_intercept_supported ?
                "Omarchy Quattro detected · " + (root.info.omarchy_backup_ready ? "backup available" : "backup will be created/verified before install") + ". New installs include Super + Space for Launcher and Super + Enter for Terminal. Existing RusticQ shortcuts are kept. Type ENABLE RUSTICQ to install." :
                "Omarchy Quattro startup has not been verified. No automatic backup or permanent install will run."
            color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
        }
        GlassLabel {
            visible: !root.info.permanent && !!root.info.reinstall && !!root.info.reinstall.stale_files && root.info.reinstall.stale_files.length > 0
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: root.info.reinstall ? root.info.reinstall.message : ""
            color: root.settingsTheme.warning; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
        }
        GlassLabel {
            Layout.fillWidth: true; wrapMode: Text.WrapAnywhere
            text: "Backups (preserved): " + (root.info.backup_dir || "~/.local/state/rusticq/integration/backup")
            color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
        }
        GlassLabel {
            Layout.fillWidth: true; wrapMode: Text.WrapAnywhere
            text: "Recovery from a TTY: python3 ~/.local/share/rusticq/shell/scripts/rustiq-desktop-integration.py revert --confirm 'RESTORE OMARCHY'"
            color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
        }
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 43
            radius: root.settingsTheme.glassRadius("card", 11); color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                Icon { icon: "\ue873"; color: root.settingsTheme.accent; font.pixelSize: Fonts.scale(17) }
                TextInput {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    verticalAlignment: TextInput.AlignVCenter
                    text: root.typedConfirmation
                    color: root.settingsTheme.foreground
                    font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
                    selectByMouse: true
                    onTextEdited: root.typedConfirmation = text
                    GlassLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: parent.text.length === 0
                        text: root.info.permanent ? "Type RESTORE OMARCHY" : "Type ENABLE RUSTICQ"
                        color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 9
            Rectangle {
                id: commitButton
                Layout.fillWidth: true; Layout.preferredHeight: 41
                // Always evaluate to a boolean, even while the status response lacks compatibility fields.
                readonly property bool canRun: !root.busy
                    && !root.backupBusy
                    && (root.info.permanent === true
                        || (root.info.compatibility !== undefined
                            && root.info.compatibility !== null
                            && root.info.compatibility.omarchy_detected === true
                            && root.info.compatibility.launcher_intercept_supported === true))
                    && root.typedConfirmation === (root.info.permanent === true ? "RESTORE OMARCHY" : "ENABLE RUSTICQ")
                color: root.settingsTheme.glassColor("card", canRun ? root.settingsTheme.accent : root.settingsTheme.borderaccent)
                radius: root.settingsTheme.glassRadius("card", 11)
                RowLayout { anchors.centerIn: parent; spacing: 7
                    Icon { icon: root.info.permanent ? "\ue863" : "\ue8b8"; font.pixelSize: Fonts.scale(17); color: root.settingsTheme.background }
                    GlassLabel { text: root.info.permanent ? "Restore Omarchy shell" : "Install RusticQ for next login"; color: root.settingsTheme.background; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(12) }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: commitButton.canRun ? Qt.PointingHandCursor : Qt.ArrowCursor
                    enabled: parent.canRun
                    onClicked: root.invoke(root.info.permanent ? "revert" : "enable", ["--confirm", root.typedConfirmation])
                }
            }
            Rectangle {
                Layout.preferredWidth: 77; Layout.preferredHeight: 41
                radius: root.settingsTheme.glassRadius("card", 11); color: root.settingsTheme.glassColor("card", root.settingsTheme.background)
                GlassLabel { anchors.centerIn: parent; text: "Refresh"; color: root.settingsTheme.foreground; font.pixelSize: Fonts.scale(12); font.family: Fonts.poppins.name }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.refresh() }
            }
        }
    }
    Rectangle {
        visible: root.message.length > 0
        Layout.fillWidth: true; Layout.preferredHeight: Math.max(49, actionMessage.implicitHeight + 24)
        radius: root.settingsTheme.glassRadius("card", 11); color: root.settingsTheme.glassColor("card", root.lastOk ? Qt.alpha(root.settingsTheme.accent, .12) : Qt.alpha(root.settingsTheme.foreground, .08))
        GlassLabel {
            id: actionMessage
            width: parent.width - 24
            x: 12; y: 12
            text: root.message
            wrapMode: Text.WordWrap
            color: root.settingsTheme.foreground
            font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(12)
        }
    }
}
