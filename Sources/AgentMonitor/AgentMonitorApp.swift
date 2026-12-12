import SwiftUI
import AppKit

@main
struct AgentMonitorApp: App {
    @NSApplicationDelegateAdaptor(MonitorDelegate.self) private var delegate
    var body: some Scene { Settings { EmptyView() } }
}

@MainActor
final class MonitorDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private let store = SessionStore()
    private let overlay = OverlayController()
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: AppConfiguration.symbol, accessibilityDescription: "Agent Monitor")
        item.button?.target = self; item.button?.action = #selector(openBoard)
        statusItem = item
        if UserDefaults.standard.object(forKey: "overlayIsVisible") == nil || UserDefaults.standard.bool(forKey: "overlayIsVisible") { showBoard() }
    }
    private func showBoard() { overlay.show { SessionBoard(store: store) } }
    @objc private func openBoard() {
        showBoard()
        let menu = NSMenu()
        let refresh = NSMenuItem()
        let row = NSView(frame: NSRect(x: 0, y: 0, width: 250, height: 42))
        let label = NSTextField(labelWithString: "Auto-refresh · \(store.refreshInterval)s")
        label.frame = NSRect(x: 14, y: 12, width: 180, height: 20)
        let stepper = NSStepper(frame: NSRect(x: 211, y: 8, width: 20, height: 28))
        stepper.minValue = 1; stepper.maxValue = 60; stepper.integerValue = store.refreshInterval; stepper.target = self; stepper.action = #selector(changeInterval(_:))
        row.addSubview(label); row.addSubview(stepper); refresh.view = row
        menu.addItem(refresh)
        let quit = NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q"); quit.target = self; menu.addItem(quit)
        if let button = statusItem?.button { menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY), in: button) }
    }
    @objc private func changeInterval(_ sender: NSStepper) {
        store.refreshInterval = sender.integerValue
        (sender.superview?.subviews.first(where: { $0 is NSTextField }) as? NSTextField)?.stringValue = "Auto-refresh · \(store.refreshInterval)s"
    }
    @objc private func quitApp() { NSApp.terminate(nil) }
}
