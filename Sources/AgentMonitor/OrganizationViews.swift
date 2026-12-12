import AppKit
import SwiftUI

struct SessionGroup: Identifiable, Equatable {
    var id: String
    var title: String
    var sessions: [AgentSession]
    var folderID: UUID? = nil
    var depth: Int = 0
}

/// Presentation grouping only; never mutates MRU, access dates, review, or assignments.
enum SessionGrouping {
    /// Search/status results reveal descendants; clearing the filter restores normal collapse state.
    static func expandedGroups(_ groups: [SessionGroup], collapsedFolderIDs: Set<UUID>, revealingMatches: Bool) -> [SessionGroup] {
        guard !revealingMatches else { return groups }
        let collapsedPaths = groups.filter { $0.folderID.map(collapsedFolderIDs.contains) == true }.map(\.title)
        return groups.filter { group in !collapsedPaths.contains { group.title.hasPrefix($0 + "/") } }
    }
    static func groups(sessions: [AgentSession], mode: SessionViewMode, organization: SessionOrganization,
                       query: String = "", filtering: Bool = false, calendar: Calendar = .current) -> [SessionGroup] {
        let visible = sessions.filter { $0.matches(query) }
        switch mode {
        case .recent: return visible.isEmpty ? [] : [SessionGroup(id: "recent", title: "Recent", sessions: visible)]
        case .recentlyClosed: return [] // ClosedChat records have a distinct lifetime and presentation below.
        case .folders:
            var grouped: [UUID: [AgentSession]] = [:]
            var unfiled: [AgentSession] = []
            for session in visible {
                if let id = organization.folderID(for: session), organization.folderPath(id) != nil {
                    grouped[id, default: []].append(session)
                } else { unfiled.append(session) }
            }
            let paths = organization.folders.compactMap { folder -> (SessionFolder, String)? in
                organization.folderPath(folder.id).map { (folder, $0) }
            }.sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }
            let revealing = filtering || !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            var result = paths.compactMap { folder, path -> SessionGroup? in
                if revealing && grouped[folder.id, default: []].isEmpty && !paths.contains(where: {
                    $0.1.hasPrefix(path + "/") && !grouped[$0.0.id, default: []].isEmpty
                }) { return nil }
                return SessionGroup(id: folder.id.uuidString, title: path, sessions: grouped[folder.id, default: []], folderID: folder.id, depth: path.split(separator: "/").count - 1)
            }
            if !unfiled.isEmpty || !revealing { result.append(SessionGroup(id: "unfiled", title: "Unfiled", sessions: unfiled)) }
            return result
        case .started, .lastUsed:
            let dated = visible.enumerated().map { index, session in
                (index, session, mode == .started ? (session.startedAt ?? session.processStartTime) : (organization.accessedAt(for: session) ?? session.lastAccessedAt))
            }.sorted { left, right in
                let a = left.2 ?? .distantPast, b = right.2 ?? .distantPast
                return a == b ? left.0 < right.0 : a > b
            }
            var result: [SessionGroup] = []
            for (_, session, date) in dated {
                let day = date.map { calendar.startOfDay(for: $0) }
                let id = day.map { "day:\($0.timeIntervalSince1970)" } ?? "unknown"
                let title = day.map { date -> String in
                    let formatter = DateFormatter()
                    formatter.calendar = calendar; formatter.timeZone = calendar.timeZone
                    formatter.dateStyle = .full; formatter.timeStyle = .none
                    return formatter.string(from: date)
                } ?? (mode == .started ? "Unknown start date" : "Not accessed yet")
                if let index = result.firstIndex(where: { $0.id == id }) { result[index].sessions.append(session) }
                else { result.append(SessionGroup(id: id, title: title, sessions: [session])) }
            }
            return result
        case .projects:
            var result: [SessionGroup] = []
            for session in visible {
                let path = session.workingDirectory.hasPrefix("/") ? URL(fileURLWithPath: session.workingDirectory).standardizedFileURL.path : "Unknown working directory"
                let id = session.source.key + ":" + path
                if let index = result.firstIndex(where: { $0.id == id }) { result[index].sessions.append(session) }
                else { result.append(SessionGroup(id: id, title: [session.source.hostLabel, path].compactMap { $0 }.joined(separator: " · "), sessions: [session])) }
            }
            return result
        }
    }
}

