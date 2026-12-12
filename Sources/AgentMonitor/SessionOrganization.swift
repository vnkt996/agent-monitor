import Foundation

struct SessionFolder: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var parentID: UUID?
}
struct ForkReceipt: Codable, Equatable {
    var provider: AgentProvider
    var tty: String
    var launchedAt: Date
    var folderID: UUID
    var existingProcessKeys: Set<String>
}
enum OrganizationError: Error, LocalizedError {
    case invalidPath, missingFolder, staleSelection
    var errorDescription: String? {
        switch self { case .invalidPath: return "Enter a folder path with nonempty names."; case .missingFolder: return "The folder no longer exists."; case .staleSelection: return "A selected chat changed. Select the chats again." }
    }
}

final class SessionOrganization {
    private struct Saved: Codable {
        var folders: [SessionFolder] = []
        var assignments: [String: UUID] = [:]
        var accessed: [String: Date] = [:]
        var receipts: [ForkReceipt] = []
    }
    private let defaults: UserDefaults
    private var saved: Saved
    private var processBindings: [String: String] = [:]
    private var learned = SessionIdentityState()
    var folders: [SessionFolder] { saved.folders }
    var pendingReceipts: [ForkReceipt] { saved.receipts }
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        saved = defaults.data(forKey: "sessionOrganization").flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
    }
    private func save() { if let data = try? JSONEncoder().encode(saved) { defaults.set(data, forKey: "sessionOrganization") } }
    func folderPath(_ id: UUID) -> String? {
        var pieces: [String] = [], current: UUID? = id, visited: Set<UUID> = []
        while let value = current {
            guard visited.insert(value).inserted, let folder = saved.folders.first(where: { $0.id == value }) else { return nil }
            pieces.insert(folder.name, at: 0); current = folder.parentID
        }
        return pieces.joined(separator: "/")
    }
    @discardableResult func createFolder(path: String) throws -> UUID {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !parts.isEmpty, parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else { throw OrganizationError.invalidPath }
        var parent: UUID?
        for name in parts {
            if let existing = saved.folders.first(where: { $0.parentID == parent && $0.name == name }) { parent = existing.id }
            else { let folder = SessionFolder(name: name, parentID: parent); saved.folders.append(folder); parent = folder.id }
        }
        save(); return parent!
    }
    func renameFolder(_ id: UUID, name: String) throws {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !clean.contains("/"), clean != ".", clean != ".." else { throw OrganizationError.invalidPath }
        guard let index = saved.folders.firstIndex(where: { $0.id == id }) else { throw OrganizationError.missingFolder }
        guard !saved.folders.contains(where: { $0.id != id && $0.parentID == saved.folders[index].parentID && $0.name == clean }) else { throw OrganizationError.invalidPath }
        saved.folders[index].name = clean; save()
    }
    /// UI must confirm before invoking this destructive-to-organization operation.
    func removeFolder(_ id: UUID) {
        var removed: Set<UUID> = [id]
        var changed = true
        while changed {
            let previous = removed.count
            for item in saved.folders where item.parentID.map(removed.contains) == true { removed.insert(item.id) }
            changed = removed.count != previous
        }
        saved.folders.removeAll { removed.contains($0.id) }
        saved.assignments = saved.assignments.filter { !removed.contains($0.value) }
        saved.receipts.removeAll { removed.contains($0.folderID) }; save()
    }
    func storageKey(for session: AgentSession) -> String { processBindings[session.processKey] ?? session.exactIdentity ?? session.processKey }
    func folderID(for session: AgentSession) -> UUID? { saved.assignments[storageKey(for: session)] }
    func accessedAt(for session: AgentSession) -> Date? { saved.accessed[storageKey(for: session)] }
    func recordAccess(_ session: AgentSession, at date: Date) { saved.accessed[storageKey(for: session)] = date; save() }
    func bind(_ sessions: [AgentSession], source: SessionSource, now: Date = Date()) {
        saved.receipts.removeAll { now.timeIntervalSince($0.launchedAt) > 120 || now < $0.launchedAt }
        for session in sessions {
            let resolved = learned.resolve(session)
            let key = resolved == session.fallbackPreferenceKey ? session.processKey : resolved
            if let previous = processBindings[session.processKey], previous != key {
                // Only provisional -> exact enrichment of the same process migrates.
                if session.exactIdentity != nil, previous == session.processKey {
                    if let folder = saved.assignments.removeValue(forKey: previous), saved.assignments[key] == nil { saved.assignments[key] = folder }
                    if let date = saved.accessed.removeValue(forKey: previous), saved.accessed[key] == nil { saved.accessed[key] = date }
                }
            }
            processBindings[session.processKey] = key
            if session.source.isLocal, let birth = session.processStartTime,
               let index = saved.receipts.firstIndex(where: { $0.provider == session.provider && Self.normalizedTTY($0.tty) == Self.normalizedTTY(session.tty) && birth >= $0.launchedAt.addingTimeInterval(-1) && !$0.existingProcessKeys.contains(session.processKey) }) {
                saved.assignments[key] = saved.receipts.remove(at: index).folderID
            }
        }
        learned.retain(sessions, source: source)
        let live = Set(sessions.map(\.processKey))
        let disappeared = processBindings.keys.filter { $0.hasPrefix(source.key + ":") && !live.contains($0) }
        for key in disappeared { processBindings.removeValue(forKey: key) }
        save()
    }
    private static func normalizedTTY(_ tty: String) -> String { tty.hasPrefix("/dev/") ? String(tty.dropFirst(5)) : tty }
    func addForkReceipt(_ receipt: ForkReceipt) {
        guard saved.folders.contains(where: { $0.id == receipt.folderID }) else { return }
        saved.receipts.append(receipt)
        saved.receipts = Array(saved.receipts.suffix(100)); save()
    }
    func assign(_ snapshots: [SessionActionSnapshot], live: [AgentSession], folderID: UUID? = nil, newPath: String? = nil) throws {
        guard !snapshots.isEmpty, snapshots.allSatisfy({ snapshot in live.contains { snapshot.matches($0) } }), Set(snapshots.map(\.processKey)).count == snapshots.count else { throw OrganizationError.staleSelection }
        if let folderID, !saved.folders.contains(where: { $0.id == folderID }) { throw OrganizationError.missingFolder }
        let target = try newPath.map { try createFolder(path: $0) } ?? folderID
        for snapshot in snapshots {
            let session = live.first { snapshot.matches($0) }!
            saved.assignments[storageKey(for: session)] = target
        }
        save()
    }
    func restoreAssignment(identity: String, folderID: UUID?) {
        if let folderID, saved.folders.contains(where: { $0.id == folderID }) { saved.assignments[identity] = folderID; save() }
    }
}
