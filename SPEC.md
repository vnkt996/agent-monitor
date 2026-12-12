# Agent Monitor — Product and Engineering Specification

| Field | Value |
| --- | --- |
| Status | Living specification |
| Product version | 0.13.1 |
| Platform | macOS 13 or later |
| Repository | [./agent-monitor]() |
| Bundle identifier | `com.saivenkat.agentmonitor` |
| Last updated | 2026-12-12 |

This document is the source of truth for Agent Monitor's intended behavior. New work should begin by changing this specification and its acceptance criteria, followed by implementation and verification.

Implementation coverage and verification evidence for every functional requirement and acceptance criterion are recorded in [the feature audit](docs/feature-audit.md). A supported capability or a source check alone does not certify its runtime behavior.

**Reading this specification.** “Must” defines a requirement, “should” a recommendation, and “may” an optional behavior. Examples illustrate a rule; they do not restrict supported project names, models, or tasks. Requirement and acceptance-criterion IDs remain stable as the document evolves. The product version identifies the source baseline, not proof that every requirement has passed runtime verification; dated evidence belongs in the audit.

## 1. Product definition

Agent Monitor is a native macOS menu-bar application that discovers local AI coding-agent sessions and Codex sessions on explicitly configured SSH hosts. It summarizes their state and lets the user return to a session, edit its display labels, or organize it into virtual folders, with fork and close actions for local agents. A hideable translucent desktop board provides these interactions across Spaces; the menu-bar dropdown contains refresh configuration and Quit.

The supported local agents are Codex CLI and Claude Code. The terminal hosts are iTerm2, Terminal, VS Code, IntelliJ IDEA, Warp, and Ghostty, with the integration limits in section 3.

### 1.1 Goals

- Provide one compact view of supported local agents and opt-in remote Codex sessions.
- Make the task, project path, model, effort, terminal, and state understandable at a glance.
- Navigate to the exact terminal session when the host exposes a stable TTY-based interface.
- Keep row order stable while still placing the most recently selected session first.
- Preserve user-facing overrides and ordering across application restarts.
- Keep configuration and presentation on the Mac, fetching remote observations only through explicitly configured SSH connections.

### 1.2 Non-goals

- Background monitoring does not send prompts or terminal contents to a model service. Explicit assistant submissions may send bounded selected chat context through Codex, as described in FR-022.
- Editing the displayed model or effort does not reconfigure the running agent.
- Agent Monitor does not promise exact status or cache-expiry information when providers do not expose it.
- Precise navigation inside editor-integrated terminals is not supported without an editor extension.
- Terminal multiplexers such as tmux and GNU Screen are not resolved to their inner panes.

## 2. Product principles

1. **Stable before clever.** Background CPU changes must not continuously reorder rows.
2. **Provider data first, local inference second.** Structured metadata wins when it can be matched reliably.
3. **Be explicit about estimates.** Approximate cache and activity information must be visually labeled as approximate.
4. **Destructive actions require confirmation.** Closing a session must never happen from an accidental click.
5. **Degrade gracefully.** A missing session ID, terminal title, or Automation permission must not hide an otherwise valid session.

### 2.1 Shared terminology

| Term | Meaning |
| --- | --- |
| Source | The local Mac or one explicitly configured SSH alias. Identities and fresh observations are scoped to that source. |
| Live session / chat | A discovered interactive agent process, including its last known remote row while Disconnected. Provider archives are outside the live board. |
| Process birth | The process start time used with source, provider, and PID to distinguish a running instance from PID reuse. |
| Exact provider identity | A provider session ID matched to its process through an open Codex rollout ID or an exact Claude PID. Sharing a working directory is insufficient. |
| Metadata gap | A still-observed process temporarily lacks provider enrichment. This differs from process absence or an unavailable source. |
| Fresh observation | A newly completed, successful enumeration from the relevant source. Reusing a cached snapshot or refreshing another source does not count. |
| Original purpose / recent requests | Sanitized user-request excerpts from the exact Codex thread under FR-004; they describe requested work, not verified results. |
| Activation / selection | Activation navigates to a chat or observes its selected terminal. Bulk selection only checks cards for a later action. |

### 2.2 Side effects shared by all views

| Event | MRU / last accessed | Review acknowledgement | Completion sound |
| --- | --- | --- | --- |
| Activate a live row or assistant match; observe a newly selected supported terminal | Promote / record access | Acknowledge Review requested | None from activation |
| Search, filter, switch views, collapse groups, resize, or bulk-select cards | Unchanged | Unchanged | None |
| Edit display labels, move folders, or Apply/Undo assistant display changes | Unchanged | Unchanged | None |
| Provider rename or task-summary-only update | Unchanged | Unchanged | None |
| Newly observed work/completion | Unchanged | Follow FR-007 | Provider-confirmed completion only, under FR-016 |

Acknowledging Review requested does not clear a provider's Needs input state. First discovery, identity changes, and persisted timestamps follow their baseline rules in FR-007, FR-008, and section 7. These rules also apply when a chat is hidden by filters.

## 3. Supported environment

| Capability | iTerm2 | Terminal | VS Code | IntelliJ | Warp | Ghostty |
| --- | --- | --- | --- | --- | --- | --- |
| Detect CLI process | Yes | Yes | Yes | Yes | Yes | Yes |
| Resolve terminal TTY | Yes | Yes | Host-dependent | Host-dependent | Host-dependent | Host-dependent |
| Read selected session/title | Yes, via AppleScript | Yes, via AppleScript | No | No | No | No |
| Focus exact session | Yes | Yes | No; activate app | No; activate app | Activate app | Activate app |
| Selected-session MRU promotion | Yes | Yes | Explicit Agent Monitor click only | Explicit Agent Monitor click only | Explicit Agent Monitor click only | Explicit Agent Monitor click only |

VS Code Remote SSH is supported for Codex on Linux and macOS hosts with Python 3.7 or later. Remote rows open their project in VS Code; precise terminal focus, fork, and close are unavailable for those rows. Connections use the Mac's default OpenSSH configuration and require noninteractive authentication.

The table describes the intended integration contract. Installed terminal/provider versions, Automation permissions, and live remote connections require the integration checks in the audit.

Detection requires a discoverable interactive process with a TTY; a listed terminal does not guarantee readable titles or exact navigation. Automation denial reduces enrichment and focus precision without removing valid process rows.

## 4. Functional requirements

### FR-001 — Process discovery

The application must scan without blocking the main thread, at the configurable interval in FR-014. It must identify interactive Codex and Claude processes with a terminal TTY and exclude:

- desktop applications and helpers inside `.app/Contents/`;
- Codex `app-server` processes;
- MCP server processes;
- commands that merely contain the words `codex` or `claude`.

On the local Mac, executable identity must come from `proc_pidpath` when available; command-line tokenization is only a fallback. Process parsing must run with `LC_ALL=C` so decimal CPU values are locale-independent. A successful enumeration with no matching agents is an empty live result. Failed or unavailable enumeration is not an empty result and must follow section 9.

Implementation: [ProcessScanner.swift](Sources/AgentMonitor/ProcessScanner.swift)

### FR-002 — Agent metadata

The application must attempt to enrich discovered sessions with the structured provider fields available from the installed CLI:

- Codex: session ID, name, preview, model, reasoning effort, Git branch, state, and update time from `codex app-server`.
- Claude: session ID, PID, name, model/effort when available, working directory, state, and start time from `claude agents --json`.

Claude metadata must be matched by exact PID when available. Codex metadata must first be matched by the exact provider session ID parsed from the rollout file held open by that Codex process. For local Codex only, normalized working-directory matching is permitted when no exact process-to-session mapping is available. Remote Codex without an exact mapping receives no provider metadata, including when another identified process shares its directory.

Local directory matching is a heuristic fallback, not verified identity. It must not authorize exact-thread history retrieval, verified folder assignment, or exact history resumption. An exact Codex ID must be read directly even when it is absent from the bounded `thread/list` page; an unavailable exact read must not substitute another thread from the same directory.

The Codex app-server connection must keep standard input open until the requested asynchronous metadata responses (`thread/list` and/or exact `thread/read`) arrive or a bounded timeout expires. Receiving only the initialization response is not a successful metadata load.

Provider-generated names must be refreshed from each successful metadata load so a rename performed inside Codex or Claude Code appears automatically. A deliberate local Agent Monitor title override retains the highest priority defined in FR-004 until the user clears it by saving an empty name. Optional or differently shaped Claude model fields must not invalidate otherwise usable agent records; background records without an exact PID must never be attached to an interactive chat by directory alone.

Implementation: [SessionMetadataLoader.swift](Sources/AgentMonitor/SessionMetadataLoader.swift)

### FR-003 — Terminal metadata fallback

For iTerm2 and Terminal, Agent Monitor must attempt to match the process TTY to the host session and read:

- whether that terminal session is selected;
- the visible status-style header when present;
- otherwise, the terminal tab/session title.

A header in the form `MODEL EFFORT · PATH · TASK` must produce:

- title: `TASK`;
- model: `MODEL`;
- effort: `EFFORT` when it is one of `low`, `medium`, `high`, `xhigh`, `max`, or `ultra`.

Recognizable Claude model banners (for example `Opus 4.5 · Claude Max`) and explicit model-switch confirmations must also supply the model for that TTY. Prefer the most recent recognized header/confirmation; ordinary conversation text mentioning a model is not model evidence. Capture only bounded candidate status lines. Normalize known Claude provider IDs into readable family/version labels without guessing a version from an unversioned alias. Preserve unknown provider IDs and manual display overrides. A missing model remains unavailable rather than using global settings or another chat's model.

If terminal metadata cannot be read, scanning must continue without it.

Implementation: [TerminalSessionLoader.swift](Sources/AgentMonitor/TerminalSessionLoader.swift)

### FR-004 — Display title

The displayed title must use the first available value in this order:

1. user-defined local name;
2. meaningful provider-generated session name, such as `Match Status app design`;
3. task title from the live structured terminal header;
4. concise task label derived locally from a recent user request in the exact Codex thread, falling back to its original purpose when recent requests are unavailable;
5. meaningful terminal tab/session title;
6. provider preview/summary;
7. `Work in <project-name>`.

