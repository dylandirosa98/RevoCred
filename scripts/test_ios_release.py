import contextlib
import io
import json
from pathlib import Path
import plistlib
import shutil
import tempfile
import unittest
from unittest.mock import patch

import ios_release


class IOSReleaseTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.config = Path(self.temp.name) / "public.json"
        self.options = Path(self.temp.name) / "ExportOptions.plist"
        self.values = dict(
            REVOCRED_USE_MOCKS="false", REVOCRED_PRODUCTION="true",
            REVOCRED_API_URL="https://api.example.test",
            SUPABASE_URL="https://project.example.test",
            SUPABASE_ANON_KEY="sb_publishable_example_test_only",
            REVOCRED_AUTH_REDIRECT_URL=ios_release.MOBILE_AUTH_CALLBACK,
            REVOCRED_LEGAL_ENTITY="RevoCred Example LLC", REVOCRED_SUPPORT_EMAIL="support@example.test",
            REVOCRED_LEGAL_JURISDICTION="New Jersey, USA", REVOCRED_LEGAL_EFFECTIVE_DATE="2026-11-06",
            REVOCRED_PRIVACY_URL="https://app.example.test/privacy", REVOCRED_TERMS_URL="https://app.example.test/terms",
        )
        self.config.write_text(json.dumps(self.values))
        self.options.write_bytes(plistlib.dumps(dict(
            method="app-store-connect", destination="export", teamID="AB12345678")))

    def test_prepare_keeps_only_public_values_and_native_callback(self):
        source = Path(self.temp.name) / "preview.env"
        output = Path(self.temp.name) / "incomplete.json"
        source.write_text('\n'.join([
            'REVOCRED_API_URL="https://api.revocred.com"',
            'SUPABASE_URL=https://project.supabase.co',
            'SUPABASE_ANON_KEY=sb_publishable_unit_test_only_123',
            'REVOCRED_AUTH_REDIRECT_URL=https://web.revocred.com',
            'DATABASE_URL=private-must-not-copy',
            'REVOCRED_LEGAL_ENTITY=Unapproved owner',
        ]))
        staged = ios_release.prepare_config(source, output)
        self.assertEqual(set(staged), ios_release.PUBLIC_KEYS)
        self.assertEqual(staged["REVOCRED_AUTH_REDIRECT_URL"], ios_release.MOBILE_AUTH_CALLBACK)
        self.assertEqual(staged["REVOCRED_LEGAL_ENTITY"], "")
        self.assertNotIn("private-must-not-copy", output.read_text())
        with self.assertRaisesRegex(ValueError, "required"):
            ios_release.load_config(output)
        with self.assertRaisesRegex(ValueError, "already exists"):
            ios_release.prepare_config(source, output)

    def test_prepare_rejects_secret_key_and_shell_expansion(self):
        source = Path(self.temp.name) / "preview.env"
        output = Path(self.temp.name) / "incomplete.json"
        for key in ("sb_secret_must_not_copy", "$(cat private)", "`cat private`"):
            source.write_text("REVOCRED_API_URL=https://api.revocred.com\n"
                              "SUPABASE_URL=https://project.supabase.co\nSUPABASE_ANON_KEY=" + key)
            with self.subTest(key=key), self.assertRaises(ValueError):
                ios_release.prepare_config(source, output)
            self.assertFalse(output.exists())

    def test_public_config_and_native_project(self):
        self.assertEqual(ios_release.load_config(self.config, allow_fixture=True), self.values)
        ios_release.validate_project()
        ios_release.validate_export_options(self.options)

    def test_fixture_is_never_a_real_release_configuration(self):
        with self.assertRaisesRegex(ValueError, "fixture|public|production"):
            ios_release.load_config(self.config)

    def test_rejects_private_reserved_and_tunnel_release_hosts(self):
        for host in ("127.1.2.3", "192.168.1.1", "api.local", "api.test",
                     "api.example.com", "preview.trycloudflare.com", "abc.ngrok-free.app"):
            self.config.write_text(json.dumps({**self.values,
                "REVOCRED_API_URL": "https://" + host,
                "SUPABASE_URL": "https://project.supabase.co",
                "SUPABASE_ANON_KEY": "sb_publishable_not_a_verified_key"}))
            with self.subTest(host=host), self.assertRaises(ValueError):
                ios_release.load_config(self.config)

    def test_native_project_rejects_missing_or_drifting_release_metadata(self):
        for old, new in (("IPHONEOS_DEPLOYMENT_TARGET = 13.0;", "IPHONEOS_DEPLOYMENT_TARGET = 12.0;"),
                         ("PRODUCT_BUNDLE_IDENTIFIER = com.revocred.mobile;", "PRODUCT_BUNDLE_IDENTIFIER = wrong.bundle;"),
                         ("PrivacyInfo.xcprivacy in Resources", "Missing.xcprivacy in Resources")):
            with self.subTest(old=old), tempfile.TemporaryDirectory() as directory:
                app = Path(directory)
                for relative in ('Runner/Info.plist', 'Runner/PrivacyInfo.xcprivacy', 'Runner.xcodeproj/project.pbxproj'):
                    target = app / 'ios' / relative
                    target.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copyfile(ios_release.APP / 'ios' / relative, target)
                project = app / 'ios/Runner.xcodeproj/project.pbxproj'
                project.write_text(project.read_text().replace(old, new, 2 if old.startswith('Privacy') else 1))
                with self.assertRaises(ValueError):
                    ios_release.validate_project(app)

    def test_unknown_secret_keys_never_enter_client(self):
        self.config.write_text(json.dumps({**self.values, "DATABASE_URL": "secret"}))
        with self.assertRaises(ValueError):
            ios_release.load_config(self.config)

    def test_revenuecat_key_is_optional_and_public_only(self):
        for value in ("", "appl_PublicTestOnlyKey123"):
            with self.subTest(value=value):
                self.config.write_text(json.dumps({**self.values, "REVENUECAT_IOS_API_KEY": value}))
                ios_release.load_config(self.config, allow_fixture=True)
        for value in ("sk_secret_must_not_ship", "goog_android_key_only", "appl_"):
            with self.subTest(value=value):
                self.config.write_text(json.dumps({**self.values, "REVENUECAT_IOS_API_KEY": value}))
                with self.assertRaises(ValueError):
                    ios_release.load_config(self.config, allow_fixture=True)

    def test_rejects_bad_config_and_web_callback(self):
        for key, value in (("REVOCRED_USE_MOCKS", "true"),
                           ("REVOCRED_PRODUCTION", "false"),
                           ("REVOCRED_PRODUCTION", True),
                           ("REVOCRED_API_URL", "http://localhost:8082"),
                           ("SUPABASE_ANON_KEY", "sb_secret_private"),
                           ("REVOCRED_AUTH_REDIRECT_URL", "https://app.example.test")):
            with self.subTest(key=key, value=value):
                self.config.write_text(json.dumps({**self.values, key: value}))
                with self.assertRaises(ValueError):
                    ios_release.load_config(self.config)

    def test_invalid_json_does_not_echo_private_values(self):
        self.config.write_text('{"private-key-must-not-leak"')
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            self.assertEqual(ios_release.main(["--config", str(self.config), "--check"]), 1)
        self.assertNotIn("private-key-must-not-leak", output.getvalue())

    def test_config_is_exactly_public_string_keys(self):
        for value in ([], {**self.values, "SUPABASE_ANON_KEY": None},
                      {key: item for key, item in self.values.items() if key != "SUPABASE_URL"}):
            self.config.write_text(json.dumps(value))
            with self.assertRaises(ValueError):
                ios_release.load_config(self.config)

    def test_check_is_offline_and_never_builds(self):
        self.config.write_text(json.dumps({**self.values,
            "REVOCRED_API_URL": "https://api.revocred.com",
            "SUPABASE_URL": "https://project.supabase.co",
            "SUPABASE_ANON_KEY": "sb_publishable_unit_test_only_123",
            "REVOCRED_PRIVACY_URL": "https://revocred.com/privacy",
            "REVOCRED_TERMS_URL": "https://revocred.com/terms"}))
        with patch.object(ios_release.subprocess, "run") as run, \
                patch.object(ios_release.subprocess, "check_output") as output, \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(ios_release.main(["--config", str(self.config), "--check"]), 0)
        run.assert_not_called()
        output.assert_not_called()

    def test_release_command_contains_no_keys_or_inline_defines(self):
        command = ios_release.build_command("flutter", self.config, "42", self.options)
        self.assertIn("--release", command)
        self.assertIn("--build-number=42", command)
        self.assertIn("ipa", command)
        self.assertFalse(any("sb_publishable" in item for item in command))
        self.assertFalse(any(item.startswith("--dart-define=") for item in command))

    def test_build_numbers_are_explicit_positive_integers(self):
        for value in ("", "0", "-1", "1.0", "abc"):
            with self.assertRaises(ValueError):
                ios_release.build_command("flutter", self.config, value, self.options)

    def test_export_cannot_implicitly_upload(self):
        for change in (dict(destination="upload"), dict(method="development"), dict(teamID="REPLACE")):
            self.options.write_bytes(plistlib.dumps(dict(
                method="app-store-connect", destination="export", teamID="AB12345678") | change))
            with self.assertRaises(ValueError):
                ios_release.validate_export_options(self.options)

    def test_linux_cannot_claim_signed_build(self):
        with patch.object(ios_release.platform, "system", return_value="Linux"):
            with self.assertRaisesRegex(ValueError, "macOS"):
                ios_release.require_apple_toolchain()

    def test_xcode_and_sdk_minimums(self):
        for xcode, sdk, allowed in (("Xcode 26.0", "26.0", True),
                                     ("Xcode 16.4", "18.5", False),
                                     ("Xcode 26.0", "18.5", False)):
            with self.subTest(xcode=xcode, sdk=sdk), \
                    patch.object(ios_release.platform, "system", return_value="Darwin"), \
                    patch.object(ios_release.subprocess, "check_output", side_effect=[xcode, sdk]):
                if allowed:
                    ios_release.require_apple_toolchain()
                else:
                    with self.assertRaises(ValueError):
                        ios_release.require_apple_toolchain()

    def test_testflight_workflow_signs_the_validated_bundle_id(self):
        # Signing/upload use the workflow's BUNDLE_ID; the project check uses BUNDLE_ID here.
        # A bundle ID switch must change both, or the signed upload targets the wrong app.
        import re
        workflow = (ios_release.ROOT / ".github/workflows/ios-testflight.yml").read_text()
        self.assertEqual(re.findall(r"^\s*BUNDLE_ID: (\S+)$", workflow, re.M), [ios_release.BUNDLE_ID])
        self.assertIn("ref: " + ios_release.FLUTTER_REVISION, workflow)
        self.assertEqual(ios_release.validate_project(), ios_release.BUNDLE_ID)
        # Cheap secret/App Store Connect checks must run before the long build.
        order = [workflow.index(step) for step in (
            "ios_release.py --check", "apps list --bundle-id-identifier",
            "repository: flutter/flutter", "fetch-signing-files \"$BUNDLE_ID\"", "flutter build ipa",
            "app-store-connect publish")]
        self.assertEqual(order, sorted(order))
        self.assertIn("if: inputs.upload", workflow)

    def test_flutter_revision_matches_ci_and_cannot_drift(self):
        workflow = (ios_release.ROOT / ".github/workflows/ios.yml").read_text()
        self.assertIn("ref: " + ios_release.FLUTTER_REVISION, workflow)
        for revision in (ios_release.FLUTTER_REVISION, "different-sdk"):
            with patch.object(ios_release.subprocess, "check_output", return_value=json.dumps(
                    dict(frameworkRevision=revision))):
                if revision == ios_release.FLUTTER_REVISION:
                    ios_release.require_flutter_revision("flutter")
                else:
                    with self.assertRaises(ValueError):
                        ios_release.require_flutter_revision("flutter")
