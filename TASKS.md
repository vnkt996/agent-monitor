# Agent Monitor — Agent Execution Plan

Prepared 2026-12-12 from [SPEC.md](SPEC.md), product baseline **0.13.1**.

Spec SHA-256: `57a8fa1c088f80de93e4e6f6c71d435013c2646c8e4a9ff49261dc0ea8afafea`.

## Starting point and scope

At initial inspection, before this plan and the design reference were added, the workspace contained only `SPEC.md`. It had no application source, tests, scripts, feature audit, README, package manifest, or Git repository. Paths described as implementations in the spec are intended deliverables, not evidence of existing implementation in this workspace. The user confirmed a build from scratch with no existing preferences.

This document plans work only. Implementation has started; tasks without recorded evidence remain **Todo**; no application behavior, automated tests, signing, or runtime integration has been verified. The user authorized implementation, including execution of this agent task plan; publishing and release are not authorized.

`SPEC.md` remains the behavior authority. Task IDs belong to this plan; FR and AC IDs refer to the spec. If a task exposes a contract gap, document the decision and update the spec/acceptance criteria before changing intended behavior. Documentation alone does not require a version bump. Do not silently reduce scope to an MVP or treat a partial milestone as release completion.

## Visual reference supplied by the user

Use [the supplied board reference](docs/design/board-reference.png) as the visual direction for T15–T18, T21, and T24, alongside FR-013–020 and FR-022–024. The user said the app can look something like this; it is a layout/style reference rather than a requirement for identical pixels. The image is a photograph of a dark-appearance board and its menu, not a clean UI export.

| Area | Direction for implementation |
| --- | --- |
| Overall board | Rounded translucent panel, subtle borders, charcoal/forest tones in dark appearance, pale mint accents, and generous separation between sections. Provide the spec's complementary warm paper light appearance as well. |
| Masthead | App symbol at left, Agent Monitor title, a compact session/working/attention summary below it, and New folder at right. Retain the required reachable red hide control even though it is not clearly visible in the reference. |
| Assistant | Wide rounded Ask / Update field below the masthead, with a leading sparkle, scope/count at the trailing side, and a submit arrow. Keep it visually distinct from ordinary search. |
| Navigation | One band with six evenly sized icon-and-label tabs: Recent, Folders, Started, Last used, Projects, Recently closed. Give the active tab a clear rounded outline/background. |
| Search and filters | Wide rounded search field with Select beside it, then three equal-width All / Attention / Working pills with fixed count slots. Follow the history-specific exceptions for Recently closed. |
| Session cards | Rounded bordered cards with a narrow provider-colored leading accent, provider icon and model/effort column at left, serif task title and bounded work summary in the main column, then path/branch and compact runtime details. Keep status text/badge and local fork/close actions reachable at right. |
| Footer | Quiet automatic-update indicator and interval at left, Remotes and actual app version at right. Retain help text for the last completed update. |
| Menu | Compact Auto-refresh interval control and Quit only, using the same application symbol as the board. |

Use actual state and metadata, not the example chats, paths, counts, model strings, or `v0.13.0` shown in the image. Keep version/build aligned with the spec baseline. Do not reproduce photograph glare, screen texture, clipped details, or awkward model wrapping. Preserve legible/selectable labels, screen-constrained native resizing, a scrollable session list, and reachable controls as window dimensions change. Review both appearances and compact/expanded sizes during T24; the screenshot alone is not runtime evidence.

## Execution rules and shared contracts

1. Assign one owner to each task. Dependencies must be complete before a dependent task is dispatched. Independent tasks may run concurrently after their interfaces are published. Status changes should be recorded here by the coordinator: Todo → In progress → Ready for integration → Verified, or Blocked with a concrete reason.
2. Implement each task with its focused tests and a handoff. Use fixtures, injected clocks/process runners, and isolated preferences. Automated tests must not contact SSH hosts, call a model, open terminals, or signal real user sessions. Real integration checks are separate and explicitly recorded.
3. Keep one writer per file. The ownership list below includes new files. Feature workers implement their own components and supply integration instructions; they do not independently edit `Models.swift`, `SessionStore.swift`, `Views.swift`, `AgentMonitorApp.swift`, or the package manifest. T02 owns shared domain contracts, T09 owns store wiring, T16 owns initial UI wiring, and T24 owns final integration after those tasks finish. Request interface additions from the current owner.
4. The coordinator owns `TASKS.md`, `docs/feature-audit.md`, and shared validation records after T01 creates the audit. Workers return evidence for the coordinator to merge. Avoid concurrent edits to one audit or test file. New focused suites are allowed in addition to the suites named by the spec.
5. Once Git exists, separate branches/worktrees are useful if the execution environment permits them. Otherwise serialize conflicting edits in the shared directory. Do not initialize a remote, select an upstream, discard local changes, or commit/publish on the user's behalf merely to make the launcher test pass.
6. Each handoff includes task ID, changed paths, public API/schema decisions, FR/AC coverage, exact verification commands and outcomes, unresolved issues, and instructions for the integration owner. Distinguish passing assertions, source-only checks, and unperformed runtime checks. Never report an empty stub or skipped test as a verified feature.

### Contracts T02 must publish before feature work

Document concrete names and signatures in `docs/agent-contracts.md`; names below describe required concepts, not mandatory Swift API spellings.

| Contract | Required boundary |
| --- | --- |
| Source and observation | Local versus an explicit SSH alias; per-source observation generation/time; successful enumeration, failed/unavailable enumeration, enrichment failure, and configuration removal are different events. Only fresh successful observations advance sample/absence counters. |
| Runtime and durable identity | Local row PID versus known process birth; remote alias/provider/PID/birth; verified provider identity versus a local directory heuristic; provisional display keys versus exact-operation authorization. A PID alone never validates a stale action. |
| Continuity and context | Birth-bound learned identity can preserve preferences/MRU/assignments through a metadata gap. It cannot restore stale activity or authorize context for a merely heuristic match. Define exactly when exact context is retained or discarded under FR-004 and section 7. |
| Provider evidence | Provider title/model/effort, authoritative status, generic update time, explicit completion identity/generation, exact process match, and creation time remain separate values. A rename/idle timestamp is not completion evidence. |
| Testable services | Clock, preferences, process enumeration/path lookup, subprocess execution, terminal automation, metadata/history transport, sound, signal/device reset, and navigation have injectable boundaries. Main-actor state consumes immutable observations. |
| Store transactions | Activation, manual display edits, validated bulk folder assignment, validated assistant Apply/Undo, host configuration, and observation ingestion are distinct operations. Publish snapshots/revisions needed to reject stale actions atomically. |
| Fork receipt and resumption | A bounded receipt records provider, returned TTY, launch time/process constraints, and parent folder. Closed-history resumption requires exact identity plus an absolute path and never uses the live fork fallback. |
| Persistence and revisions | Preserve the exact section 7 preference keys. Distinguish absent overrides from detected values. Expose display/view/context revisions for validation. Memory-only request context, summaries, assistant state, review/inference, and selections cannot enter serialized preferences. |

### Common invariants every task preserves