struct FolderChooser: View {
    let sessions: [AgentSession]
    let organization: SessionOrganization
    let apply: (UUID?, String?) throws -> Void
    let cancel: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var target = "unfiled"
    @State private var newPath = ""
    @State private var error: String?
    private var folders: [(id: UUID, path: String)] {
        organization.folders.compactMap { folder in organization.folderPath(folder.id).map { (folder.id, $0) } }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Group selected chats").font(.title2.bold())
            Text("\(sessions.count) selected · changes virtual folders only").foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(sessions) { session in
                        Label {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(session.displayedTitle).lineLimit(2)
                                Text(session.displayPath).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
                            }
                        } icon: { Image(systemName: session.provider.symbol) }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(maxHeight: 160).padding(12).background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 12))
            Picker("Folder", selection: $target) {
                Text("Unfiled").tag("unfiled")
                ForEach(folders, id: \.id) { folder in Text(folder.path).tag(folder.id.uuidString) }
                Text("New folder…").tag("new")
            }
            if target == "new" { TextField("Nested folder path, e.g. Work/Exports", text: $newPath).textFieldStyle(.roundedBorder) }
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
            HStack {
                Button("Cancel") { cancel(); dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Group chats") {
                    do {
                        try apply(UUID(uuidString: target), target == "new" ? newPath : nil)
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                }.keyboardShortcut(.defaultAction).disabled(sessions.isEmpty || (target == "new" && newPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            }
        }.padding(24).frame(width: 460)
    }
}

struct FolderNavigation: View {
    let organization: SessionOrganization
    let changed: () -> Void
    @State private var creating = false
    @State private var parentPath = ""
    @State private var renaming: SessionFolder?
    @State private var removing: SessionFolder?
    var body: some View {
        Menu {
            Button("New folder…") { parentPath = ""; creating = true }
            ForEach(organization.folders.sorted { (organization.folderPath($0.id) ?? "") < (organization.folderPath($1.id) ?? "") }) { folder in
                Menu(organization.folderPath(folder.id) ?? folder.name) {
                    Button("Create subfolder…") { parentPath = (organization.folderPath(folder.id) ?? folder.name) + "/"; creating = true }
                    Button("Rename…") { renaming = folder }
                    Button("Remove folder tree…", role: .destructive) { removing = folder }
                }
            }
        } label: { Label("New folder", systemImage: "folder.badge.plus") }
        .sheet(isPresented: $creating) {
            FolderNameEditor(title: "New folder", initial: parentPath, placeholder: "Work/Exports") { path in
                _ = try organization.createFolder(path: path); changed()
            }
        }
        .sheet(item: $renaming) { folder in
            FolderNameEditor(title: "Rename folder", initial: folder.name, placeholder: "Folder name") { name in
                try organization.renameFolder(folder.id, name: name); changed()
            }
        }
        .alert("Remove folder tree?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("Cancel", role: .cancel) { removing = nil }
            Button("Remove folders", role: .destructive) {
                if let folder = removing { organization.removeFolder(folder.id); changed() }
                removing = nil
            }
        } message: { Text("Chats in this folder and its subfolders become Unfiled. Their processes and files stay unchanged.") }
    }
}

struct FolderGroupHeader: View {
    let folderID: UUID?
    let title: String
    let count: Int
    let organization: SessionOrganization
    let changed: () -> Void
    @State private var creating = false
    @State private var renaming = false
    @State private var removing = false
    var body: some View {
        HStack {
            Image(systemName: "folder.fill").foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text("\(count)").font(.caption).foregroundStyle(.secondary)
            Spacer()
            if let id = folderID {
                Menu {
                    Button("Create subfolder…") { creating = true }
                    Button("Rename…") { renaming = true }
                    Button("Remove folder tree…", role: .destructive) { removing = true }
                } label: { Image(systemName: "ellipsis.circle") }.menuStyle(.borderlessButton).fixedSize()
                .sheet(isPresented: $creating) {
                    FolderNameEditor(title: "New subfolder", initial: (organization.folderPath(id) ?? title) + "/", placeholder: "Work/Exports") { path in
                        _ = try organization.createFolder(path: path); changed()
                    }
                }
                .sheet(isPresented: $renaming) {
                    FolderNameEditor(title: "Rename folder", initial: organization.folders.first(where: { $0.id == id })?.name ?? title, placeholder: "Folder name") { name in
                        try organization.renameFolder(id, name: name); changed()
                    }
                }
                .alert("Remove folder tree?", isPresented: $removing) {
                    Button("Cancel", role: .cancel) {}
                    Button("Remove folders", role: .destructive) { organization.removeFolder(id); changed() }
                } message: { Text("Chats become Unfiled. No chats or files are closed or deleted.") }
            }
        }.padding(12).background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct FolderNameEditor: View {
    let title: String
    let initial: String
    let placeholder: String
    let save: (String) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var value = ""
    @State private var error: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.headline)
            TextField(placeholder, text: $value).textFieldStyle(.roundedBorder)
            if let error { Text(error).foregroundStyle(.red).font(.caption) }
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save") {
                    do { try save(value); dismiss() } catch { self.error = error.localizedDescription }
                }.keyboardShortcut(.defaultAction).disabled(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.padding(24).frame(width: 380).onAppear { value = initial }
    }
}

