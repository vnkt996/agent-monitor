import SwiftUI

struct SessionBoard: View {
    @ObservedObject var store: SessionStore
    @State private var query = ""
    @State private var filter = "All"
    @State private var selected = Set<String>()
    @State private var selecting = false
    @State private var collapsedFolders = Set<UUID>()
    @State private var closing: AgentSession?
    @State private var editing: AgentSession?
    @State private var model = ""
    @State private var effort = ""
    @State private var question = ""
    @State private var answer: String?
    @State private var assistantMatches: [AgentSession] = []
    @State private var choosingFolder = false
    @State private var groupingSnapshots: [SessionActionSnapshot] = []
    @State private var groupingSessions: [AgentSession] = []
    @State private var selectionSnapshots: [String: SessionActionSnapshot] = [:]
    @Environment(\.colorScheme) private var appearance
    private var visible: [AgentSession] {
        store.sessions.filter { (filter == "All" || (filter == "Attention" ? $0.status.needsAttention : $0.status == .inProgress)) && $0.matches(query) }
    }
    private var groups: [SessionGroup] {
        SessionGrouping.expandedGroups(SessionGrouping.groups(sessions: visible, mode: store.viewMode, organization: store.organization, query: query, filtering: filter != "All"), collapsedFolderIDs: collapsedFolders, revealingMatches: !query.isEmpty || filter != "All")
    }
    private var surface: Color { appearance == .dark ? Color(red: 0.10, green: 0.17, blue: 0.15) : Color(red: 0.96, green: 0.95, blue: 0.90) }
    var body: some View {
        VStack(spacing: 16) {
            masthead
            assistant
            navigation
            if store.viewMode != .recentlyClosed {
                HStack {
                    Image(systemName: "magnifyingglass")
                    TextField("Find a chat or what it’s working on…", text: $query).textFieldStyle(.plain)
                    Button(selecting ? "Done" : "Select") { selecting.toggle(); selected.removeAll() }
                }.padding(12).background(.quaternary.opacity(0.35), in: Capsule())
                filters
            }
            if selecting && store.viewMode != .recentlyClosed {
                HStack {
                    Text("\(selected.count) selected")
                    Button("Select all") { selected = Set(visible.map(\.processKey)); selectionSnapshots = Dictionary(uniqueKeysWithValues: visible.map { ($0.processKey, SessionActionSnapshot($0)) }) }
                    Spacer()
                    Button("Group selected") {
                        groupingSessions = store.sessions.filter { selected.contains($0.processKey) }
                        groupingSnapshots = groupingSessions.map(SessionActionSnapshot.init)
                        choosingFolder = true
                    }.disabled(selected.isEmpty)
                }.font(.caption)
            }
            ScrollView {
                LazyVStack(spacing: 12) {
                    if store.viewMode == .recentlyClosed {
                        ClosedHistoryView(entries: store.history.entries, organization: store.organization, onResume: { store.resume($0) }, onOpenProject: { chat in
                            if case .ssh(let alias) = chat.source, let url = RemoteHost(alias: alias).projectURL(path: chat.workingDirectory) { NSWorkspace.shared.open(url) }
                        })
                    } else if visible.isEmpty && !(store.viewMode == .folders && !store.organization.folders.isEmpty && query.isEmpty && filter == "All") {
                        VStack(spacing: 12) {
                            Text(store.sessions.isEmpty ? "Start Claude or Codex in a terminal to see your chats." : "No chats match these filters.")
                            if !store.sessions.isEmpty { Button("Clear filters") { query = ""; filter = "All" } }
                        }.foregroundStyle(.secondary).padding(32)
                    } else {
                        ForEach(groups) { group in
                            if store.viewMode != .recent {
                                if store.viewMode == .folders {
                                    HStack {
                                        if let id = group.folderID {
                                            Button { if !collapsedFolders.insert(id).inserted { collapsedFolders.remove(id) } } label: { Image(systemName: collapsedFolders.contains(id) ? "chevron.right" : "chevron.down") }.buttonStyle(.plain)
                                        }
                                        FolderGroupHeader(folderID: group.folderID, title: group.title, count: group.sessions.count, organization: store.organization) { store.objectWillChange.send() }
                                    }
                                } else { Text(group.title).font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8) }
                            }
                            if group.folderID.map({ !collapsedFolders.contains($0) }) ?? true || !query.isEmpty || filter != "All" {
                                ForEach(group.sessions) { session in card(session) }
                            }
                        }
                    }
                }.padding(2)
            }
            footer
        }
        .padding(22).padding(.top, 12)
        .background(surface.opacity(0.88)).background(.ultraThinMaterial)
        .tint(appearance == .dark ? Color.mint : Color(red: 0.12, green: 0.35, blue: 0.27))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .alert("Close this agent?", isPresented: Binding(get: { closing != nil }, set: { if !$0 { closing = nil } })) {
            Button("Cancel", role: .cancel) { closing = nil }
            Button("Close agent", role: .destructive) { if let session = closing { store.close(session) }; closing = nil }
        } message: { Text("Sends SIGTERM to this agent only. Its terminal stays open.") }
        .alert("Agent Monitor", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
            Button("OK") { store.errorMessage = nil }
        } message: { Text(store.errorMessage ?? "") }
        .sheet(item: $editing) { session in
            VStack(alignment: .leading, spacing: 16) {
                Text("Edit Model & Effort").font(.headline)
                Text("Changes Agent Monitor’s display only.").foregroundStyle(.secondary)
                TextField("Model", text: $model); TextField("Effort", text: $effort)
                HStack {
                    Button("Use Detected") { store.setLabels(session, model: "", effort: ""); editing = nil }
                    Spacer(); Button("Cancel") { editing = nil }
                    Button("Save") { store.setLabels(session, model: model, effort: effort); editing = nil }.keyboardShortcut(.defaultAction)
                }
            }.padding(24).frame(width: 400)
        }
        .sheet(isPresented: $choosingFolder) {
            FolderChooser(sessions: groupingSessions, organization: store.organization, apply: { folderID, newPath in
                try store.group(groupingSnapshots, folderID: folderID, newPath: newPath)
                selected.removeAll(); selectionSnapshots.removeAll(); selecting = false
            }, cancel: {})
        }
        .onChange(of: store.viewMode) { mode in if mode == .recentlyClosed { selected.removeAll(); selecting = false } }
        .onChange(of: query) { _ in pruneSelection() }
        .onChange(of: filter) { _ in pruneSelection() }
        .onChange(of: store.sessions) { _ in pruneSelection() }
    }
    private var masthead: some View {
        HStack(spacing: 14) {
            Image(systemName: AppConfiguration.symbol).font(.system(size: 28)).padding(14).background(.mint.opacity(0.25), in: RoundedRectangle(cornerRadius: 18))
            VStack(alignment: .leading, spacing: 4) {
                Text("Agent Monitor").font(.system(size: 27, weight: .semibold))
                Text("\(store.sessions.count) sessions · \(store.sessions.filter { $0.status == .inProgress }.count) working · \(store.sessions.filter { $0.status.needsAttention }.count) to check").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            FolderNavigation(organization: store.organization) { store.objectWillChange.send() }
        }
    }
    private var assistant: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "sparkles")
                TextField("Find a chat by its current work…", text: $question)
                    .textFieldStyle(.plain).onSubmit { localAnswer() }
                Text(selected.isEmpty ? "\(store.sessions.count) all live" : "\(selected.count) selected").font(.caption).foregroundStyle(.secondary)
                Button(action: localAnswer) { Image(systemName: "arrow.up.circle.fill").font(.title2) }.buttonStyle(.plain)
            }.padding(14).background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 18))
            if let answer { Text(answer).font(.caption).textSelection(.enabled).lineLimit(5) }
            ForEach(assistantMatches) { match in
                Button { store.activate(match) } label: {
                    Label(match.displayedTitle, systemImage: match.provider.symbol).font(.caption).lineLimit(1)
                }.buttonStyle(.plain)
            }
        }
    }
    private var navigation: some View {
        HStack(spacing: 2) {
            ForEach(SessionViewMode.allCases, id: \.self) { mode in
                Button { store.viewMode = mode } label: {
                    VStack(spacing: 7) { Image(systemName: mode.symbol).font(.title3); Text(mode.title).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7) }
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(store.viewMode == mode ? Color.primary.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 14))
                }.buttonStyle(.plain)
            }
        }.padding(5).background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 20))
    }
    private var filters: some View {
        HStack {
            ForEach(["All", "Attention", "Working"], id: \.self) { item in
                Button { filter = item } label: {
                    HStack { Text(item); Text("\(count(item))").monospacedDigit().frame(width: 30) }
                        .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(filter == item ? Color.mint.opacity(0.35) : Color.primary.opacity(0.06), in: Capsule())
                }.buttonStyle(.plain)
            }
        }
    }
    private var footer: some View {
        HStack {
            Circle().fill(.green).frame(width: 6, height: 6)
            Text("Updates automatically · every \(store.refreshInterval)s").help(store.lastUpdated.map { "Last completed update: \($0.formatted())" } ?? "Waiting for first successful scan")
            Spacer(); Text("v\(AppConfiguration.version)")
        }.font(.caption).foregroundStyle(.secondary)
    }
    private func count(_ item: String) -> Int {
        store.sessions.filter { item == "All" || (item == "Attention" ? $0.status.needsAttention : $0.status == .inProgress) }.count
    }
    private func card(_ session: AgentSession) -> some View {
        SessionCard(session: session, selecting: selecting, checked: selected.contains(session.processKey), activate: {
            if selecting {
                if !selected.insert(session.processKey).inserted { selected.remove(session.processKey); selectionSnapshots.removeValue(forKey: session.processKey) }
                else { selectionSnapshots[session.processKey] = SessionActionSnapshot(session) }
            } else { store.activate(session) }
        }, rename: { store.setLabels(session, name: $0) }, editModel: {
            editing = session; model = session.displayedModel ?? ""; effort = session.displayedEffort ?? ""
        }, fork: { store.fork(session) }, close: { closing = session })
    }
    private func pruneSelection() {
        selected.formIntersection(Set(visible.map(\.processKey)))
        for session in visible where selected.contains(session.processKey) {
            if let old = selectionSnapshots[session.processKey], old.exactIdentity != nil, session.exactIdentity != nil, !old.matches(session) { selected.remove(session.processKey) }
            else { selectionSnapshots[session.processKey] = SessionActionSnapshot(session) }
        }
        selectionSnapshots = selectionSnapshots.filter { selected.contains($0.key) }
    }
    private func localAnswer() {
        guard !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let scope = store.sessions.filter { selected.isEmpty || selected.contains($0.processKey) }
        guard (1...50).contains(scope.count), question.count <= 4000 else { answer = "Choose 1–50 chats and a request of at most 4,000 characters."; return }
        let words = question.split(whereSeparator: \.isWhitespace).filter { !["find","a","chat","chats","about","related","tickets","the","to","please"].contains($0.lowercased()) }.joined(separator: " ")
        let summarizing = question.lowercased().contains("summariz")
        let matches = summarizing ? scope : scope.filter { $0.matches(words) }
        assistantMatches = Array(matches.prefix(10))
        answer = matches.isEmpty ? "No matching chats in the available context." : matches.prefix(10).map { $0.displayedTitle + ": " + ($0.workSummary ?? $0.preview ?? $0.workingDirectory) }.joined(separator: "\n")
    }
}