- Provider status wins over CPU. Inference and closure confirmation consume only fresh observations of their own source. New chats establish a baseline; failed enumeration is not an empty enumeration.
- Only activation or a newly selected supported terminal changes MRU/access and acknowledges review. Search, selection, labels, grouping, resize, provider rename, and assistant display edits do not. Needs input is not cleared by acknowledgement.
- All durable/runtime remote identities include their source. Disconnected rows remain in All, outside Working/Attention; host pause/removal is not an exit.
- No background model calls, full-transcript downloads, persisted request history, remote auto-discovery, remote fork/close, or interpolated AppleScript values.
- Blocking subprocess/Automation/SSH work stays off the main thread. Published state and AppKit/SwiftUI mutations stay on the main actor.

## Implementation checkpoint — 2026-12-12

User-confirmed decisions: build from scratch, no existing preferences or legacy migration, permanent bundle ID `com.saivenkat.agentmonitor`. Future distribution channel is undecided; publishing/release is not authorized.

| Tasks | Current state | Evidence / remaining work |
| --- | --- | --- |
| T01 | Ready for integration | Package/plist/decision register/audit created; app builds. XCTest environment blocked. |
| T02–T08 | In progress | Domain, runner, local discovery/metadata/terminal/context/status components and focused test sources implemented. Runner standalone assertions pass; complete XCTest unavailable. Remote transport and remaining contract edge cases pending. |
| T09–T11 | In progress | Local store/actions/folder transactions wired. Integration tests written, not executed; runtime terminal/identity/selection checks pending. |
| T12–T13 | Todo | Remote collector/SSH loader not implemented. |
| T14 | In progress | Observed closure/history/resume core and UI wiring implemented, assertion/runtime checks pending. |
| T15–T17 | In progress | Native panel, board, group chooser, six view modes, nested folders/history presentation wired. Automatic initial sizing, hover path animation, animated activity dots, complete identity-gap selection behavior, and gesture/runtime acceptance need follow-up. |
| T18–T21 | Todo | Remotes UI and Codex-backed assistant/proposal Apply/Undo not implemented. Current top box provides local context search/summarization and selectable known-chat matches only. |
| T22–T23 | Ready for integration | Packaging/signing/verification/startup scripts and 25 fake-command workflow tests pass. Real signing/upstream/Finder checks pending. |
| T24 | In progress | Local app builds; complete verifier stops at missing XCTest before packaging. No packaged-app runtime acceptance checks completed. |

See [the feature audit](docs/feature-audit.md) for evidence and blockers. This checkpoint does not certify the full spec. Continue with missing local acceptance details, T12–T13/T18, and T19–T21 after making XCTest available; preserve existing module contracts and tests.

GitHub follow-up: the user pushed the initial implementation to `vnkt996/agent-monitor`. `main` tracks `origin/main` at `ff73430`, verified locally with zero commits ahead/behind. The missing-upstream setup blocker is resolved; XCTest and runtime-release checks remain pending.

## Dependency schedule

These are earliest-start batches, not deadlines. A batch can finish partially; dispatch the next task whenever its own dependencies are met. T09's and T16's later feature integrations wait for T24 rather than creating competing writers.

| Batch | Tasks eligible after earlier dependencies |
| --- | --- |
| A — foundation | T01 |
| B — contracts and infrastructure | T02, T03, T22 |
| C — independent adapters and policies | T04, T05, T06, T08, T10, T12, T15, T23 |
| D — shared task context | T07 |
| E — local store | T09 |
| F — features over the store | T11, T13, T16 |
| G — organization, assistant, remote UI | T14, T18, T19 |
| H — feature UI and assistant transport | T17, T20 |
| I — assistant UI | T21 |
| J — integration and evidence | T24 |

Milestones are: local monitoring board (through T16 and its dependencies); organization/history/remotes (T11–T18 integrated); explicit assistant (T19–T21 integrated); full release candidate (T22–T24 with all preceding tasks). Early milestones do not waive later requirements.

## Task packets

### T01 — Bootstrap the macOS project and decision register

**Depends on:** none. **Owner:** foundation agent. **Coverage:** spec sections 3, 6, 7, 11–14; foundations for FR-013–015 and FR-023.

**Owns:** `Package.swift`, `.gitignore`, initial `Sources/AgentMonitor/AgentMonitorApp.swift`, bundle plist/resource layout, `README.md`, `docs/decisions.md`, initial `docs/feature-audit.md`, test target/fixture scaffolding. Decide one plist/resource path and publish it for T22. Future app/UI ownership passes to T16; manifest changes remain coordinated.

**Work:**

- Establish a Swift package executable `AgentMonitor`, XCTest target `AgentMonitorTests`, macOS 13 minimum, and a minimal compilable app entry point. Set one source of truth for version/build that later packaging and the footer consume.
- Record the absent source/audit/Git baseline honestly. Create audit sections for all 24 FRs and 36 ACs with unverified statuses, automated/manual columns, evidence date/version/commit or source fingerprint, and blocked checks.
- Use the confirmed permanent bundle identifier `com.saivenkat.agentmonitor`. Distribution channel remains undecided; do not publish, create certificates, or alter trust settings.
- Record toolchain/macOS/CLI prerequisites and the absence of a Git upstream. Obtain or document the eventual checkout/upstream for real launcher verification; it does not block local feature development or fixture-based launcher tests. Do not initialize repository infrastructure without authorization.
- Keep baseline version 0.13.1 aligned with the spec; any different shipping version/build must be coordinated with the spec.

**Done when:** package/app/test-target smoke checks run on macOS or their actual environment block is recorded; decision register records the confirmed bundle ID and absence of legacy migration; all audit rows exist with no fabricated passing evidence.

### T02 — Define domain identities, persistence, and feature interfaces

**Depends on:** T01. **Owner:** domain agent. **Coverage:** FR-004, FR-006, FR-008, FR-019–024; section 7; AC-016–017, AC-023, AC-026, AC-028–032, AC-036.

**Owns:** `Models.swift`, `RemoteModels.swift`, `docs/agent-contracts.md`, new domain/preferences tests. Own these shared files until final integration; feature-specific types should live with their feature.

**Work:**

- Publish the contracts above and the section 7 preference schema, including all thirteen named keys, source-safe storage keys, date/revision semantics, verified-action snapshots, and safe decoding of absent/corrupt values.
- Separate row identity, process continuity, learned exact provider identity, heuristic metadata, provisional preferences, and durable preferences. Use stable local provider keys; remote provisional keys include host and process birth. Do not promote directory guesses to verified identities.
- Define migration of provisional names/model/effort/MRU/folders when the same process gains verified identity; discard predecessor provisional state on process/thread replacement. Unknown-birth identity cannot bridge an unidentified PID observation.
- Start with a new preference store; no legacy bundle migration or migration marker is required.
- Provide serialization boundaries that cannot include request context/work summaries, plus injected preference stores for tests.

**Done when:** fixtures demonstrate same-folder/TTY isolation, local/remote/alias isolation, known/unknown birth behavior, corrupt-preference handling, and a clean first launch without legacy migration. Published contracts unblock independent workers; unresolved compatibility decisions remain visible.

### T03 — Build a bounded asynchronous system-command runner

**Depends on:** T01. **Owner:** infrastructure agent. **Coverage:** FR-001–003, FR-009–011, FR-021–022; sections 6, 8–9.

**Owns:** a new subprocess/Automation service file, e.g. `SystemCommandRunner.swift`, and its focused tests. Publish interfaces to T02 for the contract document.

