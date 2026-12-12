import Foundation

enum AgentProvider: String, Codable, CaseIterable, Sendable {
    case codex, claude
    var displayName: String { self == .codex ? "Codex" : "Claude" }
    var symbol: String { self == .codex ? "chevron.left.forwardslash.chevron.right" : "sparkles" }
}

enum SessionSource: Hashable, Codable, Sendable {
    case local
    case ssh(String)
    var key: String { switch self { case .local: return "local"; case .ssh(let alias): return "ssh:\(alias)" } }
    var hostLabel: String? { if case .ssh(let alias) = self { return alias }; return nil }
    var isLocal: Bool { self == .local }
}

enum TerminalHost: String, Codable, CaseIterable, Sendable {
    case iterm2, terminal, vscode, intellij, warp, ghostty, unknown
    var displayName: String {
        switch self { case .iterm2: return "iTerm2"; case .terminal: return "Terminal"; case .vscode: return "VS Code"; case .intellij: return "IntelliJ"; case .warp: return "Warp"; case .ghostty: return "Ghostty"; case .unknown: return "Terminal" }
    }
    var bundleIdentifier: String? {
        switch self { case .iterm2: return "com.googlecode.iterm2"; case .terminal: return "com.apple.Terminal"; case .vscode: return "com.microsoft.VSCode"; case .intellij: return "com.jetbrains.intellij"; case .warp: return "dev.warp.Warp-Stable"; case .ghostty: return "com.mitchellh.ghostty"; case .unknown: return nil }
    }
}

enum SessionStatus: String, Codable, CaseIterable, Sendable {
    case ready = "Ready", inProgress = "In progress", needsInput = "Needs input", reviewRequested = "Review requested", disconnected = "Disconnected"
    var needsAttention: Bool { self == .needsInput || self == .reviewRequested }
}

enum ProviderActivity: Equatable, Sendable {
    case ready, inProgress, needsInput, completed(String?)
}

struct AgentSession: Identifiable, Equatable, Sendable {
    var source: SessionSource = .local
    var provider: AgentProvider
    var pid: Int32
    var processStartTime: Date?
    var tty: String
    var workingDirectory: String
    var terminalHost: TerminalHost = .unknown
    var providerSessionID: String?
    var identityVerified = false
    var parentSessionID: String?
    var providerTitle: String?
    var terminalTitle: String?
    var taskTitle: String?
    var preview: String?
    var model: String?
    var effort: String?
    var gitBranch: String?
    var activity: ProviderActivity?
    var cpuUsage: Double = 0
    var isRunning = false
    var selected = false
    var startedAt: Date?
    var status: SessionStatus = .ready
    var workSummary: String?
    var originalPurpose: String?
    var recentRequests: [String] = []
    var lastActivityAt: Date?
    var lastAccessedAt: Date?
    var lastUsedAt: Date?
    var customName: String?
    var customModel: String?
    var customEffort: String?
    var isDisconnected = false

    var id: String { source.isLocal ? "\(pid)" : "\(source.key):\(provider.rawValue):\(pid):\(processStartTime?.timeIntervalSince1970 ?? 0)" }
    var processKey: String { "\(source.key):\(provider.rawValue):\(pid):\(processStartTime?.timeIntervalSince1970 ?? 0)" }
    var exactIdentity: String? {
        guard identityVerified, let value = providerSessionID, !value.isEmpty else { return nil }
        return "\(source.key):\(provider.rawValue):id:\(value)"
    }
    var fallbackPreferenceKey: String {
        if source.isLocal { return "\(provider.rawValue):path:\(workingDirectory):tty:\(tty)" }
        return processKey
    }
    var preferenceKey: String { exactIdentity ?? fallbackPreferenceKey }
    var displayedTitle: String {
        [customName, providerTitle, taskTitle, terminalTitle, preview].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty } ?? "Work in \(URL(fileURLWithPath: workingDirectory).lastPathComponent)"
    }
    var displayedModel: String? { customModel ?? model }
    var displayedEffort: String? { customEffort ?? effort }
    var modelLabel: String { [displayedModel, displayedEffort].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ") }
    var displayPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        guard source.isLocal else { return workingDirectory }
        if workingDirectory == home { return "~" }
        if workingDirectory.hasPrefix(home + "/") { return "~" + workingDirectory.dropFirst(home.count) }
        return workingDirectory
    }
    func matches(_ query: String) -> Bool {
        let fields = [displayedTitle, provider.displayName, workingDirectory, gitBranch ?? "", modelLabel, terminalHost.displayName, tty, status.rawValue, source.hostLabel ?? "", preview ?? "", taskTitle ?? "", originalPurpose ?? ""] + recentRequests
        let text = fields.joined(separator: " ").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        return query.split(whereSeparator: { $0.isWhitespace }).allSatisfy { text.contains(String($0).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)) }
    }
}

