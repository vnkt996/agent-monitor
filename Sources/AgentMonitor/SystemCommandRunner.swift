import Foundation
import Darwin

struct CommandRequest {
    var executable: String
    var arguments: [String] = []
    var input: Data = Data()
    var workingDirectory: URL = URL(fileURLWithPath: "/")
    var timeout: TimeInterval = 10
    var outputLimit: Int = 8 * 1024 * 1024
    var keepInputOpen = false
    var responseComplete: ((Data) -> Bool)?
}

struct CommandResult {
    let output: Data
    let diagnostics: Data
    let exitCode: Int32
    var text: String { String(decoding: output, as: UTF8.self) }
}

enum CommandError: Error, LocalizedError {
    case timeout, cancelled, oversized, failed(String)
    var errorDescription: String? {
        switch self {
        case .timeout: return "The helper did not respond before its deadline."
        case .cancelled: return "The request was cancelled."
        case .oversized: return "The helper exceeded the output limit."
        case .failed(let message): return message
        }
    }
}

protocol CommandRunning {
    func run(_ request: CommandRequest) async throws -> CommandResult
}

private final class CommandState: @unchecked Sendable {
    let lock = NSLock()
    var cancelled = false
    var output = Data()
    var diagnostics = Data()
    var overflow = false
    func cancel() { lock.lock(); cancelled = true; lock.unlock() }
    func append(_ data: Data, stderr: Bool, limit: Int) {
        lock.lock(); defer { lock.unlock() }
        if output.count + diagnostics.count + data.count > limit { overflow = true; return }
        if stderr { diagnostics.append(data) } else { output.append(data) }
    }
    func snapshot() -> (Bool, Bool, Data, Data) {
        lock.lock(); defer { lock.unlock() }
        return (cancelled, overflow, output, diagnostics)
    }
}

struct SystemCommandRunner: CommandRunning {
    func run(_ request: CommandRequest) async throws -> CommandResult {
        let state = CommandState()
        return try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    do { continuation.resume(returning: try execute(request, state: state)) }
                    catch { continuation.resume(throwing: error) }
                }
            }
        }, onCancel: { state.cancel() })
    }

    private func execute(_ request: CommandRequest, state: CommandState) throws -> CommandResult {
        let process = Process()
        let stdout = Pipe(), stderr = Pipe(), stdin = Pipe()
        process.executableURL = URL(fileURLWithPath: request.executable)
        process.arguments = request.arguments
        process.currentDirectoryURL = request.workingDirectory
        var environment = ProcessInfo.processInfo.environment
        environment["LC_ALL"] = "C"
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        environment["PATH"] = ["/opt/homebrew/bin", "/usr/local/bin", home + "/.local/bin", environment["PATH"] ?? "/usr/bin:/bin"].joined(separator: ":")
        process.environment = environment
        process.standardOutput = stdout; process.standardError = stderr; process.standardInput = stdin
        try process.run()
        let readers = DispatchGroup()
        for (handle, isError) in [(stdout.fileHandleForReading, false), (stderr.fileHandleForReading, true)] {
            readers.enter()
            DispatchQueue.global(qos: .utility).async {
                defer { readers.leave() }
                while true {
                    let data = handle.availableData
                    if data.isEmpty { break }
                    state.append(data, stderr: isError, limit: request.outputLimit)
                }
            }
        }
        DispatchQueue.global(qos: .utility).async {
            try? stdin.fileHandleForWriting.write(contentsOf: request.input)
            if !request.keepInputOpen { try? stdin.fileHandleForWriting.close() }
        }
        let deadline = Date().addingTimeInterval(request.timeout)
        var failure: CommandError?
        var completed = false
        while process.isRunning {
            let (cancelled, overflow, output, _) = state.snapshot()
            if cancelled { failure = .cancelled; break }
            if overflow { failure = .oversized; break }
            if request.responseComplete?(output) == true { completed = true; break }
            if Date() >= deadline { failure = .timeout; break }
            Thread.sleep(forTimeInterval: 0.015)
        }
        if process.isRunning {
            process.terminate()
            let stop = Date().addingTimeInterval(0.5)
            while process.isRunning && Date() < stop { Thread.sleep(forTimeInterval: 0.01) }
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
        process.waitUntilExit()
        try? stdin.fileHandleForWriting.close()
        _ = readers.wait(timeout: .now() + 1)
        let (_, overflow, output, diagnostics) = state.snapshot()
        if let failure { throw failure }
        if overflow { throw CommandError.oversized }
        return CommandResult(output: output, diagnostics: diagnostics, exitCode: completed ? 0 : process.terminationStatus)
    }
}

struct AppleScriptRunner {
    var runner: any CommandRunning = SystemCommandRunner()
    func run(_ script: String, arguments: [String] = []) async throws -> CommandResult {
        try await runner.run(CommandRequest(executable: "/usr/bin/osascript", arguments: ["-e", script, "--"] + arguments, timeout: 10))
    }
}
