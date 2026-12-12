import XCTest
@testable import AgentMonitor

final class ChatFinderTests: XCTestCase {
    private func organization() -> SessionOrganization {
        let suite = "ChatFinderTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return SessionOrganization(defaults: defaults)
    }
    private func chat(_ pid: Int32, title: String, path: String = "/work/project", provider: AgentProvider = .codex, source: SessionSource = .local) -> AgentSession {
        AgentSession(source: source, provider: provider, pid: pid, processStartTime: Date(timeIntervalSince1970: Double(pid)), tty: "ttys\(pid)", workingDirectory: path, customName: title)
    }
    private func closed(_ id: String, title: String, source: SessionSource = .local) -> ClosedChat {
        ClosedChat(id: id, title: title, provider: .codex, providerSessionID: id, source: source, workingDirectory: "/closed/project", terminalHost: .terminal, closedAt: Date(timeIntervalSince1970: 100))
    }
    func testInitialBroadQuestionOffersAllCandidatesAndClarification() {
        let chats = [chat(1, title: "One"), chat(2, title: "Two")]
        let response = ChatFinder().find(question: "Can you help me find a chat?", live: chats, closed: [], organization: organization())
        XCTAssertEqual(response.candidates, chats.map(ChatLookupCandidate.live))
        XCTAssertTrue(response.needsClarification)
        XCTAssertTrue(response.message.contains("project"))
    }
    func testSeveralMatchesRequireExplicitChoiceAndStableTies() {
        let chats = [chat(3, title: "Export fixes"), chat(1, title: "Export work"), chat(2, title: "Other")]
        let response = ChatFinder().find(question: "Find chats about export", live: chats, closed: [], organization: organization())
        XCTAssertEqual(response.candidates, Array(chats.prefix(2)).map(ChatLookupCandidate.live))
        XCTAssertTrue(response.needsClarification)
    }
    func testSingleMatchDoesNotActivateOrChangeOrganization() {
        let target = chat(1, title: "Export approval")
        let org = organization()
        let response = ChatFinder().find(question: "which chat about export approval?", live: [target, chat(2, title: "Other")], closed: [], organization: org)
        XCTAssertEqual(response.candidates, [.live(target)])
        XCTAssertFalse(response.needsClarification)
        XCTAssertNil(org.accessedAt(for: target))
        XCTAssertTrue(response.message.contains("Choose"))
    }
    func testNoMatchesExplainNextStep() {
        let response = ChatFinder().find(question: "export", live: [chat(1, title: "Kafka")], closed: [], organization: organization())
        XCTAssertTrue(response.candidates.isEmpty)
        XCTAssertTrue(response.needsClarification)
        XCTAssertTrue(response.message.contains("No chats match"))
    }
    func testAllMeaningfulTermsMatchAcrossMetadataAndOriginalRecentRequests() {
        var target = chat(1, title: "Morning work", path: "/work/café")
        target.originalPurpose = "Approval pipeline"
        target.recentRequests = ["Reduce export latency"]
        let response = ChatFinder().find(question: "Find CAFÉ export approval", live: [target], closed: [], organization: organization())
        XCTAssertEqual(response.candidates, [.live(target)])
        XCTAssertTrue(ChatFinder().find(question: "cafe export absent", live: [target], closed: [], organization: organization()).candidates.isEmpty)
    }
    func testDisplayedOverrideExcludesReplacedProviderTitleAndModel() {
        var target = chat(1, title: "Custom name")
        target.providerTitle = "Old title"
        target.model = "hidden-model"; target.customModel = "Visible model"
        let finder = ChatFinder(), org = organization()
        XCTAssertTrue(finder.find(question: "old", live: [target], closed: [], organization: org).candidates.isEmpty)
        XCTAssertTrue(finder.find(question: "hidden-model", live: [target], closed: [], organization: org).candidates.isEmpty)
        XCTAssertEqual(finder.find(question: "visible", live: [target], closed: [], organization: org).candidates, [.live(target)])
    }
    func testRankingPrefersTitleThenPathOverOnlyRequestContext() {
        var context = chat(1, title: "Morning")
        context.recentRequests = ["Export approval"]
        let path = chat(2, title: "Afternoon", path: "/work/export")
        let title = chat(3, title: "Export")
        let response = ChatFinder().find(question: "export", live: [context,path,title], closed: [], organization: organization())
        XCTAssertEqual(response.candidates, [.live(title), .live(path), .live(context)])
    }
    func testFollowupNarrowsOnlyPreviousAlternatives() {
        let first = chat(1, title: "Export", provider: .codex)
        let second = chat(2, title: "Export", provider: .claude)
        let outside = chat(3, title: "Other", provider: .claude)
        let finder = ChatFinder(), org = organization()
        let initial = finder.find(question: "export", live: [first,second,outside], closed: [], organization: org)
        let followup = finder.find(question: "the Claude one", live: [first,second,outside], closed: [], organization: org, previous: initial.candidates)
        XCTAssertEqual(followup.candidates, [.live(second)])
        XCTAssertFalse(followup.needsClarification)
    }
    func testFollowupRefreshesMetadataAndRejectsReplacedBirth() {
        let old = chat(1, title: "Export old")
        var fresh = old; fresh.customName = "Export updated"
        let finder = ChatFinder(), org = organization()
        XCTAssertEqual(finder.find(question: "updated", live: [fresh], closed: [], organization: org, previous: [.live(old)]).candidates, [.live(fresh)])
        fresh.processStartTime = Date(timeIntervalSince1970: 999)
        let response = finder.find(question: "export", live: [fresh], closed: [], organization: org, previous: [.live(old)])
        XCTAssertTrue(response.candidates.isEmpty)
        XCTAssertTrue(response.message.contains("no longer available"))
    }
    func testFollowupRejectsProviderThreadReplacementAndDoesNotChangeLifecycle() {
        var old = chat(1, title: "Export")
        old.identityVerified = true; old.providerSessionID = "old"
        var fresh = old; fresh.providerSessionID = "new"
        let history = closed(old.exactIdentity!, title: "Export")
        let response = ChatFinder().find(question: "export", live: [fresh], closed: [history], organization: organization(), previous: [.live(old)])
        XCTAssertTrue(response.candidates.isEmpty)
    }
    func testClosedSearchUsesOnlySavedMetadataAndCurrentFolderPath() throws {
        let org = organization()
        let folder = try org.createFolder(path: "Work/Exports")
        var history = closed("saved", title: "Morning")
        history.folderID = folder
        let response = ChatFinder().find(question: "exports morning", live: [], closed: [history], organization: org)
        XCTAssertEqual(response.candidates, [.closed(history)])
        XCTAssertEqual(response.candidates.first?.state, "Recently closed")
        XCTAssertTrue(ChatFinder().find(question: "unsaved transcript", live: [], closed: [history], organization: org).candidates.isEmpty)
    }
    func testOpaqueIDsSeparateLiveClosedAndSourcesEvenForMatchingProviderIDs() {
        var local = chat(1, title: "Export")
        local.providerSessionID = "shared"; local.identityVerified = true
        var remote = local; remote.source = .ssh("dev")
        let history = closed("shared", title: "Export")
        let candidates: [ChatLookupCandidate] = [.live(local), .live(remote), .closed(history)]
        XCTAssertEqual(Set(candidates.map(\.id)).count, 3)
        XCTAssertTrue(candidates.allSatisfy { $0.id.count == 64 })
        XCTAssertEqual(ChatLookupCandidate.live(local).id, ChatLookupCandidate.live(local).id)
        XCTAssertEqual(candidates.map(\.state), ["Live", "Live", "Recently closed"])
    }
    func testDisconnectedIsLiveAndExplicitlyLastKnown() {
        var chat = chat(1, title: "Export")
        chat.isDisconnected = true; chat.status = .disconnected
        let candidate = ChatLookupCandidate.live(chat)
        XCTAssertEqual(candidate.state, "Live")
        XCTAssertTrue(candidate.statusLabel.contains("last known"))
    }
    func testDoesNotSilentlyTruncateLargeCandidatePools() {
        let chats = (1...75).map { chat(Int32($0), title: "Export \($0)") }
        let response = ChatFinder().find(question: "export", live: chats, closed: [], organization: organization())
        XCTAssertEqual(response.candidates.count, 75)
        XCTAssertTrue(response.message.contains("All matches"))
    }
    func testEmptyPreviousResultsAllowANewUsefulQuestion() {
        let finder = ChatFinder(), org = organization()
        let target = chat(1, title: "Export")
        let zero = finder.find(question: "kafka", live: [target], closed: [], organization: org)
        XCTAssertTrue(zero.candidates.isEmpty)
        XCTAssertEqual(finder.find(question: "export", live: [target], closed: [], organization: org, previous: zero.candidates).candidates, [.live(target)])
    }
    func testEmptyScopeAndStaleClosedCandidatesAreHandled() {
        let finder = ChatFinder(), org = organization()
        XCTAssertTrue(finder.find(question: "export", live: [], closed: [], organization: org).candidates.isEmpty)
        let old = closed("gone", title: "Export")
        XCTAssertTrue(finder.find(question: "export", live: [], closed: [], organization: org, previous: [.closed(old)]).message.contains("no longer available"))
    }
    func testDuplicateInputsAreNotRepeatedAndNoMatchesDoesNotBroadenFollowup() {
        let a = chat(1, title: "Export")
        let b = chat(2, title: "Kafka")
        let finder = ChatFinder(), org = organization()
        XCTAssertEqual(finder.find(question: "export", live: [a,a], closed: [], organization: org).candidates.count, 1)
        let noMatch = finder.find(question: "kafka", live: [a,b], closed: [], organization: org, previous: [.live(a)])
        XCTAssertEqual(noMatch.candidates, [.live(a)])
        XCTAssertTrue(noMatch.message.contains("None of those candidates"))
        XCTAssertEqual(finder.find(question: "export", live: [a,b], closed: [], organization: org, previous: noMatch.candidates).candidates, [.live(a)])
    }
}
