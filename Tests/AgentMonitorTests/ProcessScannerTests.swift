import XCTest
@testable import AgentMonitor

final class ProcessScannerTests: XCTestCase {
    func testDiscoveryRejectsIncidentalAndHelperCommands() {
        XCTAssertNil(ProcessScanner.provider(path: "/bin/echo", command: "echo codex"))
        XCTAssertNil(ProcessScanner.provider(path: "/usr/local/bin/codex", command: "codex app-server"))
        XCTAssertNil(ProcessScanner.provider(path: "/Applications/Codex.app/Contents/MacOS/codex", command: "codex"))
        XCTAssertNil(ProcessScanner.provider(path: "/bin/zsh", command: "zsh -c claude"))
        XCTAssertEqual(ProcessScanner.provider(path: "/opt/homebrew/bin/codex", command: "codex --model x"), .codex)
        XCTAssertEqual(ProcessScanner.provider(path: nil, command: "/Users/test/.local/bin/claude"), .claude)
    }
    func testParseLocaleIndependentBirthAndElapsed() {
        let records = ProcessScanner.parse("123 1 ttys001 12.5 R 1-02:03:04 Sat Dec 12 15:00:00 2026 codex --model foo")
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.cpu, 12.5)
        XCTAssertEqual(records.first?.elapsed, 93784)
        XCTAssertNotNil(records.first?.birth)
        XCTAssertEqual(records.first?.command, "codex --model foo")
    }
    func testExactRolloutAndDirectoryFromFileFields() {
        let id = "019b27bb-1111-7777-8888-abcdef123456"
        let details = ProcessScanner.openFiles("p123\nfcwd\nn/Users/test/a project\nf7\nn/Users/test/.codex/sessions/rollout-2026-12-12-\(id).jsonl\n")
        XCTAssertEqual(details.directory, "/Users/test/a project")
        XCTAssertEqual(details.rolloutID, id)
    }
    func testAncestryCyclesTerminateAndOldBackgroundWorkExcluded() {
        let a = ProcessSample(pid: 1, parentPID: 2, tty: "ttys001", cpu: 0, elapsed: 200, birth: nil, command: "codex")
        let b = ProcessSample(pid: 2, parentPID: 1, tty: "ttys001", cpu: 20, elapsed: 200, birth: nil, command: "worker")
        let c = ProcessSample(pid: 3, parentPID: 1, tty: "ttys001", cpu: 10, elapsed: 20, birth: nil, command: "mcp server")
        let d = ProcessSample(pid: 4, parentPID: 1, tty: "ttys001", cpu: 7, elapsed: 20, birth: nil, command: "swift build")
        XCTAssertEqual(ProcessScanner.host(1, processes: [1: a, 2: b]), .unknown)
        XCTAssertEqual(ProcessScanner.childCPU(of: 1, processes: [a,b,c,d]), 7)
    }
}
