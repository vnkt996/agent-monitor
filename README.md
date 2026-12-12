# Agent Monitor

A native macOS 13+ menu-bar board for local Codex/Claude sessions. The intended full product also includes explicitly configured Codex SSH hosts and an opt-in Codex assistant. Implementation is in progress against [SPEC.md](SPEC.md); see [TASKS.md](TASKS.md) for ownership/dependencies and [the visual reference](docs/design/board-reference.png).

Permanent bundle identifier: `com.saivenkat.agentmonitor`. Version/build come from `Sources/AgentMonitor/AppConfiguration.swift`; packaging checks `Resources/Info.plist` agrees. This is a new preference store with no legacy migration. Distribution channel is undecided; these workflows build locally and do not publish or notarize an application.

## Current implementation checkpoint

The initial local implementation includes process/provider/terminal discovery adapters, status and MRU policies, display overrides, focus/fork/confirmed close controllers, the native resizable board, virtual folders/bulk grouping/date/project views, observed closed history/exact resume, and local context search. UI and terminal integration are not runtime-certified. Remote SSH monitoring and Codex-backed assistant Apply/Undo are not implemented yet. Some continuity/gesture/geometry acceptance details still require follow-up; see the audit rather than assuming full spec coverage.

The app compiles with Swift 6.1.2 in Swift 5 language mode. This machine lacks XCTest (Command Line Tools only); the complete verifier stops at that stage and does not package an app. Install/select a full Xcode toolchain to run the XCTest suite. Packaging/startup fixture checks run independently.

## Development and verification

Requires macOS 13+, Apple's Swift toolchain, full Xcode for XCTest, Python 3, and the normal macOS `codesign`, `security`, `plutil`, and `osascript` tools. Git with a configured upstream is additionally required for the update launcher. Provider CLIs and terminal Automation permission are needed for their respective integrations.

```bash
swift run AgentMonitor
./scripts/verify-app.sh
open "dist/Agent Monitor.app"
```

The verifier checks whitespace/plist/configuration consistency and shell syntax, runs fixture-based packaging/launcher tests, runs the complete XCTest suite, then builds/signs the release bundle and verifies its signature/version. Every failure stops later stages. It records the commit and working-tree state (or their absence), Swift version, source version/build, and results/logs in `.build/verification/<run>/`. It does not quit/relaunch an existing app or certify runtime UI/integrations.

SwiftPM uses caches inside `.build` so normal builds do not need writable global cache locations. In an execution environment that specifically prevents SwiftPM's nested sandbox, an explicit opt-in disables only SwiftPM's nested sandbox, leaving the calling environment's sandbox intact:

```bash
AGENT_MONITOR_SWIFTPM_DISABLE_SANDBOX=1 ./scripts/verify-app.sh
```

This cannot bypass missing SDKs, filesystem restrictions, blocked XCTest execution, or denied Automation. Compiler parsing/type checking alone is not a passing test suite. Record a blocked stage and rerun from a normal macOS terminal. Only the specific SwiftPM `PlatformPath` SDK lookup failure permits the packaging script's direct compiler fallback; any other build error stops. The fallback never replaces the verifier's XCTest requirement.

`./scripts/package-app.sh` performs only lower-level release packaging/signing; it does not run tests. Fixture tests can be run independently without builds, keychain changes, or app operations:

```bash
python3 scripts/tests/test_workflow.py
```

## Update and start

From a Git checkout whose current branch has an upstream:

```bash
./start.sh
```

Or double-click `start.command` in Finder. Both resolve their checkout location when called by absolute path from another directory. `--help` performs no update/build/application operations.

The launcher performs a fast-forward-only upstream pull with paging/editing disabled, runs the full verifier, then gracefully quits the old monitor and opens the exact verified bundle. Pull/test/build failure leaves the current monitor running; failed quit/process inspection prevents another launch. Quit the monitor using its menu if requested, then rerun. Nothing resets/stashes local changes, forces a merge, force-kills an application, or stops monitored Codex/Claude sessions. A directory without Git/upstream can still use the verifier for a local build; the update launcher will stop with instructions.

## Keeping permissions across updates

A reusable code-signing certificate keeps the app's signing identity stable across code updates. macOS controls all permission grants; identity continuity is not proof that existing Automation/folder grants will remain valid.

You can create a dedicated local certificate manually in Keychain Access using Certificate Assistant → Create a Certificate: name **Agent Monitor Local**, identity **Self Signed Root**, certificate type **Code Signing**. Choose and review certificate validity/trust yourself; no script creates certificates, changes trust, or resets privacy grants. This local certificate supports local use and is not a public distribution identity. Developer ID distribution/notarization can be selected later when the release channel is decided.

List available valid signing identities:

```bash
security find-identity -v -p codesigning
```

To choose an existing identity explicitly, use its unambiguous SHA-1 (recommended) or exact certificate name:

```bash
AGENT_MONITOR_SIGN_IDENTITY="<certificate SHA-1>" ./scripts/verify-app.sh
```

Selection order is explicit environment value, saved successful certificate SHA-1 in `.build/signing-identity`, one valid **Agent Monitor Local** certificate, then ad-hoc signing. An unavailable explicit/saved certificate or ambiguous name stops before building; it never silently switches identities. `.build` deletion removes the saved certificate choice, so use the environment value if it must survive build-directory cleanup.

Without a reusable identity, ad-hoc signing is supported and explains that permission prompts can return after executable updates. Packaging reuses an unchanged bundle only after input hashes, recorded packaged executable, and signature all validate. Changed builds are signed/verified in staging before the previous app is replaced; build/sign/staged verification failure preserves the previous app.

## Manual integration evidence

The feature audit must distinguish source checks, passing fixture/XCTest assertions, real signing, and actual application behavior. After complete verification, use the packaged version for terminal focus/fork/confirmed close/TTY restoration, light/dark board/resize/Spaces, explicitly configured Linux/macOS SSH, and explicit assistant/cancellation checks. Record the version, date, commit/source fingerprint, installed integration versions, result, and unavailable integrations.

For startup acceptance, run an absolute launcher path from another terminal directory, then exercise Finder `start.command`; verify the intended newly built process/version launches after the old monitor exits and monitored sessions remain unchanged. Real Git update/Finder, valid certificate use, and macOS permission continuity require the corresponding local environment and are not certified by the fake-command fixture tests.
