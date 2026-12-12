import XCTest
@testable import AgentMonitor

final class ProviderMetadataTests: XCTestCase {
    func testIdleNotCompletionAndActiveInputWins() {
        XCTAssertEqual(SessionMetadataLoader.activity(["type": "idle"]), .ready)
        XCTAssertEqual(SessionMetadataLoader.activity(["type": "active", "activeFlags": ["waitingOnApproval"]]), .needsInput)
        XCTAssertNil(SessionMetadataLoader.activity(["type": "notLoaded"]))
    }
    func testHeuristicMetadataCannotVerifyIdentity() {
        var session = AgentSession(provider: .codex, pid: 1, tty: "ttys001", workingDirectory: "/project")
        SessionMetadataLoader.applyCodex(["id": "other-thread", "name": "Provider rename", "status": ["type": "idle"]], to: &session)
        XCTAssertEqual(session.providerTitle, "Provider rename")
        XCTAssertFalse(session.identityVerified)
        XCTAssertNil(session.exactIdentity)
    }
    func testClaudeMalformedOptionalModelDoesNotInvalidateOtherFields() {
        var session = AgentSession(provider: .claude, pid: 5, tty: "ttys005", workingDirectory: "/project")
        SessionMetadataLoader.applyClaude(["id": "exact", "name": "Build monitor", "model": ["unexpected": 4]], to: &session)
        XCTAssertTrue(session.identityVerified)
        XCTAssertEqual(session.providerTitle, "Build monitor")
        XCTAssertNil(session.model)
        XCTAssertEqual(SessionMetadataLoader.modelValue(["id": "claude-opus-4-5-20251101"]), "claude-opus-4-5-20251101")
    }
    func testResponseParserIgnoresPartialAndInitializationOnly() {
        let lines = Data("{\"id\":0,\"result\":{}}\n{\"id\":1,\"result\":{\"data\":[]}}\n{\"id\":".utf8)
        XCTAssertEqual(CodexMetadataClient.responses(lines).count, 2)
    }
}
