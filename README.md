# Agent Monitor

Agent Monitor is a native macOS menu-bar app for finding and returning to local **Codex CLI** and **Claude Code** sessions. It shows task names, work summaries, projects, models, activity, and recently closed chats in a floating desktop board.

Implementation is in progress. Native side-chat discovery works for the inspected Codex metadata format, but automatically selecting an exact side pane inside Codex is not implemented. SSH monitoring and a Codex-powered assistant are also planned, not available features. See [current verification evidence](docs/feature-audit.md), [the specification](SPEC.md), and [the task plan](TASKS.md).

## Install and start from source

You need:

- macOS 13 or later.
- Full Xcode, opened once to complete its initial setup, plus Python 3 and Git.
- Codex CLI and/or Claude Code installed separately. Start their interactive sessions in a terminal; Agent Monitor does not install or sign you into either provider.
- Access to this GitHub repository and a working Git authentication method.

Select full Xcode once if your developer tools still point to Command Line Tools:

```bash
sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
xcodebuild -version
```

Clone and launch:

```bash
git clone git@github.com:vnkt996/agent-monitor.git
cd agent-monitor
./start.sh
```

For an existing checkout, run `./start.sh` from its directory. You can also double-click `start.command` in Finder. Startup updates from the branch's configured upstream, verifies/tests/packages the app, then restarts only Agent Monitor. A failure stops the workflow; your monitored agent sessions keep running.

Once a bundle has been built successfully, open `dist/Agent Monitor.app` directly or drag it into Applications for normal use. Quit an older running monitor first. Users opening an already built app do not need Xcode or Git, but they still need their provider CLIs. There is no published notarized installer yet.

## Open, hide, and resize the board

Click the waveform icon in the macOS menu bar to show the board and its compact menu. The menu has **Auto-refresh** (1–60 seconds, default 2) and **Quit**.

The red window close button hides the board without quitting. Drag the window to move it; drag an edge or corner to resize it. The last position and manually chosen size are saved. Chat content scrolls inside the window.

## Find a chat

Use the single lookup box at the top. It searches available names, projects, displayed metadata, and bounded task context on this Mac. It does not call a model or retrieve full transcripts.

Examples:

- `find chats about DRQS`
- `export approval`
- `closed Codex`

Matches are labeled **Live** or **Recently closed**. If several match, the board lists the alternatives and asks for a project, task, provider, or host to narrow them. Your next answer filters those candidates. **New question** resets that conversation so you can search the full collection again.

Choose a live match to activate its session. Choose a recently closed match to reveal its history entry; resuming it requires a separate **Resume** click. Nothing opens automatically just because a match was returned. If you have bulk-selected cards, lookup is limited to those selected live chats.

Lookup is deterministic word/substring matching, not a general-purpose AI assistant. Claude matches use available names/metadata/terminal task headers; Codex can also supply sanitized recent/original user requests when its exact identity is known.

## Read and open session cards

Each card shows its title, available work summary, project path, model/effort, terminal, and status. Click the card outside its title/action controls to return to its terminal.

| Status | Meaning |
| --- | --- |
| Ready | Available for interaction |
| In progress | Provider reports work, or stabilized process evidence indicates activity |
| Needs input | Provider requests approval or input |
| Review requested | Newly observed work completed and awaits your review |
| Disconnected | Last-known remote state; reserved for the planned remote integration |

**All**, **Attention**, and **Working** filter the live collection. Attention includes Needs input and Review requested. Counts describe all live chats, independently of the selected grouping.

Only iTerm2 and Terminal support exact terminal-session focus. VS Code, IntelliJ, Warp, and Ghostty fall back to activating their application. macOS may request Automation permission for reading/focusing terminals. If denied, enable Agent Monitor for the relevant terminal under System Settings → Privacy & Security → Automation. Discovery should continue with reduced terminal details when Automation is unavailable.

`Cache ~M:SS` is a five-minute activity-based estimate, not a provider expiry guarantee. `Cache cold` means that estimate expired; `Cache unknown` means there is insufficient evidence.

## Change display labels

- Double-click the title to edit its local name. Return or loss of focus saves, Escape cancels, and an empty name restores automatic naming.
- Right-click a card and choose **Edit Model & Effort…** to change the displayed labels. **Use Detected** clears those overrides.

These are Agent Monitor preferences only: they do not rename the provider conversation or change the agent's actual model/effort. Display labels persist across restarts when their session identity can be matched.

