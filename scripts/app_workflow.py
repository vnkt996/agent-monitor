#!/usr/bin/env python3
"""Local build/start workflow. Never changes trust, grants, or Git configuration."""
from __future__ import annotations
import argparse
import contextlib
import hashlib
import json
import os
from pathlib import Path
import platform
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parent.parent
ENV = dict(os.environ, GIT_PAGER='cat', PAGER='cat', GIT_EDITOR='true', GIT_MERGE_AUTOEDIT='no',
           CLANG_MODULE_CACHE_PATH=str(ROOT / '.build/clang'),
           SWIFTPM_MODULECACHE_OVERRIDE=str(ROOT / '.build/clang'))
BUILD = ROOT / '.build'
APP = ROOT / 'dist' / 'Agent Monitor.app'

class WorkflowError(Exception):
    pass

def tool(name):
    return os.environ.get('AGENT_MONITOR_' + name.upper(), name)

def run(args, *, check=True, cwd=ROOT, log=None):
    result = subprocess.run([str(x) for x in args], cwd=cwd, env=ENV,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if log:
        Path(log).write_text(result.stdout)
    if result.stdout:
        print(result.stdout, end='', flush=True)
    if check and result.returncode:
        raise WorkflowError(f'{args[0]} failed (exit {result.returncode}).' + (f' See {log}.' if log else ''))
    return result

def configuration():
    source = (ROOT / 'Sources/AgentMonitor/AppConfiguration.swift').read_text()
    values = {}
    for key in ('bundleIdentifier', 'version', 'build'):
        match = re.search(r'static let ' + key + r'\s*=\s*"([^"]+)"', source)
        if not match:
            raise WorkflowError(f'Missing AppConfiguration.{key}')
        values[key] = match.group(1)
    info = plistlib.loads((ROOT / 'Resources/Info.plist').read_bytes())
    for key, plistkey in [('bundleIdentifier', 'CFBundleIdentifier'), ('version', 'CFBundleShortVersionString'), ('build', 'CFBundleVersion')]:
        if values[key] != info.get(plistkey):
            raise WorkflowError(f'Info.plist {plistkey} disagrees with AppConfiguration.{key}')
    return values

def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()

def sign_identity():
    result = run([tool('security'), 'find-identity', '-v', '-p', 'codesigning'], check=False)
    identities = re.findall(r'\b([A-Fa-f0-9]{40})\s+"([^"]+)"', result.stdout) if result.returncode == 0 else []
    saved = BUILD / 'signing-identity'
    explicit = os.environ.get('AGENT_MONITOR_SIGN_IDENTITY')
    selected = explicit if explicit is not None else (saved.read_text().strip() if saved.exists() else None)
    if selected is not None:
        matches = [(sha.upper(), name) for sha, name in identities if sha.upper() == selected.upper() or name == selected]
        if len(matches) != 1:
            raise WorkflowError('Selected/saved signing certificate is missing or ambiguous. Set AGENT_MONITOR_SIGN_IDENTITY to a valid certificate SHA-1; no identity was changed.')
        return matches[0][0]
    matches = [(sha.upper(), name) for sha, name in identities if name == 'Agent Monitor Local']
    if len(matches) > 1:
        raise WorkflowError('Multiple Agent Monitor Local certificates exist. Select a certificate SHA-1 explicitly.')
    if matches:
        return matches[0][0]
    print('Using ad-hoc signing: macOS Automation/folder permission prompts can return after code updates. Configure a reusable certificate to preserve signing identity.')
    return '-'

def swift_args(command, configuration_name=None):
    args = [tool('swift'), command, '--cache-path', str(BUILD / 'cache'),
            '--config-path', str(BUILD / 'config'), '--security-path', str(BUILD / 'security'),
            '--manifest-cache', 'local', '--scratch-path', str(BUILD / 'swift')]
    if os.environ.get('AGENT_MONITOR_SWIFTPM_DISABLE_SANDBOX') == '1':
        args.append('--disable-sandbox')
    if configuration_name:
        args += ['-c', configuration_name]
    return args

def package(logdir=None):
    config = configuration()
    BUILD.mkdir(exist_ok=True)
    identity = sign_identity()  # Fail before building if a configured certificate is unavailable.
    build_log = (Path(logdir) if logdir else BUILD) / 'release-build.log'
    result = run(swift_args('build', 'release'), check=False, log=build_log)
    if result.returncode:
        if 'PlatformPath' not in result.stdout or not re.search(r'SDK|sdk', result.stdout):
            raise WorkflowError(f'Release build failed; previous bundle preserved. See {build_log}.')
        print('SwiftPM PlatformPath SDK lookup failed; using the documented direct compiler fallback.')
        sdk = run([tool('xcrun'), '--sdk', 'macosx', '--show-sdk-path']).stdout.strip()
        binary = BUILD / 'fallback' / 'AgentMonitor'
        binary.parent.mkdir(parents=True, exist_ok=True)
        sources = sorted((ROOT / 'Sources/AgentMonitor').glob('*.swift'))
        run([tool('xcrun'), 'swiftc', '-O', '-sdk', sdk, '-target', platform.machine() + '-apple-macosx13.0', '-o', binary, *sources], log=(Path(logdir) if logdir else BUILD) / 'fallback-build.log')
    else:
        output = run(swift_args('build', 'release') + ['--show-bin-path']).stdout.strip().splitlines()
        if not output:
            raise WorkflowError('SwiftPM did not report its binary directory.')
        binary = Path(output[-1]) / 'AgentMonitor'
    if not binary.is_file():
        raise WorkflowError('Build produced no AgentMonitor executable; previous app preserved.')
    resource_hash = hashlib.sha256()
    for path in sorted((ROOT / 'Resources').rglob('*')):
        if path.is_file():
            resource_hash.update(str(path.relative_to(ROOT / 'Resources')).encode())
            resource_hash.update(path.read_bytes())
    state = {'executable': digest(binary), 'plist': digest(ROOT / 'Resources/Info.plist'),
             'resources': resource_hash.hexdigest(), 'identity': identity}
    state_path = BUILD / 'package-state.json'
    previous = {}
    try:
        previous = json.loads(state_path.read_text())
    except (OSError, ValueError):
        pass
    packaged_binary = APP / 'Contents/MacOS/AgentMonitor'
    if previous.get('inputs') == state and (APP / 'Contents/Info.plist').is_file() and packaged_binary.is_file() and digest(packaged_binary) == previous.get('packagedExecutable') and digest(APP / 'Contents/Info.plist') == state['plist']:
        if run([tool('codesign'), '--verify', '--deep', '--strict', APP], check=False).returncode == 0:
            print(f'Reusing unchanged verified bundle: {APP}')
            if identity != '-':
                (BUILD / 'signing-identity').write_text(identity + '\n')
            return APP
    APP.parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='.stage-', dir=APP.parent) as temporary:
        staged = Path(temporary) / APP.name
        (staged / 'Contents/MacOS').mkdir(parents=True)
        shutil.copy2(binary, staged / 'Contents/MacOS/AgentMonitor')
        shutil.copy2(ROOT / 'Resources/Info.plist', staged / 'Contents/Info.plist')
        (staged / 'Contents/Resources').mkdir()
        for path in (ROOT / 'Resources').iterdir():
            if path.name != 'Info.plist':
                target = staged / 'Contents/Resources' / path.name
                shutil.copytree(path, target) if path.is_dir() else shutil.copy2(path, target)
        run([tool('codesign'), '--force', '--options', 'runtime', '--sign', identity, staged])
        run([tool('codesign'), '--verify', '--deep', '--strict', staged])
        validate_bundle(staged, config)
        packaged_hash = digest(staged / 'Contents/MacOS/AgentMonitor')
        backup = Path(temporary) / 'previous.app'
        if APP.exists():
            APP.rename(backup)
        try:
            staged.rename(APP)
        except BaseException:
            if backup.exists():
                backup.rename(APP)
            raise
        state_path.write_text(json.dumps({'inputs': state, 'packagedExecutable': packaged_hash}, indent=2) + '\n')
        if identity != '-':
            (BUILD / 'signing-identity').write_text(identity + '\n')
    print(f'Packaged {APP} v{config["version"]} ({config["build"]})')
    return APP

