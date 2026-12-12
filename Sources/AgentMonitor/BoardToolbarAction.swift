import SwiftUI

/// A compact toolbar action that shares the board's quiet surface treatment.
struct BoardToolbarAction: View {
    let title: String
    let symbol: String
    let isActive: Bool
    let action: () -> Void
    @State private var hovered = false
    @Environment(\.isEnabled) private var enabled

    init(title: String, symbol: String, isActive: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.isActive = isActive
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                .frame(width: 30, height: 30)
                .background(Color.primary.opacity(isActive ? 0.10 : hovered ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.primary.opacity(isActive ? 0.12 : hovered ? 0.08 : 0))
                }
                .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.4)
        .help(title)
        .accessibilityLabel(Text(title))
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.12), value: hovered)
        .animation(.easeOut(duration: 0.12), value: isActive)
    }
}