**Work:**

- Support executable-plus-argument invocation, stdin streaming/lifetime, concurrent bounded stdout/stderr collection, exit/error distinctions, cancellation, and per-operation deadlines. Do not deadlock on full output pipes or close interactive metadata stdin after initialization.
- Let callers set neutral `/` for system helpers and temporary directories for provider/assistant work. Set `LC_ALL=C` for process parsing. Do not inherit protected project directories as helper working directories.
- Provide an off-main-thread AppleScript adapter that passes untrusted values as arguments, not generated source. Provide owned-helper cancellation so the assistant never terminates a monitored session.
- Leave concrete provider/SSH/assistant limits to their callers, while making limit/deadline failures observable and diagnostics bounded.

**Done when:** fake helpers verify delayed responses, incremental I/O, output overflow, nonzero exit, hung helpers, cancellation, safe arguments, cwd/environment policy, and no main-thread blocking. No real terminal or model is invoked by tests.

### T04 — Implement local process discovery and activity observations

**Depends on:** T02, T03. **Owner:** discovery agent. **Coverage:** FR-001, FR-002 process matching, FR-007 activity inputs; AC-001, AC-017, AC-021, AC-035 isolation.

**Owns:** `ProcessScanner.swift`, `ProcessScannerTests.swift`, discovery fixtures.

**Work:**

- Identify interactive Codex/Claude processes with TTYs, preferring `proc_pidpath` to command-token fallback. Exclude `.app/Contents/` helpers, Codex app-server, MCP servers, and incidental word matches.
- Resolve provider, PID, known birth/process age, TTY, directory, host ancestry, and open Codex rollout identity. Terminate ancestry cycles safely. Missing `lsof`/enrichment must retain a valid discovered process.
- Capture relevant agent/short-lived child activity, excluding background services and children older than two minutes. Emit evidence rather than independently mutating MRU/review.
- Return a typed successful-empty result separately from enumeration failure. Use locale-independent parsing and stable scanner order for ties.

**Done when:** fixtures cover supported host ancestry, false positives, missing paths/TTYs, locale CPU decimals, cycles, child age/service exclusion, different rollouts in one directory, PID reuse, and failed versus empty enumeration.

### T05 — Implement structured Codex and Claude metadata

**Depends on:** T02, T03. **Owner:** provider agent. **Coverage:** FR-002; AC-015, AC-017–018, AC-035.

**Owns:** `SessionMetadataLoader.swift`, new `SessionMetadataLoaderTests.swift`, provider protocol fixtures. Consume T04's published process/rollout contract during T09 integration.

**Work:**

- Implement bounded Codex app-server initialization and response correlation, keeping stdin open until requested `thread/list`/`thread/read` responses or timeout. Initialization alone is not success.
- Read exact active IDs directly even outside the list page. Failed exact reads cannot borrow same-directory threads. Permit normalized-directory fallback only for unidentified local Codex and label it heuristic; remote enrichment requires exact matching.
- Refresh provider names on every successful load. Keep explicit completion evidence separate from idle/general update timestamps.
- Decode Claude records with exact PID matching, tolerate malformed optional model fields per record, and support string/nested ID/display-name model shapes. Background/no-PID records cannot attach by directory.
- Expose the transport needed by T07 for exact history, including reuse over T13's configured SSH transport. Check installed CLI protocol compatibility and capture versioned fixtures rather than relying on guessed current fields.

**Done when:** tests cover delayed asynchronous responses, missing pages, exact-read failure, directory ambiguity/local-only fallback, provider renames, optional-field resilience, and exact Claude PID isolation. Unsupported CLI versions degrade to process rows with actionable integration notes.

### T06 — Implement terminal enrichment and Claude model recognition

**Depends on:** T02, T03. **Owner:** terminal agent. **Coverage:** FR-003, FR-005 model inputs, FR-015 symbol policy inputs; AC-002, AC-035.

**Owns:** `TerminalSessionLoader.swift`, `ClaudeModelPolicy.swift`, `ClaudeModelTests.swift`, new terminal-loader tests.

**Work:**

- Match iTerm2/Terminal sessions by TTY and read selected state, bounded candidate status lines, structured task headers, and fallback titles. Avoid whole-screen retention.
- Parse `MODEL EFFORT · PATH · TASK`, supporting low/medium/high/xhigh/max/ultra effort values. Prefer the latest recognized Claude banner/model-switch confirmation for that TTY.
- Normalize known versioned Claude IDs; do not invent alias versions or discard unknown IDs. Exclude conversation mentions, Codex headers as Claude evidence, other TTYs, and global settings.
- Handle Automation denial/missing terminals without failing discovery. Publish detected metadata only; local overrides remain a presentation/store concern.

**Done when:** fixtures verify header extraction, latest-evidence order, optional/malformed lines, provider/TTY isolation, alias/unknown-ID rules, selected-session data, and denied-Automation fallback. Live Automation permission and terminal versions remain manual evidence.

### T07 — Implement bounded task context, automatic naming, summaries, and search

**Depends on:** T05. **Owner:** context agent. **Coverage:** FR-004–005, FR-018; inputs to FR-022; AC-015, AC-018–019, AC-024–025.

**Owns:** new context/naming/search policy files beside the loader, `SessionNamingTests.swift`, `SessionTaskSearchTests.swift`. Shared model additions go through T02; transport hooks go through T05.

**Work:**

- Query exact source/thread IDs only: one descending page of at most 20 turns and a separate ascending initial page of at most 20 turns. Extract at most 20 meaningful recent requests and the first meaningful initial request; never page through full transcripts.
- Sanitize user text only, removing wrappers, code fences/code-only text, acknowledgements, tool/assistant output, and transient UI content. Cap each retained request/original purpose at 4,000 characters.
- Throttle attempts, including failures, to at most once per 15 seconds per source/thread for each lookup stream; stop origin lookup after success. Cache independently in memory and retain useful results on failed/empty lookups while exact identity remains observed. Discard on identity loss/successful disappearance, not on failed enumeration. Document metadata-gap versus exact-identity-loss decisions using the shared contract.
- Implement the seven-level title precedence, generic-title rejection, provider-rename behavior, deduplicated ≤600-character work summary, and relevant fallbacks. No separate Started label or background model calls.
- Implement all-term whitespace search across displayed fields and available task context, case/diacritic-insensitive substrings, excluding superseded undisplayed titles/models. Provide bounded explanatory excerpts only when visible details do not explain the match. Search performs no I/O.

**Done when:** injected-clock fixtures prove cadence/failure limits, 19 acknowledgement-only newer turns, origin caching/retry/eviction, source isolation, summary limits, Unicode/cross-field matches, stale-override exclusion, and no persisted request fields or extra search lookups.

### T08 — Implement status, completion, cache, and recency policies

**Depends on:** T02. **Owner:** state-policy agent. **Coverage:** FR-007–008, FR-012, FR-016; AC-003–004, AC-010, AC-013–014, AC-021–023.

**Owns:** `RecencyOrdering.swift`, new status/cache reducer files, focused reducer/ordering tests. T09 owns orchestration tests.

**Work:**