def validate_bundle(app, config):
    info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
    if (info.get('CFBundleIdentifier'), info.get('CFBundleShortVersionString'), info.get('CFBundleVersion')) != (config['bundleIdentifier'], config['version'], config['build']):
        raise WorkflowError('Packaged bundle identity/version/build is incorrect.')
    if not os.access(app / 'Contents/MacOS/AgentMonitor', os.X_OK):
        raise WorkflowError('Packaged executable is not executable.')

def source_checks():
    excluded = {'.build', '.git', '.swiftpm', 'dist'}
    for directory, dirs, files in os.walk(ROOT):
        dirs[:] = [d for d in dirs if d not in excluded]
        for name in files:
            path = Path(directory) / name
            if path.suffix in {'.swift', '.sh', '.command', '.py', '.md', '.plist'}:
                for index, line in enumerate(path.read_text().splitlines(), 1):
                    if line.rstrip() != line:
                        raise WorkflowError(f'Trailing whitespace: {path.relative_to(ROOT)}:{index}')
    configuration()
    run(['/usr/bin/plutil', '-lint', ROOT / 'Resources/Info.plist'])
    for path in [ROOT / 'start.sh', ROOT / 'start.command', *sorted((ROOT / 'scripts').glob('*.sh'))]:
        run(['/bin/bash', '-n', path])

