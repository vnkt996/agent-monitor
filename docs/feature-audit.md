# Feature audit

Baseline: 0.13.1 build 1; bundle `com.saivenkat.agentmonitor`. Implementation in progress; no runtime certification.

Spec SHA-256: `57a8fa1c088f80de93e4e6f6c71d435013c2646c8e4a9ff49261dc0ea8afafea`. Initial verification preceded Git initialization; the user subsequently pushed commit `ff73430` to `vnkt996/agent-monitor`.

## Functional requirements

| Requirement | Implementation | Automated evidence | Runtime evidence |
| --- | --- | --- | --- |
| FR-001 Process discovery | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-002 Agent metadata | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-003 Terminal metadata fallback | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-004 Display title | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-005 Session details | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-006 Model and effort overrides | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-007 Status model | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-008 Most-recently-used ordering | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-009 Focus behavior | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-010 Fork behavior | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-011 Close behavior | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-012 Cache estimate | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-013 Overlay | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-014 Refresh configuration | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-015 Application icon consistency | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-016 Completion chime | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-017 Session board presentation | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-018 Search by current work | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-019 Folder organization and alternate views | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-020 Visual selection and bulk grouping | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |
| FR-021 Codex in VS Code Remote SSH | Not implemented | Suite passes; detailed coverage still pending | Not run |
| FR-022 Ask about chats and update display details | Not implemented | Suite passes; detailed coverage still pending | Not run |
| FR-023 One-command update and startup | Scripts implemented; 25 workflow fixtures pass | Suite passes; detailed coverage still pending | Not run |
| FR-024 Recently closed chats | Implemented in part; acceptance pending | Suite passes; detailed coverage still pending | Not run |

| FR-025 Browse side chats | Provider/receipt relationships and single-choice picker implemented | SessionSideChatsTests + CodexSideChatTests: 11 tests pass | Focus/picker smoke pending |

## Acceptance criterion traceability

| Criterion | Automated coverage | Manual integration | Result |
| --- | --- | --- | --- |
| AC-001 Discovery correctness | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-002 Terminal-derived title | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-003 Stable recency | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-004 Persistent recency | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-005 Title editing | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-006 Model/effort editing | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-007 Precise focus | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-008 Safe fork | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-009 Safe close | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-010 Honest cache display | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-011 Overlay close behavior | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-012 Configurable refresh | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-013 Completion chime | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-014 Expired cache color | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-015 Provider-generated title | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-016 Independent title editing | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-017 Exact Codex metadata matching | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-018 Provider rename refresh | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-019 Session board filtering | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-020 Session board appearance | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-021 Stable activity counts | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-022 Attention requires newly observed work | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-023 Overrides and recency survive metadata changes | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-024 Provider titles and work summaries | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-025 Find an agent by its work | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-026 Organize chats and inherit folders on fork | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-027 Alternate date and directory views | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-028 Select and group chats visually | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-029 Monitor explicitly configured SSH hosts | Not implemented | Required per SPEC.md | Not verified |
| AC-030 Remote failure and configuration lifecycle | Not implemented | Required per SPEC.md | Not verified |
| AC-031 Ask and preview display updates | Not implemented | Required per SPEC.md | Not verified |
| AC-032 Assistant validation and isolation | Not implemented | Required per SPEC.md | Not verified |
| AC-033 Resize and restore the overlay | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-034 Update, verify, and launch from one command | 25 workflow fixtures pass; real workflow pending | Required per SPEC.md | Not verified |
| AC-035 Accurate Claude model labels | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |
| AC-036 Recently closed folder view | Focused tests present; suite passes (see Xcode follow-up) | Required per SPEC.md | Not verified |

| AC-037 Side chats/central lookup | Side-chat + attached metadata + lookup tests: 28 pass | Direct creation, picker/focus, badges, clarification and history reveal checks pending | Partially verified |

## Environment and evidence

