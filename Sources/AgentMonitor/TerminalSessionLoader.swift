import Foundation

struct TerminalHeader: Equatable {
    let model: String
    let effort: String?
    let task: String
}

struct TerminalSessionLoader {
    var runner: any CommandRunning = SystemCommandRunner()
    func enrich(_ sessions: [AgentSession]) async -> [AgentSession] {
        var output = sessions
        for host in [TerminalHost.iterm2, .terminal] where sessions.contains(where: { $0.terminalHost == host && $0.source.isLocal }) {
            guard let response = try? await AppleScriptRunner(runner: runner).run(Self.script(host)), response.exitCode == 0 else { continue }
            let records = Self.records(response.text)
            for index in output.indices where output[index].terminalHost == host && output[index].source.isLocal {
                let tty = output[index].tty.hasPrefix("/dev/") ? output[index].tty : "/dev/" + output[index].tty
                guard let record = records[tty] else { continue }
                output[index].selected = record.selected
                output[index].terminalTitle = SessionTextPolicy.meaningfulTitle(record.title, directory: output[index].workingDirectory)
                for line in record.candidates.reversed() {
                    if output[index].provider == .codex, let header = Self.header(line) {
                        output[index].taskTitle = header.task
                        if output[index].model == nil { output[index].model = header.model }
                        if output[index].effort == nil { output[index].effort = header.effort }
                        break
                    }
                    if output[index].provider == .claude, let model = ClaudeModelPolicy.recognizedBanner(line), output[index].model == nil { output[index].model = model }
                }
            }
        }
        return output
    }

    static func header(_ text: String) -> TerminalHeader? {
        let parts = text.components(separatedBy: " · ").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard parts.count >= 3, !parts[0].isEmpty, parts[1].hasPrefix("/") || parts[1].hasPrefix("~/"), !parts[2].isEmpty else { return nil }
        var tokens = parts[0].split(separator: " ").map(String.init)
        let efforts = ["low", "medium", "high", "xhigh", "max", "ultra"]
        let effort = tokens.last.flatMap { efforts.contains($0.lowercased()) ? $0.lowercased() : nil }
        if effort != nil { tokens.removeLast() }
        guard !tokens.isEmpty else { return nil }
        return TerminalHeader(model: tokens.joined(separator: " "), effort: effort, task: parts.dropFirst(2).joined(separator: " · "))
    }

    struct Record { var title: String; var selected: Bool; var candidates: [String] }
    static func records(_ text: String) -> [String: Record] {
        var result: [String: Record] = [:]
        for record in text.components(separatedBy: "\u{1E}") {
            let fields = record.components(separatedBy: "\u{1F}")
            guard fields.count >= 3 else { continue }
            let tty = fields[0].trimmingCharacters(in: .whitespacesAndNewlines)
            result[tty] = Record(title: String(fields[1].prefix(500)), selected: fields[2] == "true", candidates: fields.dropFirst(3).map { String($0.prefix(500)) })
        }
        return result
    }

    static func script(_ host: TerminalHost) -> String {
        let isIterm = host == .iterm2
        let application = isIterm ? "iTerm2" : "Terminal"
        let selected = isIterm ? "tty of current session of current tab of front window" : "tty of selected tab of front window"
        let loop = isIterm ? "repeat with t in tabs of w\nrepeat with s in sessions of t" : "repeat with s in tabs of w"
        let title = isIterm ? "name of s" : "name of s"
        let close = isIterm ? "end repeat\nend repeat" : "end repeat"
        return """
        tell application "\(application)"
            if not running then return ""
            set selectedTTY to ""
            try
                set selectedTTY to \(selected)
            end try
            set answer to ""
            repeat with w in windows
                \(loop)
                    try
                        set device to tty of s
                        set answer to answer & device & (ASCII character 31) & (\(title)) & (ASCII character 31) & ((device is selectedTTY) as text)
                        set candidates to paragraphs of (contents of s)
                        set firstLine to (count candidates) - 40
                        if firstLine < 1 then set firstLine to 1
                        repeat with n from firstLine to count candidates
                            set candidate to item n of candidates
                            if candidate contains " · " or candidate starts with "Model changed to" or candidate starts with "Switched to" then
                                if (count characters of candidate) > 500 then set candidate to text 1 thru 500 of candidate
                                set answer to answer & (ASCII character 31) & candidate
                            end if
                        end repeat
                        set answer to answer & (ASCII character 30)
                    end try
                \(close)
            end repeat
            return answer
        end tell
        """
    }
}