## Organize chats

Hover over the masthead icons to see their tooltips:

- **Folder with a plus:** New folder. Opens the name editor directly; a path such as `Work/Exports` creates nested virtual folders.
- **Checkmark circle:** Select chats. Cards become checkable without opening their terminals. Select all applies to the visible status-filtered results. **Group selected** opens a chooser to move them to an existing/new folder or Unfiled. The active selection control becomes an **×** to finish selection.

Folder headers have an action menu for creating subfolders, renaming, and confirmed removal. Folders organize the board only; they do not move files or terminate agents.

| View | What it shows |
| --- | --- |
| Recent | Most recently activated chats first |
| Folders | Nested virtual folders; use the chevrons to collapse them |
| Started | Chats grouped by their start date |
| Last used | Chats grouped by actual access; untouched chats show Not accessed yet |
| Projects | Chats grouped by their full working-directory path |
| Recently closed | Observed closures grouped by folder or project |

## Use side chats

Click **Side chats** on a card. That card becomes highlighted and compact on the left, with available side chats in a scrollable list on the right **inside the same card**. Use the collapse icon to restore the normal card.

Codex attached conversations are discovered from bounded, read-only local metadata; a separate agent process or terminal is not required. If a daemon-backed terminal cannot expose a verified main-conversation identity, confirm the displayed main conversation before loading its attached chats. Missing permissions/schema support are shown as errors rather than an empty list.

- An already discovered related terminal session offers **Go to terminal**.
- An attached Codex conversation offers **Go to main terminal**. It validates the relationship and focuses the existing owner terminal. **You must still select the named Codex side tab manually.** Exact native-pane switching requires a Codex integration bridge and is not implemented. The app does not open a new terminal or send a prompt for this action.

Claude attached-pane discovery is not implemented; related sessions can appear when reliable provider/fork evidence is available. Sharing a directory alone is never treated as a relationship.

## Fork, close, and resume

- The branch icon forks a local session into a new terminal, using provider-specific commands. This starts a new fork; it is different from browsing Side chats.
- The trailing **×** asks for confirmation, then sends SIGTERM only to the selected agent process. Its terminal remains open. Cancel leaves it unchanged.
- Recently closed records exits after two successful source observations confirm absence. It keeps at most 200 entries for 30 elapsed days; it does not import provider archives or exits that happened while the monitor was stopped.
- **Resume** opens an identified closed chat by its exact provider ID in its saved directory. Missing identity/directory makes exact resume unavailable. **Copy command** copies its exact resume command when available.

There is no separate search field in Recently closed; use the top lookup to find history entries. History stores minimal display metadata, not request history or work summaries.

## Troubleshooting

| Problem | What to check |
| --- | --- |
| No chats appear | Start an interactive Codex/Claude session with a terminal TTY. Desktop helpers/app-server/MCP processes are excluded. Check that the provider executable is available. |
| Terminal details or focus are unavailable | Check macOS Automation permission and the terminal-host limitations above. |
| Side chats are missing | Confirm the correct main conversation when prompted. Native attached lookup currently supports the inspected Codex database schema, not Claude panes or arbitrary same-folder sessions. |
| A lookup follow-up finds nothing | Try another keyword or use New question to reset the candidate list. |
| `no such module 'XCTest'` | Select full Xcode, not `/Library/Developer/CommandLineTools`, then rerun verification. |
| Startup cannot pull | Check Git authentication, the branch's upstream, divergence, and local edits. The launcher never resets/stashes your work. |
| Packaging fails with `Operation not permitted` | Run from a normal macOS terminal. The agent execution sandbox can block Xcode's debug-symbol tool. |
| Permission prompts return after updates | Ad-hoc signing can cause this; see the reusable signing identity setup below. |

## Project identity and limitations

Bundle identifier: `com.saivenkat.agentmonitor`. Version/build come from `Sources/AgentMonitor/AppConfiguration.swift`; packaging verifies agreement with `Resources/Info.plist`. This is a new preference store with no legacy migration. Distribution channel is undecided; these workflows do not publish or notarize the app.

The latest local suite passes 86 XCTest tests and 25 workflow fixtures; runtime UI/terminal checks and missing features are tracked separately in [the audit](docs/feature-audit.md). A passing suite is not a claim that every specification criterion or supported terminal/provider version has passed live testing.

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
