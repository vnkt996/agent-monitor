import AppKit
import SwiftUI

private final class BoardPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class OverlayController: NSObject, NSWindowDelegate {
    private var panel: NSPanel?
    private let defaults: UserDefaults
    private var restoring = false
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func show<Content: View>(@ViewBuilder content: () -> Content) {
        if let panel { panel.orderFrontRegardless(); defaults.set(true, forKey: "overlayIsVisible"); return }
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1100, height: 900)
        let size = defaults.dictionary(forKey: "overlaySize")
        let position = defaults.dictionary(forKey: "overlayPosition")
        let proposed = NSRect(x: position?["x"] as? Double ?? screen.maxX - 820,
                              y: position?["y"] as? Double ?? screen.maxY - 840,
                              width: size?["width"] as? Double ?? 800,
                              height: size?["height"] as? Double ?? 800)
        let valid = proposed.origin.x.isFinite && proposed.origin.y.isFinite && proposed.width.isFinite && proposed.height.isFinite && proposed.width > 0 && proposed.height > 0
        let frame = OverlayLayout.fitted(valid ? proposed : NSRect(x: screen.minX, y: screen.minY, width: 800, height: 800), to: NSScreen.screens.map(\.visibleFrame))
        let window = BoardPanel(contentRect: frame, styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
        window.title = "Agent Monitor"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.isFloatingPanel = true
        window.hidesOnDeactivate = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: min(480, screen.width), height: min(540, screen.height))
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.contentView = NSHostingView(rootView: content())
        window.delegate = self
        panel = window
        window.orderFrontRegardless()
        defaults.set(true, forKey: "overlayIsVisible")
    }
    func hide() { panel?.orderOut(nil); defaults.set(false, forKey: "overlayIsVisible") }
    func windowShouldClose(_ sender: NSWindow) -> Bool { hide(); return false }
    func windowDidMove(_ notification: Notification) { savePosition() }
    func windowDidResize(_ notification: Notification) {
        guard let panel, !restoring else { return }
        defaults.set(["width": panel.frame.width, "height": panel.frame.height], forKey: "overlaySize")
        savePosition()
    }
    private func savePosition() {
        guard let panel else { return }
        defaults.set(["x": panel.frame.minX, "y": panel.frame.minY], forKey: "overlayPosition")
    }
}
