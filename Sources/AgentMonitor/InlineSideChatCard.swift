import SwiftUI

/// Expands a selected main chat in place while keeping its side chats in the same card.
struct InlineSideChatCard: View {
    let parent: AgentSession
    @ObservedObject var store: SessionStore
    let collapse: () -> Void

    private var current: AgentSession {
        store.sessions.first { SessionActionSnapshot(parent).matches($0) } ?? parent
    }
    private var statusColor: Color {
        switch current.status {
        case .needsInput: return .red
        case .disconnected: return .secondary
        case .reviewRequested: return .green.opacity(0.6)
        default: return .green
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let available = geometry.size.width - 28
            let rightWidth = min(330, max(180, available * 0.5))
            HStack(alignment: .top, spacing: 12) {
                mainChat.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .frame(minWidth: 130)
                Divider()
                SideChatChooser(parent: current, store: store)
                    .frame(width: rightWidth)
                    .frame(maxHeight: .infinity, alignment: .topLeading)
                    .clipped()
            }
            .padding(14)
        }
        .frame(height: 300)
        .background(Color.mint.opacity(0.10), in: RoundedRectangle(cornerRadius: 17))
        .overlay {
            RoundedRectangle(cornerRadius: 17).strokeBorder(Color.mint.opacity(0.85), lineWidth: 2)
        }
        .accessibilityElement(children: .contain)
    }

    private var mainChat: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text("Main chat").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                BoardToolbarAction(title: "Collapse side chats", symbol: "arrow.down.right.and.arrow.up.left", isActive: true, action: collapse)
            }
            Label(current.provider.displayName, systemImage: current.provider.symbol)
                .font(.subheadline.weight(.semibold))
            if !current.modelLabel.isEmpty {
                Text(current.modelLabel)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2).textSelection(.enabled).help(current.modelLabel)
            }
            Text(current.displayedTitle)
                .font(.system(size: 17, weight: .bold, design: .serif))
                .lineLimit(2).textSelection(.enabled).help(current.displayedTitle)
            HStack(spacing: 5) {
                Circle().fill(statusColor).frame(width: 6, height: 6)
                Text(current.status.rawValue).font(.caption2).lineLimit(1)
            }
            Text(current.displayPath)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary).lineLimit(2).truncationMode(.head)
                .textSelection(.enabled).help(current.workingDirectory)
            if let host = current.source.hostLabel {
                Text(host).font(.caption2).foregroundStyle(.secondary).lineLimit(1).help(host)
            }
            Spacer(minLength: 0)
            Button {
                store.activate(current)
            } label: {
                Label(current.source.isLocal ? "Go to terminal" : "Open project", systemImage: "arrow.up.forward")
                    .font(.caption).lineLimit(1)
            }
            .buttonStyle(.borderless)
            .help("Open the main chat")
        }
    }
}
