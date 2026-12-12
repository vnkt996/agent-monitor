# Shared domain contracts

`Models.swift` defines `AgentSession` with defaultable memberwise initialization. Required fields: `provider`, `pid`, `tty`, `workingDirectory`. Local `id` is PID; `processKey` also includes provider/source/birth and validates actions. Remote `id` includes the source alias and birth. `providerSessionID` alone is insufficient: `identityVerified` must indicate process-exact matching before `exactIdentity` is usable.

`SessionIdentityState.resolve` returns a preference key and remembers exact identity only with a known process birth. Missing enrichment retains that key for the same birth, never provider status or context. Successful disappearance uses `retain`; failed enumeration never calls it. Provider-thread replacement uses a new exact key and reducer baseline; callers must discard predecessor provisional preferences on replacement. `SessionActionSnapshot` requires process and exact identity to match, so stale actions fail closed.

`SessionPreferences` stores only named section 7 display dictionaries and MRU. Its generic label access is for customSessionNames/Models/Efforts only. `migrateProvisional` moves those labels and MRU to a verified identity without overwriting existing exact preferences. Organization migration is owned by SessionOrganization. Request context is not Codable. No legacy preference migration exists.

`SourceObservation` contains one fresh successful enumeration with source-local monotonically increasing generation, observation time, and sessions. Failed enumeration preserves prior rows without calling activity/history reducers. Configuration removal is a distinct operation, not successful-empty enumeration.

`SessionStatusReducer.observe(ActivityObservation)` is pure in-memory policy; a generation reused for the same process is ignored. Unknown provider activity uses two matching fresh samples; authoritative states apply immediately. A new process or provider identity establishes baseline. Pass `disconnected=true` on SSH failure; reconnect baselines silently. `.completed(token)` identifies explicit completion; generic idle/update timestamps use `.ready`, never completion. The caller coalesces `shouldChime` to one sound per refresh. Activation calls `acknowledge`; it does not clear Needs input. `CacheEstimate` uses latest observed activity and 300 seconds.

`RecencyOrdering` uses stable input ties and strictly newer promotion timestamps. Only activation/new supported-terminal selection writes recency/access. `AgentSession.lastUsedAt/lastAccessedAt` are optional; never-accessed is distinct from creation time. `RemoteHost.projectURL` encodes a VS Code Remote SSH absolute project path; aliases must pass validation.

Store transaction API details (display revision, source generation, folder batch, assistant Apply/Undo) are owned by the store integrator. They must validate all supplied `SessionActionSnapshot`s before any mutation and compare display/view/context revisions for assistant conflict rejection. Feature callers must not directly mutate preferences.

All blocking service interfaces are injected by their adapters; main-actor stores consume completed immutable value observations. Work summaries, original/recent requests, reviews/inference, cache values, selections, filters, assistant preview/Undo remain memory only.
