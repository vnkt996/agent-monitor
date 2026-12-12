import XCTest
@testable import AgentMonitor

final class SessionGroupingTests: XCTestCase {
    private func organization() -> SessionOrganization {
        let name = "SessionGroupingTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return SessionOrganization(defaults: defaults)
    }
    private func session(_ pid: Int32, path: String = "/work/project", source: SessionSource = .local) -> AgentSession {
        AgentSession(source: source, provider: .codex, pid: pid, processStartTime: Date(timeIntervalSince1970: Double(pid)), tty: "ttys\(pid)", workingDirectory: path)
    }
    func testRecentRetainsIncomingMRUSequenceWithoutRecordingAccess() {
        let organization = organization()
        let sessions = [session(3), session(1), session(2)]
        XCTAssertEqual(SessionGrouping.groups(sessions: sessions, mode: .recent, organization: organization).flatMap(\.sessions).map(\.pid), [3,1,2])
        XCTAssertTrue(sessions.allSatisfy { organization.accessedAt(for: $0) == nil })
    }
    func testEmptyNestedFoldersRemainVisibleOutsideFiltering() throws {
        let organization = organization()
        _ = try organization.createFolder(path: "Work/Exports")
        let groups = SessionGrouping.groups(sessions: [], mode: .folders, organization: organization)
        XCTAssertEqual(groups.map(\.title), ["Work", "Work/Exports", "Unfiled"])
        XCTAssertEqual(groups.map(\.depth), [0,1,0])
        XCTAssertTrue(groups.allSatisfy { $0.sessions.isEmpty })
    }
    func testSearchRevealsMatchingDescendantsAndAncestorsOnly() throws {
        let organization = organization()
        let target = try organization.createFolder(path: "Work/Exports")
        _ = try organization.createFolder(path: "Personal")
        var match = session(1); match.customName = "Export approval"
        try organization.assign([SessionActionSnapshot(match)], live: [match], folderID: target)
        let groups = SessionGrouping.groups(sessions: [match], mode: .folders, organization: organization, query: "approval export")
        XCTAssertEqual(groups.map(\.title), ["Work", "Work/Exports"])
        XCTAssertEqual(groups.last?.sessions.map(\.pid), [1])
    }
    func testStatusFilteringSuppressesUnmatchedEmptyFolders() throws {
        let organization = organization()
        _ = try organization.createFolder(path: "Empty")
        let groups = SessionGrouping.groups(sessions: [session(2)], mode: .folders, organization: organization, filtering: true)
        XCTAssertEqual(groups.map(\.title), ["Unfiled"])
    }
    func testDateStartedUsesProviderDateThenProcessBirthAndStableTies() {
        let organization = organization()
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var first = session(1), second = session(2), older = session(3), unknown = session(4)
        first.startedAt = Date(timeIntervalSince1970: 172800)
        second.startedAt = first.startedAt
        older.startedAt = Date(timeIntervalSince1970: 86400)
        unknown.processStartTime = nil
        let groups = SessionGrouping.groups(sessions: [second, older, first, unknown], mode: .started, organization: organization, calendar: calendar)
        XCTAssertEqual(groups.map { $0.sessions.map(\.pid) }, [[2,1],[3],[4]])
        XCTAssertEqual(groups.last?.title, "Unknown start date")
    }
    func testDateGroupingUsesLocalCalendarRatherThanElapsedDays() {
        let organization = organization()
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: -5 * 3600)!
        var a = session(1), b = session(2)
        a.startedAt = Date(timeIntervalSince1970: 4 * 3600)
        b.startedAt = Date(timeIntervalSince1970: 6 * 3600)
        let groups = SessionGrouping.groups(sessions: [a,b], mode: .started, organization: organization, calendar: calendar)
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(groups.first?.sessions.map(\.pid), [2])
    }
    func testAccessedGroupsIncludeExplicitNeverAccessedSection() {
        let organization = organization()
        let never = session(1), visited = session(2)
        organization.recordAccess(visited, at: Date(timeIntervalSince1970: 100000))
        let groups = SessionGrouping.groups(sessions: [never, visited], mode: .lastUsed, organization: organization)
        XCTAssertEqual(groups.first?.sessions.map(\.pid), [2])
        XCTAssertEqual(groups.last?.title, "Not accessed yet")
        XCTAssertEqual(groups.last?.sessions.map(\.pid), [1])
    }
    func testProjectsDistinguishFullPathsAndSourceAndNormalizePaths() {
        let organization = organization()
        let sessions = [session(1, path: "/work/a/project"), session(2, path: "/work/b/project"), session(3, path: "/work/a/project", source: .ssh("dev")), session(4, path: "/work/a/./project")]
        let groups = SessionGrouping.groups(sessions: sessions, mode: .projects, organization: organization)
        XCTAssertEqual(groups.count, 3)
        XCTAssertEqual(groups.first?.sessions.map(\.pid), [1,4])
        XCTAssertEqual(groups.last?.title, "dev · /work/a/project")
    }
    func testCollapseHidesDescendantsAndFilteringTemporarilyRevealsThem() throws {
        let organization = organization()
        let parent = try organization.createFolder(path: "Work")
        _ = try organization.createFolder(path: "Work/Exports")
        let groups = SessionGrouping.groups(sessions: [], mode: .folders, organization: organization)
        XCTAssertEqual(SessionGrouping.expandedGroups(groups, collapsedFolderIDs: [parent], revealingMatches: false).map(\.title), ["Work", "Unfiled"])
        XCTAssertEqual(SessionGrouping.expandedGroups(groups, collapsedFolderIDs: [parent], revealingMatches: true).map(\.title), groups.map(\.title))
    }
    func testHistoryCannotAccidentallyRenderLiveSessions() {
        XCTAssertTrue(SessionGrouping.groups(sessions: [session(1)], mode: .recentlyClosed, organization: organization()).isEmpty)
    }
}