Automatic titles follow provider renames; new user requests update the work summary without replacing an available provider title. Neither operation changes MRU order, acknowledges review, or writes titles back into the running agent. Derived labels are computed locally without model calls.

Codex request context has one shared contract for naming, summaries, search, and the explicit assistant:

- **Identity and transport:** use `thread/turns/list` only for exact known thread IDs, on the Mac for local threads and over the configured SSH connection for remote threads. Directory-only metadata never authorizes a history request.
- **Recent window:** request one descending page of at most 20 turns with summary items; retain at most 20 meaningful user requests. The newest meaningful request supplies the fallback task excerpt. This is a turn window, not a promise to find 20 meaningful requests by paging further back.
- **Original purpose:** separately request one ascending page of at most 20 initial turns and take its first meaningful user request. Cache it independently after success, including after it leaves the recent window. If that page has no meaningful request, the original purpose remains unavailable; do not traverse the full transcript.
- **Bounds and cadence:** retain at most 4,000 sanitized characters per request, including the original purpose. Attempt recent and still-missing original-purpose lookups no more often than every 15 seconds per source/thread, including failed attempts. Stop original-purpose lookups after success while that exact thread remains observed. The poll interval and request latency can make updates slower than 15 seconds.
- **Content and lifetime:** consider user-message text only. Exclude tool/assistant output, context wrappers, fenced code, code-only messages, short acknowledgements, and transient UI text. Keep context in memory only and isolate it by source/thread. Failed or empty history lookups retain useful context while the exact identity remains observed. Losing that identity or a successful scan with no remaining sessions discards its context; a failed source enumeration is not proof of disappearance.

Unsupported or unavailable history falls back to existing title sources. Claude uses its current reported name or structured terminal task; no conversation contents are guessed when the provider exposes no task.

Bare folder names, folder-plus-number terminal labels, and generic provider/shell names must not hide a more useful task or summary. User-defined local names retain highest priority until cleared.

Double-clicking only the title must replace it with an inline text field. The non-editing title must remain selectable, but text selection must not consume the double-click edit gesture. Return or loss of focus saves; Escape cancels. Saving an empty name restores automatic naming. When no provider session ID is available, title persistence must use provider, path, and TTY so same-folder sessions remain independent.

Once a provider identity has been observed with a known process start time, a temporary metadata gap must retain that process's saved name. Edits during that gap use the known provider identity. Remote provisional identities also include the SSH host and process birth; they never use a local path/TTY key.

Implementation: [Models.swift](Sources/AgentMonitor/Models.swift), [SessionStore.swift](Sources/AgentMonitor/SessionStore.swift), and [Views.swift](Sources/AgentMonitor/Views.swift)

### FR-005 — Session details

Each row's main content column must present:

1. task title;
2. an optional work summary combining distinct meaningful recent requests, with provider preview/original-purpose/terminal fallbacks; display up to three lines and expose the bounded full summary as help text;
3. compact full path and optional Git branch;
4. terminal host, TTY, elapsed process time, and cache estimate.

During a search, a matching task excerpt may appear below these lines to explain a match outside the displayed details, as defined in FR-018.

The work summary is a local, bounded description of requested work, not a claim that the work is complete. It must remove duplicate requests and wrapper/acknowledgement text, contain at most 600 characters, and never trigger a background model request. The separate **Started:** label is removed; the original request remains searchable and available to the explicit assistant.

The detected or locally overridden `model effort` label must appear beneath the provider icon rather than sharing the path line. The icon column must remain compact, and the label must remain selectable and expose its full value as help text.

Local paths below the user's home directory must begin with `~/`; other local paths must begin at `/`. Remote paths remain absolute and must not be abbreviated against the Mac's home directory. An overflowing path line must show its trailing content by default and animate toward its beginning while hovered. Visible session text must be selectable and copyable.

### FR-006 — Model and effort overrides

Right-clicking or two-finger-clicking a row must offer **Edit Model & Effort…**. The editor must:

- show detected values when available;
- accept local display overrides;
- offer **Use Detected** to remove overrides even when detected values are unavailable;
- state that it changes Agent Monitor's display only.

Overrides must persist across restarts and must not inject commands into the agent terminal. Overrides entered before provider identity arrives must migrate to that exact running session when its ID becomes available, just as local titles do.

Saved overrides remain available during a temporary metadata gap when the learned provider identity is bound to the same known process start time. Editing or clearing them during that gap updates the provider's saved display preferences. A replaced process or thread must not receive provisional edits from its predecessor.

### FR-007 — Status model

The UI exposes four live states and a Disconnected state for unavailable remote snapshots:

| State | Indicator | Meaning |
| --- | --- | --- |
| Ready | Bright green dot | Idle and available for user interaction |
| In progress | Three animated green dots | Agent or relevant short-lived child work is active |
| Needs input | Red dot | Provider metadata reports approval or user input is required |
| Review requested | Dark green dot | A work cycle completed and awaits user review |
| Disconnected | Secondary-color dot | Last known remote snapshot; current activity is unavailable |

An explicit provider status is authoritative: Ready, Needs input, In progress, or a completed response must not be overridden by CPU usage or the process run-state flag. CPU and process run-state inference apply only when provider status is absent or unknown.

Status resolution must follow these rules:

1. **Source availability:** Disconnected replaces stale remote activity/input/review indicators. Reconnection alone is not evidence of a completion.
2. **Observed activity:** apply explicit provider states immediately and clear pending inference. Otherwise count the agent and relevant short-lived children, excluding known background services and children older than two minutes. After initial discovery, require two consecutive matching fresh observations from that source before applying an inferred change. A cached sample, one CPU spike, or one quiet sample cannot confirm a change.
3. **Baseline:** establish a baseline separately for each newly discovered process/provider chat, including chats discovered after launch. Already idle or completed chats appear Ready; explicit input requests remain Needs input and active work remains In progress. Codex `idle` means Ready rather than completion evidence.
4. **Review:** after the baseline, an observed work cycle reaching idle or a new explicit completion raises Review requested. A general thread update or rename is insufficient. Review is a local pending acknowledgement over an idle state; it survives unchanged idle scans until activation acknowledges it. Another completed cycle can request review again. Inferred cycles may raise visual review, but only provider-confirmed completions can chime under FR-016.
5. **Reset:** discard review and inference history when the process exits, its known birth changes, or its provider session identity changes. Preserving saved display preferences through a metadata gap must not restore an old provider activity/input state as current.

### FR-008 — Most-recently-used ordering

Rows must be sorted by most-recent use, descending. A session is promoted when:

- its terminal becomes the selected iTerm2 or Terminal session; or
- the user activates it from Agent Monitor.

Changing CPU/status while typing must not promote a row. The selected session's promotion timestamp must be strictly newer than every initialized row, including during the first scan. Equal timestamps must preserve the previous scanner order. Recency must persist across application restarts using the session ID when available and a provider/path/TTY fallback otherwise, with host/process scope for remote fallbacks. A metadata gap must not change the storage identity or ordering of a chat whose provider identity was learned with the same known process birth. Provisional use of a replaced process must not be transferred to its replacement.

Implementation: [SessionStore.swift](Sources/AgentMonitor/SessionStore.swift) and [RecencyOrdering.swift](Sources/AgentMonitor/RecencyOrdering.swift)

### FR-009 — Focus behavior

Outside selection mode, single- or double-clicking a row outside its title and action controls must activate that session. For local sessions:

- iTerm2 and Terminal: select the session whose TTY matches the process TTY, including the `/dev/` prefix.
- VS Code, IntelliJ, Warp, and Ghostty: activate the host application.
- Unknown host: no precise-focus guarantee.

AppleScript must receive the TTY through process arguments rather than source interpolation. Automation must execute away from the main thread so permission prompts do not freeze the UI.

Remote rows open their remote project in VS Code as defined in FR-021.

Implementation: [FocusController.swift](Sources/AgentMonitor/FocusController.swift)

### FR-010 — Fork behavior

The branch action for a local session must open a new terminal and run a provider-specific fork command in the session's working directory:

- Codex with ID: `codex fork <session-id>`
- Codex fallback: `codex fork --last`
- Claude with ID: `claude --resume <session-id> --fork-session`
- Claude fallback: `claude --continue --fork-session`

Arguments and working directories must be shell-escaped. iTerm2 is preferred for iTerm-hosted sessions; Terminal is the fallback. Failures must show a visible alert. Remote rows have no fork control, and the controller rejects remote fork requests.

Implementation: [ForkController.swift](Sources/AgentMonitor/ForkController.swift)

### FR-011 — Close behavior

The trailing × button of a local row must display a confirmation alert and then send `SIGTERM` only to that agent process. It must not close the terminal window. After the process exits, Agent Monitor must restore interactive terminal behavior on that exact validated TTY by disabling leftover TUI mouse, focus, alternate-screen, paste, and enhanced-keyboard modes and flushing queued mouse reports. It must never construct the TTY path from characters outside a validated terminal-device name. Invalid PIDs and termination failures must show an error alert. Remote rows have no close control, and the controller rejects remote close requests.

Implementation: [SessionController.swift](Sources/AgentMonitor/SessionController.swift)

### FR-012 — Cache estimate

Agent Monitor must not describe its cache value as an exact provider expiry. The current UI uses a conservative five-minute estimate from the latest observed activity:

- positive estimate: `Cache ~M:SS`;
- expired estimate: `Cache cold`, rendered in amber to distinguish expired cache state;
- insufficient data: `Cache unknown`.