- 2026-12-12, macOS arm64, Swift 6.1.2, Command Line Tools; full Xcode is not installed.
- App compilation/linking passed with workspace-local caches and SwiftPM nested sandbox disabled, under the unchanged outer sandbox. Build log: `.build/local-build.log`.
- Full verifier invoked with `AGENT_MONITOR_SWIFTPM_DISABLE_SANDBOX=1 ./scripts/verify-app.sh`. Source/plist/configuration checks and 25 packaging/startup fixture tests passed. XCTest stopped at `no such module 'XCTest'`; packaging/signature/version stages did not run. Stage evidence is in `.build/verification/20261212T203615Z-28272/` (and subsequent runs if recorded).
- 56 XCTest test methods have been written across 15 suites. They have **not executed**, and compiler failure at the XCTest import does not establish whether all test bodies type-check or pass.
- Infrastructure agent separately compiled and executed a standalone command-runner harness (`.build/runner-smoke.swift`), checking cwd, locale, literal argv, delayed response with held stdin, timeout, output cap, and cancellation. This is limited runtime evidence for the runner, not a passing XCTest suite.
- A second infrastructure standalone executable smoke harness (`.build/infrastructure-smoke.swift`) passed parser/model/header/context-throttle/completion-baseline assertions with fake transport; this does not certify live providers.
- Actual `ps` enumeration is denied in this execution sandbox. Real discovery/Automation/focus/fork/close/device reset have not been certified. No packaged app has been launched for UI acceptance.
- Git/upstream connection subsequently verified: `main` tracks `origin/main` at `ff73430`, with zero commits ahead/behind in the local remote-tracking state. No remote fetch/pull, real signing, Finder startup, SSH hosts, or Codex assistant requests have been exercised. No app publication/release occurred.

## Xcode follow-up — 2026-12-12

- Xcode 27.2 (27B52) / Swift 6.4.2 installed; system developer selection remains `/Library/Developer/CommandLineTools`.
- Ran `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer AGENT_MONITOR_SWIFTPM_DISABLE_SANDBOX=1 ./scripts/verify-app.sh` against commit `ff73430` plus documentation changes. Evidence: `.build/verification/20261212T210330Z-3708/`.
- Source checks, **25 workflow fixture tests**, and **56 XCTest tests** passed with zero failures. This supersedes the earlier missing-XCTest blocker and unexecuted-test status; assertions now execute successfully. It does not imply every acceptance criterion is covered or missing features exist.
- Release packaging failed in this execution sandbox: `GenerateDSYMFile` / Xcode `dsymutil` returned `Operation not permitted`. No direct compiler fallback was attempted because this is not the allowed PlatformPath failure. No newly signed bundle was installed; signature/version stages were not reached.
- Select full Xcode and rerun `./start.sh` or `./scripts/verify-app.sh` from a normal macOS terminal to verify release packaging/signature. Live UI/terminal/SSH/model checks remain unverified.

## Remaining implementation and verification

- T12–T13/T18 remote collector/SSH polling/configuration UI are unimplemented. Remote types/URLs/controller guards alone do not satisfy FR-021.
- T19–T21 Codex-backed assistant/proposal Apply/Undo/isolation are unimplemented. The current top field provides local context search/summaries and selectable matches only; it makes no model call.
- Local acceptance details remain: automatic initial height/resize-screen lifecycle, path hover animation, animated activity dots, complete selection continuity through metadata gaps, empty-folder/filter edge cases, full title-selection/edit gesture behavior, and live terminal reset/error behavior.
- Source/task context sanitization and provider protocol compatibility require installed-version integration checks; task-context cache tests and all other XCTest assertions are blocked, not certified.
- Install/select full Xcode, run the complete verifier, resolve failures, then perform all relevant AC manual checks on the packaged version. Record actual version/build/date/commit or source fingerprint; do not promote this checkpoint to a release merely because it compiles.

## Chat organization and lookup follow-up — 2026-12-12

- New folder is a direct creation button; folder header menus retain rename/subfolder/remove actions. Recently closed no longer contains a search field.
- Side chat chooser links existing sessions to main sessions. `sessionLinks` persists verified identities only, validates atomic batches/cycles, and leaves agent state/folders/MRU untouched. Associated children expand under activated main cards; filtered-out parents do not prevent matching child discovery.
- Main lookup includes live and saved recently closed metadata, lifecycle badges, accessible complete candidate lists, clarification followups, and stale identity validation. Closed match selection reveals history without resuming it. Selected bulk scope restricts lookup to selected live rows. The lookup is local and deterministic; Codex-backed free-form answers/display proposals remain unimplemented.
- **81 XCTest tests passed**, zero failures, under Xcode 27.2/Swift 6.4.2. This includes 8 SessionLinksTests and 17 ChatFinderTests. Final suite log: `.build/chat-improvements-tests.log`.
- Complete verifier run `.build/verification/20261212T211303Z-5284/` passed source checks, 25 workflow fixtures, and the then-present 64 tests; release packaging again failed on sandbox-denied dsymutil. The final 81-test run covers subsequent lookup tests and final UI compilation. Packaging/signature and real UI acceptance remain unverified; no app was launched or sessions signalled by these tests.

