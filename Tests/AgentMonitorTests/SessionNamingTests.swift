import XCTest
@testable import AgentMonitor

final class SessionNamingTests: XCTestCase {
    func testSanitizingAndSummaryBounds() {
        XCTAssertNil(SessionTextPolicy.sanitize("yes please"))
        XCTAssertEqual(SessionTextPolicy.sanitize("<environment_context>private context</environment_context>Fix the export pipeline ```secret code``` please"), "Fix the export pipeline please")
        XCTAssertEqual(SessionTextPolicy.sanitize(String(repeating: "a", count: 5000))?.count, 4000)
        XCTAssertEqual(SessionTextPolicy.summary(["Fix the export pipeline", "Fix the export pipeline"], fallback: nil), "Fix the export pipeline")
        XCTAssertEqual(SessionTextPolicy.summary([String(repeating: "a", count: 1000)], fallback: nil)?.count, 600)
    }
    func testGenericTitlesAndUserTextOnly() {
        XCTAssertNil(SessionTextPolicy.meaningfulTitle("project 2", directory: "/work/project"))
        XCTAssertEqual(SessionTextPolicy.meaningfulTitle("Build monitor", directory: "/work/project"), "Build monitor")
        let turns: [[String: Any]] = [["items": [["type": "agentMessage", "text": "Wrong output"], ["type": "userMessage", "content": [["type": "text", "text": "Fix DRQS exports"]]]]]]
        XCTAssertEqual(SessionTextPolicy.requests(from: turns), ["Fix DRQS exports"])
    }
    func testTaskExcerptsAndUnicodeSearch() {
        XCTAssertNotNil(SessionTextPolicy.excerpt("Improve café exports", query: "CAFE"))
        var session = AgentSession(provider: .codex, pid: 1, tty: "ttys001", workingDirectory: "/work")
        session.customName = "Morning work"
        session.recentRequests = ["Improve café exports and approval checks"]
        XCTAssertTrue(session.matches("CAFE approval"))
        XCTAssertFalse(session.matches("cafe missing"))
    }
}
