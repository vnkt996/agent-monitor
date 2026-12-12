import SwiftUI

struct SideChatChooser: View {
    let parent: AgentSession
    @ObservedObject var store: SessionStore
    @State private var attached: [CodexSideThread] = []
    @State private var loading = false
    @State private var opening = false
    @State private var loaded = false
    @State private var error: String?
    @State private var selectedSideID: String?
    @State private var navigationNote: String?
    private var live: [AgentSession] { store.sideChats.children(of: parent, live: store.sessions) }
    private var needsConfirmation: Bool { parent.provider == .codex && parent.source.isLocal && !parent.identityVerified && !loaded }
    private var attachedOnly: [CodexSideThread] {
        attached.filter { item in !live.contains { $0.identityVerified && $0.providerSessionID == item.id } }
    }
    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 8) {
            Text("Side chats").font(.headline)
            if needsConfirmation, let id = parent.providerSessionID, UUID(uuidString: id) != nil {
                Text("Confirm the main conversation to look up its attached side chats. This terminal’s thread identity is not available directly.").font(.caption).foregroundStyle(.secondary)
                Button("Show side chats for this conversation") { Task { await load(ownerID: id) } }
                Text(id).font(.system(.caption2, design: .monospaced)).textSelection(.enabled)
            }
            if loading { ProgressView("Loading side chats…") }
            if let error {
                Text(error).font(.caption).foregroundStyle(.secondary)
                if let id = parent.providerSessionID, UUID(uuidString: id) != nil {
                    Button("Retry") { Task { await load(ownerID: id) } }.disabled(loading)
                }
            }
            if parent.provider == .codex && parent.providerSessionID == nil {
                Text("The main conversation is not identified yet. Wait for metadata to load, then reopen Side chats.").font(.caption).foregroundStyle(.secondary)
            }
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(live) { chat in
                        Button { selectedSideID = chat.providerSessionID ?? chat.processKey; store.activate(chat) } label: {
                            row(title: chat.displayedTitle, detail: chat.terminalHost.displayName + " · " + chat.tty, action: "Go to terminal")
                        }.buttonStyle(.plain)
                    }
                    ForEach(attachedOnly) { chat in
                        Button {
                            guard let ownerID = parent.providerSessionID else { return }
                            opening = true
                            Task {
                                defer { opening = false }
                                do {
                                    try await store.openAttachedSideChat(chat, parent: parent, ownerID: ownerID)
                                    selectedSideID = chat.id
                                    navigationNote = "Choose “\(chat.title)” in the main terminal’s Codex side tabs; automatic pane selection is not available."
                                }
                                catch { self.error = error.localizedDescription }
                            }
                        } label: { row(title: chat.title, detail: chat.workingDirectory, action: "Go to main terminal")
                            .background(selectedSideID == chat.id ? Color.mint.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 10)) }
                        .buttonStyle(.plain)
                    }
                }
                .disabled(opening)
            if loaded && live.isEmpty && attached.isEmpty && error == nil { Text("No attached side chats were found for this conversation.").foregroundStyle(.secondary) }
            if let navigationNote {
                Text(navigationNote).font(.caption).foregroundStyle(.secondary)
            } else if !attachedOnly.isEmpty {
                Text("Opens the main terminal. Selecting a specific Codex side pane still requires its side tabs.").font(.caption).foregroundStyle(.secondary)
            }
            if parent.provider != .codex && live.isEmpty { Text("No related terminal sessions were detected. Attached-pane discovery is currently available for Codex.").font(.caption).foregroundStyle(.secondary) }
        }
        }.padding(8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task {
            if parent.provider == .codex && parent.source.isLocal && parent.identityVerified, let id = parent.providerSessionID { await load(ownerID: id) }
        }
    }
    private func row(title: String, detail: String, action: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).lineLimit(2)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
                Text(action).font(.caption).foregroundStyle(.tint)
            }
            Spacer(); Image(systemName: "arrow.up.forward")
        }.padding(8).frame(maxWidth: .infinity, alignment: .leading).background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
    }
    private func load(ownerID: String) async {
        guard store.sessions.contains(where: { SessionActionSnapshot(parent).matches($0) && $0.providerSessionID == ownerID }) else { error = "The main chat changed. Open Side chats again."; return }
        loading = true; error = nil
        defer { loading = false; loaded = true }
        do { attached = try await CodexSideChatLoader().load(parentID: ownerID) }
        catch { self.error = error.localizedDescription }
    }
}
