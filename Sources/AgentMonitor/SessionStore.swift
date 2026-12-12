import AppKit
import Combine

@MainActor
final class SessionStore: ObservableObject {
    @Published private(set) var sessions: [AgentSession] = []
    @Published var errorMessage: String?
    @Published var viewMode: SessionViewMode { didSet { preferences.defaults.set(viewMode.rawValue, forKey: "sessionViewMode") } }
    @Published var refreshInterval: Int { didSet { let value = min(60, max(1, refreshInterval)); if value != refreshInterval { refreshInterval = value }; preferences.refreshInterval = value; schedule() } }
    @Published private(set) var lastUpdated: Date?
    let organization: SessionOrganization
    let history: SessionHistory
    let sideChats = SessionSideChats()
    private let focusSession: (AgentSession) async throws -> Void
    private let revalidateSideChat: (CodexSideThread, String) async throws -> CodexSideThread
    private let preferences: SessionPreferences
    private var identity = SessionIdentityState()
    private var statuses = SessionStatusReducer()
    private var resolvedKeys: [String: String] = [:]
    private var recency: [String: Date] = [:]
    private var timer: Timer?
    private var scanning = false
    private var generation: UInt64 = 0
    private var sourceGenerations: [SessionSource: UInt64] = [:]
    private var selectedProcess: String?