- Resolve provider-authoritative Ready/In progress/Needs input/completion before CPU inference. Establish a per-process/provider baseline, with discovered idle/completed chats Ready and explicit input preserved.
- Require two consecutive matching fresh same-source samples for inferred changes after discovery. Clear pending inference on authoritative status; stale/failed/other-source samples cannot confirm it.
- Raise and preserve local Review requested only after newly observed work/completion. Activation acknowledges review without clearing Needs input. Reset runtime trackers for process birth/provider replacement.
- Emit completion events only for new structured provider-confirmed responses after baseline; CPU cycles stay silent. Deduplicate repeats and coalesce simultaneous completions to one Tink per refresh.
- Compute the conservative five-minute activity-based cache estimate with positive/cold/unknown states. Preserve stable MRU ties, strict promotion above initialized rows, persistent key continuity, and promotion only on activation/new supported-terminal selection.

**Done when:** table-driven sequences cover first/later discovery, typing spikes, quiet samples, generic idle updates, repeated completions, acknowledgement/new cycles, disconnect/reconnect, identity replacement, first-scan selection, new-row insertion while selected, equal timestamps, and exact cache boundary behavior.

### T09 — Integrate local scanning and durable display state in the session store

**Depends on:** T04, T05, T06, T07, T08. **Owner:** store integration agent. **Coverage:** FR-001–008, FR-012, FR-014, FR-016–018; AC-001–006, AC-010, AC-012–025 as applicable.

**Owns:** `SessionStore.swift`, `SessionStoreTests.swift`, `SessionContinuityTests.swift`. Remains the sole store writer while feature agents deliver integration requests; final ownership passes to T24.

**Work:**

- Run local enumeration/enrichment off-main; publish completed state on the main actor. Use a private in-flight guard; timer ticks cannot overlap or queue duplicate scans. Do not publish scan-start/end churn to the board.
- Compose identity continuity, preference continuity, naming, context, status, completion generation, cache, MRU/access tracking, and isolated persistence. Failed enumeration preserves the prior local snapshot and cannot advance activity, chimes, or closure confirmation; missing enrichment is a different event.
- Implement title/model/effort edit/reset operations and provisional-to-exact migration, including edits during birth-bound metadata gaps and replacement cleanup.
- Persist/reschedule the integer 1–60 second refresh setting immediately, default two, safely clamping invalid saved values. Expose quiet footer interval/last-completed-update help data.
- Implement the contracted snapshot validation/transaction hooks and per-source observation events for organization, history, remote loading, and assistant workers; feature-specific reducers remain in their files. Unit tests can ingest fixture observations without real services.

**Done when:** integrated local-store sequences prove baseline/review/sound, persisted recency, title/model continuity and clear semantics, identity replacement/unknown birth, scan overlap prevention, timer changes, and preservation of all section 2.2 side effects. Return stable wiring instructions for T11/T13/T14/T19 and T24.

### T10 — Implement safe local focus, fork, close, and terminal launching

**Depends on:** T02, T03. **Owner:** action agent. **Coverage:** FR-009–011, FR-019 fork receipts, FR-024 resume support; AC-007–009, AC-026, AC-029 remote guards, AC-036.

**Owns:** `FocusController.swift`, `ForkController.swift`, `SessionController.swift`, new action/quoting tests. UI confirmations belong to T16; history eligibility belongs to T14.

**Work:**

- Focus exact iTerm2/Terminal TTYs including `/dev/`; pass TTYs through AppleScript arguments off-main. For other supported hosts, activate the app; degrade to host activation after precise-focus failure.
- Implement the four specified local fork command forms, quoting every argument and directory; prefer iTerm2 for iTerm-hosted sessions and otherwise use Terminal. Return the actual created TTY and a bounded launch receipt, never directory-only correlation.
- Require confirmation before termination; validate the current target snapshot, reject remote/invalid targets, send SIGTERM only to that agent PID, await exit, and reset only the validated terminal device. Restore mouse/focus/alternate-screen/paste/enhanced-keyboard modes and flush queued reports. Never kill the terminal or reset a reused/unrelated device.
- Expose terminal launch support for exact history resume without `--last`/`--continue`; errors are visible and no unrelated chat is substituted. Remote action guards apply in controllers even if called without UI.

**Done when:** fakes verify safe quote handling for punctuation/newlines, argument-only AppleScript data, confirmation/cancel behavior, identity revalidation, invalid device/PID rejection, exit-before-reset ordering, provider-specific commands, receipt TTY output, and no local signal/command for remote rows.

### T11 — Implement folder hierarchy, alternate grouping, and atomic selection moves

**Depends on:** T09, T10. **Owner:** organization agent. **Coverage:** FR-019–020; AC-026–028.

**Owns:** `SessionOrganization.swift`, `SessionOrganizationTests.swift`. T09/T24 wire store transactions; T17 owns views.

**Work:**

- Persist nested virtual folders and assignments; create paths, rename without losing descendants, and remove trees after confirmation, returning affected live chats to Unfiled without filesystem/process effects. Retain empty folders outside searches/status filters.
- Bind assignments only to verified provider identity or the exact provisional process, migrate late exact identities, preserve metadata gaps, and reject replacement inheritance. Consume two-minute fork receipts using returned TTY/provider/birth constraints; failed/expired/existing/unrelated processes cannot consume them. Preserve pending valid receipts across relaunch.
- Implement Recent/Folders/Started/Last used/Projects ordering with local-calendar-day grouping, source plus normalized full paths, explicit unknown sections, stable equal-date order, and true selection-only access timestamps.
- Validate every member of bulk folder moves before any assignment or folder creation. Supply verified selection identity enrichment/pruning and filtered descendant grouping without changing stored MRU, review, dates, or sound.

**Done when:** fixtures verify hierarchy persistence/removal, identity gaps/replacement, safe fork inheritance, date/time-zone/day boundaries, never-accessed groups, same basename/different path/source projects, stale-batch atomicity, and no unrelated side effects.

### T12 — Implement the read-only remote process collector

**Depends on:** T02, T03. **Owner:** collector agent. **Coverage:** FR-021, sections 8–9; AC-029–030.

**Owns:** `RemoteCollector.swift`, collector resource if embedded separately, new collector fixtures/tests. Coordinate resource declarations with T01's manifest owner.

**Work:**

- Provide a Python 3.7+ collector for Linux and macOS, executed transiently over configured SSH. Inspect only the SSH user's interactive Codex processes, relevant ancestry/activity, and exact open rollout filenames.
- Return versioned, bounded, validated data for at most 256 sessions and 4,096 relevant processes, including TTY, absolute directory, PID/birth, and raw CPU counters needed by T13. Never read environments, terminal screens, or conversation-file contents; do not install an agent or open a listening port.
- Define partial/malformed/oversized enumeration behavior so a truncated or failed collector cannot masquerade as authoritative absence. Implement safe JSON output and bounded diagnostics.

**Done when:** Linux/macOS fixtures and Python compatibility checks cover user/provider filtering, birth/counter fields, exact IDs, inaccessible processes, limits, malformed records, and schema rejection. AST validation alone is labeled partial; real Linux/macOS collection is left for T24.

### T13 — Implement explicit SSH sources, scheduling, and remote observation loading

**Depends on:** T05, T07, T08, T09, T12. **Owner:** remote agent. **Coverage:** FR-021, remote parts of FR-002/004/007–008/018–019; AC-023, AC-029–030.

