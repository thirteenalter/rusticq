#!/usr/bin/env python3
"""Stable release metadata, numeric ordering and target-specific updates; offline."""
import copy
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import test_beta4_versioning as fixtures

RELEASE = fixtures.RELEASE
ROOT = fixtures.ROOT


def load_updater():
    spec = importlib.util.spec_from_file_location('stable_update_test', ROOT / 'scripts/rusticq-shell-updates.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class StableManifests(unittest.TestCase):
    setUp = fixtures.ReleaseManifests.setUp
    write_manifest = fixtures.ReleaseManifests.write_manifest

    def test_active_stable_release(self):
        catalog = RELEASE.release_catalog(ROOT)
        current = catalog['current']
        self.assertEqual(current['tag'], 'v1.0.0')
        self.assertEqual(current['name'], '1.0.0')
        self.assertEqual(current['channel'], 'stable')
        self.assertEqual(current['date'], '2026-11-27')
        self.assertEqual(current['minimumQuickshell'], '0.3.1')
        self.assertIsNone(current['candidate'])
        self.assertEqual(catalog['releases'][0], current)
        self.assertEqual(catalog['warnings'], [])
        self.assertEqual(len(catalog['releases']), 17)

    def test_stable_versions_sort_numerically_before_beta_and_alpha(self):
        template = RELEASE.current_release(ROOT)
        for tag in ('v1.0.2', 'v1.0.10', 'v1.2.0', 'v1.10.0', 'v2.0.0'):
            manifest = {key: copy.deepcopy(value) for key, value in template.items()
                        if key not in ('channel', 'number', 'candidate', 'manifest')}
            manifest.update(tag=tag, name=tag[1:])
            self.write_manifest(tag, manifest)
        (self.root / 'VERSION').write_text('v1.0.0\n')
        tags = [entry['tag'] for entry in RELEASE.release_catalog(self.root)['releases']]
        self.assertEqual(tags[:8], ['v2.0.0', 'v1.10.0', 'v1.2.0', 'v1.0.10',
                                   'v1.0.2', 'v1.0.0', 'beta-4', 'beta-3'])

    def test_stable_name_must_match_tag(self):
        (self.root / 'VERSION').write_text('v1.0.0\n')
        manifest = json.loads((self.root / 'config/releases/v1.0.0.json').read_text())
        manifest['name'] = 'Beta 1'
        self.write_manifest('v1.0.0', manifest)
        with self.assertRaisesRegex(ValueError, 'name does not match'):
            RELEASE.current_release(self.root)

    def test_noncanonical_stable_tags_are_rejected(self):
        for tag in ('v1', 'v1.0', '1.0.0', 'v01.0.0', 'v1.00.0', 'v1.0.00',
                    'v-1.0.0', 'v1.0.0/../beta-4', 'v1.0.0-rc1', 'v1.0.0+local'):
            with self.subTest(tag=tag):
                (self.root / 'VERSION').write_text(tag + '\n')
                with self.assertRaises(ValueError):
                    RELEASE.current_release(self.root)

    def test_stable_archive_uses_manifest_and_preserves_beta_history(self):
        (self.root / 'VERSION').write_text('v1.0.0\n')
        out = Path(self.temp.name) / 'stable-dist'
        result = fixtures.BUILDER.build(out, root=self.root)
        self.assertEqual(result['label'], 'rusticq-v1.0.0')
        self.assertEqual(result['release']['channel'], 'stable')
        with zipfile.ZipFile(out / 'rusticq-v1.0.0-full.zip') as archive:
            self.assertIsNone(archive.testzip())
            self.assertEqual(archive.read('quickshell/VERSION').decode().strip(), 'v1.0.0')
            self.assertIn('quickshell/config/releases/beta-4.json', archive.namelist())
            self.assertIn('quickshell/changelog/V1.0.0.md', archive.namelist())
        rebuilt = fixtures.BUILDER.build(Path(self.temp.name) / 'rebuilt', root=self.root)
        self.assertEqual(result['full_sha256'], rebuilt['full_sha256'])
        # The exact files produced by the builder must also work with the updater
        # when GitHub provides no per-asset digest.
        updater = load_updater()
        archive = out / 'rusticq-v1.0.0-full.zip'
        checksum = out / 'rusticq-v1.0.0-SHA256SUMS.txt'
        asset = dict(name=archive.name, size=archive.stat().st_size, state='uploaded')
        release = dict(tag_name='v1.0.0', assets=[asset, dict(name=checksum.name)],
                       zipball_url='https://api.github.com/repos/thirteenalter/rusticq/zipball/v1.0.0')
        self.assertEqual(updater.choose_full_asset(release), asset)
        with patch.object(updater, 'curl_bytes', return_value=checksum.read_bytes()):
            self.assertEqual(updater.verify_checksum(archive, release, asset), result['full_sha256'])


class StableUpdates(unittest.TestCase):
    def setUp(self):
        self.updater = load_updater()

    def test_stable_and_legacy_comparisons(self):
        for newer, older in [('v1.0.0', 'beta-99'), ('v1.0.0', 'rustiq-alpha-3'),
                             ('v1.0.1', 'v1.0.0'), ('v1.0.10', 'v1.0.2'),
                             ('v1.10.0', 'v1.2.0'), ('v2.0.0', 'v1.99.99'),
                             ('beta-1', 'alpha-99'), ('alpha-4', 'alpha-4-rc5'),
                             ('rustiq-alpha-3-rc-4', 'rustiq-alpha-3-rc-3')]:
            with self.subTest(newer=newer, older=older):
                self.assertEqual(self.updater.version_relation(newer, older), 1)
                self.assertEqual(self.updater.version_relation(older, newer), -1)
        for left, right in [('v1.0.0', 'v1.0.0'), ('1.0.0', 'v1.0.0'),
                            ('BETA4', 'beta-4'), ('vbeta_4', 'beta-4')]:
            with self.subTest(left=left, right=right):
                self.assertEqual(self.updater.version_relation(left, right), 0)
        for tag in ('', 'nightly', 'v1.0', 'v01.0.0', 'v1.0.0-rc1', 'garbage'):
            with self.subTest(tag=tag):
                self.assertIsNone(self.updater.version_relation(tag, 'v1.0.0'))
                self.assertIsNone(self.updater.version_relation('v1.0.0', tag))

    def test_updater_order_matches_every_catalog_entry(self):
        releases = RELEASE.release_catalog(ROOT)['releases']
        for index, release in enumerate(releases):
            for older in releases[index + 1:]:
                with self.subTest(newer=release['tag'], older=older['tag']):
                    self.assertEqual(self.updater.version_relation(release['tag'], older['tag']), 1)

    def test_beta_is_a_downgrade_from_stable_for_each_update_target(self):
        module = self.updater
        with tempfile.TemporaryDirectory(prefix='rusticq-stable-updates-') as folder:
            base = Path(folder)
            dev = base / 'dev'
            installed = base / 'installed'
            for source in (dev, installed):
                source.mkdir()
                (source / 'VERSION').write_text('v1.0.0\n')
            release = dict(tag_name='beta-4', name='Beta 4', prerelease=True,
                           assets=[dict(name='rusticq-beta-4-full.zip', size=1234,
                                        state='uploaded', digest='sha256:' + 'a' * 64)])
            with patch.object(module, 'LOCAL', dev), patch.object(module, 'SHELL', installed), \
                 patch.object(module, 'STATE_FILE', base / 'state/status.json'), \
                 patch.object(module, 'STATE_DIR', base / 'state'), \
                 patch.object(module, 'releases_get', return_value=release):
                for target in ('dev', 'installed'):
                    with self.subTest(target=target):
                        result = module.check_updates('beta-4', target=target)
                        self.assertFalse(result['update_available'])
                        self.assertTrue(result['downgrade'])
                        self.assertTrue(result['release']['downgrade'])
                        self.assertIn('OLDER', result['message'])
                        release.update(tag_name='v1.0.1', name='1.0.1', prerelease=False)
                        newer = module.check_updates('v1.0.1', target=target)
                        self.assertTrue(newer['update_available'])
                        self.assertFalse(newer['downgrade'])
                        self.assertFalse(newer['release']['danger'])
                        release.update(tag_name='1.0.0', name='1.0.0')
                        same = module.check_updates('1.0.0', target=target)
                        self.assertFalse(same['update_available'])
                        self.assertFalse(same['downgrade'])
                        self.assertIn('matches this target', same['message'])
                        release.update(tag_name='beta-4', name='Beta 4', prerelease=True)


if __name__ == '__main__':
    unittest.main()
