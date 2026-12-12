import Foundation

struct ClosedChat: Identifiable, Codable, Equatable {
    var id: String
    var title: String
    var provider: AgentProvider
    var providerSessionID: String?
    var source: SessionSource
    var folderID: UUID?
    var workingDirectory: String
    var model: String?
    var effort: String?
    var terminalHost: TerminalHost
    var closedAt: Date
    var canResume: Bool { providerSessionID.map { !$0.isEmpty && !$0.hasPrefix("-") && !$0.contains("\0") } == true && workingDirectory.hasPrefix("/") && !workingDirectory.contains("\0") }
    var exactResumeCommand: String? {
        guard canResume, let providerSessionID else { return nil }
        let args = provider == .codex ? ["codex", "resume", providerSessionID] : ["claude", "--resume", providerSessionID]
        return "cd " + Self.quote(workingDirectory) + " && " + args.map(Self.quote).joined(separator: " ")
    }
    private static func quote(_ value: String) -> String { "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'" }
    func matches(_ query: String, folderPath: String?) -> Bool {
        let fields = [title, provider.displayName, model ?? "", effort ?? "", folderPath ?? "", workingDirectory, source.hostLabel ?? ""].joined(separator: " ").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        return query.split(whereSeparator: { $0.isWhitespace }).allSatisfy { fields.contains(String($0).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)) }
    }
}

final class SessionHistory {
    private struct Pending { var session: AgentSession; var missingAt: Date; var count: Int; var folderID: UUID? }
    private let defaults: UserDefaults
    private var previous: [SessionSource: [String: AgentSession]] = [:]
    private var pending: [String: Pending] = [:]
    private var generations: [SessionSource: UInt64] = [:]
    private(set) var entries: [ClosedChat]
    init(defaults: UserDefaults = .standard, now: Date = Date()) {
        self.defaults = defaults
        entries = defaults.data(forKey: "recentlyClosedChats").flatMap { try? JSONDecoder().decode([ClosedChat].self, from: $0) } ?? []
        prune(now: now)
    }
    func prune(now: Date) {
        entries.removeAll { now.timeIntervalSince($0.closedAt) >= 30 * 24 * 60 * 60 }
        entries.sort { $0.closedAt > $1.closedAt }
        entries = Array(entries.prefix(200)); save()
    }
    private func save() { if let data = try? JSONEncoder().encode(entries) { defaults.set(data, forKey: "recentlyClosedChats") } }
    /// Only call for a new successful enumeration. Never call for SSH outages or host configuration changes.
    func observe(_ observation: SourceObservation, folderID: (AgentSession) -> UUID? = { _ in nil }) {
        guard observation.generation > (generations[observation.source] ?? 0) else { return }
        generations[observation.source] = observation.generation
        let prior = previous[observation.source] ?? [:]
        let normalized = observation.sessions.map { session -> AgentSession in
            var current = session
            if current.providerSessionID == nil, current.processStartTime != nil, let known = prior.values.first(where: { $0.processKey == current.processKey && $0.identityVerified }) {
                current.providerSessionID = known.providerSessionID; current.identityVerified = true
            }
            return current
        }
        let live = Dictionary(normalized.map { ($0.processKey + ":chat:" + ($0.exactIdentity ?? "unidentified"), $0) }, uniquingKeysWith: { a, _ in a })
        for (key, session) in prior where live[key] == nil && pending[key] == nil {
            // Late exact enrichment is the same observed process, not a closed chat.
            if session.exactIdentity == nil, session.processStartTime != nil, normalized.contains(where: { $0.processKey == session.processKey && $0.exactIdentity != nil }) { continue }
            pending[key] = Pending(session: session, missingAt: observation.observedAt, count: 0, folderID: folderID(session))
        }
        for key in Array(pending.keys) {
            guard var missing = pending[key], missing.session.source == observation.source else { continue }
            if live[key] != nil || (missing.session.exactIdentity == nil && missing.session.processStartTime != nil && normalized.contains(where: { $0.processKey == missing.session.processKey && $0.exactIdentity != nil })) { pending.removeValue(forKey: key); continue }
            missing.count += 1
            if missing.count >= 2 {
                let session = missing.session
                let exactID = session.identityVerified ? session.providerSessionID : nil
                let id = session.exactIdentity ?? session.processKey
                entries.removeAll { $0.id == id }
                entries.append(ClosedChat(id: id, title: session.displayedTitle, provider: session.provider, providerSessionID: exactID, source: session.source, folderID: missing.folderID, workingDirectory: session.workingDirectory, model: session.displayedModel, effort: session.displayedEffort, terminalHost: session.terminalHost, closedAt: missing.missingAt))
                pending.removeValue(forKey: key)
            } else { pending[key] = missing }
        }
        for session in observation.sessions {
            if let identity = session.exactIdentity { entries.removeAll { $0.id == identity } }
        }
        previous[observation.source] = live
        prune(now: observation.observedAt)
    }
    /// Pausing/removing discards observation baselines without recording a closure or deleting saved history.
    func stopMonitoring(source: SessionSource) {
        previous.removeValue(forKey: source); generations.removeValue(forKey: source)
        pending = pending.filter { $0.value.session.source != source }
    }
    func groups(organization: SessionOrganization, query: String = "") -> [(title: String, chats: [ClosedChat])] {
        var result: [String: [ClosedChat]] = [:]
        for chat in entries {
            let path = chat.folderID.flatMap { organization.folderPath($0) }
            guard chat.matches(query, folderPath: path) else { continue }
            let title = path ?? [chat.source.hostLabel, chat.workingDirectory].compactMap { $0 }.joined(separator: " · ")
            result[title, default: []].append(chat)
        }
        return result.map { (title: $0.key, chats: $0.value.sorted { $0.closedAt > $1.closedAt }) }.sorted { ($0.chats.first?.closedAt ?? .distantPast) > ($1.chats.first?.closedAt ?? .distantPast) }
    }
}