def verify():
    run_id = datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%SZ') + '-' + str(os.getpid())
    logs = BUILD / 'verification' / run_id
    logs.mkdir(parents=True)
    fingerprint = hashlib.sha256()
    for path in [ROOT / 'Package.swift', *sorted((ROOT / 'Sources').rglob('*.swift')), *sorted((ROOT / 'Resources').rglob('*'))]:
        if path.is_file():
            fingerprint.update(str(path.relative_to(ROOT)).encode())
            fingerprint.update(path.read_bytes())
    metadata = {'utc': run_id, 'configuration': configuration(), 'root': str(ROOT),
                'sourceFingerprint': fingerprint.hexdigest(), 'stages': {}}
    git = run([tool('git'), 'rev-parse', 'HEAD'], check=False)
    metadata['commit'] = git.stdout.strip() if git.returncode == 0 else 'unavailable: directory is not a Git checkout'
    status = run([tool('git'), '--no-pager', 'status', '--short'], check=False)
    metadata['workingTree'] = status.stdout if status.returncode == 0 else 'unavailable'
    metadata['swift'] = run([tool('swift'), '--version']).stdout
    record = logs / 'result.json'
    def stage(name, action):
        metadata['stages'][name] = 'running'
        record.write_text(json.dumps(metadata, indent=2) + '\n')
        try:
            with (logs / (name.replace(' ', '-') + '.log')).open('w') as stage_log:
                class Tee:
                    def write(self, value):
                        sys.__stdout__.write(value)
                        stage_log.write(value)
                    def flush(self):
                        sys.__stdout__.flush()
                        stage_log.flush()
                with contextlib.redirect_stdout(Tee()):
                    action()
        except BaseException as error:
            metadata['stages'][name] = 'failed: ' + str(error)
            record.write_text(json.dumps(metadata, indent=2) + '\n')
            raise
        metadata['stages'][name] = 'passed'
        record.write_text(json.dumps(metadata, indent=2) + '\n')
    stage('source checks', source_checks)
    stage('workflow fixtures', lambda: run([sys.executable, ROOT / 'scripts/tests/test_workflow.py'], log=logs / 'workflow-tests.log'))
    stage('XCTest', lambda: run(swift_args('test'), log=logs / 'tests.log'))
    stage('package', lambda: package(logs))
    stage('signature', lambda: run([tool('codesign'), '--verify', '--deep', '--strict', APP], log=logs / 'signature.log'))
    stage('bundle version', lambda: validate_bundle(APP, configuration()))
    print(f'Verification passed. Evidence: {logs}')
    return logs

def process_ids():
    result = run([tool('pgrep'), '-u', str(os.getuid()), '-x', 'AgentMonitor'], check=False)
    if result.returncode == 1:
        return []
    if result.returncode != 0 or not result.stdout.strip() or not all(x.isdigit() for x in result.stdout.split()):
        raise WorkflowError('Unable to inspect Agent Monitor processes. Quit it from its menu and rerun.')
    return result.stdout.split()

def start():
    if run([tool('git'), 'rev-parse', '--is-inside-work-tree'], check=False).returncode:
        raise WorkflowError('Startup requires a Git checkout with an upstream; use scripts/verify-app.sh for a local build.')
    upstream = run([tool('git'), 'rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{u}'], check=False)
    if upstream.returncode or not upstream.stdout.strip():
        raise WorkflowError('Current branch has no configured upstream. Configure it before using start.sh.')
    run([tool('git'), '-c', 'core.pager=cat', '-c', 'core.editor=true', 'pull', '--ff-only'])
    run([ROOT / 'scripts/verify-app.sh'])
    if process_ids():
        bundle = configuration()['bundleIdentifier']
        result = run([tool('osascript'), '-e', f'tell application id "{bundle}" to quit'], check=False)
        if result.returncode:
            raise WorkflowError('Agent Monitor did not quit. Quit it from its menu and rerun; no new app was opened.')
        deadline = time.monotonic() + 15
        while process_ids():
            if time.monotonic() >= deadline:
                raise WorkflowError('Agent Monitor is still running. Quit it from its menu and rerun; no process was force-killed.')
            time.sleep(.2)
    run([tool('open'), '-n', APP])

def main():
    parser = argparse.ArgumentParser(description='Agent Monitor local workflow; no publishing or permission changes.')
    parser.add_argument('operation', choices=['package', 'verify', 'start'])
    args = parser.parse_args()
    try:
        if args.operation == 'package':
            package()
        elif args.operation == 'verify':
            verify()
        else:
            start()
    except (WorkflowError, OSError, ValueError) as error:
        print('Error: ' + str(error), file=sys.stderr)
        return 1
    return 0

if __name__ == '__main__':
    sys.exit(main())