struct ClosedHistoryView: View {
    let entries: [ClosedChat]
    let organization: SessionOrganization
    let onResume: (ClosedChat) -> Void
    let onOpenProject: (ClosedChat) -> Void
    @State private var query = ""
    private struct HistoryGroup: Identifiable {
        let id: String
        let title: String
        var chats: [ClosedChat]
    }
    private var groups: [HistoryGroup] {
        var result: [HistoryGroup] = []
        for chat in entries.enumerated().sorted(by: { $0.element.closedAt == $1.element.closedAt ? $0.offset < $1.offset : $0.element.closedAt > $1.element.closedAt }).map(\.element) {
            let path = chat.folderID.flatMap { organization.folderPath($0) }
            guard chat.matches(query, folderPath: path) else { continue }
            let id = path != nil ? "folder:\(chat.folderID!.uuidString)" : chat.source.key + ":" + chat.workingDirectory
            let title = path ?? [chat.source.hostLabel, chat.workingDirectory].compactMap { $0 }.joined(separator: " · ")
            if let index = result.firstIndex(where: { $0.id == id }) { result[index].chats.append(chat) }
            else { result.append(HistoryGroup(id: id, title: title, chats: [chat])) }
        }
        return result
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Search recently closed chats…", text: $query).textFieldStyle(.roundedBorder)
            if groups.isEmpty {
                Text(entries.isEmpty ? "No observed closures yet." : "No recently closed chats match your search.").foregroundStyle(.secondary).padding()
                if !query.isEmpty { Button("Clear search") { query = "" } }
            }
            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Label(group.title, systemImage: "folder").font(.headline)
                    ScrollView {
                        LazyVStack(spacing: 8) { ForEach(group.chats) { chat in closedRow(chat) } }
                    }.frame(height: CGFloat(min(3, group.chats.count)) * 108 - 8)
                }.padding(12).background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 15))
            }
        }
    }
    private func closedRow(_ chat: ClosedChat) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 5) {
                Image(systemName: chat.provider.symbol).font(.title3)
                Text([chat.model, chat.effort].compactMap { $0 }.joined(separator: " "))
                    .font(.system(size: 9, design: .monospaced)).lineLimit(2).multilineTextAlignment(.center)
            }.frame(width: 52)
            VStack(alignment: .leading, spacing: 4) {
                Text(chat.title).font(.system(.headline, design: .serif)).lineLimit(1).textSelection(.enabled)
                Text(chat.workingDirectory).font(.caption).lineLimit(1).truncationMode(.head).textSelection(.enabled)
                Text([chat.source.hostLabel, "Closed \(chat.closedAt.formatted(date: .abbreviated, time: .shortened))"].compactMap { $0 }.joined(separator: " · ")).font(.caption2).foregroundStyle(.secondary)
                if !chat.canResume { Text("Exact resume unavailable: missing chat ID or absolute directory.").font(.caption2).foregroundStyle(.secondary).lineLimit(1).help("Exact resume requires a verified provider ID and an absolute working directory.") }
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 7) {
                if chat.source.isLocal {
                    Button("Resume") { onResume(chat) }.disabled(!chat.canResume)
                } else { Button("Open project") { onOpenProject(chat) } }
                if let command = chat.exactResumeCommand {
                    Button("Copy command") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(command, forType: .string) }
                }
            }.font(.caption)
        }.padding(10).frame(height: 100).background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 10))
    }
}
