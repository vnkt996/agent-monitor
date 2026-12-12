import Foundation

/// A persisted native Codex attachment, not a separate OS process or evidence of current activity.
/// The owning thread is attached_thread_parent_id, not a subagent spawn parent.
struct CodexSideThread: Equatable, Identifiable, Sendable {
    let id: String
    let title: String
    let workingDirectory: String
    let parentID: String
}

enum CodexSideChatError: LocalizedError {
    case unverifiedParent
    case unsupportedSchema
    case unavailable
    case invalidResponse
    case staleTarget

    var errorDescription: String? {
        switch self {
        case .unverifiedParent:
            return "Codex's exact terminal-to-thread identity is unavailable. Attached chats cannot be safely matched from the project directory alone."
        case .unsupportedSchema:
            return "This Codex installation does not expose the supported attached-chat metadata schema."
        case .unavailable:
            return "Codex attached-chat metadata is unavailable. Check access to the local Codex state database."
        case .invalidResponse:
            return "Codex returned invalid or oversized attached-chat metadata."
        case .staleTarget:
            return "This attached chat changed or is no longer attached. Refresh the board before opening it."
        }
    }
}

struct CodexSideChatLoader {
    var runner: any CommandRunning = SystemCommandRunner()
    var databaseURL: URL = {
        let configured = ProcessInfo.processInfo.environment["CODEX_HOME"]
        let home = configured.flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0, isDirectory: true) : nil }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex", isDirectory: true)
        return home.appendingPathComponent("state_5.sqlite")
    }()

    func load(parent: AgentSession) async throws -> [CodexSideThread] {
        guard parent.source.isLocal, parent.provider == .codex, parent.exactIdentity != nil,
              let parentID = parent.providerSessionID, UUID(uuidString: parentID) != nil else {
            throw CodexSideChatError.unverifiedParent
        }
        return try await load(parentID: parentID)
    }

    /// Use only after the user explicitly confirms this exact provider thread ID.
    /// This does not verify any OS process-to-thread relationship.
    func load(parentID: String) async throws -> [CodexSideThread] {
        guard UUID(uuidString: parentID) != nil else { throw CodexSideChatError.unverifiedParent }
        // UUID validation excludes SQL syntax. Arguments/cwd never enter a shell; -readonly
        // prevents creating or modifying a database and JSON limits avoid transcript collection.
        let query = """
        SELECT id, attached_thread_parent_id AS parentID, name AS title, cwd AS workingDirectory
        FROM threads
        WHERE attached_thread_parent_id = '\(parentID.lowercased())' AND archived = 0
        ORDER BY created_at DESC, id LIMIT 257;
        """
        let result: CommandResult
        do {
            result = try await runner.run(CommandRequest(
                executable: "/usr/bin/sqlite3",
                arguments: ["-readonly", "-json", databaseURL.path, query],
                timeout: 3,
                outputLimit: 512 * 1024
            ))
        } catch CommandError.oversized { throw CodexSideChatError.invalidResponse }
        catch { throw CodexSideChatError.unavailable }
        if result.exitCode != 0 {
            let diagnostic = String(decoding: result.diagnostics.prefix(2048), as: UTF8.self).lowercased()
            if diagnostic.contains("no such column") || diagnostic.contains("no such table") { throw CodexSideChatError.unsupportedSchema }
            throw CodexSideChatError.unavailable
        }
        // sqlite emits no text for an empty result; this is distinct from an execution failure.
        if result.output.isEmpty { return [] }
        return try Self.decode(result.output, parentID: parentID)
    }

    func revalidate(target: CodexSideThread, parent: AgentSession) async throws -> CodexSideThread {
        guard parent.providerSessionID?.lowercased() == target.parentID.lowercased(),
              let current = try await load(parent: parent).first(where: { $0.id == target.id }),
              current.workingDirectory == target.workingDirectory else { throw CodexSideChatError.staleTarget }
        return current
    }

    /// Explicit-provider-ID route; callers must separately revalidate their row/process snapshot.
    func revalidate(target: CodexSideThread, parentID: String) async throws -> CodexSideThread {
        guard parentID.lowercased() == target.parentID.lowercased(),
              let current = try await load(parentID: parentID).first(where: { $0.id == target.id }),
              current.workingDirectory == target.workingDirectory else { throw CodexSideChatError.staleTarget }
        return current
    }

    static func decode(_ data: Data, parentID: String) throws -> [CodexSideThread] {
        guard data.count <= 512 * 1024,
              let records = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]], records.count <= 256 else {
            throw CodexSideChatError.invalidResponse
        }
        var seen = Set<String>()
        return try records.map { record in
            guard let id = record["id"] as? String, UUID(uuidString: id) != nil,
                  let owner = record["parentID"] as? String, owner.lowercased() == parentID.lowercased(),
                  id.lowercased() != owner.lowercased(), seen.insert(id.lowercased()).inserted,
                  let directory = record["workingDirectory"] as? String,
                  directory.hasPrefix("/"), !directory.contains("\0"), directory.count <= 16_384 else {
                throw CodexSideChatError.invalidResponse
            }
            let name = (record["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = name.flatMap { $0.isEmpty ? nil : String($0.prefix(500)) } ?? "Attached Codex chat"
            return CodexSideThread(id: id.lowercased(), title: title, workingDirectory: directory, parentID: owner.lowercased())
        }
    }
}