**Owns:** `RemoteSessionLoader.swift`, `RemoteSessionTests.swift`. Domain/URL types are added by T02's owner to `RemoteModels.swift`; store wiring goes through T09/T24.

**Work:**

- Use explicit validated aliases only, default OpenSSH config/agent, batch auth, and normal host-key verification. Store only alias/enabled state. `startsAutomatically=false` must perform no network work.
- Enforce 15-second SSH deadlines, 8 MiB responses, bounded diagnostics, at least five seconds between polls, and 5–60 second failure backoff. Use a separate remote in-flight guard and independent source freshness; local scans continue while SSH is slow.
- Validate collector schema/limits and Linux CPU deltas; reset baselines on PID birth/counter changes. Reusing cached samples cannot confirm inference. Fetch metadata/context only for exact remote rollout identities through configured SSH, with T07 bounds/throttles and no directory guessing.
- Retain failures as Disconnected snapshots with no attention/chime/closure advancement. Pause/remove immediately clears live rows, invalidates obsolete in-flight generations, and never terminates remote processes or creates history.
- Generate correctly encoded VS Code Remote SSH project URLs from alias and absolute remote path. Include host labels/source identity throughout search, preferences, folders, dates, and activation snapshots.

**Done when:** fake SSH sequences cover limits/timeouts/backoff, malformed aliases/snapshots, paused/removed races, no implicit hosts, local/remote identical IDs, CPU freshness/reset, exact-only metadata/context, reconnect baselines, and URL punctuation escaping.

### T14 — Implement source-confirmed recently closed history and exact resume

**Depends on:** T09, T10, T11. **Owner:** history agent. **Coverage:** FR-024; AC-001 failure handling, AC-036.

**Owns:** `SessionHistory.swift`, `SessionHistoryTests.swift`. Consume the shared per-source event contract; T24 connects T13's real events.

**Work:**

- Track absence across two successive successful fresh observations of the same source; use first absence time. Clear pending absence on reappearance. Failures/disconnects/host changes/gaps do not advance confirmation; do not infer stopped-monitor exits or import archives.
- Keep at most 200 entries for 30 elapsed days, pruning expiry before oldest excess entries. Serialize only the allowed title/provider/verified identity/folder/path/source/model/effort/terminal preference/closure fields; never summaries, request history, terminal text, or commands.
- Resolve grouping by saved folder ID and current nested path; use source/project fallback after folder removal. Sort groups/rows newest first and search saved fields with the shared all-term matching policy.
- Resume identified local chats only with exact quoted `codex resume <id>` or `claude --resume <id>` and an absolute directory. Unidentified entries explain unavailable resume. Remote entries expose VS Code navigation and a copyable exact command, never a local launch.
- Preserve labels/folders on exact resumption; keep history until the exact chat is observed live again. Failed archive/resume launch must be visible and cannot select another chat.

**Done when:** deterministic sequences cover one/two absences, intervening reappearance/failure, PID/provider replacement, source separation, disconnected/paused sources, retention/relaunch, minimal serialization, folder renames/removal, exact command quoting, and post-resume restoration.

### T15 — Implement the native overlay window and saved geometry

**Depends on:** T01, T02. **Owner:** window agent. **Coverage:** FR-013; AC-011, AC-020 overlay bounds, AC-033.

**Owns:** `OverlayController.swift`, `OverlayLayout.swift`, `OverlayLayoutTests.swift`. T16 provides board content and lifecycle wiring.

**Work:**

- Build a translucent floating nonactivating panel visible on all Spaces and with full-screen apps, using the supplied reference's rounded frame and material treatment. Support dragging, hide/show/bring-forward, and a red top-left hide control that leaves the app running.
- Use native edge/corner resizing, normal 480 × 540 point minimum, and screen-usable-area limits that take precedence on smaller displays. Do not add a resize arrow or movement instructions.
- Choose initial automatic height from chat count only until a manual resize. Save origin and manual width/height independently; scans/content/grouping/assistant/hide-show must not reset user size.
- Restore safely on missing/corrupt/oversized/offscreen preferences, disconnected displays, and negative-coordinate screens. Keep controls reachable and list content scrollable.

**Done when:** geometry assertions cover fitting/minimums/anchored corners/manual-size preservation. Record live panel focus, native resize, Spaces/full-screen, and multi-display behavior as T24 manual checks, not inferred from geometry tests.

### T16 — Build the local board, row interactions, and compact menu

**Depends on:** T06, T07, T09, T10, T15. **Owner:** board UI agent. **Coverage:** FR-004–006, FR-009–018; AC-002, AC-005–014, AC-016, AC-019–020, AC-025, AC-033, AC-035.

**Owns:** `Views.swift`, `AgentMonitorApp.swift`, `SessionBoardTests.swift`, shared UI style resources. T01 hands over the app entry point; T17/T18/T21 supply separate feature views for later T24 composition.

**Work:**

- Compose the menu-bar lifecycle with one consistent app symbol in menu/header. Icon selection brings forward the board and opens a dropdown containing only refresh interval and Quit. Persist show/hide and interval through store/window APIs.
- Use the supplied visual reference for the masthead, assistant/search separation, navigation band, status pills, card hierarchy, and footer. Render warm paper/forest styling, serif titles, provider edges, light/dark palettes, text-labeled live/Disconnected states, compact readable provider/model column, bounded three-line work summary/help, path/branch, terminal/TTY/elapsed/cache, and optional search excerpt. Amber applies to Cache cold only.
- Make visible text selectable/copyable. Title double-click enters inline edit; Return/focus loss saves, Escape cancels, empty restores automatic naming. Text selection cannot consume edit gestures. Context editing offers detected values and Use Detected even when values are unavailable, with display-only wording.
- Route row/background activation, local fork, confirmed close, and context controls without gesture collisions. No local fork/close appears on remote rows; bulk-selection mode will suppress these behaviors.
- Implement fixed-width All/Attention/Working counts from the full live collection, all-term search, stable selected filters/MRU, distinct empty/no-match messages and reset. Show quiet refresh footer/help with no spinner/manual refresh/per-scan message.
- Abbreviate only local home paths to `~/`; remote paths stay absolute. Overflowing paths initially show trailing content and animate toward the start on hover. Long text cannot push controls off-card.

**Done when:** board/presentation tests verify counts/filter behavior and formatting; a packaged UI smoke check is explicitly pending for gesture selection/editing, path animation, light/dark appearance, action placement, and menu/panel behavior. Supply named composition points for feature views.

### T17 — Build organization, bulk selection, and history views

**Depends on:** T11, T14, T16. **Owner:** organization UI agent. **Coverage:** FR-019–020, FR-024; AC-026–028, AC-036.

**Owns:** `OrganizationViews.swift`, focused organization/history presentation tests. Do not edit `Views.swift`; supply integration instructions for T24.

**Work:**

- Render the six icon tabs and exact toolbar labels/full names with the reference's evenly sized icon/label navigation and active-tab treatment; add graphical nested folder cards/actions, persistent view mode, collapse state, search-revealed descendants, stable date/project grouping, and explicit fallback sections.
- Implement selection mode/checkable cards, visible-result Select all, count and Done. Card clicks only toggle selection. Search/status changes prune hidden selections; identity replacement/closure prunes stale members while late metadata/gaps preserve verified membership.
- Build a folder chooser with chat preview and existing/new nested/Unfiled targets. Cancel retains selection; atomic success exits selection and shows Folders. Confirm removal of folder trees.
- Recently closed omits live status/bulk controls, searches saved fields, shows at most three visible rows per independently scrolling group plus outer scrolling, and provides explicit Resume/Copy command/Open project/unavailable/error states.