private struct SessionCard: View {
    let session: AgentSession
    let selecting: Bool
    let checked: Bool
    let activate: () -> Void
    let rename: (String) -> Void
    let editModel: () -> Void
    let fork: () -> Void
    let close: () -> Void
    @State private var editing = false
    @State private var name = ""
    @FocusState private var focused: Bool
    private var color: Color { session.status == .needsInput ? .red : session.status == .disconnected ? .gray : .green }
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 8) {
                Image(systemName: session.provider.symbol).font(.title2).padding(10).background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                Text(session.modelLabel).font(.system(size: 11, design: .monospaced)).multilineTextAlignment(.center).textSelection(.enabled).help(session.modelLabel)
            }.frame(width: 88)
            VStack(alignment: .leading, spacing: 7) {
                if editing && !selecting {
                    TextField("Chat title", text: $name).focused($focused).onSubmit { save() }.onExitCommand { editing = false }
                        .onChange(of: focused) { value in if !value && editing { save() } }
                } else {
                    Text(session.displayedTitle).font(.system(size: 19, weight: .bold, design: .serif)).lineLimit(2).textSelection(.enabled)
                        .onTapGesture(count: 2) { if !selecting { name = session.customName ?? session.displayedTitle; editing = true; focused = true } }
                }
                if let summary = session.workSummary ?? session.preview, !summary.isEmpty { Text(summary).font(.subheadline).lineLimit(3).textSelection(.enabled).help(summary) }
                Text(session.displayPath + (session.gitBranch.map { " · " + $0 } ?? "")).font(.system(size: 12, design: .monospaced)).lineLimit(1).truncationMode(.head).textSelection(.enabled).help(session.workingDirectory)
                HStack(spacing: 4) {
                    Text(session.terminalHost.displayName + " · " + session.tty)
                    if let start = session.startedAt { Text(start, style: .relative) }
                    Text("· " + CacheEstimate(lastActivityAt: session.lastActivityAt, now: Date()).label).foregroundStyle(CacheEstimate(lastActivityAt: session.lastActivityAt, now: Date()) == .cold ? .orange : .secondary)
                }.font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 16) {
                HStack(spacing: 4) { Circle().fill(color).frame(width: 6, height: 6); Text(session.status.rawValue).font(.system(size: 10, weight: .semibold)) }.padding(7).background(.quaternary, in: Capsule())
                if selecting { Image(systemName: checked ? "checkmark.circle.fill" : "circle") }
                else if session.source.isLocal {
                    HStack { Button(action: fork) { Image(systemName: "arrow.triangle.branch") }.help("Fork chat"); Button(action: close) { Image(systemName: "xmark") }.help("Close agent…") }.buttonStyle(.borderless)
                }
            }
        }.padding(14).background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 17))
            .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 2).fill(session.provider == .codex ? Color.cyan : Color.orange).frame(width: 3).padding(.vertical, 10) }
            .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(.primary.opacity(0.16)) }
            .contentShape(Rectangle()).onTapGesture(perform: activate)
            .contextMenu { if !selecting { Button("Edit Model & Effort…", action: editModel) } }
    }
    private func save() { rename(name); editing = false }
}
