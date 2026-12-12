import XCTest
@testable import AgentMonitor

final class SideChatNavigationTests: XCTestCase {
    @MainActor func testAttachedSelectionFocusesOwningMainProcess() async throws {
        let ownerID = "00000000-0000-0000-0000-000000000001"
        let target = CodexSideThread(id: "00000000-0000-0000-0000-000000000002", title: "Side", workingDirectory: "/work", parentID: ownerID)
        let main = AgentSession(provider: .codex, pid: 10, processStartTime: Date(timeIntervalSince1970: 100), tty: "ttys010", workingDirectory: "/work", providerSessionID: ownerID, identityVerified: true)
        let focused = expectation(description: "Existing main terminal focused")
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let store = SessionStore(defaults: defaults, startsAutomatically: false, focusSession: { value in
            XCTAssertEqual(value.processKey, main.processKey)
            XCTAssertEqual(value.providerSessionID, ownerID)
            focused.fulfill()
        }, revalidateSideChat: { value, owner in
            XCTAssertEqual(value, target); XCTAssertEqual(owner, ownerID); return value
        })
        store.ingest(SourceObservation(source: .local, generation: 1, observedAt: Date(), sessions: [main]))
        try await store.openAttachedSideChat(target, parent: main, ownerID: ownerID)
        await fulfillment(of: [focused], timeout: 1)
        XCTAssertEqual(store.sessions.count, 1)
        XCTAssertNotNil(store.organization.accessedAt(for: main))
    }
    @MainActor func testReplacedMainIsRejectedBeforeLookupOrFocus() async {
        let ownerID = "00000000-0000-0000-0000-000000000001"
        let target = CodexSideThread(id: "00000000-0000-0000-0000-000000000002", title: "Side", workingDirectory: "/work", parentID: ownerID)
        let main = AgentSession(provider: .codex, pid: 10, processStartTime: Date(timeIntervalSince1970: 100), tty: "ttys010", workingDirectory: "/work", providerSessionID: ownerID, identityVerified: true)
        let store = SessionStore(defaults: UserDefaults(suiteName: UUID().uuidString)!, startsAutomatically: false,
                                 focusSession: { _ in XCTFail("Stale process must not receive focus") },
                                 revalidateSideChat: { _, _ in XCTFail("Stale row must be rejected before lookup"); return target })
        var replacement = main; replacement.processStartTime = Date(timeIntervalSince1970: 200)
        store.ingest(SourceObservation(source: .local, generation: 1, observedAt: Date(), sessions: [replacement]))
        do { try await store.openAttachedSideChat(target, parent: main, ownerID: ownerID); XCTFail("Expected stale rejection") }
        catch { XCTAssertTrue(error.localizedDescription.contains("changed")) }
    }
}