**Done when:** presentation/store interaction tests cover chooser cancellation/success/staleness, hidden-selection pruning, saved view mode, grouping order, and live/history control separation. Nested scrolling, discoverability, and all action/selection gesture interactions are exercised during T24's UI run.

### T18 — Build remote-host configuration and diagnostic UI

**Depends on:** T13, T16. **Owner:** remote UI agent. **Coverage:** FR-021; AC-029–030.

**Owns:** `RemoteHostsView.swift`, focused remote configuration presentation tests.

**Work:** expose Remotes from the board footer; add explicit aliases, pause/enable/remove hosts, show connection state and bounded diagnostics, explain noninteractive SSH/Python prerequisites and project-only navigation, and preserve enabled/paused state through store APIs. No host discovery, credential storage, terminal content, local fork, or local close is added. Supply host labels/Disconnected presentation integration instructions to T24.

**Done when:** fixture UI/state tests show invalid aliases, initial/no-host state, connect/failure/backoff diagnostics, pause/remove lifecycle, and no automatic contact of unconfigured hosts. A real configured Linux and macOS host remain T24 integration checks.

### T19 — Implement assistant scope, local actions, proposal validation, and Undo

**Depends on:** T07, T09, T11. **Owner:** assistant-domain agent. **Coverage:** FR-022; AC-031–032.

**Owns:** `ChatAssistant.swift`, `AssistantStore.swift`, `ChatAssistantTests.swift`. T09/T24 own shared-store transaction wiring.

**Work:**

- Snapshot either explicitly selected cards or all live rows including filtered-out/Disconnected rows; exclude closed history. Validate 1–50 chats and a nonempty ≤4,000-character question without silent truncation. Assign opaque supplied IDs, never executable targets.
- Budget original purpose separately from up to 20 recent requests: ≤12,000 task-context characters per chat, ≤60,000 shared, fair space across available requests, and ≤160,000 bytes for the complete serialized payload. Include last-known labeling for Disconnected context and the required metadata disclosure.
- Implement local summarize/topic search/provider-title-restoration actions with no Codex dependency. Ignore conversational filler for topic search, search bounded available context, and preserve stable ties; DRQS examples must work when titles lack the term.
- Validate answers, up to ten ranked known-ID matches/reasons, and display/view proposals. Reject duplicate/unknown IDs, unsupported fields/views, oversized/malformed output. Match activation revalidates current live identity and never auto-navigates.
- Implement whole-batch preview/Apply/Undo with null=unchanged, empty=clear, value=set; snapshots detect replaced/closed chats, conflicting edits, changed view, and changed recent/original context for nonempty suggested names, including newly arriving original purpose. Undo restores old overrides, not old detected values; later conflicts reject all writes.
- Clear only requested manual names with available provider titles when restoring titles. Preserve all unrelated organization/source/review/MRU/date/sound state. Keep preview/last update/Undo in memory for the board lifetime, including panel reopen.

**Done when:** fixtures cover all scope/budget boundaries, long newest request versus older/origin allocation, local-only operation, DRQS matches, ranked-ID validation/navigation staleness, atomic Apply/Undo/conflicts, field semantics, newly arrived origin, and unrelated-state preservation.

### T20 — Implement isolated explicit Codex assistant execution

**Depends on:** T03, T19. **Owner:** assistant-client agent. **Coverage:** FR-022 isolation/transport; AC-031–032.

**Owns:** `AssistantCodexClient.swift`, new client/process-event tests. Consume T19's payload/response contract.

**Work:**

- Invoke compatible signed-in Codex only after explicit submission, using an empty temporary cwd, ephemeral/read-only sandbox, structured output, and disabled user/project tools/plugins/hooks/instructions. Preserve default authentication/model without importing provider/profile/tool configuration. Verify actual installed CLI isolation flags and behavior; unsupported isolation must fail clearly rather than weaken the contract.
- Send bounded context through stdin; any temporary response-schema file contains only the schema, never chat context. Clean up owned temporary resources and avoid context in diagnostics/logs.
- Enforce a 90-second deadline, cancellation of only the assistant-owned helper, 65,536-byte response JSON maximum, output/schema checks, and rejection of tool-call events. Never execute model-provided commands/URLs/PIDs or interact with monitored terminals.
- Return actionable missing-CLI/authentication/unsupported-version/timeout/cancel errors while preserving local quick actions. Automatic polling cannot call this client.

**Done when:** fake CLI tests assert argv/cwd/config isolation, stdin/schema separation, response bounds/events, timeouts/cancellation/cleanup, no automatic submissions, and no effect on monitored agents. A real CLI request/cancel is recorded separately by T24 with its exact CLI version.

### T21 — Build the assistant controller and Ask / Update UI

**Depends on:** T16, T19, T20. **Owner:** assistant UI agent. **Coverage:** FR-022; AC-031–032.

**Owns:** `AssistantController.swift`, `ChatAssistantView.swift`, focused controller/presentation tests. Supply composition hooks to T24 instead of editing shared `Views.swift`.

**Work:**

- Put the compact launcher below the masthead as in the visual reference, with leading sparkle, trailing scope indicator, and submit arrow; keep it distinct from search. State selected/all-live scope before submission, disclose metadata/request excerpts going through Codex, and support the `assistantUsesCodex` preference with local quick actions always available.
- Show local answers, ranked selectable match cards with reasons, explicit cancellable Codex progress/results/errors, and before/after display/view previews. Questions/matches do not require Apply or trigger automatic navigation.
- Apply and Undo only through validated T19 transactions; report whole-batch rejection clearly. Keep panel state/Undo through close/reopen during board lifetime and handle scope/context changes without stale writes.
- Provide actionable invalid scope/question, missing CLI/auth, cancellation, unavailable context, and timeout states without generating background model calls.

**Done when:** controller fixtures verify scope disclosure, submission/cancel/error paths, matches versus display-edit behavior, Apply/Undo conflict errors, and panel lifetime. UI fits the resizable board without hiding controls or resetting its geometry.

### T22 — Build staged packaging, repeatable verification, and signing policy

**Depends on:** T01. **Owner:** build agent. **Coverage:** FR-023 packaging; AC-034; sections 11–12.

**Owns:** `scripts/verify-app.sh`, packaging/signing helpers and fixture shell tests, packaging documentation for README handoff. Coordinate bundle/version/resource inputs with T01 and include later feature resources without changing ownership unilaterally.

**Work:**

