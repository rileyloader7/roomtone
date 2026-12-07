import base64
import importlib.util
import os
import plistlib
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import xml.etree.ElementTree as ET

spec = importlib.util.spec_from_file_location('release', Path(__file__).parents[1] / 'release.py')
release = importlib.util.module_from_spec(spec)
spec.loader.exec_module(release)

class ReleaseTests(unittest.TestCase):
    def test_host_and_widget_signing_share_team_container(self):
        config = Path(__file__).parents[2] / "Configuration"
        host = plistlib.loads(release.signing_entitlements(config / "Roomtone.entitlements", release.BUNDLE_ID, "ABC1234567"))
        widget = plistlib.loads(release.signing_entitlements(config / "Widget.entitlements", release.BUNDLE_ID + ".Widget", "ABC1234567"))
        group = ["ABC1234567." + release.BUNDLE_ID + ".shared"]
        self.assertEqual(host["com.apple.security.application-groups"], group)
        self.assertEqual(widget["com.apple.security.application-groups"], group)
        self.assertNotIn("com.apple.security.network.client", widget)
        self.assertEqual(host["com.apple.security.temporary-exception.mach-lookup.global-name"][0], release.BUNDLE_ID + "-spks")
        with self.assertRaises(ValueError):
            release.signing_entitlements(config / "Widget.entitlements", release.BUNDLE_ID, "bad-team")

    def test_versions_have_strict_monotonic_build_numbers(self):
        tags = ['v0.0.1', 'v0.1.0', 'v0.999.999', 'v1.0.0', 'v1.1.0', 'v2.0.0']
        builds = [int(release.build_number(tag)) for tag in tags]
        self.assertEqual(builds, sorted(set(builds)))
        self.assertEqual(release.build_number('v1.2.3'), '1002003')

    def test_invalid_or_prerelease_versions_are_rejected(self):
        for tag in ['', 'v0.0.0', '1.0.0', 'v01.0.0', 'v1.2.3-beta', 'v1.0.1000', 'v1.0.0\n', 'v1.0.0;echo bad']:
            with self.subTest(tag=tag), self.assertRaises(ValueError):
                release.version_parts(tag)

    def test_public_keys_are_validated(self):
        valid = base64.b64encode(bytes(range(32))).decode()
        self.assertEqual(release.public_key(valid), valid)
        for key in ['', 'not base64', base64.b64encode(bytes(32)).decode(), base64.b64encode(b'short').decode()]:
            with self.subTest(key=key), self.assertRaises(ValueError):
                release.public_key(key)

    def test_repository_cannot_inject_paths_or_commands(self):
        self.assertEqual(release.feed_url('rileyloader7/roomtone'), 'https://github.com/rileyloader7/roomtone/releases/latest/download/appcast.xml')
        for repo in ['https://github.com/a/b', '../a', 'a/b/c', 'a/b?test', 'a/$(cmd)', 'a/b\n']:
            with self.subTest(repo=repo), self.assertRaises(ValueError):
                release.repository_name(repo)

    def test_appcast_signature_size_url_and_xml_escaping(self):
        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / 'Roomtone-1.2.3.zip'
            archive.write_bytes(b'archive fixture')
            signature = base64.b64encode(bytes(range(64))).decode()
            data = release.appcast('v1.2.3', 'rileyloader7/roomtone', archive, signature, 'Fix <volume> & playback')
            item = ET.fromstring(data).find('./channel/item')
            enclosure = item.find('enclosure')
            self.assertEqual(enclosure.get('url'), 'https://github.com/rileyloader7/roomtone/releases/download/v1.2.3/Roomtone-1.2.3.zip')
            self.assertEqual(enclosure.get('length'), str(archive.stat().st_size))
            self.assertEqual(enclosure.get(f'{{{release.SPARKLE_NS}}}edSignature'), signature)
            self.assertEqual(item.findtext(f'{{{release.SPARKLE_NS}}}version'), '1002003')
            self.assertEqual(item.findtext(f'{{{release.SPARKLE_NS}}}minimumSystemVersion'), '14.0')
            self.assertEqual(item.findtext('description'), 'Fix <volume> & playback')
            with self.assertRaises(ValueError):
                release.appcast('v1.2.3', 'rileyloader7/roomtone', archive, 'bad', '')

    def test_existing_public_release_cannot_be_replaced(self):
        metadata = [{'private': False, 'default_branch': 'main'}, {'draft': False}]
        with patch.object(release, 'github_json', side_effect=metadata), patch.object(release, 'run', return_value='same-commit'):
            with self.assertRaisesRegex(ValueError, 'already public'):
                release.validate_repository('v1.0.0', 'rileyloader7/roomtone')

    def test_stale_version_cannot_move_latest_backwards(self):
        metadata = [{'private': False, 'default_branch': 'main'}, None, {'tag_name': 'v2.0.0'}]
        with patch.object(release, 'github_json', side_effect=metadata), patch.object(release, 'run', return_value='same-commit'):
            with self.assertRaisesRegex(ValueError, 'newer'):
                release.validate_repository('v1.0.0', 'rileyloader7/roomtone')

    def test_wrong_checkout_cannot_be_published(self):
        with patch.object(release, 'github_json', return_value={'private': False, 'default_branch': 'main'}), patch.object(release, 'run', side_effect=['', 'head', 'different-tag']):
            with self.assertRaisesRegex(ValueError, 'does not match'):
                release.validate_repository('v1.0.0', 'rileyloader7/roomtone')

    def test_temporary_signing_files_are_private_and_never_overwritten(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / 'key'
            release.write_private(path, b'fixture')
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            with self.assertRaises(FileExistsError):
                release.write_private(path, b'overwrite')

    def test_keychain_search_list_is_restored_after_signing_setup_fails(self):
        original = ['/Users/test/Library/Keychains/login.keychain-db', '/Users/test/Keychain Backups/work.keychain-db']
        commands = []
        def fake_run(args, **kwargs):
            commands.append(args)
            if args == ['security', 'list-keychains', '-d', 'user']:
                return '\n'.join('"' + path + '"' for path in original)
            if args[:2] == ['security', 'find-identity']:
                raise RuntimeError('simulated identity failure')
            return ''
        credentials = {name: 'fixture' for name in ['SPARKLE_PRIVATE_KEY', 'DEVELOPER_ID_P12_PASSWORD', 'APPLE_API_KEY_ID', 'APPLE_API_ISSUER_ID', 'APPLE_API_PRIVATE_KEY']}
        credentials.update(SPARKLE_PUBLIC_ED_KEY=base64.b64encode(bytes(range(32))).decode(), DEVELOPER_ID_P12_BASE64=base64.b64encode(b'fixture').decode(), APPLE_TEAM_ID='TESTTEAM01')
        with tempfile.TemporaryDirectory() as temporary, patch.dict(os.environ, credentials), patch.object(release, 'ROOT', Path(temporary)), patch.object(release, 'validate_repository'), patch.object(release, 'run', side_effect=fake_run), patch.object(release.subprocess, 'run') as cleanup:
            with self.assertRaisesRegex(RuntimeError, 'simulated identity failure'):
                release.build_release('v0.1.1', 'test/roomtone')
            selected = next(args for args in commands if args[:5] == ['security', 'list-keychains', '-d', 'user', '-s'])
            self.assertEqual(selected[6:], original)
            self.assertTrue(selected[5].endswith('/release.keychain-db'))
            self.assertEqual(cleanup.call_args_list[0].args[0], ['security', 'list-keychains', '-d', 'user', '-s', *original])
            self.assertEqual(cleanup.call_args_list[1].args[0], ['security', 'delete-keychain', selected[5]])

if __name__ == '__main__':
    unittest.main()