## Side-chat correction and header simplification — 2026-12-12

- Supersedes manual SessionLinks behavior and its evidence above. Side chats is now a named button opening a single-choice list; picking an entry calls the normal identity-validating terminal activation. No manual link/unlink workflow or persisted association key remains.
- Exact Codex provider `parentThreadId`/`forkedFromId` metadata is decoded from the installed app-server schema. Validated monitor-created fork receipts also identify child terminals. Unknown relationships, unrelated same-directory sessions, and background agents without independently discovered TTYs are not guessed. This limits available candidates when providers do not expose relationships (including unsupported Claude parent metadata).
- Removed the lower live search field; main lookup remains. Moved Select to the masthead. Explicit top inset reduced from 34 to 4 points, preserving native close-button clearance. Visual measurement/gesture checks on the live app remain pending.
- Final suite: **79 XCTest tests passed**, zero failures, including 6 SessionSideChatsTests and 17 ChatFinderTests; `.build/side-chats-tests.log`. Eight superseded manual-link tests were removed. No model requests, terminal activations, or signals were performed by tests.
- Packaging remains subject to the previously recorded sandbox dsymutil failure; no new app launch/publication occurred.

## Native attached conversations and toolbar correction — 2026-12-12

- The screenshot's side chat shares the main TUI process and is not a separate terminal/subagent. Codex records this through local threads.attached_thread_parent_id, not app-server parentThreadId or the generic attachment table (empty in the inspected installation). This supersedes the separate-terminal-only limitation recorded above.
- On explicit Side chats lookup, CodexSideChatLoader performs a read-only SQLite metadata query limited by time/output/row count. It returns ID/owner/name/cwd only; no transcripts, environments, authentication data, or model prompts. Unsupported schema/unavailable metadata differ from a genuine empty result. Exact owner confirmation is required when the process has only a heuristic match; global identity is not upgraded.
- Actual read-only smoke detection and owner/directory revalidation **passed**, finding the screenshot's Check Claude compatibility attached chat. No terminal was opened and no running conversation was modified by this check.
- Selection offers Go to terminal for an already discovered live exact session; attached-only selection revalidates parent/process/relationship/directory and safely runs codex resume with its exact ID in a new terminal. The installed CLI has no supported focus-existing-native-pane operation. This explicit fallback is described in the picker. Real resume/navigation remains a manual acceptance check.
- Select/Done and New folder now use BoardToolbarAction compact plain icon buttons with hover state, tooltips and accessibility labels, replacing the inconsistent default rectangular controls. New folder still opens its editor directly.
- **84 XCTest tests passed**, zero failures; log `.build/attached-side-chats-tests.log`. 25 workflow fixture tests pass. Packaging and final UI acceptance remain distinct; the user's screenshot shows a successful prior normal-terminal packaged verification, while this session previously hit sandbox dsymutil restrictions.

## Inline card and native-pane navigation gap — 2026-12-12

- Side chats is no longer modal: InlineSideChatCard highlights and narrows main details left, embeds a scrollable candidate list on the right inside the same rounded card, and supports collapse. Opening/collapse changes presentation only; selection mode closes the inline card. Replaced main snapshots close/reject stale panels.
- Removed exact side-thread resume/new-terminal launch from attached selection. Revalidate relationship and main snapshot, then activate the existing owning main terminal. An inline message explicitly requires manual selection of the named native side tab. No prompt or guessed key sequence is injected.
- **Automatic selection of the requested native pane remains unimplemented**, so AC-037 is only partially verified. Installed Codex CLI0.177.3 and app-server request schema expose no exact-pane focus command. Version-matched private TUI navigation: https://github.com/openai/codex/blob/rust-v0.177.3/codex-rs/tui/src/app/side_focus.rs#L117 . A generic focus-right shortcut cannot guarantee a particular side-thread UUID.
- **86 XCTest tests passed**, zero failures; `.build/inline-side-chats-tests.log`. Two new injected-navigation regressions assert that attached selection focuses the main process and rejects a replaced main before lookup/focus. Tests do not activate terminals or contact models. Live inline layout/terminal UX still needs manual smoke checks; package verification is separate.
