#!/usr/bin/env python3
"""Behavioral workflow fixtures. No Swift build, keychain, signing, or real app operations."""
import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch

SOURCE = Path(__file__).resolve().parents[1] / 'app_workflow.py'
spec = importlib.util.spec_from_file_location('workflow', SOURCE)
w = importlib.util.module_from_spec(spec)
spec.loader.exec_module(w)
SHA = 'A' * 40

class WorkflowTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        (self.root / 'Sources/AgentMonitor').mkdir(parents=True)
        (self.root / 'Resources').mkdir()
        (self.root / 'Sources/AgentMonitor/AppConfiguration.swift').write_text('static let bundleIdentifier = "com.saivenkat.agentmonitor"\nstatic let version = "0.13.1"\nstatic let build = "1"\n')
        self.info = {'CFBundleIdentifier': 'com.saivenkat.agentmonitor', 'CFBundleShortVersionString': '0.13.1', 'CFBundleVersion': '1'}
        self.plist = self.root / 'Resources/Info.plist'
        self.plist.write_bytes(plistlib.dumps(self.info))
        self.binary = self.root / 'bin/AgentMonitor'
        self.binary.parent.mkdir()
        self.binary.write_bytes(b'binary1')
        self.binary.chmod(0o755)
        self.calls = []
        self.certificates = ''
        self.build_error = ''
        self.sign_error = False
        self.verify_error = False
        self.pull_error = False
        self.test_error = False
        self.lookup_error = False
        self.pids = []
        self.quit_error = False
        self.upstream = True
        self.return_git = True
        self.addCleanup(patch.stopall)
        patch.object(w, 'ROOT', self.root).start()
        patch.object(w, 'BUILD', self.root / '.build').start()
        patch.object(w, 'APP', self.root / 'dist/Agent Monitor.app').start()
        patch.object(w, 'run', side_effect=self.fake_run).start()
        patch.dict(os.environ, {}, clear=True).start()
        self.output = contextlib.redirect_stdout(io.StringIO())
        self.output.__enter__()
        self.addCleanup(self.output.__exit__, None, None, None)

    def fake_run(self, args, *, check=True, cwd=None, log=None):
        args = [str(x) for x in args]
        self.calls.append(args)
        exe = Path(args[0]).name
        rc, output = 0, ''
        if exe == 'security':
            output = self.certificates
        elif exe == 'swift':
            if '--show-bin-path' in args:
                output = str(self.binary.parent) + '\n'
            elif 'build' in args and self.build_error:
                rc, output = 1, self.build_error
            elif 'test' in args and self.test_error:
                rc, output = 1, 'failing XCTest fixture'
            elif '--version' in args:
                output = 'Swift fixture version\n'
        elif exe == 'xcrun':
            if '--show-sdk-path' in args:
                output = '/fake/sdk\n'
            else:
                target = Path(args[args.index('-o') + 1])
                target.write_bytes(b'fallback')
                target.chmod(0o755)
        elif exe == 'codesign':
            if '--force' in args:
                if self.sign_error:
                    rc = 1
                else:
                    path = Path(args[-1]) / 'Contents/MacOS/AgentMonitor'
                    path.write_bytes(path.read_bytes() + b'SIGNED')
            elif self.verify_error:
                rc = 1
        elif exe == 'git':
            if not self.return_git:
                rc = 128
            elif 'pull' in args:
                rc = int(self.pull_error)
            elif '@{u}' in args:
                rc, output = (0, 'origin/main\n') if self.upstream else (1, '')
            elif 'HEAD' in args:
                output = 'fixture-commit\n'
            else:
                output = 'true\n'
        elif exe == 'verify-app.sh' and self.test_error:
            rc = 1
        elif exe == 'pgrep':
            if self.lookup_error:
                rc = 2
            else:
                pids = self.pids.pop(0) if self.pids else ''
                output, rc = pids, 0 if pids else 1
        elif exe == 'osascript':
            rc = int(self.quit_error)
        if log:
            Path(log).write_text(output)
        if check and rc:
            raise w.WorkflowError('fixture command failed: ' + exe)
        return subprocess.CompletedProcess(args, rc, output)

    def bundle_bytes(self):
        return (w.APP / 'Contents/MacOS/AgentMonitor').read_bytes()

    def test_adhoc_package_and_saved_signed_executable_digest(self):
        w.package()
        self.assertEqual(self.bundle_bytes(), b'binary1SIGNED')
        self.assertFalse((w.BUILD / 'signing-identity').exists())
        self.assertEqual(json.loads((w.BUILD / 'package-state.json').read_text())['packagedExecutable'], w.digest(w.APP / 'Contents/MacOS/AgentMonitor'))

    def test_unchanged_signed_bundle_is_reused(self):
        w.package()
        inode = w.APP.stat().st_ino
        self.calls.clear()
        w.package()
        self.assertEqual(w.APP.stat().st_ino, inode)
        self.assertFalse(any('--force' in call for call in self.calls))

    def test_changed_executable_is_replaced(self):
        w.package()
        self.binary.write_bytes(b'binary2')
        w.package()
        self.assertEqual(self.bundle_bytes(), b'binary2SIGNED')

    def test_modified_packaged_executable_is_not_reused(self):
        w.package()
        (w.APP / 'Contents/MacOS/AgentMonitor').write_bytes(b'tampered')
        w.package()
        self.assertEqual(self.bundle_bytes(), b'binary1SIGNED')

    def test_dedicated_certificate_is_saved_and_reused(self):
        self.certificates = f'  1) {SHA} "Agent Monitor Local"\n'
        w.package()
        self.assertEqual((w.BUILD / 'signing-identity').read_text().strip(), SHA)
        self.binary.write_bytes(b'new')
        w.package()
        signs = [call for call in self.calls if '--force' in call]
        self.assertTrue(all(call[call.index('--sign') + 1] == SHA for call in signs))

    def test_missing_saved_certificate_fails_before_build(self):
        w.BUILD.mkdir()
        (w.BUILD / 'signing-identity').write_text(SHA)
        with self.assertRaises(w.WorkflowError):
            w.package()
        self.assertFalse(any('build' in call for call in self.calls))

    def test_explicit_certificate_precedes_saved(self):
        other = 'B' * 40
        w.BUILD.mkdir()
        (w.BUILD / 'signing-identity').write_text(SHA)
        self.certificates = f'1) {SHA} "Old"\n2) {other} "New"\n'
        with patch.dict(os.environ, {'AGENT_MONITOR_SIGN_IDENTITY': other}):
            w.package()
        self.assertEqual((w.BUILD / 'signing-identity').read_text().strip(), other)

    def test_ambiguous_certificate_name_fails(self):
        self.certificates = f'1) {SHA} "Agent Monitor Local"\n2) {"B" * 40} "Agent Monitor Local"\n'
        with self.assertRaises(w.WorkflowError):
            w.package()
        self.assertFalse(any('build' in call for call in self.calls))

    def test_generic_build_failure_preserves_previous_and_never_falls_back(self):
        w.package()
        self.build_error = 'syntax error'
        with self.assertRaises(w.WorkflowError):
            w.package()
        self.assertEqual(self.bundle_bytes(), b'binary1SIGNED')
        self.assertFalse(any(Path(call[0]).name == 'xcrun' for call in self.calls))

    def test_nested_sandbox_failure_never_uses_compiler_fallback(self):
        self.build_error = 'sandbox-exec: sandbox_apply: Operation not permitted'
        with self.assertRaises(w.WorkflowError):
            w.package()
        self.assertFalse(any(Path(call[0]).name == 'xcrun' for call in self.calls))

    def test_known_sdk_platformpath_error_allows_fallback(self):
        self.build_error = 'SDK lookup failed: PlatformPath unavailable'
        w.package()
        self.assertEqual(self.bundle_bytes(), b'fallbackSIGNED')

    def test_signing_failure_preserves_previous(self):
        w.package()
        self.binary.write_bytes(b'changed')
        self.sign_error = True
        with self.assertRaises(w.WorkflowError):
            w.package()
        self.assertEqual(self.bundle_bytes(), b'binary1SIGNED')

    def test_staged_verification_failure_preserves_previous(self):
        w.package()
        self.binary.write_bytes(b'changed')
        self.verify_error = True
        with self.assertRaises(w.WorkflowError):
            w.package()
        self.assertEqual(self.bundle_bytes(), b'binary1SIGNED')

    def test_corrupt_existing_signature_triggers_restage(self):
        w.package()
        original = self.fake_run
        def fake(args, **kwargs):
            if '--verify' in args and str(args[-1]) == str(w.APP):
                return subprocess.CompletedProcess(args, 1, 'bad signature')
            return original(args, **kwargs)
        with patch.object(w, 'run', side_effect=fake):
            self.calls.clear()
            w.package()
        self.assertTrue(any('--force' in call for call in self.calls))

    def test_wrong_plist_version_fails(self):
        self.info['CFBundleShortVersionString'] = 'wrong'
        self.plist.write_bytes(plistlib.dumps(self.info))
        with self.assertRaises(w.WorkflowError):
            w.package()

    def test_test_failure_prevents_packaging_and_records_failed_stage(self):
        self.test_error = True
        with patch.object(w, 'source_checks'), patch.object(w, 'package') as packaging:
            with self.assertRaises(w.WorkflowError):
                w.verify()
            packaging.assert_not_called()
        evidence = json.loads(next((w.BUILD / 'verification').glob('*/result.json')).read_text())
        self.assertIn('failed', evidence['stages']['XCTest'])
        self.assertNotIn('package', evidence['stages'])

    def test_missing_upstream_does_not_verify_quit_or_open(self):
        self.upstream = False
        with self.assertRaises(w.WorkflowError):
            w.start()
        self.assertFalse(any(Path(c[0]).name in {'verify-app.sh', 'pgrep', 'osascript', 'open'} for c in self.calls))

    def test_failed_pull_does_not_verify_or_quit(self):
        self.pull_error = True
        with self.assertRaises(w.WorkflowError):
            w.start()
        self.assertFalse(any(Path(c[0]).name in {'verify-app.sh', 'pgrep', 'osascript', 'open'} for c in self.calls))

    def test_failed_verification_does_not_quit_or_open(self):
        self.test_error = True
        with self.assertRaises(w.WorkflowError):
            w.start()
        self.assertFalse(any(Path(c[0]).name in {'pgrep', 'osascript', 'open'} for c in self.calls))

    def test_successful_start_order_and_exact_bundle(self):
        self.pids = ['123\n', '']
        w.start()
        names = [Path(c[0]).name for c in self.calls]
        self.assertLess(names.index('verify-app.sh'), names.index('osascript'))
        self.assertLess(names.index('osascript'), names.index('open'))
        self.assertEqual(self.calls[-1], ['open', '-n', str(w.APP)])
        self.assertTrue(any('pull' in c and '--ff-only' in c for c in self.calls))
        self.assertFalse(any(Path(c[0]).name == 'kill' for c in self.calls))

    def test_lookup_error_prevents_open(self):
        self.lookup_error = True
        with self.assertRaises(w.WorkflowError):
            w.start()
        self.assertFalse(any(Path(c[0]).name == 'open' for c in self.calls))

    def test_failed_quit_prevents_open(self):
        self.pids = ['123\n']
        self.quit_error = True
        with self.assertRaises(w.WorkflowError):
            w.start()
        self.assertFalse(any(Path(c[0]).name == 'open' for c in self.calls))

    def test_quit_timeout_prevents_open_without_forcing_exit(self):
        self.pids = ['123\n', '123\n']
        with patch.object(w.time, 'monotonic', side_effect=[0, 16]):
            with self.assertRaises(w.WorkflowError):
                w.start()
        self.assertFalse(any(Path(c[0]).name in {'open', 'kill'} for c in self.calls))

    def test_local_cache_arguments_and_explicit_sandbox_opt_in(self):
        self.assertNotIn('--disable-sandbox', w.swift_args('test'))
        with patch.dict(os.environ, {'AGENT_MONITOR_SWIFTPM_DISABLE_SANDBOX': '1'}):
            args = w.swift_args('test')
        self.assertIn('--disable-sandbox', args)
        for option in ['--cache-path', '--config-path', '--security-path', '--manifest-cache', '--scratch-path']:
            self.assertIn(option, args)

class HelpTests(unittest.TestCase):
    def test_absolute_launchers_help_from_another_directory(self):
        root = SOURCE.parent.parent
        with tempfile.TemporaryDirectory() as temporary:
            for name in ['start.sh', 'start.command', 'scripts/verify-app.sh', 'scripts/package-app.sh']:
                result = subprocess.run([str(root / name), '--help'], cwd=temporary, capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn('Usage:', result.stdout)

if __name__ == '__main__':
    unittest.main()
