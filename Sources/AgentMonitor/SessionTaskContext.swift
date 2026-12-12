import Foundation

enum SessionTextPolicy {
    static func sanitize(_ value: String) -> String? {
        var text = value.replacingOccurrences(of: #"(?s)```.*?```"#, with: " ", options: .regularExpression)
        for tag in ["environment_context", "system-reminder", "context", "instructions", "developer_instructions"] {
            text = text.replacingOccurrences(of: "(?s)<" + tag + #"\b[^>]*>.*?</"# + tag + ">", with: " ", options: .regularExpression)
        }
        text = text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard text.count >= 8, text.rangeOfCharacter(from: .letters) != nil else { return nil }
        let plain = text.lowercased().trimmingCharacters(in: .punctuationCharacters)
        guard !["yes", "yes please", "ok", "okay", "thanks", "thank you", "continue", "go ahead", "sounds good", "looks good"].contains(plain) else { return nil }
        guard !text.hasPrefix("#!/"), !text.hasPrefix("{"), !text.hasPrefix("<environment_context>"), !text.hasPrefix("import "), !text.hasPrefix("func ") else { return nil }
        return String(text.prefix(4000))
    }
    static func meaningfulTitle(_ title: String?, directory: String) -> String? {
        guard let title = title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return nil }
        let lower = title.lowercased()
        let folder = URL(fileURLWithPath: directory).lastPathComponent.lowercased()
        if ["codex", "claude", "claude code", "zsh", "bash", "terminal", folder].contains(lower) { return nil }
        if lower.hasPrefix(folder + " "), Int(lower.dropFirst(folder.count + 1)) != nil { return nil }
        return title
    }
    static func summary(_ requests: [String], fallback: String?) -> String? {
        var seen = Set<String>()
        let distinct = requests.compactMap(sanitize).filter { seen.insert($0.lowercased()).inserted }
        let text = distinct.isEmpty ? fallback : distinct.joined(separator: " · ")
        return text.flatMap { $0.isEmpty ? nil : String($0.prefix(600)) }
    }
    static func excerpt(_ text: String, query: String, limit: Int = 180) -> String? {
        guard let term = query.split(whereSeparator: { $0.isWhitespace }).first,
              let range = text.range(of: String(term), options: [.caseInsensitive, .diacriticInsensitive]) else { return nil }
        let start = text.index(range.lowerBound, offsetBy: -min(50, text.distance(from: text.startIndex, to: range.lowerBound)))
        let result = String(text[start...].prefix(limit))
        return (start == text.startIndex ? "" : "…") + result + (text.distance(from: start, to: text.endIndex) > limit ? "…" : "")
    }
    static func requests(from turns: [[String: Any]]) -> [String] {
        Array(turns.prefix(20).flatMap { turn -> [String] in
            let items = turn["items"] as? [[String: Any]] ?? []
            return items.filter { $0["type"] as? String == "userMessage" }.compactMap { item in
                let content = item["content"] as? [[String: Any]] ?? []
                return sanitize(content.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined(separator: " "))
            }
        }.prefix(20))
    }
}

actor SessionTaskContextLoader {
    static let shared = SessionTaskContextLoader()
    struct Entry {
        var recent: [String] = []
        var original: String?
        var recentAttempt: Date = .distantPast
        var originAttempt: Date = .distantPast
        var completionID: String?
        var completionBaselineEstablished = false
    }
    private var cache: [String: Entry] = [:]
    func enrich(_ sessions: [AgentSession], runner: any CommandRunning, now: Date = Date()) async -> [AgentSession] {
        let exact = Set(sessions.compactMap(\.exactIdentity))
        cache = cache.filter { exact.contains($0.key) }
        var output = sessions
        for index in output.indices {
            let session = output[index]
            guard session.provider == .codex, session.source.isLocal, let key = session.exactIdentity, let id = session.providerSessionID else { continue }
            var entry = cache[key] ?? Entry()
            var requests: [(String, [String: Any])] = []
            var recentIndex: Int?, originIndex: Int?
            var newCompletionID: String?
            if now.timeIntervalSince(entry.recentAttempt) >= 15 {
                entry.recentAttempt = now
                requests.append(("thread/turns/list", ["threadId": id, "sortDirection": "desc", "limit": 20, "itemsView": "summary"]))
                recentIndex = requests.count
            }
            if entry.original == nil, now.timeIntervalSince(entry.originAttempt) >= 15 {
                entry.originAttempt = now
                requests.append(("thread/turns/list", ["threadId": id, "sortDirection": "asc", "limit": 20, "itemsView": "summary"]))
                originIndex = requests.count
            }
            cache[key] = entry // Failed and reentrant attempts consume the same throttle.
            if !requests.isEmpty, let responses = try? await CodexMetadataClient(runner: runner).requests(requests) {
                for response in responses {
                    guard let responseID = response["id"] as? Int, let result = response["result"] as? [String: Any], let turns = result["data"] as? [[String: Any]] else { continue }
                    let values = SessionTextPolicy.requests(from: turns)
                    if responseID == recentIndex {
                        defer { entry.completionBaselineEstablished = true }
                        if !values.isEmpty { entry.recent = values }
                        if let turn = turns.first, turn["status"] as? String == "completed", let token = turn["id"] as? String, token != entry.completionID {
                            if entry.completionBaselineEstablished { newCompletionID = token }
                            entry.completionID = token
                        }
                    }
                    if responseID == originIndex, let first = values.first { entry.original = first }
                }
                cache[key] = entry
            }
            output[index].recentRequests = entry.recent
            output[index].originalPurpose = entry.original
            output[index].providerTitle = SessionTextPolicy.meaningfulTitle(session.providerTitle, directory: session.workingDirectory)
            if output[index].taskTitle == nil, let fallback = entry.recent.first ?? entry.original { output[index].taskTitle = String(fallback.prefix(90)) }
            output[index].workSummary = SessionTextPolicy.summary(entry.recent, fallback: session.preview ?? entry.original ?? session.taskTitle)
            if let completion = newCompletionID, session.activity == .ready { output[index].activity = .completed(completion) }
        }
        return output
    }
}
