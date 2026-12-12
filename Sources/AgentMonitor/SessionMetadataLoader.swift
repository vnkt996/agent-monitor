import Foundation

struct CodexMetadataClient {
    var runner: any CommandRunning = SystemCommandRunner()
    func requests(_ requests: [(String, [String: Any])]) async throws -> [[String: Any]] {
        var messages: [[String: Any]] = [
            ["id": 0, "method": "initialize", "params": ["clientInfo": ["name": "agent-monitor", "version": AppConfiguration.version], "capabilities": ["experimentalApi": true]]],
            ["method": "initialized"]
        ]
        for (index, request) in requests.enumerated() { messages.append(["id": index + 1, "method": request.0, "params": request.1]) }
        var input = Data()
        for message in messages { input.append(try JSONSerialization.data(withJSONObject: message)); input.append(10) }
        let wanted = Set(1...max(1, requests.count))
        let complete: (Data) -> Bool = { data in
            let received = Set(Self.responses(data).compactMap { $0["id"] as? Int })
            return wanted.isSubset(of: received)
        }
        let result = try await runner.run(CommandRequest(executable: "/usr/bin/env", arguments: ["codex", "app-server"], input: input, workingDirectory: FileManager.default.temporaryDirectory, timeout: 8, outputLimit: 8 * 1024 * 1024, keepInputOpen: true, responseComplete: complete))
        return Self.responses(result.output).filter { ($0["id"] as? Int ?? 0) > 0 }
    }
    static func responses(_ data: Data) -> [[String: Any]] {
        data.split(separator: 10).compactMap { try? JSONSerialization.jsonObject(with: Data($0)) as? [String: Any] }
    }
}

struct SessionMetadataLoader {
    var runner: any CommandRunning = SystemCommandRunner()
    func enrich(_ sessions: [AgentSession]) async -> [AgentSession] {
        var output = sessions
        let codex = sessions.filter { $0.provider == .codex && $0.source.isLocal }
        if !codex.isEmpty {
            var requests: [(String, [String: Any])] = [("thread/list", ["limit": 100, "sortKey": "updated_at", "sortDirection": "desc"])]
            let exactIDs = Array(Set(codex.filter { $0.identityVerified }.compactMap(\.providerSessionID)))
            requests += exactIDs.map { ("thread/read", ["threadId": $0, "includeTurns": false]) }
            if let responses = try? await CodexMetadataClient(runner: runner).requests(requests) {
                let list = responses.first { $0["id"] as? Int == 1 }?["result"] as? [String: Any]
                let threads = list?["data"] as? [[String: Any]] ?? []
                var exact: [String: [String: Any]] = [:]
                for response in responses {
                    if let thread = (response["result"] as? [String: Any])?["thread"] as? [String: Any], let id = thread["id"] as? String { exact[id] = thread }
                }
                for index in output.indices where output[index].provider == .codex && output[index].source.isLocal {
                    let session = output[index]
                    let thread: [String: Any]?
                    if session.identityVerified, let id = session.providerSessionID { thread = exact[id] }
                    else { thread = threads.first { Self.normalize($0["cwd"] as? String ?? "") == Self.normalize(session.workingDirectory) } }
                    if let thread { Self.applyCodex(thread, to: &output[index]) }
                }
            }
        }
        if sessions.contains(where: { $0.provider == .claude && $0.source.isLocal }),
           let result = try? await runner.run(CommandRequest(executable: "/usr/bin/env", arguments: ["claude", "agents", "--json"], workingDirectory: FileManager.default.temporaryDirectory, timeout: 5)), result.exitCode == 0,
           let records = try? JSONSerialization.jsonObject(with: result.output) as? [[String: Any]] {
            for index in output.indices where output[index].provider == .claude && output[index].source.isLocal {
                if let record = records.first(where: { ($0["pid"] as? NSNumber)?.int32Value == output[index].pid }) { Self.applyClaude(record, to: &output[index]) }
            }
        }
        return await SessionTaskContextLoader.shared.enrich(output, runner: runner)
    }

    static func normalize(_ path: String) -> String { URL(fileURLWithPath: path).standardizedFileURL.path }
    static func applyCodex(_ thread: [String: Any], to session: inout AgentSession) {
        // Heuristic metadata is display-only: the original verification flag is never upgraded.
        if !session.identityVerified { session.providerSessionID = thread["id"] as? String }
        session.parentSessionID = session.identityVerified ? ((thread["parentThreadId"] as? String) ?? (thread["forkedFromId"] as? String)) : nil
        session.providerTitle = SessionTextPolicy.meaningfulTitle(thread["name"] as? String, directory: session.workingDirectory)
        session.preview = thread["preview"] as? String
        session.model = thread["model"] as? String
        session.effort = thread["reasoningEffort"] as? String
        session.gitBranch = (thread["gitInfo"] as? [String: Any])?["branch"] as? String
        if let time = thread["createdAt"] as? Double { session.startedAt = Date(timeIntervalSince1970: time) }
        session.activity = activity(thread["status"])
    }
    static func activity(_ value: Any?) -> ProviderActivity? {
        let object = value as? [String: Any]
        let state = ((object?["type"] as? String) ?? (value as? String) ?? "").lowercased()
        if let flags = object?["activeFlags"] as? [String], flags.contains(where: { $0.lowercased().contains("approval") || $0.lowercased().contains("input") }) { return .needsInput }
        switch state {
        case "idle", "ready": return .ready
        case "active", "working", "running", "in_progress": return .inProgress
        case "needs_input", "waiting_for_input", "waiting_for_approval": return .needsInput
        default: return nil
        }
    }
    static func applyClaude(_ record: [String: Any], to session: inout AgentSession) {
        session.providerSessionID = (record["sessionId"] ?? record["session_id"] ?? record["id"]) as? String
        session.identityVerified = session.providerSessionID != nil
        session.providerTitle = SessionTextPolicy.meaningfulTitle((record["name"] ?? record["title"]) as? String, directory: session.workingDirectory)
        session.model = ClaudeModelPolicy.normalize(modelValue(record["model"]))
        session.effort = record["effort"] as? String
        session.activity = activity(record["state"] ?? record["status"])
    }
    static func modelValue(_ value: Any?) -> String? {
        if let value = value as? String { return value }
        if let object = value as? [String: Any] { return (object["displayName"] ?? object["display_name"] ?? object["id"]) as? String }
        return nil
    }
}