OpenAI exposes cache-token usage and configurable retention, but not an exact per-session expiry timestamp. Official documentation says in-memory entries typically remain active for 5–10 minutes of inactivity, up to one hour; supported extended modes can retain entries for up to 24 hours. See [OpenAI Prompt Caching](https://developers.openai.com/api/docs/guides/prompt-caching/#cache-retention).

### FR-013 — Overlay

The hideable desktop overlay must be shown or brought forward when the Agent Monitor menu-bar icon is selected. It must:

- use a translucent material;
- float without activating itself;
- appear on every Space and alongside full-screen applications;
- be draggable and preserve its last valid screen position;
- allow resizing from its native edges and corners, without a visible resize arrow or movement instructions;
- automatically choose an initial height from session count until the user resizes it, then preserve that chosen width/height through scans, hide/show, and application restarts;
- keep its size and position within the current screen's usable area, including after restoring on a smaller or disconnected display;
- provide a macOS-style red close button at the top-left that hides the overlay without quitting Agent Monitor;
- provide the session board and all chat interactions in one place, with the menu-bar dropdown reserved for refresh interval and Quit.

The normal minimum size is 480 × 540 points. A smaller usable screen takes precedence over that minimum; the window must remain reachable. The chat list scrolls within the chosen dimensions, while the header, controls, and hide button remain available.

Implementation: [OverlayController.swift](Sources/AgentMonitor/OverlayController.swift), [OverlayLayout.swift](Sources/AgentMonitor/OverlayLayout.swift), and [Views.swift](Sources/AgentMonitor/Views.swift).

### FR-014 — Refresh configuration

The compact menu-bar dropdown must contain only the automatic refresh interval and Quit. Selecting the menu-bar icon also reveals or brings forward the desktop board; the dropdown must not duplicate its chat list, filters, folder controls, assistant, or remote controls. The refresh interval must accept a whole number of seconds from 1 through 60, show the current value, and apply changes immediately. It defaults to two seconds and persists across application restarts. No separate Settings popover is required.

Implementation: [SessionStore.swift](Sources/AgentMonitor/SessionStore.swift) and [Views.swift](Sources/AgentMonitor/Views.swift)

### FR-015 — Application icon consistency

The Agent Monitor menu-bar item and desktop-overlay header must use the same application symbol. Session activity must be communicated by row status indicators rather than changing the application symbol.

Implementation: [AgentMonitorApp.swift](Sources/AgentMonitor/AgentMonitorApp.swift), [Models.swift](Sources/AgentMonitor/Models.swift), and [Views.swift](Sources/AgentMonitor/Views.swift)

### FR-016 — Completion chime

Agent Monitor must play the subtle macOS `Tink` sound only when structured provider metadata reports that an LLM response has completed and is ready for review. CPU-derived visual activity transitions, including activity caused by the user typing and then pausing, must remain silent. Initial discovery of an already completed session, repeated completed scans, and transitions to **Needs input** must also remain silent. If multiple responses complete in one refresh, the app must play only one chime for that refresh.

Implementation: [Models.swift](Sources/AgentMonitor/Models.swift) and [SessionStore.swift](Sources/AgentMonitor/SessionStore.swift)

### FR-017 — Session board presentation

The masthead starts close below the native hide control, with minimal top inset rather than a large blank band. The desktop board uses warm paper surfaces, forest accents, a compact rounded masthead, serif chat titles, graphical folder cards, and provider-colored card edges. The compact menu dropdown uses the same palette but contains only refresh interval and Quit. A complementary dark palette follows the system appearance. Status indicators must retain the four live meanings and the remote Disconnected meaning, with visible text labels so color is not the only cue. Existing title selection, renaming, model overrides, focus, local fork/close confirmation, cache estimates, and MRU ordering remain available outside explicit selection mode. Disconnected rows remain in All and do not count as Working or Attention.

In live views, the desktop board must show totals with **All**, **Attention** (Needs input or Review requested), and **Working** (In progress) filters. The top main assistant is the only chat lookup field; there is no separate live-list or Recently closed search field. Select chats and New folder use matching compact icon toolbar controls with tooltips and accessibility labels, with a distinct active selection state. Main lookup matches all whitespace-separated query terms across the displayed title, provider, project/path, Git branch, displayed model/effort, terminal host, TTY, status, and available task context defined in FR-018. Filtering preserves the store's MRU order and never acknowledges or focuses a session. Counts describe the full live collection independently of query, grouping, or collapsed folders; Disconnected rows contribute only to All. Filter widths and count slots remain fixed as counts change; automatic scans must not change the selected filter. Search and filter selections belong to the board and do not require persistence. Empty discovery and no matching results have distinct messages; no-results offers a reset. Recently closed follows FR-024 instead of this live-count contract.

Scans run automatically without a manual refresh button, progress spinner, or per-scan status message. A quiet footer shows the configured refresh interval; the last completed update time is available in its help text. The store prevents overlapping scans without publishing scan-start and scan-end events to the UI. The overlay must accommodate the board controls and keep a bounded, scrollable session area that fits the screen.

Implementation: [Views.swift](Sources/AgentMonitor/Views.swift), [Models.swift](Sources/AgentMonitor/Models.swift), [SessionStore.swift](Sources/AgentMonitor/SessionStore.swift), and [OverlayController.swift](Sources/AgentMonitor/OverlayController.swift). No new persistence keys.

### FR-018 — Main lookup by current work

Search must find agents by terms in their available task context even when a manual name hides the task or an automatic title is truncated. Searchable context includes recent meaningful Codex user requests, the original request, the provider preview/summary, and the live terminal task title. Split the query on whitespace and require every term to match a case- and diacritic-insensitive substring somewhere in the session's combined searchable fields. Terms may match different fields or different requests; they need not form a phrase or whole word. An empty query leaves all sessions eligible for the current status filter. Replaced provider titles and model overrides remain excluded from search when they are no longer displayed.

Codex context must reuse FR-004's bounded lookup, sanitization, throttle, and in-memory caches. Search performs no extra history requests, model calls, or remote indexing, and never persists request-context fields or downloads full transcripts. Persisting user display labels or minimal closed-chat titles under section 7 and FR-024 is separate from retaining request history. Unsupported metadata falls back to the available summaries/terminal tasks, with Claude's current-request limitation unchanged.

When displayed details alone do not explain a match, show a bounded task excerpt around a matching query term beneath the normal row details. Selecting the result uses the existing row-focus behavior. Searching itself must leave names, review state, completion sound, MRU order, tab selection, and global counts unchanged. Clearing the query removes search excerpts while retaining the normal work summary. Failed/empty task lookups preserve the last useful context while that exact session remains observed.

Implementation: [Models.swift](Sources/AgentMonitor/Models.swift), [SessionMetadataLoader.swift](Sources/AgentMonitor/SessionMetadataLoader.swift), and [Views.swift](Sources/AgentMonitor/Views.swift). No new persistence keys.

### FR-019 — Folder organization and alternate views

The desktop board must persist the chosen view mode. Toolbar labels and their full names are:

| Toolbar label | Full view name | Grouping / order |
| --- | --- | --- |
| Recent | Recent | Flat MRU list |
| Folders | My folders | Nested virtual folders; MRU within each folder |
| Started | Date started | Local calendar day of creation; newest dates and times first |
| Last used | Last accessed | Local calendar day of actual access; newest dates and times first |
| Projects | Working directory | Source and normalized full working-directory path; MRU within each group |
| Recently closed | Recently closed | Saved closures under FR-024 |

Custom folders form a nested virtual hierarchy, independent of filesystem directories. The masthead **New folder** button opens the folder-name editor directly; it is not a dropdown. Folder management remains in each folder header’s action menu. Users can create a path such as `Work/Exports`, move a chat into an existing or new folder, rename a folder, and remove a folder tree without terminating chats or modifying files. Folder removal requires confirmation and returns affected live chats to Unfiled. Empty custom folders remain available outside searches/status filters.

Folder assignments and hierarchy persist across restarts. Exact provider identity is preferred only when verified against the process; provisional process assignments migrate when that identity arrives. A new process or changed provider identity must not inherit an unrelated chat's folder. Losing metadata temporarily must retain the running process's assignment. Search and status filters apply before grouping, reveal matching descendants, and retain existing row actions. Grouping may organize the filtered MRU sequence as specified in the table; it never changes the stored MRU timestamps. Equal date values retain their incoming relative order. Unknown dates/directories have explicit fallback sections.

Date started uses provider creation time when available, otherwise the process start time or a stable estimate from process age. Last accessed records actual board/terminal selections, persists them, and must not treat provider update times, polling, naming, search, or folder moves as access. A session never observed as selected belongs in Not accessed yet. Grouping changes must not affect review state, completion sounds, or tab selection.

Forks launched by Agent Monitor inherit the parent's custom folder, including its nested path. Correlate the new process using the TTY returned by the newly created terminal, provider kind, process start time, and a bounded launch receipt; never guess using the working directory. Preserve provisional inheritance through late exact identity. Failed/expired launches and existing processes must not consume inheritance. External CLI forks without a launch receipt remain Unfiled. Pending receipts expire after two minutes.

Implementation: [SessionOrganization.swift](Sources/AgentMonitor/SessionOrganization.swift), [SessionStore.swift](Sources/AgentMonitor/SessionStore.swift), [ForkController.swift](Sources/AgentMonitor/ForkController.swift), and [Views.swift](Sources/AgentMonitor/Views.swift).

### FR-020 — Visual selection and bulk grouping

The desktop board exposes the icon tabs and view names in FR-019. A compact header, equal-width status pills, graphical folder headers, and visible folder action menus keep organization discoverable. Recently closed uses the history behavior in FR-024 rather than live status filters or bulk selection.

Select enters a board-local selection mode with checkable chat cards and a count. Clicking a card in this mode only changes the selection; it must not focus, rename, fork, close, acknowledge, or record access. Select all applies to the current search/status results. Changing search/status removes hidden selections. Closing a process or changing its verified identity removes its selection; late metadata enriches the selection identity and subsequent metadata gaps retain it.

Group selected opens a visual folder chooser with a preview of the chosen chats. Users can choose an existing folder, create a nested path, or unfile the chats. The store validates the entire batch before changing assignments or creating folders, so a stale selection cannot cause a partial move or orphan folder. Cancel retains selection; successful grouping exits selection and displays Folders. Grouping retains existing review, MRU, dates, sound, and fork-inheritance behavior. Selection itself is not persisted.

Implementation: [OrganizationViews.swift](Sources/AgentMonitor/OrganizationViews.swift), [Views.swift](Sources/AgentMonitor/Views.swift), [SessionOrganization.swift](Sources/AgentMonitor/SessionOrganization.swift), and [SessionStore.swift](Sources/AgentMonitor/SessionStore.swift).

### FR-021 — Codex in VS Code Remote SSH

Users can add an explicit SSH host alias through a Remote hosts panel. Connections use the existing default OpenSSH configuration and agent, with batch authentication and normal host-key verification. No password/key material is stored. A bounded read-only Python 3.7+ collector on Linux or macOS discovers that user's interactive Codex processes and exact open rollout IDs. Provider metadata and bounded task context use the existing Codex app-server requests over SSH, with no directory-only identity guesses. Remote polling is independent of local scans, occurs at least five seconds apart subject to the refresh timer/connection latency, and does not confirm an unchanged remote CPU sample more than once. Local samples likewise cannot be confirmed by a remote-only refresh. SSH requests have a 15-second deadline, an 8 MiB response limit, and bounded diagnostics. The collector returns at most 256 sessions and 4,096 relevant processes.

Remote chats appear in the same board with a host label, search, naming, date/directory views, and persistent custom folders. Process and provider identities must include the SSH host, so identical PIDs, thread IDs, or paths on different machines never collide. Disconnects retain the last snapshot with an explicit Disconnected state; old working/input states must not be presented as current. Failed hosts retry with bounded backoff, and disabling a host immediately removes its rows without terminating remote agents.

Selecting a remote chat opens its working directory in VS Code Remote SSH. Precise integrated-terminal selection is unavailable. Fork and close controls apply only to local sessions; remote monitoring must never pass a remote PID to a local signal or a remote path to a local fork command. Remote hosts are opt-in and no archived/recent SSH destination is contacted automatically.

Implementation: [RemoteModels.swift](Sources/AgentMonitor/RemoteModels.swift), [RemoteCollector.swift](Sources/AgentMonitor/RemoteCollector.swift), [RemoteSessionLoader.swift](Sources/AgentMonitor/RemoteSessionLoader.swift), [RemoteHostsView.swift](Sources/AgentMonitor/RemoteHostsView.swift), [SessionStore.swift](Sources/AgentMonitor/SessionStore.swift), [SessionOrganization.swift](Sources/AgentMonitor/SessionOrganization.swift), and [FocusController.swift](Sources/AgentMonitor/FocusController.swift).

### FR-022 — Ask about chats and update display details

The desktop board exposes a compact Ask / Update box near the top. Its default scope is all live rows, including chats hidden by board filters; an explicit bulk selection limits the scope to those chats. Disconnected rows supply last-known context only and must remain labeled Disconnected. Local chat lookup also includes recently closed entries using saved metadata only, while explicit model display-update scope remains live chats only. An explicit bulk selection limits local lookup to those live chats. State the scope before submission. Accept 1–50 chats and a nonempty request of at most 4,000 characters; an invalid scope prompts the user to narrow it rather than silently omitting chats.

Local quick actions summarize available recent context and original purpose, find chats by topic, and propose restoring provider titles without making a model call. Custom questions and display requests use an explicit Codex CLI option and the user's existing Codex sign-in. Only bounded metadata and the sanitized request context in FR-004 are supplied. Name suggestions must consider the supplied recent window and original purpose together. Chats share a 60,000-character task-context budget, with at most 12,000 per chat and space reserved across available requests so a long newest turn cannot crowd out the others. These limits cover request excerpts; the complete serialized metadata/question payload is separately capped at 160,000 bytes. The assistant does not load full transcripts or send commands into monitored chats.

Responses can explain the available context, return up to ten ranked matching chat IDs with short supporting reasons, and propose title, displayed model/effort, and board-view changes. Topic questions such as `find chats about DRQS tickets` must return selectable matches even when the topic is absent from the displayed title. Only supplied opaque IDs are accepted; the model cannot supply executable commands, URLs, or PIDs. Clicking a match revalidates its live process/provider identity and uses the normal terminal/VS Code navigation, review acknowledgement, and access behavior. Returning matches never navigates automatically and requires no display-edit Apply step. Main assistant lookup labels every match Live or Recently closed. If several chats match, it presents a selectable list with a request to narrow by project, task, provider, or time; a follow-up narrows the available candidates. A broad request asks for clarification instead of guessing. All alternatives remain accessible (paged or scrollable), with the total count visible. Live activation revalidates identity; a closed match reveals its current history entry and requires a separate explicit Resume action, never an automatic launch. Local lookup can inspect the complete in-memory live/history collection; the 1–50-chat model submission cap does not silently truncate local lookup. Local topic search uses the same bounded context, ignores conversational filler words, and preserves stable order for equally relevant results.

A preview precedes Apply for display edits, and the last applied update can be undone during the board's lifetime. Apply and Undo validate the complete batch against live process/provider identities and conflicting display edits before any write. A nonempty name suggestion also requires its recent-request and original-purpose context to remain unchanged. A proposed view change requires the current view to match the preview snapshot. Closed/replaced chats, unknown/duplicate response IDs, unsupported fields, and malformed/oversized output are rejected. Response JSON is limited to 65,536 bytes. For editable labels, `null` leaves a field unchanged, an empty string clears its override, and a nonempty string sets an override; Undo restores override values rather than freezing detected labels. Changes affect Agent Monitor preferences only, preserve source isolation, MRU, review state, dates, and sounds, and never change the monitored agents' model, files, or running tasks. Restoring provider titles clears only the requested local overrides where a provider title is available.

Codex runs only on explicit submission, as a cancellable, ephemeral request with a 90-second deadline in an empty temporary directory with read-only sandboxing, user-configured tools/plugins/hooks disabled, no project instructions, and structured output. The UI explains that the supplied chat context goes to the model through Codex. Missing CLI/authentication, timeouts, cancellation, and unavailable context have actionable outcomes; background refresh never submits an assistant request.

Implementation: [ChatAssistant.swift](Sources/AgentMonitor/ChatAssistant.swift), [AssistantCodexClient.swift](Sources/AgentMonitor/AssistantCodexClient.swift), [AssistantStore.swift](Sources/AgentMonitor/AssistantStore.swift), [AssistantController.swift](Sources/AgentMonitor/AssistantController.swift), [ChatAssistantView.swift](Sources/AgentMonitor/ChatAssistantView.swift), and [Views.swift](Sources/AgentMonitor/Views.swift).

### FR-023 — One-command update and startup

The executable root [start.sh](start.sh) must run from any working directory, update its checkout from the current branch's configured upstream using a fast-forward-only pull, run the existing complete test/package/signature/version verification, and open the newly built app. A failed pull or verification must stop before quitting the current monitor. It must not reset/stash local changes or create merge commits. Git reports edits that prevent an update and diverged histories.

Git update and diff checks must write directly to the terminal without opening a pager or merge-message editor. An executable [start.command](start.command) supports double-clicking from Finder and delegates to the same script, preserving arguments and exit status.

After verification succeeds, the launcher gracefully quits a running Agent Monitor and waits a bounded time for it to exit before opening the exact `dist/Agent Monitor.app` bundle. A failed quit or process lookup stops with an actionable message. The launcher restarts only the monitor; Codex/Claude sessions continue running. `--help` exits successfully without Git, build, or application operations. Startup is intended for a normal macOS terminal; it does not bypass restrictions of the calling environment.

Packaging must preserve an unchanged signed bundle when its executable, Info.plist, selected signing identity, and recorded packaged executable match and its signature verifies. Select a reusable certificate through `AGENT_MONITOR_SIGN_IDENTITY`, a previously successful saved certificate SHA-1, or the dedicated valid `Agent Monitor Local` certificate. A missing explicitly selected/saved certificate or an ambiguous name must stop instead of changing identities. When no certificate is configured or available, explain that ad-hoc signing can cause macOS permission prompts to return after code updates. Sign and verify a staged bundle before replacing an existing app; a build/signing failure must preserve it. Never create/trust certificates or reset permission grants automatically. The complete verification includes repeatable packaging checks using fake build/signing commands; these do not certify the real signature or macOS grants.

### FR-024 — Recently closed chats

The **Recently closed** icon tab records closures observed while Agent Monitor is running. Retain at most 200 entries across all sources for 30 elapsed days (30 × 24 hours), including across restarts; discard expired entries and then the oldest excess entries. Do not import provider archives or infer exits that occurred while monitoring was stopped. Group entries by their saved custom-folder ID using its current nested path; entries whose folder was removed fall back to working directory and source host, as do unfiled chats. Sort groups by their latest closure and chats newest first. A group shows at most three rows in an independently scrollable region, while the outer list scrolls through additional groups. The Recently closed tab has no dedicated search field. Chat lookup is requested through the main assistant; any closed-chat lookup uses only saved title, provider/model/effort, current folder path, working directory, and host, using FR-018's term-matching rules over these saved fields. The live All/Attention/Working filters and bulk-select controls are absent in this tab.

Require the previously observed chat to be absent from two successive successful fresh observations of its source before declaring it closed. Reappearance before confirmation clears the pending absence. Use the first missing observation as the closure timestamp; this is an observed time, not an exact provider exit time. Failed local process enumeration, stale SSH snapshots, disconnects, paused/removed hosts, metadata gaps, and view/search changes do not advance closure confirmation. A resumed exact provider chat is removed from closed history. Live process replacement cannot inherit its predecessor's identity. Persist only the display title, provider/session identity when verified, folder/path/source, displayed model/effort, terminal preference, and closure timestamp; never persist work summaries, original/recent request-context fields, terminal contents, or commands.

An identified local chat can be resumed in a new terminal using `codex resume <session-id>` or `claude --resume <session-id>` in its saved directory. Shell-quote the directory and every argument; require a valid exact ID and absolute working directory. Never fall back to `--last`/`--continue` for history. Remote entries offer the existing VS Code project navigation and a copyable exact resume command, without running a local command against a remote path. Entries without a usable exact ID/directory remain visible with an explanation that exact resume is unavailable. Resumption starts only after an explicit user click, preserves the saved custom-folder assignment and manual labels, and leaves history visible until that chat is observed running again. An unavailable provider archive produces a visible launch/resume error rather than selecting another chat.

Implementation: [SessionHistory.swift](Sources/AgentMonitor/SessionHistory.swift), [SessionStore.swift](Sources/AgentMonitor/SessionStore.swift), [OrganizationViews.swift](Sources/AgentMonitor/OrganizationViews.swift), [Views.swift](Sources/AgentMonitor/Views.swift), [ProcessScanner.swift](Sources/AgentMonitor/ProcessScanner.swift), and [ForkController.swift](Sources/AgentMonitor/ForkController.swift).

### FR-025 — Browse available side chats

Each live session card has a text button named **Side chats**. Clicking it highlights the main card and compresses its main content to a left column; a scrollable single-choice list of related live terminal sessions and native attached Codex conversations appears on the right inside the same rounded box, without a modal sheet. A collapse control restores the normal card. This includes side panes sharing the main terminal process. There is no manual linking/unlinking workflow. Opening/dismissing the list does not activate or acknowledge a chat.

Separate-terminal relationships require exact provider parent/fork metadata or a validated two-minute fork receipt. Native Codex side panes use its read-only local `threads.attached_thread_parent_id` metadata, not `parentThreadId` (subagent lineage) or folder/name guesses. The explicit lookup reads only child ID, owner ID, name, and absolute working directory, excludes archived entries, and has a three-second/512-KiB/256-entry bound. No transcript or turn content is read or persisted. Unsupported database schemas or permissions must produce an actionable error rather than a false empty list. Remote paths never read the Mac's local database.

A process-verified exact owner may load immediately. If a daemon-backed TUI exposes only a heuristic thread match, the picker must identify the matched main conversation and ask the user to confirm its exact provider ID before reading attached metadata. Confirmation is scoped to this lookup; it never promotes a heuristic to process-verified identity or authorizes unrelated history retrieval.

Selecting an attached Codex conversation must navigate to the owning main terminal and display the chosen side pane within that same Codex session. It must not resume the conversation in a new terminal or send a prompt. Revalidate the child/owner relationship and original main-process snapshot before navigation. Opening/collapsing the inline list must not change MRU/access/review; terminal activation follows normal activation rules. If the installed Codex version exposes no safe exact-pane bridge, focus the main terminal and explicitly explain that the side tab still needs manual selection. This fallback is not completion of automatic pane-selection acceptance; record the integration gap in the audit. Do not inject guessed keystrokes or claim that an exact pane was selected.


## 5. Interaction contract

| Gesture/control | Result |
| --- | --- |
| Single click outside title/actions, outside selection mode | Promote and navigate to session; acknowledge pending review |
| Double click outside title/actions, outside selection mode | Same as single click |
| Double click title, outside selection mode | Edit local title |
| Right click / two-finger click row, outside selection mode | Offer Edit Model & Effort… in the context menu |
| Branch icon (local chats) | Fork session into a new terminal |
| Row × icon (local chats) | Confirm and terminate session process |
| Remote chat card, outside selection mode | Open its project in VS Code Remote SSH |
| Remotes footer button | Add, pause, or remove an SSH host and inspect its connection status |
| Ask / Update box | Find or ask about selected/all live chats, or preview display changes |
| Assistant match card | Revalidate and open the selected live chat |
| Apply changes / Undo last display update | Validate the full batch, then update or restore monitor display preferences |
| Red overlay close button | Hide the desktop overlay; keep Agent Monitor running |
| Agent Monitor menu-bar icon | Show or bring forward the desktop overlay and open the menu |
| Overlay native edge or corner | Resize the overlay and remember its dimensions |
| Status indicator | Informational only |
| Provider icon | Identifies Codex (`</>`) or Claude (sparkles) |
| All / Attention / Working | Filter visible sessions without changing their MRU order |
| Search / Clear filters in a live view | Match displayed details and bounded task context / clear query and restore All |
| Select / checked chat cards | Select several visible chats without focusing or acknowledging them |
| Group selected | Preview selection and create, choose, or clear its folder assignment |
| Folder header … | Create subfolder, rename, or remove the folder tree |
| Recently closed tab | Browse saved closures by folder with three visible rows per independently scrollable group |
| Closed chat Resume / Copy command / Open project | Resume an exact local chat, copy an exact command, or open a remote project, respectively |

## 6. Architecture

| Component | Responsibility |
| --- | --- |
| [AgentMonitorApp.swift](Sources/AgentMonitor/AgentMonitorApp.swift) | Application lifecycle, menu-bar scene, shared stores |
| [ProcessScanner.swift](Sources/AgentMonitor/ProcessScanner.swift) | Process discovery, ancestry, host identification, activity inference |
| [SessionMetadataLoader.swift](Sources/AgentMonitor/SessionMetadataLoader.swift) | Codex and Claude structured metadata |
| [TerminalSessionLoader.swift](Sources/AgentMonitor/TerminalSessionLoader.swift) | TTY-to-terminal mapping, selected session, visible title/header |
| [RemoteModels.swift](Sources/AgentMonitor/RemoteModels.swift) | SSH configuration, source-scoped session identity, remote status, VS Code project URLs |
| [RemoteCollector.swift](Sources/AgentMonitor/RemoteCollector.swift) | Bounded Linux/macOS process collector executed on explicitly configured SSH hosts |
| [RemoteSessionLoader.swift](Sources/AgentMonitor/RemoteSessionLoader.swift) | Bounded SSH transport, snapshot validation, CPU deltas, exact metadata, disconnection cache/backoff |
| [RemoteHostsView.swift](Sources/AgentMonitor/RemoteHostsView.swift) | Add/pause/remove remote hosts and show connection diagnostics |
| [ChatAssistant.swift](Sources/AgentMonitor/ChatAssistant.swift) | Bounded scoped context, structured proposals, validation, and undo records |
| [AssistantCodexClient.swift](Sources/AgentMonitor/AssistantCodexClient.swift) | Ephemeral isolated Codex execution, structured JSON parsing, timeout/cancellation, tool exclusions |
| [AssistantStore.swift](Sources/AgentMonitor/AssistantStore.swift) | Verified context snapshots, match navigation, provider-title restoration, atomic display Apply/Undo |
| [AssistantController.swift](Sources/AgentMonitor/AssistantController.swift), [ChatAssistantView.swift](Sources/AgentMonitor/ChatAssistantView.swift) | Asynchronous requests and compact launcher, local actions, answer/preview display |
| [Models.swift](Sources/AgentMonitor/Models.swift) | Domain types and derived presentation values |
| [SessionStore.swift](Sources/AgentMonitor/SessionStore.swift) | Refresh orchestration, review acknowledgement, MRU ordering, local overrides |
| [SessionOrganization.swift](Sources/AgentMonitor/SessionOrganization.swift) | Persistent folder hierarchy, verified assignments, fork inheritance, creation/access dates, and grouping |
| [SessionHistory.swift](Sources/AgentMonitor/SessionHistory.swift) | Source-confirmed closures, minimal durable history, retention/folder grouping, exact resume commands |
| [ClaudeModelPolicy.swift](Sources/AgentMonitor/ClaudeModelPolicy.swift) | Claude model ID normalization and bounded header/confirmation recognition |
| [OrganizationViews.swift](Sources/AgentMonitor/OrganizationViews.swift) | Icon view tabs, folder cards, visual group chooser, move menu, and folder dialogs |
| [FocusController.swift](Sources/AgentMonitor/FocusController.swift) | Existing-session navigation |
| [ForkController.swift](Sources/AgentMonitor/ForkController.swift) | Safe provider-specific fork commands and terminal creation |
| [SessionController.swift](Sources/AgentMonitor/SessionController.swift) | Confirmed process termination |
| [OverlayController.swift](Sources/AgentMonitor/OverlayController.swift) | Floating panel lifecycle, sizing, and position |
| [OverlayLayout.swift](Sources/AgentMonitor/OverlayLayout.swift) | Persistent user size, initial automatic sizing, and screen-constrained geometry |
| [Views.swift](Sources/AgentMonitor/Views.swift) | Menu, overlay, rows, status indicators, editors |

The local scanner and remote loader run on independent detached utility tasks. Published session state and all AppKit/SwiftUI mutation remain on the main actor. Separate in-flight guards privately prevent overlapping scans within each pipeline; local and remote work may run concurrently. A timer tick during an in-flight scan must not queue another overlapping scan. The configured interval schedules attempts, not a guarantee that slow requests complete at that rate. Remote configuration generations reject results from an obsolete host list. CPU-only state changes are stabilized using fresh samples from their own source before review acknowledgements and completion generations are computed.

## 7. Identity and persistence

Local runtime row identity preserves the agent PID. Remote runtime identity additionally includes the SSH alias and process start time, so the same PID on multiple machines or a recycled remote PID cannot share row state. Durable remote provider identities include the SSH alias and provider; local provider keys remain compatible with earlier versions. Fallback remote keys include process identity instead of relying on directory/TTY alone. Folder identities require process-verified provider IDs and preserve assignments through temporary metadata gaps.

Runtime row identity, durable display preferences, and verified provider identity serve different purposes. A local PID locates a row but does not prove that it still represents the same chat. A fallback path/TTY key keeps unidentified rows separate but does not authorize exact-thread operations. Different configured SSH aliases remain separate sources even if they connect to the same physical machine; the monitor does not deduplicate host aliases.

The store separately tracks known process start times and provider identities. A provider identity learned with a known birth may supply saved name/model/effort preferences, cache identity, and MRU identity while metadata is temporarily missing for that same birth. It must not hydrate stale provider activity or task context. An identity observed without a known birth must not be bound to a later unidentified process solely because the PID matches. A changed birth, provider, or agent clears process-local review/inference/cache/recency trackers and pending overrides. Provisional terminal preferences and provisional MRU entries from the replaced row are discarded; durable preferences for its exact provider chat remain available if that chat is resumed.

| UserDefaults key | Purpose |
| --- | --- |
| `customSessionNames` | Local title overrides |
| `customSessionModels` | Local model display overrides |
| `customSessionEfforts` | Local effort display overrides |
| `sessionLastUsedAt` | Durable MRU timestamps |
| `sessionOrganization` | Virtual folder tree, assignments, start/access dates, and bounded pending fork receipts |
| `sessionViewMode` | Shared persistent board grouping selection |
| `recentlyClosedChats` | Up to 200 minimal closed-chat metadata records for 30 days; no work summaries or request text |
| `remoteHosts` | Explicit SSH aliases and enabled flags; no credentials or conversation text |
| `assistantUsesCodex` | Allow explicit custom assistant submissions through Codex; quick actions remain local |
| `overlayIsVisible` | Overlay visibility |
| `overlayPosition` | Overlay origin |
| `overlaySize` | User-chosen overlay width/height; absent until the first manual resize |
| `refreshInterval` | Automatic scan interval in seconds |

Request-context caches, work summaries, review acknowledgements, inferred activity, cache countdowns, bulk selections, search/status filters, and assistant previews/Undo records are runtime state, not durable conversation storage. Display titles and labels may be saved under the keys above, including when derived from a request; this does not permit serializing the underlying original/recent request fields. Closing and reopening the assistant panel retains its state only during the board's lifetime.

This is a new application with no existing preference store. Legacy bundle preference migration is not required.

## 8. Privacy and permissions

- Process observations and preferences are collected and managed on the Mac, with remote observations fetched only from enabled SSH hosts. The explicit Codex assistant is a separate data-sharing action: its supplied metadata includes names, project paths, host aliases, status, provider/model/effort labels, work summaries, and bounded original/recent request excerpts. The launcher and panel identify that behavior before submission. Background refresh and local quick actions do not invoke a model.
- Remote collectors do not collect process environments, terminal screens, or conversation files; they inspect process metadata and rollout filenames. Task requests use the existing bounded provider API and remain in memory only. No collector installation or listening port is needed, and no host is contacted without being explicitly added and enabled.
- Reading and focusing iTerm2 or Terminal requires macOS Automation permission.
- Background system helpers use a neutral `/` working directory; provider metadata lookups use the temporary directory. They must not inherit a protected project folder. Directory filters and exact chat IDs remain explicit provider API inputs.
- Reusable code signing and unchanged-bundle preservation follow FR-023. Keep the bundle identifier stable. First-time folder/Automation grants remain macOS decisions; an ad-hoc build cannot promise permission continuity across executable changes.
- Terminal inspection is limited to bounded candidate status headers, recognized model banners, and explicit model-switch confirmations. Raw terminal contents are not persisted or sent to the assistant. Derived task/model labels may become display metadata and be included in an explicit assistant submission; saved display titles follow section 7.
- Recently closed retains only the minimal display metadata in FR-024. It never serializes the original/recent request fields or work summary. Removing or pausing a remote host stops monitoring it; already saved history follows its normal retention policy.
- Denied Automation permission must degrade to process/provider metadata rather than stopping scans.
- Agent Monitor must never interpolate untrusted TTY or command values into AppleScript source.

## 9. Failure behavior

| Failure or observation | Required result |
| --- | --- |
| Successful process enumeration finds no matching agents | Remove absent live rows; advance history confirmation only for that freshly sampled source. |
| Local process enumeration fails or is unavailable | Retain the last successful local snapshot. Do not advance inferred activity, review/completion events, or closure confirmation from the failed attempt. |
| `lsof`, provider metadata, history, or terminal enrichment fails | Continue with discovered processes and available enrichment. Apply section 7's identity/preference continuity and FR-004's exact-context lifetime rules; do not treat missing enrichment as process exit. |
| SSH or remote collector fails | Retain that host's last rows as Disconnected, suppress stale activity/attention, expose a bounded diagnostic in Remotes, and retry with 5–60-second backoff subject to polling. Local scanning continues. |
| Host is paused or removed | Remove its live rows immediately, reject obsolete in-flight results, and leave remote agents running. Do not create closed-history entries from this configuration change. |
| Fork, resume launch, or close fails | Show a visible error; never substitute an unrelated history chat or terminate the terminal window. |
| Precise focus fails | Activate the owning application when possible; retain the documented precision limits. |
| Assistant request or validation fails | Show the actionable error and apply no partial display changes. Local quick actions remain available without CLI/authentication. |

Process-ancestry cycles must terminate safely. Locale differences must not invalidate numeric process parsing. Background failure handling must preserve the quiet refresh presentation in FR-017 rather than producing per-scan alerts.

## 10. Acceptance criteria

### AC-001 — Discovery correctness

Given interactive Codex and Claude processes with TTYs, when a scan completes, then each appears once and desktop helpers, app-server processes, and unrelated command lines do not appear. A successful enumeration with no agents clears absent live rows. Failed or unavailable enumeration retains the last successful snapshot and advances neither inferred activity nor closure confirmation.

### AC-002 — Terminal-derived title

Given a visible terminal header `GPT-5.6-Sol high · ~/workspace/project · Build monitor`, no local overrides, and unavailable provider metadata, when the row renders, then the title is `Build monitor` and `GPT-5.6-Sol high` appears beneath the provider icon.

### AC-003 — Stable recency

Given several rows initialized at the same time, when one is the selected terminal session, then it sorts first with a strictly newer timestamp. If another row is discovered while that terminal remains selected, the selected terminal stays first. Continued CPU/status updates do not reorder it. Switching to another terminal promotes that terminal once.

### AC-004 — Persistent recency

Given an MRU order, when Agent Monitor restarts and the same sessions remain, then persisted timestamps restore that order before new explicit selection changes it.

### AC-005 — Title editing

Given a session row, when the title is double-clicked and a value is submitted, then the new title appears on the desktop board and survives restart. Escape leaves the previous value unchanged.

### AC-006 — Model/effort editing

Given detected model/effort values, when a local override is saved from the context menu, then the label beneath the provider icon shows the override and the running agent receives no terminal input. **Use Detected** restores detected values.

### AC-007 — Precise focus

Given an iTerm2 or Terminal session with TTY `ttys012`, when its row is activated, then the script compares against `/dev/ttys012` and selects the matching session.

### AC-008 — Safe fork

Given a working directory containing spaces or shell metacharacters, when Fork is selected, then the generated command quotes the directory and every argument and opens the appropriate provider fork.

### AC-009 — Safe close

Given a valid session, when × is clicked, then no signal is sent before confirmation. Confirming sends `SIGTERM` to the agent PID and leaves the terminal open; after the PID exits, terminal input is usable and mouse movements do not appear as escape-sequence text. Cancelling changes nothing.

### AC-010 — Honest cache display

Given observed activity but no provider expiry timestamp, a positive local five-minute estimate renders as `Cache ~M:SS`. At expiry it becomes `Cache cold`; without sufficient observations it is `Cache unknown`. No form claims an exact provider expiry.

### AC-011 — Overlay close behavior

Given the desktop overlay is visible, when its red top-left close button is clicked, then the overlay is hidden and Agent Monitor continues running in the menu bar. Selecting the Agent Monitor menu-bar icon shows it again without requiring another control.

### AC-012 — Configurable refresh

Given the refresh interval is changed directly in the menu panel, when the value is set from 1 through 60 seconds, then the automatic timer is rescheduled immediately, the selected value remains visible in that panel, and it is restored after relaunch. Values loaded outside the supported range are clamped safely.

### AC-013 — Completion chime

Given provider metadata reports a session as working, when a later refresh reports its response as ready for review, then one subtle chime plays. A newer explicit provider completion may also chime when a short response completed between refreshes; a generic idle-thread timestamp update is insufficient evidence. Further unchanged refreshes do not replay it, an initially completed session makes no sound, and CPU activity from typing never triggers a chime.

### AC-014 — Expired cache color

Given a session's estimated cache window has expired, when its runtime details render, then `Cache cold` appears in amber while the other runtime text retains its secondary color.

### AC-015 — Provider-generated title

Given Codex app-server sends initialization before a delayed `thread/list` response, when metadata is loaded, then Agent Monitor keeps the connection open for the list response and displays its meaningful provider-generated session name ahead of terminal/request/folder fallbacks, even when recent task context is available.

### AC-016 — Independent title editing

Given two sessions from the same provider and working directory but different TTYs, when one title is double-clicked and renamed, then the inline editor opens and only that session receives the persistent override. Single-click dragging over the non-editing title remains available for text selection.

### AC-017 — Exact Codex metadata matching

Given multiple Codex processes in the same working directory with different open rollout files, when sessions are scanned, then each process receives metadata whose session ID matches its rollout filename. Exact active threads must be read directly even when they are outside the bounded thread-list page; a failed exact read does not substitute a same-directory thread. Closing one process and starting a different provider chat must not reuse the closed chat's provider title, local override, or persisted recency. Resuming the same exact provider chat may restore its durable preferences under section 7.

### AC-018 — Provider rename refresh

Given a session without a local Agent Monitor title override, when its name changes in Codex or Claude Code provider metadata, then the next successful metadata refresh replaces the displayed title without changing MRU order.

### AC-019 — Session board filtering

Given mixed session states and providers, Attention shows only Needs input and Review requested, Working shows only In progress, and All includes every live row, including Disconnected rows. Filtering preserves the incoming MRU sequence; grouped views then apply FR-019's presentation order without changing recency. Searching for multiple terms finds a session only when every term matches its displayed details or available task context, including displayed local title/model overrides. Counts stay based on the full live collection regardless of query or grouping. No matches offers Clear filters, while no discovered processes prompts the user to start Claude or Codex.

### AC-020 — Session board appearance

Given the desktop board in light or dark appearance, only the top main lookup field is present (no second search field), the masthead has no excessive top padding, and it has legible text, provider accents, visible status names, and bounded scrolling. The menu-bar dropdown contains only refresh interval and Quit, and selecting the icon reveals the board. No resize arrow or movement instructions appear. Automatic refresh runs without a Rescan button, spinner, or flashing scan text. Tabs retain their selection and dimensions while counts update only with the displayed session states. Long titles and details must not push actions outside the card. Overlay close, dragging, title editing, context-menu editing, focus, fork, and confirmed close retain their existing behavior.

### AC-021 — Stable activity counts

Given an explicitly idle/review-requested provider session, high CPU or a runnable process flag must not move it into Working. Given a session with unknown provider state, one transient CPU activity or quiet sample leaves its displayed status and Attention/Working counts unchanged; two consecutive matching samples apply the inferred change. An explicit provider state applies on the first sample, with idle/completed discovery used as a Ready baseline rather than an unread-work alert. A discarded activity spike must not generate a review cycle or undo an acknowledgement.

### AC-022 — Attention requires newly observed work

Given any number of already idle or completed sessions at launch, their first scan shows Ready and zero Attention entries unless a provider explicitly requires input. Subsequent unchanged idle scans, metadata timestamp changes, renames, and newly discovered old sessions do not request review or chime. An observed work cycle completing raises Review requested; selecting it acknowledges it until the next completion. Replacing a process/provider session starts a fresh baseline rather than inheriting unread work.

### AC-023 — Overrides and recency survive metadata changes

Given a session whose provider ID is not yet available, a saved title, model, or effort override still appears when its exact provider ID arrives. Clearing overrides with Use Detected works with and without detected values and removes pending overrides so they cannot return on a later scan.

Given a provider identity observed with a known process birth, temporarily missing metadata preserves saved names, model/effort overrides, MRU order, and existing access dates for that same process. Edits and resets during the gap save to that provider identity and survive restart once it is identified again. Reusing the PID with a different birth or switching its provider thread creates a fresh review/inference baseline and does not inherit provisional edits, cache, or recency. An identity learned without a birth is not assumed during an unidentified observation. Matching local/remote PIDs remain independent, and remote disconnection stays Disconnected without attention or chimes.

### AC-024 — Provider titles and work summaries

Given an exact Codex session with provider title `Match Status app design`, recent requests update a bounded, deduplicated work summary while that title stays stable. A provider rename refreshes the title; local manual names still win. Without a meaningful provider title, the structured terminal task and newest useful request supply fallbacks, including when 19 newer turns contain only acknowledgements. An initial request found within the first 20 turns remains independently cached and searchable, but no **Started:** line is rendered. No useful request in that first page leaves the origin unavailable without further transcript paging. The origin lookup stops after success, retries missing context on the task throttle, stays isolated to its thread/source, and is discarded with the exact-session cache. A short acknowledgement, context-only turn, tool output, or failed history lookup does not replace useful context. No history is requested for ambiguous directory-only matches. Title/summary updates preserve ordering, review acknowledgement, and completion sound.

### AC-025 — Find an agent by its work

Given an agent named `Morning work` whose recent request describes reducing approval churn in the export pipeline outside its displayed title, searching `export approval` finds it and shows a task excerpt near a matching term. Terms may match across project details and separate requests, including an original purpose no longer in the recent window. Matching ignores case and accents and accepts substrings, so `export` also matches `exports`; a query containing an absent term excludes the chat. The result sequence retains MRU before grouping and can be activated using normal navigation. Clearing the query removes search excerpts without changing ordering, the work summary, or review state. Context stays limited to 20 sanitized recent requests plus the original request from the exact session, with unavailable-history and Claude fallbacks as in FR-018.

### AC-026 — Organize chats and inherit folders on fork

Clicking the masthead New folder button immediately opens the name editor without a menu. Given `Work/Exports` and `Personal` folders, moving chats into them produces a persistent nested My folders view. Renaming Work retains its descendant assignments. Removing Work returns those chats to Unfiled without affecting their agent processes. Forking an Exports chat assigns only the new process on the returned TTY to Exports; an unrelated same-directory process, failed/expired launch, or existing PID cannot consume the receipt. Inheritance survives late exact provider identity and relaunch; replacing that identity does not carry the folder forward.

### AC-027 — Alternate date and directory views

Given chats from multiple local days/directories, Date started groups by chat creation/process start, Last accessed groups by actual selection time, and Working directory distinguishes full paths even when folder names match. Polls and metadata edits do not change access dates. Never-selected sessions show Not accessed yet. Changing view, searching, collapsing folders, and switching status tabs preserve review acknowledgement and completion sound; search reveals matching nested results and clearing restores normal groups.

### AC-028 — Select and group chats visually

Given several chats in different folders, Select reveals checkable cards. Clicking two cards changes only their selection, and Group selected previews those chats. Applying an existing folder or new `Work/Exports` folder moves both together; Unfiled clears both assignments. Cancel in the chooser retains selection. Successful grouping clears selection and shows Folders; Done in the selection toolbar exits selection without moving chats. Search/status changes remove hidden selections. Metadata gaps preserve verified selection identity, while a replaced chat or reused PID is removed. If any submitted snapshot is stale, neither assignments nor a new folder are partially created. Review state, MRU, start/access dates, and completion sounds remain unchanged.

### AC-029 — Monitor explicitly configured SSH hosts

Given an existing VS Code Remote SSH alias with noninteractive SSH access and Python 3.7+, adding it under Remotes displays that user's interactive remote Codex chats with host labels. Exact rollout IDs receive their own task metadata; an unidentified same-directory process cannot consume another thread's metadata. Host/task searches and folder/date views work, while identical local/remote PIDs, thread IDs, and paths retain independent names, configuration, recency, and assignments. Clicking a row opens the remote project in VS Code with path punctuation escaped. Remote fork/close controls are absent and controller guards reject remote actions. Linux CPU uses fresh counter deltas and resets when a PID's start time changes; polling the other source cannot confirm a cached CPU observation.

### AC-030 — Remote failure and configuration lifecycle

Given previously connected remote chats, an SSH/collector failure changes them to Disconnected without generating attention or a completion chime from the failed observation. A bounded diagnostic is available in Remotes and retries back off automatically. Local scanning continues independently. Pausing/removing the host immediately removes its rows, rejects in-flight obsolete results, and leaves remote processes running. Enabled/paused configuration survives restart, startsAutomatically=false initiates no network work, and malformed aliases/snapshots are rejected. No additional host is discovered or contacted automatically.

### AC-031 — Ask and preview display updates

Given several chats and two selected cards, the top assistant uses only those two chats and labels that scope. With no selection it includes all live rows even when board filters hide some; Disconnected context remains labeled as last known. A zero-chat or over-50-chat scope is rejected without a model call or silent truncation. Summarize and topic search work without Codex; `find DRQS related tickets` finds a chat whose request context covers DRQS while its title does not. Custom questions return ranked selectable known chat IDs with supporting reasons; clicking revalidates the live identity before normal navigation and a replaced/closed target is rejected. Questions alone have no display edits and never auto-focus a match. Use provider titles previews clearing only manual overrides with an available provider title. Name suggestions receive the original purpose separately from up to 20 recent requests, preserving space for older turns even when the newest request is long. Requests for names/model labels/effort/view show before/after values and require Apply. No monitored agent receives input or changes its actual model/files/task. Undo restores previous overrides without freezing previously detected values. Close/reopen of the panel retains its last update and Undo during the board's lifetime.

### AC-032 — Assistant validation and isolation

Given a pending batch, replacing/closing any targeted chat or making a conflicting display edit rejects the whole Apply. A nonempty name suggestion is also rejected if its recent-request context or original purpose changed, including when the purpose first arrives after submission. A view proposal is rejected if the view changed after preview. A conflicting override/view change after Apply rejects the whole Undo. Display edits use FR-022's null/empty/value semantics; unrelated folder assignments, source identities, review states, MRU, access/start dates, and completion sounds remain unchanged. Unknown/duplicate chat IDs, unsupported fields/views, malformed/oversized output, and tool-call events cannot produce display changes. No project/user-configured tools or instructions are loaded for the model request; stdin carries bounded context, the temporary file contains only the response schema, and cancellation/90-second timeout terminates only the assistant's helper. Missing CLI/authentication leaves local quick actions available. Automated polling never starts Codex assistant work.

### AC-033 — Resize and restore the overlay

Given the desktop overlay, dragging a native edge/corner changes its width and height within usable screen bounds, without a separate resize arrow or movement instructions. Rows use the available space and the session list scrolls; the hide button and board controls remain reachable. Automatic refresh, changed chat counts, filters, grouping, selection, and assistant use do not reset a manually chosen size. Hide/show and relaunch restore the saved dimensions and position. Missing/corrupt size preferences use the initial automatic size. An oversized or offscreen saved frame is fitted to an available display, including displays with negative coordinates; a smaller screen may reduce the normal minimum. Resizing does not alter chat metadata, selection, ordering, or review state.

### AC-034 — Update, verify, and launch from one command

Given a checkout with an upstream and the required macOS tools, running `./start.sh` fast-forwards the branch, passes the complete verification, then starts the packaged app. An already running monitor is quit first and a new process uses the built bundle; monitored chats retain their processes and metadata. Launching the script by its absolute path from another directory performs the same workflow. Double-clicking `start.command` in Finder runs that workflow in Terminal. Git update and diff checks do not open a pager or merge-message editor. A conflicting/diverged pull or failed test/build skips quitting and launching; a failed quit or process check skips launch and prints an actionable error. The launcher never forces a merge, discards local work, or force-kills sessions. `--help` on either launcher prints usage without performing the workflow.

With unchanged build inputs and a valid recorded signature, packaging leaves the existing bundle in place. A configured or saved certificate remains selected on the next launch, and a missing/ambiguous certificate, failed build, failed signing, or failed staged verification preserves the previous app. A changed executable is signed with the same selected certificate. The dedicated local-certificate setup is documented, and ad-hoc mode explains its permission limitation without changing system trust or permission settings.

### AC-035 — Accurate Claude model labels

Given Claude API model values as strings or supported nested ID/display-name objects, usable records still decode when another record has malformed optional fields. Known versioned IDs display a readable family/version, aliases do not invent versions, unknown IDs are preserved, and manual overrides win. A TTY with a recognizable Claude banner or newer model-switch confirmation supplies its own latest model when exact provider metadata is absent. Conversation mentions and Codex headers cannot supply a Claude model, and same-directory background jobs cannot supply another chat's model.

### AC-036 — Recently closed folder view

Given five observed chats in one custom folder and chats in other project folders, two successive successful source scans in which they are absent add them to Recently closed, using the first absence as closure time. Reappearance between those scans clears the pending closure. Groups and entries appear newest first; each group's viewport shows at most three rows and scrolls to its remaining entries while the outer list scrolls to other groups. The Recently closed tab has no search field; current folder names/removal fallback, persistence, 30-elapsed-day/200-entry retention, and local/remote identity separation behave as in FR-024. One missing scan, a failed process scan, an SSH outage, and pausing/removing a host do not create closed entries. Exact local Resume uses the saved chat ID and absolute directory with safely quoted arguments; unidentified chats cannot resume a different chat, remote entries never run a local resume, and a chat observed running again leaves the closed list without losing its folder assignment or manual labels. Saved history contains no work summary or original/recent request-context fields.

### AC-037 — Browse side chats and clarify central lookup

Clicking New folder opens the name editor directly. Clicking a live card's **Side chats** button highlights and compresses the main card with a right-hand inline single-choice list in the same box (no sheet), including native attached Codex conversations (even without their own process/TTY), related terminal sessions, and verified fork launches. Selecting a live candidate activates its terminal. An attached candidate is revalidated, its owning terminal is focused, and its selected native side pane should be displayed in that same terminal; no new terminal/resume is launched. If exact pane selection is unavailable, the UI labels manual tab selection as required and the audit retains this acceptance gap. Stale/replaced/deleted/detached targets are rejected. Opening/cancelling the list changes no MRU/review/access state. There is no Link existing or Unlink action, no manual association persistence, and unrelated same-directory chats do not appear. The screenshot-style attached conversation is discovered from read-only attached_thread_parent_id metadata. A heuristic main-owner match requires explicit confirmation; errors are distinguished from genuine empty lists. Asking the main assistant for a topic returns labeled Live and Recently closed candidates; multiple matches show an accessible list and a narrowing question. Follow-up answers narrow that list without automatically opening/resuming a chat. Recently closed has no separate search field.

## 11. Verification strategy

The XCTest suite covers the following areas. Executed test counts, versions, dates, and outcomes belong in the feature audit rather than serving as a fixed requirement here.

- [ProcessScannerTests.swift](Tests/AgentMonitorTests/ProcessScannerTests.swift): discovery/false positives, host ancestry, child activity, provider/terminal metadata, command quoting, cache states, and recency ties.
- [SessionStoreTests.swift](Tests/AgentMonitorTests/SessionStoreTests.swift) and [SessionContinuityTests.swift](Tests/AgentMonitorTests/SessionContinuityTests.swift): review/chimes, stable persistent ordering, late/missing metadata, process/thread replacement, durable display preferences, and side effects of organization.
- [SessionBoardTests.swift](Tests/AgentMonitorTests/SessionBoardTests.swift), [SessionNamingTests.swift](Tests/AgentMonitorTests/SessionNamingTests.swift), and [SessionTaskSearchTests.swift](Tests/AgentMonitorTests/SessionTaskSearchTests.swift): status filtering, inference stabilization, task naming, bounded/throttled context, multi-term matching, Unicode, and task excerpts.
- [SessionOrganizationTests.swift](Tests/AgentMonitorTests/SessionOrganizationTests.swift): nested folders, atomic bulk moves, verified selection, fork receipts/expiry, local-day grouping, and start/access dates.
- [RemoteSessionTests.swift](Tests/AgentMonitorTests/RemoteSessionTests.swift): SSH boundaries, project URLs, snapshots, exact metadata, CPU deltas/PID reuse, backoff, independent machines/sources, and paused configuration.
- [ChatAssistantTests.swift](Tests/AgentMonitorTests/ChatAssistantTests.swift): scoped context, DRQS/topic matches, ranked-ID validation, stale/source-isolated navigation, atomic Apply/Undo, conflict rejection, provider-title restoration, isolated CLI arguments/events, and size limits.
- [ClaudeModelTests.swift](Tests/AgentMonitorTests/ClaudeModelTests.swift): model ID/alias formats, latest banner/confirmation, TTY/provider isolation, optional model shapes, and manual-label precedence.
- [SessionHistoryTests.swift](Tests/AgentMonitorTests/SessionHistoryTests.swift): confirmed exits, failed enumeration, metadata gaps/replacements, host disconnect/pause isolation, folder grouping/renames, minimal persistence, retention, resumption identity, and quoted exact commands.
- [OverlayLayoutTests.swift](Tests/AgentMonitorTests/OverlayLayoutTests.swift): saved manual size independent of chat count, invalid preferences, screen fitting with negative coordinates, smaller displays, and anchored corner resizing.

Tests use fixtures and isolated preferences; they do not open terminals, contact SSH hosts, or make model calls. Each of the 37 acceptance criteria maps to automated coverage and manual integration steps in [the audit matrix](docs/feature-audit.md#acceptance-criterion-traceability). The startup shell script has syntax/help checks and a separate external-terminal acceptance check; it does not add XCTest methods.

Run the repeatable verification from a normal macOS terminal in the repository:

```bash
./scripts/verify-app.sh
```

This checks whitespace/plist syntax, runs the complete XCTest suite, and only then packages the release app, verifies its signature, and checks the packaged version/build. Any failure stops later stages. It records the commit, working-tree state, source version/build, Swift version, and stage logs under `.build/verification/<run>/`. A test failure never proceeds to packaging. To run just the suite, use `swift test`.

Source parsing, non-UI compilation, test-source type-checking, collector AST validation, and shell syntax checks are useful partial evidence. They do not execute assertions, fully type-check/render SwiftUI, or certify integrations. If the execution environment blocks XCTest or app builds, record the blocked stage and run the same verification command in a normal terminal; do not report a compiler-only check as a passing suite.

After a successful build, run the audit's UI smoke steps on the packaged version, including supported terminal focus/fork/close, overlay/Spaces/appearance, a real configured Linux/macOS SSH host, and explicit Codex assistant requests/cancellation. Runtime evidence must record the tested version/commit, result, and any unavailable integrations. Packaging/signature success alone does not satisfy those checks.

## 12. Build and release

Normal update, verification, build, and startup:

```bash
./start.sh
```

The launcher runs a fast-forward-only upstream pull and [verify-app.sh](scripts/verify-app.sh), then quits any previous monitor and opens the verified bundle. Use it in a normal macOS terminal, or double-click [start.command](start.command) in Finder. Calling either launcher by its absolute path also works outside the checkout directory. Git paging and merge-message editing are disabled for the workflow. Pull/test/build errors stop before restarting the app; quit failures ask the user to quit the monitor from its menu and rerun. Codex and Claude processes remain running.

Development run:

```bash
swift run AgentMonitor
```

Application bundle:

```bash
./scripts/verify-app.sh
open "dist/Agent Monitor.app"
```

Quit any previous Agent Monitor before opening the verified bundle; otherwise Launch Services may activate the existing version. Verify the footer reads **v0.13.1**. The verification script does not quit/relaunch the app or certify visual/integration behavior.

The lower-level packaging script may use direct `swiftc` compilation only when SwiftPM fails with the known `PlatformPath` SDK-lookup error. Other compiler failures must stop packaging and preserve the previous bundle. That packaging fallback is not a substitute for a passing test suite.

See [Keeping permissions across updates](README.md#keeping-permissions-across-updates) for dedicated local-certificate setup or selecting an existing signing identity. Unchanged verified bundles are reused; code updates use the selected reusable certificate when available. Ad-hoc signing remains supported but cannot preserve a certificate identity across executable changes. Signing-key availability is checked before building, and a replacement bundle must pass staged signature verification before installation.

## 13. Known limitations

- Provider state and macOS CPU are imperfect proxies for agent activity. Responses entirely between polls can be missed when only generic idle-thread timestamps are available; those timestamps are deliberately not treated as proof of completion.
- If a local Codex process's rollout file cannot be inspected, same-directory matching falls back to newest provider metadata and may remain ambiguous because Codex thread listings do not expose the terminal PID. Remote processes require exact IDs for provider details and otherwise show process fallbacks.
- Terminal-header extraction depends on Automation access and recognizable `·`-separated content.
- Only iTerm2 and Terminal support exact TTY focus and selected-session MRU detection.
- Cache expiry is estimated; no exact provider timestamp is available.
- tmux and GNU Screen obscure the visible inner session.
- Remote support is limited to Codex visible to the SSH user on Linux/macOS with Python 3.7+. It uses the default OpenSSH configuration, cannot complete interactive authentication prompts, and opens remote projects without selecting an exact terminal. Remote fork/close are unavailable.
- Assistant answers and chat matches are limited to available original/recent requests and metadata, not full transcripts or verified work results. Custom questions need a compatible signed-in Codex CLI and use its default authentication/model; user provider/profile/tool configuration is intentionally not imported. Local topic search matches words rather than performing full semantic retrieval. AI name suggestions become manual display names until cleared; Use provider titles restores automatic titles where available.
- Some Claude CLI versions do not expose interactive PID/model fields. In hosts without readable Claude model banners, the model remains unavailable rather than being inferred from global settings.
- Recently closed records observed exits only while monitoring runs, has 30-day/200-entry retention, and cannot resume unidentified chats. Remote history opens the project and offers a copyable command; it does not select or create an integrated terminal automatically.

## 14. Spec-driven development workflow

Every behavioral change should follow this sequence:

1. Add or amend a numbered requirement in this specification.
2. Add or amend at least one observable acceptance criterion.
3. Identify affected architecture components and persistence keys.
4. Implement the smallest change satisfying the criterion.
5. Add focused automated coverage, including a regression test for bug fixes.
6. Run the complete test/package/signature verification and the affected manual acceptance checks; record source-only checks and unavailable runtime evidence separately.
7. Update the product version when shipping a new build.
8. Commit the specification, implementation, and tests together.

For documentation refinements that preserve intended behavior, validate requirement IDs, cross-references, local links, and consistency with the acceptance criteria. They do not require a product-version bump or application rebuild. Clarifying the contract does not upgrade prior source checks into runtime verification; the audit retains its tested version and date.

The latest requirement-by-requirement audit and outstanding runtime checks are recorded in [docs/feature-audit.md](docs/feature-audit.md).

A change is done only when its specification and code agree, its acceptance criteria are verified, the app degrades safely when metadata or permissions are unavailable, and the working tree contains no unrelated modifications.


