#!/usr/bin/env python3
"""Exercise the shared defaults UI with real QML and isolated Hyprland files."""
import json
import os
from pathlib import Path
import re
import tempfile

from test_clock_ui import run_qml
from test_glassmorphism_ui import fixture

QML = '''import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import "config"
import "modules/settings/pages"
ShellRoot {
    SettingsDesignTokens { id: design }
    Window {
        visible: true; width: 850; height: 900
        Flickable {
            readonly property var settingsDesign: design
            anchors.fill: parent
            contentHeight: page.implicitHeight
            SettingsShortcutsPage { id: page; width: 810 }
        }
        TestCase {
            name: "ShortcutDefaults"; when: true
            function cleanupTestCase() { console.log("DEFAULTS RESULTS " + qtest_results.passCount + " passed, " + qtest_results.failCount + " failed"); }
            function test_01_browse_releases_layout_space() {
                tryVerify(() => page.defaultProfile.count > 0 && page.availableActions.length > 0);
                const height = page.implicitHeight;
                page.showDefaultKeys = true;
                tryVerify(() => page.implicitHeight > height + 100);
                page.defaultFilter = "terminal";
                compare(page.visibleDefaults.length, 1);
                page.showDefaultKeys = false;
                tryCompare(page, "implicitHeight", height);
                page.defaultFilter = "";
            }
            function test_02_confirmation_freezes_intent_and_cancel_keeps_keys() {
                page.change("defaults-add");
                verify(Store.shortcutConfirmVisible);
                verify(!page.busy);
                compare(page.pendingCommand[2], "apply-shortcut-defaults");
                compare(page.pendingCommand[4], "APPLY RUSTICQ DEFAULTS");
                verify(Store.shortcutConfirmTarget.includes("Keep custom"));
                Store.cancelShortcutConfirmation();
                compare(page.pendingCommand.length, 0);
                compare(Object.keys(page.managed).length, 0);
            }
            function test_03_add_and_customize() {
                page.change("defaults-add");
                Store.approveShortcutConfirmation();
                tryVerify(() => page.defaultProfile.matching === page.defaultProfile.count, 10000);
                verify(page.successful, page.feedback);
                compare(page.managed.launcher, "SUPER + SPACE");
                compare(page.managed["item-shell-terminal"], "SUPER + RETURN");
                page.combo = "SUPER + R";
                page.action = "launcher";
                page.change("shortcut");
                Store.approveShortcutConfirmation();
                tryVerify(() => page.managed.launcher === "SUPER + R", 10000);
                compare(page.defaultProfile.customized, 1);
            }
            function test_04_reset_restores_rusticq_defaults() {
                page.change("defaults-reset");
                verify(Store.shortcutConfirmVisible);
                verify(Store.shortcutConfirmTarget.includes("ALL"));
                compare(page.pendingCommand[4], "RESET RUSTICQ DEFAULTS");
                compare(page.pendingCommand[5], "--reset");
                Store.approveShortcutConfirmation();
                tryVerify(() => page.managed.launcher === "SUPER + SPACE", 10000);
                compare(page.defaultProfile.customized, 0);
                compare(page.defaultProfile.matching, page.defaultProfile.count);
                verify(page.shortcutArchives.count >= 3);
                verify(page.successful, page.feedback);
            }
        }
    }
}'''


def main():
    with tempfile.TemporaryDirectory(prefix='rusticq-shortcut-defaults-ui-') as folder:
        root = fixture(folder)
        home = root / 'home'
        hypr = home / '.config/hypr'
        hypr.mkdir(parents=True)
        (hypr / 'bindings.lua').write_text('-- Original user bindings\n')
        (hypr / 'hyprland.lua').write_text('require("default.hypr.omarchy")\nrequire("hypr.bindings")\n')
        defaults = root / 'omarchy/default/hypr'
        defaults.mkdir(parents=True)
        (defaults / 'autostart.lua').write_text('hl.exec_cmd("omarchy-launch-shell")\n')
        env = dict(os.environ, QT_QPA_PLATFORM='offscreen', QT_QPA_PLATFORMTHEME='generic',
                   QT_QUICK_BACKEND='software', XDG_RUNTIME_DIR=folder, HOME=str(home),
                   XDG_CONFIG_HOME=str(home / '.config'), XDG_STATE_HOME=str(home / '.local/state'),
                   XDG_DATA_HOME=str(home / '.local/share'), OMARCHY_PATH=str(root / 'omarchy'))
        env.pop('HYPRLAND_INSTANCE_SIGNATURE', None)
        output = run_qml(root, env, QML)
        result = re.search(r'DEFAULTS RESULTS (\d+) passed, (\d+) failed', output)
        assert result and int(result[1]) >= 4 and int(result[2]) == 0, output
        assert not re.search(r'Unable to assign|Cannot assign|recursive rearrange', output), output
        saved = json.loads((home / '.local/state/rusticq/integration/shortcuts.json').read_text())
        assert saved['launcher'] == 'SUPER + SPACE'
    print('Default shortcut QML preview, layout, confirmation, apply and reset passed in an isolated home.')


if __name__ == '__main__':
    main()
