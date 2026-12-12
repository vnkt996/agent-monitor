import Foundation

/// Only evidence-backed terminal relationships; no user-created associations.
final class SessionSideChats {
    private struct Receipt {
        let parent: SessionActionSnapshot
        let tty: String
        let launchedAt: Date
        let existing: Set<String>
    }
    private var receipts: [Receipt] = []
    private var launches: [String: SessionActionSnapshot] = [:]
    private var observedParents: [String: String] = [:]
    private var providerIdentities: [String: String] = [:]
    private var births: [String: Date] = [:]
    func recordFork(parent: AgentSession, tty: String, launchedAt: Date, existingProcessKeys: Set<String>) {
        guard parent.source.isLocal else { return }
        receipts.append(Receipt(parent: SessionActionSnapshot(parent), tty: Self.tty(tty), launchedAt: launchedAt, existing: existingProcessKeys))
    }
    func observe(_ live: [AgentSession], now: Date = Date()) {
        receipts.removeAll { now.timeIntervalSince($0.launchedAt) > 120 || now < $0.launchedAt }
        let keys = Set(live.map(\.processKey))
        launches = launches.filter { keys.contains($0.key) }
        observedParents = observedParents.filter { keys.contains($0.key) }
        for chat in live {
            if let exact = chat.exactIdentity {
                if let prior = providerIdentities[chat.processKey], prior != exact {
                    observedParents.removeValue(forKey: chat.processKey); launches.removeValue(forKey: chat.processKey)
                }
                providerIdentities[chat.processKey] = exact
                if chat.parentSessionID == nil { observedParents.removeValue(forKey: chat.processKey) }
            }
            if let parent = chat.parentSessionID, chat.identityVerified, let birth = chat.processStartTime { observedParents[chat.processKey] = parent; births[chat.processKey] = birth }
            else if chat.processStartTime == nil { observedParents.removeValue(forKey: chat.processKey) }
            if let birth = chat.processStartTime, let index = receipts.firstIndex(where: { receipt in
                live.contains { receipt.parent.matches($0) && $0.provider == chat.provider && $0.source == chat.source } && Self.tty(chat.tty) == receipt.tty && !receipt.existing.contains(chat.processKey) && birth >= receipt.launchedAt.addingTimeInterval(-1)
            }) { launches[chat.processKey] = receipts.remove(at: index).parent }
        }
    }
    func children(of parent: AgentSession, live: [AgentSession]) -> [AgentSession] {
        guard live.contains(where: { SessionActionSnapshot(parent).matches($0) }) else { return [] }
        return live.filter { chat in
            guard chat.processKey != parent.processKey, chat.source == parent.source, chat.provider == parent.provider, !chat.tty.isEmpty, chat.tty != "??", !chat.isDisconnected else { return false }
            if let launch = launches[chat.processKey], launch.matches(parent) { return true }
            guard parent.identityVerified, let id = parent.providerSessionID else { return false }
            if chat.identityVerified, chat.parentSessionID == id { return true }
            return chat.parentSessionID == nil && chat.processStartTime != nil && births[chat.processKey] == chat.processStartTime && observedParents[chat.processKey] == id
        }
    }
    private static func tty(_ value: String) -> String { value.hasPrefix("/dev/") ? String(value.dropFirst(5)) : value }
}
