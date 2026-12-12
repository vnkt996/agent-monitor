import XCTest
@testable import AgentMonitor

private actor HistoryFixtureRunner: CommandRunning {
    var calls = 0
    func run(_ request: CommandRequest) async throws -> CommandResult {
        calls += 1
        let input = CodexMetadataClient.responses(request.input)
        var data = Data()
        for message in input {
            guard let id = message["id"] as? Int, id > 0 else { continue }
            let params = message["params"] as? [String: Any] ?? [:]
            let origin = params["sortDirection"] as? String == "asc"
            let turn: [String: Any] = ["id": origin ? "origin-turn" : "recent-\(calls)", "status": "completed", "items": [["type": "userMessage", "content": [["type": "text", "text": origin ? "Original export purpose" : "Fix approval pipeline"]]]]]
            data.append(try JSONSerialization.data(withJSONObject: ["id": id, "result": ["data": [turn]]]))
            data.append(10)
        }
        return CommandResult(output: data, diagnostics: Data(), exitCode: 0)
    }
    func count() -> Int { calls }
}

final class SessionContextCacheTests: XCTestCase {
    func testFirstHistoryCompletionIsBaselineAndCachedPollCannotEmitCompletion() async {
        let loader = SessionTaskContextLoader()
        let runner = HistoryFixtureRunner()
        var session = AgentSession(provider: .codex, pid: 1, tty: "ttys001", workingDirectory: "/project")
        session.providerSessionID = "exact"; session.identityVerified = true; session.activity = .ready
        let now = Date(timeIntervalSince1970: 1000)
        let first = await loader.enrich([session], runner: runner, now: now)
        XCTAssertEqual(first.first?.activity, .ready)
        XCTAssertEqual(first.first?.originalPurpose, "Original export purpose")
        let cached = await loader.enrich([session], runner: runner, now: now.addingTimeInterval(2))
        XCTAssertEqual(cached.first?.activity, .ready)
        let count = await runner.count()
        XCTAssertEqual(count, 1)
        let new = await loader.enrich([session], runner: runner, now: now.addingTimeInterval(16))
        XCTAssertEqual(new.first?.activity, .completed("recent-2"))
        XCTAssertEqual(new.first?.originalPurpose, "Original export purpose")
    }
    func testHeuristicIdentityCannotRequestHistory() async {
        let loader = SessionTaskContextLoader(), runner = HistoryFixtureRunner()
        var session = AgentSession(provider: .codex, pid: 1, tty: "ttys001", workingDirectory: "/project")
        session.providerSessionID = "heuristic"
        _ = await loader.enrich([session], runner: runner)
        let count = await runner.count()
        XCTAssertEqual(count, 0)
    }
    func testSuccessfulDisappearanceDiscardsOriginalPurposeAndCompletionBaseline() async {
        let loader = SessionTaskContextLoader(), runner = HistoryFixtureRunner()
        var session = AgentSession(provider: .codex, pid: 1, tty: "ttys001", workingDirectory: "/project")
        session.providerSessionID = "exact"; session.identityVerified = true; session.activity = .ready
        _ = await loader.enrich([session], runner: runner, now: Date(timeIntervalSince1970: 1000))
        _ = await loader.enrich([], runner: runner, now: Date(timeIntervalSince1970: 1001))
        let resumed = await loader.enrich([session], runner: runner, now: Date(timeIntervalSince1970: 1002))
        XCTAssertEqual(resumed.first?.activity, .ready)
        let count = await runner.count()
        XCTAssertEqual(count, 2)
    }
}
