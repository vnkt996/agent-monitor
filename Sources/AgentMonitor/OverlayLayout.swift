import AppKit

struct OverlayLayout {
    static func fitted(_ frame: NSRect, to screens: [NSRect]) -> NSRect {
        guard let screen = screens.max(by: { a, b in
            a.intersection(frame).area < b.intersection(frame).area
        }) else { return frame }
        let width = min(max(frame.width, min(480, screen.width)), screen.width)
        let height = min(max(frame.height, min(540, screen.height)), screen.height)
        return NSRect(x: min(max(frame.minX, screen.minX), screen.maxX - width),
                      y: min(max(frame.minY, screen.minY), screen.maxY - height),
                      width: width, height: height)
    }
}
private extension NSRect { var area: CGFloat { isNull ? 0 : width * height } }
