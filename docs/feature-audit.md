# Feature audit

Baseline: 0.13.1 build 1; bundle `com.saivenkat.agentmonitor`. Implementation in progress; no runtime certification.

Spec SHA-256: `acf20815e61e42f529ce17992ac9e3c638760e627d36f0419308aea41c8e4d8e`. No Git repository exists.

## Functional requirements

| Requirement | Implementation | Automated evidence | Runtime evidence |
| --- | --- | --- | --- |
| FR-001 Process discovery | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-002 Agent metadata | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-003 Terminal metadata fallback | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-004 Display title | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-005 Session details | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-006 Model and effort overrides | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-007 Status model | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-008 Most-recently-used ordering | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-009 Focus behavior | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-010 Fork behavior | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-011 Close behavior | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-012 Cache estimate | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-013 Overlay | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-014 Refresh configuration | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-015 Application icon consistency | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-016 Completion chime | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-017 Session board presentation | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-018 Search by current work | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-019 Folder organization and alternate views | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-020 Visual selection and bulk grouping | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |
| FR-021 Codex in VS Code Remote SSH | Not implemented | XCTest blocked (missing module) | Not run |
| FR-022 Ask about chats and update display details | Not implemented | XCTest blocked (missing module) | Not run |
| FR-023 One-command update and startup | Scripts implemented; 25 workflow fixtures pass | XCTest blocked (missing module) | Not run |
| FR-024 Recently closed chats | Implemented in part; acceptance pending | XCTest blocked (missing module) | Not run |

## Acceptance criterion traceability

| Criterion | Automated coverage | Manual integration | Result |
| --- | --- | --- | --- |
| AC-001 Discovery correctness | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-002 Terminal-derived title | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-003 Stable recency | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-004 Persistent recency | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-005 Title editing | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-006 Model/effort editing | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-007 Precise focus | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-008 Safe fork | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-009 Safe close | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-010 Honest cache display | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-011 Overlay close behavior | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-012 Configurable refresh | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-013 Completion chime | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-014 Expired cache color | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-015 Provider-generated title | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-016 Independent title editing | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-017 Exact Codex metadata matching | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-018 Provider rename refresh | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-019 Session board filtering | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-020 Session board appearance | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-021 Stable activity counts | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-022 Attention requires newly observed work | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-023 Overrides and recency survive metadata changes | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-024 Provider titles and work summaries | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-025 Find an agent by its work | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-026 Organize chats and inherit folders on fork | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-027 Alternate date and directory views | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-028 Select and group chats visually | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-029 Monitor explicitly configured SSH hosts | Not implemented | Required per SPEC.md | Not verified |
| AC-030 Remote failure and configuration lifecycle | Not implemented | Required per SPEC.md | Not verified |
| AC-031 Ask and preview display updates | Not implemented | Required per SPEC.md | Not verified |
| AC-032 Assistant validation and isolation | Not implemented | Required per SPEC.md | Not verified |
| AC-033 Resize and restore the overlay | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-034 Update, verify, and launch from one command | 25 workflow fixtures pass; real workflow pending | Required per SPEC.md | Not verified |
| AC-035 Accurate Claude model labels | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |
| AC-036 Recently closed folder view | Focused source coverage exists; XCTest blocked | Required per SPEC.md | Not verified |

## Environment and evidence

- 2026-12-12, macOS arm64, Swift 6.1.2, Command Line Tools; full Xcode is not installed.
- App compilation/linking passed with workspace-local caches and SwiftPM nested sandbox disabled, under the unchanged outer sandbox. Build log: `.build/local-build.log`.
- Full verifier invoked with `AGENT_MONITOR_SWIFTPM_DISABLE_SANDBOX=1 ./scripts/verify-app.sh`. Source/plist/configuration checks and 25 packaging/startup fixture tests passed. XCTest stopped at `no such module 'XCTest'`; packaging/signature/version stages did not run. Stage evidence is in `.build/verification/20261212T203615Z-28272/` (and subsequent runs if recorded).
- 56 XCTest test methods have been written across 15 suites. They have **not executed**, and compiler failure at the XCTest import does not establish whether all test bodies type-check or pass.
- Infrastructure agent separately compiled and executed a standalone command-runner harness (`.build/runner-smoke.swift`), checking cwd, locale, literal argv, delayed response with held stdin, timeout, output cap, and cancellation. This is limited runtime evidence for the runner, not a passing XCTest suite.
- A second infrastructure standalone executable smoke harness (`.build/infrastructure-smoke.swift`) passed parser/model/header/context-throttle/completion-baseline assertions with fake transport; this does not certify live providers.
- Actual `ps` enumeration is denied in this execution sandbox. Real discovery/Automation/focus/fork/close/device reset have not been certified. No packaged app has been launched for UI acceptance.
- No Git repository/upstream, real signing, Finder startup, SSH hosts, or Codex assistant requests have been exercised. No publication/release occurred.

## Remaining implementation and verification

- T12–T13/T18 remote collector/SSH polling/configuration UI are unimplemented. Remote types/URLs/controller guards alone do not satisfy FR-021.
- T19–T21 Codex-backed assistant/proposal Apply/Undo/isolation are unimplemented. The current top field provides local context search/summaries and selectable matches only; it makes no model call.
- Local acceptance details remain: automatic initial height/resize-screen lifecycle, path hover animation, animated activity dots, complete selection continuity through metadata gaps, empty-folder/filter edge cases, full title-selection/edit gesture behavior, and live terminal reset/error behavior.
- Source/task context sanitization and provider protocol compatibility require installed-version integration checks; task-context cache tests and all other XCTest assertions are blocked, not certified.
- Install/select full Xcode, run the complete verifier, resolve failures, then perform all relevant AC manual checks on the packaged version. Record actual version/build/date/commit or source fingerprint; do not promote this checkpoint to a release merely because it compiles.
