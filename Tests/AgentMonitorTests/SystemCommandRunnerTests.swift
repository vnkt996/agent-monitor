import XCTest
@testable import AgentMonitor

final class SystemCommandRunnerTests: XCTestCase {
    func testArgumentsNeutralDirectoryAndLocale() async throws {
        let result = try await SystemCommandRunner().run(CommandRequest(executable: "/bin/sh", arguments: ["-c", "printf '%s:%s:%s' \"$PWD\" \"$LC_ALL\" \"$1\"", "test", "$(echo untrusted); spaced"]))
        XCTAssertEqual(result.text, "/:C:$(echo untrusted); spaced")
    }
    func testHeldInputAllowsDelayedResponse() async throws {
        let result = try await SystemCommandRunner().run(CommandRequest(executable: "/bin/sh", arguments: ["-c", "read message; sleep 0.1; printf done; read next"], input: Data("request\n".utf8), timeout: 2, keepInputOpen: true, responseComplete: { String(decoding: $0, as: UTF8.self).contains("done") }))
        XCTAssertEqual(result.text, "done")
    }
    func testTimeoutAndOutputLimit() async {
        do {
            _ = try await SystemCommandRunner().run(CommandRequest(executable: "/bin/sleep", arguments: ["2"], timeout: 0.05))
            XCTFail("Expected timeout")
        } catch { XCTAssertTrue(error is CommandError) }
        do {
            _ = try await SystemCommandRunner().run(CommandRequest(executable: "/usr/bin/printf", arguments: [String(repeating: "a", count: 1000)], outputLimit: 20))
            XCTFail("Expected output bound")
        } catch { XCTAssertTrue(error is CommandError) }
    }
}