    init(defaults: UserDefaults = .standard, startsAutomatically: Bool = true,
         focusSession: @escaping (AgentSession) async throws -> Void = { try await FocusController().activate($0) },
         revalidateSideChat: @escaping (CodexSideThread, String) async throws -> CodexSideThread = { try await CodexSideChatLoader().revalidate(target: $0, parentID: $1) }) {
        self.focusSession = focusSession
        self.revalidateSideChat = revalidateSideChat
        preferences = SessionPreferences(defaults: defaults)
        organization = SessionOrganization(defaults: defaults)
        history = SessionHistory(defaults: defaults)
        refreshInterval = preferences.refreshInterval
        viewMode = SessionViewMode(rawValue: defaults.string(forKey: "sessionViewMode") ?? "") ?? .recent
        recency = (defaults.dictionary(forKey: "sessionLastUsedAt") ?? [:]).compactMapValues { $0 as? Date }
        if startsAutomatically { schedule(); Task { await refresh() } }
    }
    private func schedule() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: Double(refreshInterval), repeats: true) { [weak self] _ in Task { @MainActor in await self?.refresh() } }
    }
    func refresh() async {
        guard !scanning else { return }
        scanning = true
        defer { scanning = false }
        do {
            let observed = try await ProcessScanner().scan()
            let metadata = await SessionMetadataLoader().enrich(observed)
            let terminal = await TerminalSessionLoader().enrich(metadata)
            generation += 1
            ingest(SourceObservation(source: .local, generation: generation, observedAt: Date(), sessions: terminal))
        } catch { /* Failed enumeration is not an empty snapshot; keep quiet and retain rows. */ }
    }
    func ingest(_ observation: SourceObservation) {
        guard observation.generation > (sourceGenerations[observation.source] ?? 0) else { return }
        sourceGenerations[observation.source] = observation.generation
        let previous = Dictionary(uniqueKeysWithValues: sessions.map { ($0.processKey, $0) })
        var shouldChime = false
        let oldKeys = resolvedKeys
        var next = observation.sessions.map { raw -> AgentSession in
            var session = raw
            if let replaced = sessions.first(where: { $0.id == raw.id && $0.processKey != raw.processKey }), replaced.exactIdentity == nil {
                for field in ["customSessionNames", "customSessionModels", "customSessionEfforts"] { preferences.setLabel(nil, key: field, identity: replaced.fallbackPreferenceKey) }
                recency.removeValue(forKey: replaced.fallbackPreferenceKey)
            }
            let key = identity.resolve(raw)
            if raw.processStartTime != nil, raw.exactIdentity != nil, let old = previous[raw.processKey], old.exactIdentity == nil, let oldKey = oldKeys[old.processKey], oldKey == old.fallbackPreferenceKey, oldKey != key {
                preferences.migrateProvisional(from: oldKey, to: key)
                if let date = recency.removeValue(forKey: oldKey), recency[key] == nil { recency[key] = date }
            }
            resolvedKeys[session.processKey] = key
            session.customName = preferences.label("customSessionNames", identity: key)
            session.customModel = preferences.label("customSessionModels", identity: key)
            session.customEffort = preferences.label("customSessionEfforts", identity: key)
            let update = statuses.observe(ActivityObservation(processKey: session.processKey, providerIdentity: session.exactIdentity, source: session.source, generation: observation.generation, observedAt: observation.observedAt, providerActivity: session.activity, inferredActive: session.cpuUsage > 1 || session.isRunning, disconnected: session.isDisconnected))
            session.status = update.status
            session.lastActivityAt = update.lastActivityAt
            session.lastUsedAt = recency[key]
            session.lastAccessedAt = organization.accessedAt(for: session)
            shouldChime = shouldChime || update.shouldChime
            return session
        }
        history.observe(SourceObservation(source: observation.source, generation: observation.generation, observedAt: observation.observedAt, sessions: next), folderID: { organization.folderID(for: $0) })
        organization.bind(next, source: observation.source, now: observation.observedAt)
        identity.retain(next, source: observation.source)
        statuses.retain(processKeys: Set(next.map(\.processKey)), source: observation.source)
        let selected = next.first(where: \.selected)?.processKey
        let selectionChanged = selected != nil && selected != selectedProcess
        if let selected, selectionChanged || next.contains(where: { previous[$0.processKey] == nil }), let index = next.firstIndex(where: { $0.processKey == selected }) {
            let key = resolvedKeys[selected] ?? next[index].preferenceKey
            recency[key] = RecencyOrdering.promotionTime(now: observation.observedAt, initialized: Array(recency.values))
            if selectionChanged {
                next[index].lastAccessedAt = observation.observedAt
                organization.recordAccess(next[index], at: observation.observedAt)
            }
            if selectionChanged { statuses.acknowledge(processKey: selected); if next[index].status == .reviewRequested { next[index].status = .ready } }
        }
        selectedProcess = selected
        let retained = sessions.filter { $0.source != observation.source }
        sessions = stableSort(retained + next)
        sideChats.observe(sessions)
        lastUpdated = observation.observedAt
        preferences.defaults.set(recency, forKey: "sessionLastUsedAt")
        if shouldChime { NSSound(named: "Tink")?.play() }
    }
    private func stableSort(_ values: [AgentSession]) -> [AgentSession] {
        values.enumerated().sorted { a, b in
            let x = recency[resolvedKeys[a.element.processKey] ?? a.element.preferenceKey] ?? .distantPast
            let y = recency[resolvedKeys[b.element.processKey] ?? b.element.preferenceKey] ?? .distantPast
            return x == y ? a.offset < b.offset : x > y
        }.map(\.element)
    }
    func activate(_ session: AgentSession) {
        guard let current = sessions.first(where: { SessionActionSnapshot(session).matches($0) }) else { errorMessage = "This chat changed or closed."; return }
        let key = resolvedKeys[current.processKey] ?? current.preferenceKey
        let now = Date()
        recency[key] = RecencyOrdering.promotionTime(now: now, initialized: Array(recency.values))
        organization.recordAccess(current, at: now)
        statuses.acknowledge(processKey: current.processKey)
        sessions = stableSort(sessions.map { row in var copy = row; if row.processKey == current.processKey { copy.lastAccessedAt = now; if copy.status == .reviewRequested { copy.status = .ready } }; return copy })
        preferences.defaults.set(recency, forKey: "sessionLastUsedAt")
        Task { do { try await focusSession(current) } catch { errorMessage = error.localizedDescription } }
    }
    func setLabels(_ session: AgentSession, name: String? = nil, model: String? = nil, effort: String? = nil) {
        guard let index = sessions.firstIndex(where: { SessionActionSnapshot(session).matches($0) }) else { errorMessage = "This chat changed or closed."; return }
        let key = resolvedKeys[session.processKey] ?? session.preferenceKey
        for (value, field) in [(name,"customSessionNames"),(model,"customSessionModels"),(effort,"customSessionEfforts")] {
            if let value { preferences.setLabel(value, key: field, identity: key) }
        }
        sessions[index].customName = preferences.label("customSessionNames", identity: key)
        sessions[index].customModel = preferences.label("customSessionModels", identity: key)
        sessions[index].customEffort = preferences.label("customSessionEfforts", identity: key)
    }
    func fork(_ session: AgentSession) { Task { do {
        guard sessions.contains(where: { SessionActionSnapshot(session).matches($0) }) else { throw OrganizationError.staleSelection }
        let launchedAt = Date()
        let existing = Set(sessions.map(\.processKey))
        let tty = try await ForkController().fork(session)
        sideChats.recordFork(parent: session, tty: tty, launchedAt: launchedAt, existingProcessKeys: existing)
        if let folderID = organization.folderID(for: session) { organization.addForkReceipt(ForkReceipt(provider: session.provider, tty: tty, launchedAt: launchedAt, folderID: folderID, existingProcessKeys: existing)) }
    } catch { errorMessage = error.localizedDescription } } }
    func group(_ snapshots: [SessionActionSnapshot], folderID: UUID?, newPath: String?) throws {
        try organization.assign(snapshots, live: sessions, folderID: folderID, newPath: newPath)
        viewMode = .folders
        objectWillChange.send()
    }
    func resume(_ chat: ClosedChat) { Task { do {
        guard chat.source.isLocal, chat.canResume, let id = chat.providerSessionID else { throw CommandError.failed("Exact local resume is unavailable.") }
        let args = chat.provider == .codex ? ["codex", "resume", id] : ["claude", "--resume", id]
        _ = try await ForkController().launch(directory: chat.workingDirectory, arguments: args, preferITerm: chat.terminalHost == .iterm2)
    } catch { errorMessage = error.localizedDescription } } }
    func openAttachedSideChat(_ target: CodexSideThread, parent: AgentSession, ownerID: String) async throws {
        guard let current = sessions.first(where: { SessionActionSnapshot(parent).matches($0) }),
              current.providerSessionID == ownerID, current.source.isLocal, current.provider == .codex else {
            throw CommandError.failed("The main chat changed or closed. Open Side chats again.")
        }
        _ = try await revalidateSideChat(target, ownerID)
        guard sessions.contains(where: { SessionActionSnapshot(parent).matches($0) && $0.providerSessionID == ownerID }) else {
            throw CommandError.failed("The main chat changed while loading. Open Side chats again.")
        }
        // Native pane selection has no external Codex control API. Focus only the
        // validated owning terminal; never resume the side thread in another terminal.
        guard let main = sessions.first(where: { SessionActionSnapshot(parent).matches($0) }) else {
            throw CommandError.failed("The main chat changed. Open Side chats again.")
        }
        activate(main)
    }
    func close(_ session: AgentSession) { Task { do { try await SessionController().terminate(session); await refresh() } catch { errorMessage = error.localizedDescription } } }
}
