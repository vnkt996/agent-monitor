import XCTest
@testable import AgentMonitor

final class SessionOrganizationTests: XCTestCase {
    func testNestedRenameRemovalAndAtomicStaleBatch() throws {
        let name = "AgentMonitorTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let organization = SessionOrganization(defaults: defaults)
        let exports = try organization.createFolder(path: "Work/Exports")
        var row = AgentSession(provider: .codex, pid: 1, processStartTime: Date(timeIntervalSince1970: 10), tty: "ttys001", workingDirectory: "/tmp/p")
        organization.bind([row], source: .local)
        try organization.assign([SessionActionSnapshot(row)], live: [row], folderID: exports)
        XCTAssertEqual(organization.folderID(for: row), exports)
        let work = organization.folders.first { $0.name == "Work" }!.id
        try organization.renameFolder(work, name: "Office")
        XCTAssertEqual(organization.folderPath(exports), "Office/Exports")
        let snapshot = SessionActionSnapshot(row)
        row.processStartTime = Date(timeIntervalSince1970: 20)
        XCTAssertThrowsError(try organization.assign([snapshot], live: [row], newPath: "Orphan/Never"))
        XCTAssertFalse(organization.folders.contains { $0.name == "Orphan" })
        organization.removeFolder(work)
        XCTAssertNil(organization.folderID(for: row))
    }
    func testLateIdentityAndForkReceiptsAreProcessScoped() throws {
        let name = "AgentMonitorTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let organization = SessionOrganization(defaults: defaults)
        let folder = try organization.createFolder(path: "Work")
        let now = Date(timeIntervalSince1970: 100)
        var row = AgentSession(provider: .codex, pid: 1, processStartTime: now, tty: "ttys001", workingDirectory: "/tmp/p")
        organization.bind([row], source: .local, now: now)
        try organization.assign([SessionActionSnapshot(row)], live: [row], folderID: folder)
        row.providerSessionID = "exact"; row.identityVerified = true
        organization.bind([row], source: .local, now: now)
        XCTAssertEqual(organization.folderID(for: row), folder)
        var replacement = row; replacement.processStartTime = now.addingTimeInterval(1); replacement.providerSessionID = nil; replacement.identityVerified = false
        organization.bind([replacement], source: .local, now: now)
        XCTAssertNil(organization.folderID(for: replacement))
        organization.addForkReceipt(ForkReceipt(provider: .codex, tty: "ttys002", launchedAt: now, folderID: folder, existingProcessKeys: []))
        let child = AgentSession(provider: .codex, pid: 2, processStartTime: now.addingTimeInterval(1), tty: "ttys002", workingDirectory: "/tmp/p")
        organization.bind([replacement,child], source: .local, now: now.addingTimeInterval(2))
        XCTAssertEqual(organization.folderID(for: child), folder)
        XCTAssertTrue(organization.pendingReceipts.isEmpty)
    }
}
