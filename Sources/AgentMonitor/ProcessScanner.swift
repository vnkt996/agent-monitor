import Foundation
import Darwin

struct ProcessSample {
    let pid: Int32
    let parentPID: Int32
    let tty: String
    let cpu: Double
    let elapsed: TimeInterval
    let birth: Date?
    let command: String
    var runnable = false
}

struct ProcessScanner {
    var runner: any CommandRunning = SystemCommandRunner()
    var executablePath: (Int32) -> String? = { pid in
        var buffer = [CChar](repeating: 0, count: 4096)
        return proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 ? String(cString: buffer) : nil
    }

    func scan() async throws -> [AgentSession] {
        let result = try await runner.run(CommandRequest(executable: "/bin/ps", arguments: ["-axo", "pid=,ppid=,tty=,pcpu=,state=,etime=,lstart=,command="], timeout: 5))
        guard result.exitCode == 0 else { throw CommandError.failed("Process enumeration failed.") }
        let samples = Self.parse(result.text)
        // A nonempty malformed response must never become an authoritative empty observation.
        guard !samples.isEmpty || result.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CommandError.failed("Unrecognized process enumeration output.")
        }
        let byPID = Dictionary(samples.map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })
        var sessions: [AgentSession] = []
        for sample in samples {
            guard sample.tty != "??", sample.tty != "?", let provider = Self.provider(path: executablePath(sample.pid), command: sample.command) else { continue }
            let files = try? await runner.run(CommandRequest(executable: "/usr/sbin/lsof", arguments: ["-a", "-p", String(sample.pid), "-Ffn"], timeout: 2, outputLimit: 512 * 1024))
            let details = Self.openFiles(files?.text ?? "")
            var session = AgentSession(provider: provider, pid: sample.pid, processStartTime: sample.birth, tty: sample.tty, workingDirectory: details.directory ?? "/", terminalHost: Self.host(sample.pid, processes: byPID), providerSessionID: details.rolloutID, identityVerified: details.rolloutID != nil)
            session.cpuUsage = sample.cpu + Self.childCPU(of: sample.pid, processes: samples)
            session.isRunning = sample.runnable || session.cpuUsage > 1
            session.startedAt = sample.birth ?? Date().addingTimeInterval(-sample.elapsed)
            sessions.append(session)
        }
        return sessions
    }

    static func parse(_ text: String) -> [ProcessSample] {
        let date = DateFormatter(); date.locale = Locale(identifier: "en_US_POSIX"); date.dateFormat = "EEE MMM d HH:mm:ss yyyy"
        return text.split(separator: "\n").compactMap { line in
            let fields = line.split(maxSplits: 11, omittingEmptySubsequences: true, whereSeparator: { $0.isWhitespace })
            guard fields.count == 12, let pid = Int32(fields[0]), let ppid = Int32(fields[1]), let cpu = Double(fields[3]) else { return nil }
            return ProcessSample(pid: pid, parentPID: ppid, tty: String(fields[2]), cpu: cpu, elapsed: elapsed(String(fields[5])), birth: date.date(from: fields[6...10].joined(separator: " ")), command: String(fields[11]), runnable: fields[4].hasPrefix("R"))
        }
    }

    static func elapsed(_ value: String) -> TimeInterval {
        let day = value.split(separator: "-")
        let parts = (day.last ?? "0").split(separator: ":").compactMap { Double($0) }
        var result = parts.reversed().enumerated().reduce(0.0) { $0 + $1.element * pow(60, Double($1.offset)) }
        if day.count == 2 { result += (Double(day[0]) ?? 0) * 86400 }
        return result
    }

    static func provider(path: String?, command: String) -> AgentProvider? {
        let tokens = command.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let candidate = path ?? tokens.first ?? ""
        guard !candidate.contains(".app/Contents/"), !command.contains(".app/Contents/"), !tokens.contains("app-server"), !tokens.contains("mcp-server"), !tokens.contains("mcp") else { return nil }
        let name = URL(fileURLWithPath: candidate).lastPathComponent.lowercased()
        if name == "codex" || name.hasPrefix("codex-") { return .codex }
        if name == "claude" { return .claude }
        // Node-hosted CLIs require an actual known CLI executable entry point, not a text mention.
        if name == "node", tokens.count > 1 {
            if tokens[1].hasSuffix("/@openai/codex/bin/codex.js") { return .codex }
            if tokens[1].contains("/@anthropic-ai/claude-code/"), tokens[1].hasSuffix("/cli.js") { return .claude }
        }
        return nil
    }

    static func openFiles(_ text: String) -> (directory: String?, rolloutID: String?) {
        var directory: String?, rollout: String?, cwd = false
        for line in text.split(separator: "\n") {
            if line.first == "f" { cwd = line == "fcwd" }
            if line.first == "n" {
                let path = String(line.dropFirst())
                if cwd { directory = path }
                if path.contains("/rollout-"), path.hasSuffix(".jsonl"), let range = path.range(of: #"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}(?=\.jsonl$)"#, options: .regularExpression) { rollout = String(path[range]) }
            }
        }
        return (directory, rollout)
    }

    static func host(_ pid: Int32, processes: [Int32: ProcessSample]) -> TerminalHost {
        var current = pid, visited = Set<Int32>()
        while let process = processes[current], visited.insert(current).inserted {
            let command = process.command.lowercased()
            if command.contains("iterm") { return .iterm2 }
            if command.contains("terminal.app") { return .terminal }
            if command.contains("visual studio code") || command.contains("code helper") { return .vscode }
            if command.contains("intellij") || command.contains("idea.app") { return .intellij }
            if command.contains("warp.app") { return .warp }
            if command.contains("ghostty") { return .ghostty }
            current = process.parentPID
        }
        return .unknown
    }

    static func childCPU(of pid: Int32, processes: [ProcessSample]) -> Double {
        let lookup = Dictionary(processes.map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })
        return processes.filter { process in
            guard process.elapsed <= 120, !["app-server", "mcp", "language-server", "watchman"].contains(where: { process.command.contains($0) }) else { return false }
            var parent = process.parentPID, visited = Set<Int32>()
            while let ancestor = lookup[parent], visited.insert(parent).inserted {
                if parent == pid { return true }
                parent = ancestor.parentPID
            }
            return false
        }.reduce(0) { $0 + $1.cpu }
    }
}
