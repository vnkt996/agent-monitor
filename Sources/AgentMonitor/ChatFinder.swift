import CryptoKit
import Foundation

/// Candidates carry immutable snapshots. Navigation must revalidate against current store state.
enum ChatLookupCandidate: Identifiable, Equatable {
    case live(AgentSession)
    case closed(ClosedChat)

    var id: String {
        let identity: String
        switch self {
        case .live(let chat): identity = "live\0" + chat.processKey + "\0" + (chat.exactIdentity ?? "unidentified")
        case .closed(let chat): identity = "closed\0" + chat.source.key + "\0" + chat.id
        }
        return SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    var title: String {
        switch self { case .live(let chat): return chat.displayedTitle; case .closed(let chat): return chat.title }
    }
    /// Explicit lifecycle badges; live Disconnected rows retain their separate status label.
    var state: String { switch self { case .live: return "Live"; case .closed: return "Recently closed" } }
    var statusLabel: String {
        switch self {
        case .live(let chat): return chat.isDisconnected || chat.status == .disconnected ? "Disconnected · last known" : chat.status.rawValue
        case .closed(let chat): return "Closed " + chat.closedAt.formatted(date: .abbreviated, time: .shortened)
        }
    }
    var subtitle: String {
        switch self {
        case .live(let chat):
            let detail = chat.workSummary ?? chat.preview ?? chat.taskTitle ?? chat.originalPurpose
            return [chat.provider.displayName, chat.source.hostLabel, chat.displayPath, detail.map { String($0.prefix(180)) }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        case .closed(let chat):
            return [chat.provider.displayName, chat.source.hostLabel, chat.workingDirectory].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        }
    }
}

struct ChatLookupResponse: Equatable {
    var message: String
    var candidates: [ChatLookupCandidate]
    var needsClarification: Bool
}

/// Deterministic local lookup over supplied, already available data. Does not fetch history or call a model.
struct ChatFinder {
    private static let filler: Set<String> = [
        "a", "an", "the", "i", "me", "my", "we", "our", "you", "your", "it", "its", "that", "this", "these", "those",
        "can", "could", "would", "will", "please", "help", "want", "need", "trying", "try", "to", "for", "of", "in", "on", "at", "by", "with", "and", "or",
        "find", "finding", "look", "looking", "locate", "search", "show", "tell", "get", "which", "what", "where", "who", "how", "is", "are", "was", "were", "do", "did", "does",
        "chat", "chats", "session", "sessions", "agent", "agents", "conversation", "conversations", "about", "related", "relating", "regarding", "doing", "working", "work",
        "one", "ones", "some", "any", "all", "only", "just", "actually", "instead", "also", "then", "them", "there", "here", "yes", "no", "thanks", "thank"
    ]
    static func terms(in question: String) -> [String] {
        let punctuation = CharacterSet.punctuationCharacters.union(.symbols)
        var seen: Set<String> = []
        return question.split(whereSeparator: \.isWhitespace).compactMap { token in
            let term = folded(String(token).trimmingCharacters(in: punctuation))
            guard !term.isEmpty, !filler.contains(term), seen.insert(term).inserted else { return nil }
            return term
        }
    }
    private static func folded(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }
    func find(question: String, live: [AgentSession], closed: [ClosedChat], organization: SessionOrganization,
              previous: [ChatLookupCandidate]? = nil) -> ChatLookupResponse {
        let fresh = live.map(ChatLookupCandidate.live) + closed.map(ChatLookupCandidate.closed)
        var pool: [ChatLookupCandidate] = []
        var seen: Set<String> = []
        if let previous, !previous.isEmpty {
            // Refresh content in previous rank order, dropping replaced/closed targets. Never search stale snapshots.
            for candidate in previous {
                if let current = fresh.first(where: { Self.sameIdentity(candidate, $0) }), seen.insert(current.id).inserted { pool.append(current) }
            }
        } else {
            pool = fresh.filter { seen.insert($0.id).inserted }
        }
        guard !pool.isEmpty else {
            return ChatLookupResponse(message: previous == nil ? "There are no chats in this lookup scope." : "Those chats are no longer available in this scope. Start a new search to look through the current chats.", candidates: [], needsClarification: false)
        }
        let terms = Self.terms(in: question)
        guard !terms.isEmpty else {
            return ChatLookupResponse(message: "Which chat do you mean? Add a project, task, provider, or host to narrow these \(pool.count) candidates, or choose one below.", candidates: pool, needsClarification: true)
        }
        let ranked = pool.enumerated().compactMap { index, candidate -> (index: Int, score: Int, candidate: ChatLookupCandidate)? in
            let fields = searchableFields(candidate, organization: organization).map(Self.folded)
            guard terms.allSatisfy({ term in fields.contains { $0.contains(term) } }) else { return nil }
            let title = Self.folded(candidate.title)
            let path: String
            switch candidate { case .live(let chat): path = chat.workingDirectory; case .closed(let chat): path = chat.workingDirectory }
            let score = terms.reduce(0) { total, term in total + (title.contains(term) ? 10 : 0) + (Self.folded(path).contains(term) ? 5 : 0) + 1 }
            return (index, score, candidate)
        }.sorted { left, right in left.score == right.score ? left.index < right.index : left.score > right.score }
        let matches = ranked.map(\.candidate)
        if matches.isEmpty {
            let narrowing = previous?.isEmpty == false
            return ChatLookupResponse(message: narrowing ? "None of those candidates match all the new terms. The previous alternatives remain below; try another project, task, or provider, or start a new search." : "No chats match all those terms in the available context. Try a project, task, provider, or host.", candidates: narrowing ? pool : [], needsClarification: true)
        }
        if matches.count == 1 {
            return ChatLookupResponse(message: "Found one matching chat. Choose it below to open it.", candidates: matches, needsClarification: false)
        }
        return ChatLookupResponse(message: "Found \(matches.count) matching chats. Which one do you mean? Add a project, task, provider, or host to narrow them, or choose a candidate below. All matches are listed.", candidates: matches, needsClarification: true)
    }
    private func searchableFields(_ candidate: ChatLookupCandidate, organization: SessionOrganization) -> [String] {
        switch candidate {
        case .live(let chat):
            return [chat.displayedTitle, chat.provider.displayName, chat.workingDirectory, chat.gitBranch ?? "", chat.modelLabel,
                    chat.terminalHost.displayName, chat.tty, chat.status.rawValue, chat.source.hostLabel ?? "", chat.preview ?? "",
                    chat.taskTitle ?? "", chat.workSummary ?? "", chat.originalPurpose ?? "", "live",
                    organization.folderID(for: chat).flatMap { organization.folderPath($0) } ?? ""] + chat.recentRequests
        case .closed(let chat):
            return [chat.title, chat.provider.displayName, chat.workingDirectory, chat.model ?? "", chat.effort ?? "",
                    chat.source.hostLabel ?? "", chat.folderID.flatMap { organization.folderPath($0) } ?? "", "recently closed"]
        }
    }
    private static func sameIdentity(_ old: ChatLookupCandidate, _ new: ChatLookupCandidate) -> Bool {
        switch (old, new) {
        case (.live(let a), .live(let b)):
            guard a.processKey == b.processKey else { return false }
            if let exact = a.exactIdentity, let updated = b.exactIdentity { return exact == updated }
            // Exact enrichment/gaps can retain the same known process birth; an unknown birth cannot bridge identities.
            return a.exactIdentity == b.exactIdentity || (a.processStartTime != nil && a.processStartTime == b.processStartTime)
        case (.closed(let a), .closed(let b)): return a.id == b.id && a.source == b.source && a.provider == b.provider
        default: return false
        }
    }
}