/// The observation generation is source-local; failures never create a successful generation.
struct SourceObservation: Sendable {
    var source: SessionSource
    var generation: UInt64
    var observedAt: Date
    var sessions: [AgentSession]
}

struct SessionActionSnapshot: Equatable, Sendable {
    let processKey: String
    let exactIdentity: String?
    init(_ session: AgentSession) { processKey = session.processKey; exactIdentity = session.exactIdentity }
    func matches(_ session: AgentSession) -> Bool { processKey == session.processKey && exactIdentity == session.exactIdentity }
}

/// Birth-bound learned identity carries preference identity only, never stale provider status/context.
struct SessionIdentityState {
    private var learned: [String: (birth: Date, identity: String)] = [:]
    mutating func resolve(_ session: AgentSession) -> String {
        let row = "\(session.source.key):\(session.provider.rawValue):\(session.pid)"
        if let birth = session.processStartTime {
            if let exact = session.exactIdentity { learned[row] = (birth, exact); return exact }
            if let known = learned[row], known.birth == birth { return known.identity }
        }
        learned.removeValue(forKey: row)
        return session.preferenceKey
    }
    mutating func retain(_ sessions: [AgentSession], source: SessionSource) {
        let observed = Set(sessions.map { "\($0.source.key):\($0.provider.rawValue):\($0.pid)" })
        learned = learned.filter { !$0.key.hasPrefix(source.key + ":") || observed.contains($0.key) }
    }
}

final class SessionPreferences {
    let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    static let keys = ["customSessionNames", "customSessionModels", "customSessionEfforts", "sessionLastUsedAt", "sessionOrganization", "sessionViewMode", "recentlyClosedChats", "remoteHosts", "assistantUsesCodex", "overlayIsVisible", "overlayPosition", "overlaySize", "refreshInterval"]
    func labels(_ key: String) -> [String: String] { defaults.dictionary(forKey: key)?.compactMapValues { $0 as? String } ?? [:] }
    func label(_ key: String, identity: String) -> String? { labels(key)[identity] }
    func setLabel(_ value: String?, key: String, identity: String) {
        var values = labels(key)
        if let text = value?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty { values[identity] = text }
        else { values.removeValue(forKey: identity) }
        defaults.set(values, forKey: key)
    }
    func migrateProvisional(from: String, to: String) {
        guard from != to else { return }
        for key in ["customSessionNames", "customSessionModels", "customSessionEfforts"] {
            var values = labels(key)
            if let value = values.removeValue(forKey: from), values[to] == nil { values[to] = value }
            defaults.set(values, forKey: key)
        }
        var dates = defaults.dictionary(forKey: "sessionLastUsedAt") ?? [:]
        if let value = dates.removeValue(forKey: from), dates[to] == nil { dates[to] = value }
        defaults.set(dates, forKey: "sessionLastUsedAt")
    }
    var refreshInterval: Int {
        get { guard defaults.object(forKey: "refreshInterval") != nil else { return 2 }; return min(60, max(1, defaults.integer(forKey: "refreshInterval"))) }
        set { defaults.set(min(60, max(1, newValue)), forKey: "refreshInterval") }
    }
}
