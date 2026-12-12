import XCTest
@testable import AgentMonitor

final class SessionSideChatsTests: XCTestCase {
    private func chat(_ pid: Int32, id: String, parent: String? = nil, source: SessionSource = .local) -> AgentSession {
        AgentSession(source: source, provider: .codex, pid: pid, processStartTime: Date(timeIntervalSince1970: 100), tty: "ttys\(pid)", workingDirectory: "/work", providerSessionID: id, identityVerified: true, parentSessionID: parent)
    }
    func testOnlyRelatedSameSourceSessionsAreOffered() {
        let policy = SessionSideChats()
        let main = chat(10, id: "main"), child = chat(11, id: "child", parent: "main"), unrelated = chat(12, id: "other"), remote = chat(13, id: "remote", parent: "main", source: .ssh("dev"))
        let live = [main, child, unrelated, remote]
        policy.observe(live)
        XCTAssertEqual(policy.children(of: main, live: live).map(\.pid), [11])
    }
    func testMetadataGapRetainsButThreadReplacementResetsRelationship() {
        let policy = SessionSideChats(); let main = chat(10, id: "main")
        var child = chat(11, id: "child", parent: "main")
        policy.observe([main,child])
        child.identityVerified = false; child.providerSessionID = nil; child.parentSessionID = nil
        policy.observe([main,child])
        XCTAssertEqual(policy.children(of: main, live: [main,child]).count, 1)
        child.identityVerified = true; child.providerSessionID = "replacement"
        policy.observe([main,child])
        XCTAssertTrue(policy.children(of: main, live: [main,child]).isEmpty)
    }
    func testStaleMainAndBirthReplacementDoNotNavigate() {
        let policy = SessionSideChats(); let main = chat(10, id: "main")
        var child = chat(11, id: "child", parent: "main")
        policy.observe([main,child]); child.processStartTime = Date(timeIntervalSince1970: 110); child.parentSessionID = nil
        policy.observe([main,child])
        XCTAssertTrue(policy.children(of: main, live: [main,child]).isEmpty)
        var replacement = main; replacement.providerSessionID = "new"
        XCTAssertTrue(policy.children(of: main, live: [replacement,child]).isEmpty)
    }
    func testForkReceiptNeedsNewTTYBirthAndExpires() {
        let policy = SessionSideChats(); let main = chat(10, id: "main")
        let child = chat(11, id: "child")
        let time = Date(timeIntervalSince1970: 100)
        policy.recordFork(parent: main, tty: "/dev/ttys11", launchedAt: time, existingProcessKeys: [main.processKey])
        policy.observe([main,child], now: time)
        XCTAssertEqual(policy.children(of: main, live: [main,child]).count, 1)
        let expired = SessionSideChats()
        expired.recordFork(parent: main, tty: "ttys11", launchedAt: time, existingProcessKeys: [])
        expired.observe([main,child], now: time.addingTimeInterval(121))
        XCTAssertTrue(expired.children(of: main, live: [main,child]).isEmpty)
    }
    func testHeuristicMetadataCannotAuthorizeSideChats() {
        var child = chat(11, id: "child", parent: "main"); child.identityVerified = false
        let main = chat(10, id: "main"), policy = SessionSideChats()
        policy.observe([main,child])
        XCTAssertTrue(policy.children(of: main, live: [main,child]).isEmpty)
    }
    func testProviderParentAndForkFieldsAreDecodedOnlyForExactSessions() {
        var child = chat(11, id: "child")
        SessionMetadataLoader.applyCodex(["parentThreadId": "parent", "forkedFromId": "fork"], to: &child)
        XCTAssertEqual(child.parentSessionID, "parent")
        child.identityVerified = false
        SessionMetadataLoader.applyCodex(["forkedFromId": "fork"], to: &child)
        XCTAssertNil(child.parentSessionID)
    }
}