- Verify whitespace/plist syntax, run the complete XCTest suite, and only on success package release output, verify the signature, and check version/build. Save stage logs/tool versions/commit/working-tree state under `.build/verification/<run>/`; explicitly describe unavailable Git identity until a checkout exists. Do not claim XCTest success from parsing or compilation alone.
- Build `dist/Agent Monitor.app` using the stable bundle identifier/version source. Restrict direct `swiftc` fallback to the known SwiftPM `PlatformPath` SDK lookup failure; any other build failure stops. A packaging fallback does not bypass failed tests.
- Select certificate in precedence order: explicit `AGENT_MONITOR_SIGN_IDENTITY`, saved successful certificate SHA-1, dedicated valid `Agent Monitor Local`, otherwise explained ad-hoc mode. Missing explicit/saved identities or ambiguous names fail before build; never silently change identities.
- Preserve an unchanged valid signed bundle only when executable/plist/identity/recorded packaged executable all match and signature verifies. Sign and verify a staged replacement before installation; every build/sign/staged-validation failure preserves the old app. Never automatically create/trust certificates or reset grants.
- Document dedicated local-certificate setup, existing-certificate selection, and ad-hoc permission limitations. Build fake-command packaging checks into complete verification without recursively invoking the entire verifier.

**Done when:** shell fixtures cover reuse, changed executable/identity, corrupt signature, missing/ambiguous cert, failed build/sign/staged verification, old-bundle preservation, and allowed/forbidden compiler fallback. Real signature and permission continuity are separate T24 runtime evidence.

### T23 — Build one-command update, verification, and graceful startup

**Depends on:** T22. **Owner:** launcher agent. **Coverage:** FR-023 startup; AC-034.

**Owns:** executable `start.sh`, executable `start.command`, launcher fixture tests and README usage handoff.

**Work:**

- Resolve the script directory so relative/absolute invocation from any cwd and Finder delegation behave identically. Forward arguments/status; `--help` performs no Git/build/application work.
- Run a fast-forward-only pull from the current branch's upstream with pagers/merge-message editors disabled, then the full verifier. No forced merge, reset, stash, or discarded edits; conflicts/divergence/missing upstream stop with actionable messages.
- Only after successful verification, gracefully quit the existing monitor, wait a bounded time, validate process lookup/exit, and open the exact built bundle. Quit/lookup failure stops; never force-kill the monitor or Codex/Claude sessions.
- Provide shell syntax/help and fake-command ordering/error tests, plus a documented external-terminal/Finder acceptance procedure.

**Done when:** fixtures demonstrate help/no-side-effects, correct cwd/argument forwarding, failed pull/test/build leaving the running app alone, bounded quit behavior, no session termination, and successful opening of the intended bundle. Real upstream/Finder execution remains T24 evidence.

### T24 — Integrate all features and complete the release audit

**Depends on:** T09, T11, T13, T14, T17, T18, T21, T23 (and their transitive dependencies). **Owner:** integration/verification agent.

**Owns:** final shared-file wiring in `Models.swift`, `RemoteModels.swift`, `SessionStore.swift`, `Views.swift`, `AgentMonitorApp.swift`, `Package.swift`, resources/plist as needed; final `docs/feature-audit.md`, `README.md`, and integrated regression fixtures. Coordinate changes back to original component owners; do not leave duplicate stores/adapters from parallel work.

**Work:**

- Compose independent local/remote pipelines, organization/selection/history events, action receipts, all six views, Remotes, and assistant. Feed closure/inference only fresh successful same-source events; reject obsolete host results and stale UI action snapshots. Keep one preference/identity implementation and one transaction boundary.
- Verify all section 2.2 side effects end to end, including hidden rows, bulk selection, assistant Apply/Undo/matches, metadata gaps, PID/thread replacement, disconnected/reconnected remotes, resume restoration, and manual overlay size retention.
- Reconcile version/build/bundle identity/distribution decisions, all section 7 keys, source resource registration, feature-local APIs, and spec links. If an input remains unavailable, mark its requirement/check blocked rather than silently certifying it.
- Run `./scripts/verify-app.sh` from a normal macOS terminal; record complete suite and packaging/signature/version outcomes and source fingerprint/commit. Source-only checks may supplement but cannot replace blocked stages. Check scripts' syntax/help and fake packaging/launcher checks.
- Exercise the packaged UI on supported macOS, recording provider/terminal versions: discovery in all six hosts; exact focus/selected-session MRU and bounded metadata in iTerm2/Terminal; other-host activation; title/model editing and selection; fork and confirmed close/TTY restoration; light/dark palettes; native resize/multi-display/Spaces/full-screen; search, all groups, bulk moves, and nested history scroll. Compare the visual hierarchy against the supplied reference at compact and expanded sizes, checking readable model labels, reachable actions/hide control, and real version/counts rather than literal screenshot values.
- Exercise explicitly configured real Linux and macOS SSH hosts, disconnect/backoff/pause/remove, path URL encoding, source isolation, and continued local scans. Exercise explicit Codex assistant requests/matches/Apply/Undo/cancellation and missing-auth/local-action behavior. Do not auto-contact unconfigured hosts or feed input to monitored sessions.
- Validate one-command startup from another cwd and Finder, failure behavior using safe fixtures, unchanged signed-bundle reuse, and changed-binary signing identity continuity. Real startup needs an actual configured upstream and signing decisions; real permission grants cannot be certified by fake signing tests.
- Update every FR/AC audit row with actual evidence, pending runtime checks, and material limitations. Record version/date/commit (or honest fingerprint if no Git) and exact test logs. Do not mark the release complete while required checks are blocked or unverified.

**Done when:** every requirement/criterion has an implementation owner, meaningful automated coverage, and required runtime evidence; the full verification passes; real integration results are recorded; spec/code agree; no unrelated workspace modifications remain. If the environment prevents completion, hand off the exact blocked stage and rerun instructions with the candidate clearly labeled unverified.

## Requirement coverage

T24 verifies integration for every row; these tasks own implementation and focused tests. Shared requirements deliberately span policy, store, and UI tasks.

| Requirement | Implementation tasks |
| --- | --- |
| FR-001 Process discovery | T03, T04, T09 |
| FR-002 Agent metadata | T04, T05, T13 |
| FR-003 Terminal metadata fallback | T03, T06 |
| FR-004 Display title/context/editing | T02, T05, T07, T09, T16 |
| FR-005 Session details | T06, T07, T16 |
| FR-006 Model/effort overrides | T02, T09, T16 |
| FR-007 Status model | T04, T08, T09, T13, T16 |
| FR-008 MRU | T02, T08, T09 |
| FR-009 Focus | T03, T10, T13, T16 |
| FR-010 Fork | T10, T11, T16 |
| FR-011 Close | T10, T16 |
| FR-012 Cache estimate | T08, T09, T16 |
| FR-013 Overlay | T15, T16 |
| FR-014 Refresh | T09, T16 |
| FR-015 Application icon | T16 |
| FR-016 Completion chime | T08, T09 |
| FR-017 Board presentation | T09, T15, T16 |
| FR-018 Task search | T07, T16 |
| FR-019 Organization/views | T02, T10, T11, T17 |
| FR-020 Selection/bulk grouping | T11, T17 |
| FR-021 Remote SSH | T02, T10 guards, T12, T13, T18 |
| FR-022 Assistant | T03, T07 context, T19, T20, T21 |
| FR-023 Startup/packaging | T01, T22, T23 |
| FR-024 Recently closed | T02, T10, T14, T17 |

## Acceptance-criterion assignment

This is task traceability, not verification evidence. T01 creates and T24 completes the separate `docs/feature-audit.md` with automated cases and manual results for each criterion.

