import XCTest
@testable import AgentMonitor

private actor SideChatFixtureRunner: CommandRunning {
    var requests: [CommandRequest] = []
    var response: CommandResult
    init(_ response: CommandResult) { self.response = response }
    func run(_ request: CommandRequest) async throws -> CommandResult { requests.append(request); return response }
    func captured() -> [CommandRequest] { requests }
}

final class CodexSideChatTests: XCTestCase {
    let owner = "019b27bb-1111-7777-8888-abcdef123456"
    let side = "019b27bb-2222-7777-8888-abcdef123456"
    func parent(verified: Bool = true) -> AgentSession {
        var parent = AgentSession(provider: .codex, pid: 10, tty: "ttys010", workingDirectory: "/work")
        parent.providerSessionID = owner; parent.identityVerified = verified
        return parent
    }
    func fixtureData() throws -> Data {
        try JSONSerialization.data(withJSONObject: [["id": side, "parentID": owner, "title": "Check Claude compatibility", "workingDirectory": "/work/a project"]])
    }
    func testNativeAttachmentDoesNotNeedSubagentParentThreadField() async throws {
        let runner = SideChatFixtureRunner(CommandResult(output: try fixtureData(), diagnostics: Data(), exitCode: 0))
        let loader = CodexSideChatLoader(runner: runner, databaseURL: URL(fileURLWithPath: "/tmp/state.sqlite"))
        let found = try await loader.load(parent: parent())
        XCTAssertEqual(found.first?.title, "Check Claude compatibility")
        XCTAssertEqual(found.first?.parentID, owner)
        let requests = await runner.captured()
        XCTAssertEqual(requests.first?.executable, "/usr/bin/sqlite3")
        XCTAssertEqual(requests.first?.arguments.prefix(2), ["-readonly", "-json"])
        XCTAssertTrue(requests.first?.arguments.last?.contains("attached_thread_parent_id") == true)
        XCTAssertFalse(requests.first?.arguments.last?.contains("first_user_message") == true)
    }
    func testDirectoryHeuristicParentRejectedBeforeDatabaseRead() async {
        let runner = SideChatFixtureRunner(CommandResult(output: Data(), diagnostics: Data(), exitCode: 0))
        let loader = CodexSideChatLoader(runner: runner)
        do { _ = try await loader.load(parent: parent(verified: false)); XCTFail("Expected unverified identity rejection") }
        catch { XCTAssertTrue(error is CodexSideChatError) }
        let count = await runner.captured().count
        XCTAssertEqual(count, 0)
    }
    func testMalformedRelationshipAndDuplicateIDsAreRejected() throws {
        let valid = try fixtureData()
        XCTAssertEqual(try CodexSideChatLoader.decode(valid, parentID: owner).count, 1)
        XCTAssertThrowsError(try CodexSideChatLoader.decode(valid, parentID: side))
        let record = try JSONSerialization.jsonObject(with: valid) as! [[String: Any]]
        XCTAssertThrowsError(try CodexSideChatLoader.decode(JSONSerialization.data(withJSONObject: record + record), parentID: owner))
        XCTAssertThrowsError(try CodexSideChatLoader.decode(JSONSerialization.data(withJSONObject: Array(repeating: record[0], count: 257)), parentID: owner))
    }
    func testSchemaFailureIsNotAnEmptySuccessfulList() async {
        let runner = SideChatFixtureRunner(CommandResult(output: Data(), diagnostics: Data("no such column: attached_thread_parent_id".utf8), exitCode: 1))
        do { _ = try await CodexSideChatLoader(runner: runner).load(parent: parent()); XCTFail("Expected unsupported schema") }
        catch CodexSideChatError.unsupportedSchema {} catch { XCTFail("Unexpected error: \(error)") }
    }
    func testRevalidationRejectsChangedPathAndDetachedChat() async throws {
        let runner = SideChatFixtureRunner(CommandResult(output: try fixtureData(), diagnostics: Data(), exitCode: 0))
        let loader = CodexSideChatLoader(runner: runner)
        let stale = CodexSideThread(id: side, title: "Old", workingDirectory: "/different", parentID: owner)
        do { _ = try await loader.revalidate(target: stale, parent: parent()); XCTFail("Expected stale target") }
        catch CodexSideChatError.staleTarget {} catch { XCTFail("Unexpected error: \(error)") }
    }
}