| Criterion | Primary task(s) and supporting integration |
| --- | --- |
| AC-001 Discovery correctness | T04, T09; T14 absence handling |
| AC-002 Terminal-derived title | T06, T16 |
| AC-003 Stable recency | T08, T09 |
| AC-004 Persistent recency | T08, T09 |
| AC-005 Title editing | T09, T16 |
| AC-006 Model/effort editing | T09, T16 |
| AC-007 Precise focus | T10, T16 |
| AC-008 Safe fork | T10 |
| AC-009 Safe close | T10, T16 |
| AC-010 Honest cache display | T08, T16 |
| AC-011 Overlay close | T15, T16 |
| AC-012 Configurable refresh | T09, T16 |
| AC-013 Completion chime | T08, T09 |
| AC-014 Expired cache color | T08, T16 |
| AC-015 Provider title/delayed metadata | T05, T07 |
| AC-016 Independent title editing | T02, T09, T16 |
| AC-017 Exact Codex matching | T02, T04, T05, T09 |
| AC-018 Provider rename refresh | T05, T07, T09 |
| AC-019 Board filtering | T07, T16; T17 grouping |
| AC-020 Board appearance | T15, T16; T17/T18/T21 feature composition |
| AC-021 Stable activity counts | T08, T09; T13 source freshness |
| AC-022 Newly observed attention | T08, T09 |
| AC-023 Override/recency continuity | T02, T08, T09; T13 remote isolation |
| AC-024 Titles/work summaries | T05, T07 |
| AC-025 Find by work | T07, T16 |
| AC-026 Folder/fork inheritance | T10, T11, T17 |
| AC-027 Alternate views | T11, T17 |
| AC-028 Bulk grouping | T11, T17 |
| AC-029 Remote monitoring | T12, T13, T18; T10 action guards |
| AC-030 Remote failure/config lifecycle | T13, T18 |
| AC-031 Ask/preview updates | T19, T20, T21 |
| AC-032 Assistant validation/isolation | T19, T20, T21 |
| AC-033 Overlay resize/restore | T15, T16 |
| AC-034 Update/verify/launch/signing | T22, T23 |
| AC-035 Claude labels | T05, T06, T16 |
| AC-036 Recently closed | T14, T17; T10 resume launcher |

## Dispatch and handoff template

Give each implementing agent the spec, this plan, `docs/agent-contracts.md` after T02, and the relevant dependency handoffs. Do not dispatch tasks against unpublished guessed interfaces.

```text
Execute TASKS.md task Txx against SPEC.md baseline 0.13.1.
Read the task packet, common invariants, and published contracts first.
For UI work, also inspect docs/design/board-reference.png and its guidance here.
Confirm dependency handoffs: <task IDs and evidence>.
Own only: <task paths>; coordinate shared-file edits with <owner>.
Implement the required behavior and meaningful focused fixture-based tests.
Do not change intended behavior without updating the spec and ACs.
Return changed paths, API/schema notes, FR/AC mapping, exact check results,
integration instructions, and blocked runtime checks. Do not mark unrun checks passed.
```

Release evidence belongs in the feature audit. Task completion, a supported API, a successful compiler invocation, and a real runtime pass are separate facts.

## Xcode verification follow-up — 2026-12-12

Xcode 27.2 (27B52), Swift 6.4.2 is installed. All 56 XCTest tests and 25 workflow fixtures passed using `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer AGENT_MONITOR_SWIFTPM_DISABLE_SANDBOX=1 ./scripts/verify-app.sh`. This supersedes the earlier missing-XCTest blocker; it does not implement missing features or certify UI/integrations. System xcode-select still points to Command Line Tools and must be switched, or DEVELOPER_DIR supplied per invocation. Packaging results are recorded in the feature audit.

Release packaging in that run was blocked by the execution sandbox at Xcode dsymutil (`Operation not permitted`). No bundle was installed and signature/version checks did not run. Rerun from a normal terminal after selecting Xcode; do not treat the suite pass as a complete release pass.

## Follow-up: direct creation, side chats, and central lookup

User requested direct New folder creation; existing Codex/Claude sessions linked under selected main chats; no Recently closed search field; and main-assistant lookup across live/recently closed chats with explicit lifecycle badges and clarification lists. Implement against FR-019/022/024/025 and AC-026/036/037. New `sessionLinks` preference stores verified association identities only; request context remains in memory. Files: SessionLinks.swift, SideChatChooser.swift, ChatFinder.swift, OrganizationViews.swift, Views.swift, SessionStore.swift. The baseline matrices above cover original 24 FR/36 AC; FR-025 and AC-037 extend that baseline. Tests and updated verification evidence belong in the audit.

Follow-up verification: 81 XCTest tests pass (zero failures), including 8 link-identity and 17 lookup regression cases. Full verification also passed 25 workflow fixtures before hitting the known sandbox dsymutil packaging restriction; UI interaction smoke remains pending. Logs: `.build/chat-improvements-tests.log`, `.build/verification/20261212T211303Z-5284/`.

## Corrected side-chat behavior and simplified header

This supersedes the manual-link interpretation above: Side chats is a read-only single-choice list of available related terminal sessions; choose one to focus its terminal. SessionSideChats.swift uses verified provider parent/fork IDs or returned-TTY fork receipts, not arbitrary manual associations or same-directory guesses. SessionLinks.swift and its eight superseded tests were removed; six relationship/navigation-policy regression tests replace them. No sessionLinks preference is used. The top assistant/lookup is the sole search field; Select remains in the masthead and live status filters remain available. Reduced explicit masthead top padding from 34 to 4 points below the native titlebar safe area. Final suite: 79 XCTest tests pass, zero failures; log `.build/side-chats-tests.log`. Runtime UI/terminal focus and packaging remain separately unverified.

## Native side-pane detection and compact toolbar follow-up

User screenshot demonstrated native Codex attached side panes sharing a TUI process. This supersedes the separate-TTY-only restriction above. CodexSideChatLoader.swift reads bounded read-only attached_thread_parent_id metadata on explicit Side chats lookup. Process-verified owner loads directly; a heuristic daemon owner requires user confirmation of its exact provider ID without changing global identity verification. Attached-only chats revalidate owner/directory and open via exact codex resume in a new terminal; Codex exposes no supported focus-existing-pane command. New BoardToolbarAction.swift supplies matching icon-only Select/Done and New folder actions with tooltips/accessibility labels. 84 XCTest tests pass (5 new metadata-loader cases); read-only live smoke detects and revalidates the screenshot's Check Claude compatibility chat. No model prompt, transcript read, or terminal activation was performed during verification.

## Inline side-chat card and existing-terminal navigation follow-up

Side chats now expands the main card in place: highlighted outer box, compressed main context left, scrollable side choices right, collapse action. The sheet was removed. Native attached selection now validates the relationship and focuses the existing main terminal; the new-terminal exact-resume fallback is removed at the user's request. Selection highlighting is local to the inline card. Exact native-pane switching is still an explicit acceptance gap: Codex CLI 0.177.3 has no external exact-UUID TUI view selection API; private local pane handlers are not a usable bridge. A Codex-side integration or separately validated stateful terminal UI automation is required. Do not guess keystrokes or claim that the chosen tab was selected. 86 XCTest tests pass (including owner focus and stale-owner rejection), 25 workflow fixtures pass; see audit.
