import AppKit
import HavaCore
import SwiftUI

/// Places Hava widgets the way macOS places its own desktop widgets: on a grid of
/// `WidgetSizeFamily.gridCell` cells, next to and aligned with the system widgets and other
/// Hava widgets, never overlapping them.
@MainActor
enum WidgetSnapping {
    /// Notification Center lays out its first widget group 8pt from the left of the visible frame,
    /// flush with its top (read from `com.apple.notificationcenterui` placement storage).
    static let systemGridOrigin = CGPoint(x: 8, y: 0)
    /// How close (in points) a drop must be to a spot next to an existing widget to join its grid.
    static let neighborSnapRadius: CGFloat = WidgetSizeFamily.gridCell * 0.6

    /// Frames (AppKit coordinates) of the system desktop widgets, drawn by Notification Center.
    static func systemWidgetFrames() -> [NSRect] {
        guard let primaryHeight = NSScreen.screens.first?.frame.height,
              let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return [] }
        let desktopLayers = Int(CGWindowLevelForKey(.desktopWindow))...Int(CGWindowLevelForKey(.desktopIconWindow)) + 4
        // Only grid-sized windows are widgets (1–4 cells per side); Notification Center also keeps
        // other, hidden windows on the desktop layer.
        func isWholeCells(_ length: CGFloat) -> Bool {
            let cells = (length / WidgetSizeFamily.gridCell).rounded()
            return (1...4).contains(cells) && abs(length - cells * WidgetSizeFamily.gridCell) <= 2
        }

        return list.compactMap { info -> NSRect? in
            // Off-screen ones belong to another Space or are hidden; only the visible ones count.
            guard info[kCGWindowOwnerName as String] as? String == "Notification Center",
                  info[kCGWindowIsOnscreen as String] as? Bool == true,
                  let layer = info[kCGWindowLayer as String] as? Int, desktopLayers.contains(layer),
                  let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
                  let cgRect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                  isWholeCells(cgRect.width), isWholeCells(cgRect.height)
            else { return nil }
            return NSRect(x: cgRect.minX, y: primaryHeight - cgRect.maxY, width: cgRect.width, height: cgRect.height)
        }
    }

    /// The frame a widget of `size` lands on when released at `rawOrigin`.
    static func landingFrame(rawOrigin: NSPoint, size: CGSize, obstacles: [NSRect], screen: NSScreen) -> NSRect {
        let visible = screen.visibleFrame
        let raw = NSRect(origin: rawOrigin, size: size)

        func isFree(_ rect: NSRect) -> Bool {
            let tolerance: CGFloat = 0.5
            guard rect.minX >= visible.minX - tolerance, rect.maxX <= visible.maxX + tolerance,
                  rect.minY >= visible.minY - tolerance, rect.maxY <= visible.maxY + tolerance else {
                return false
            }
            let probe = rect.insetBy(dx: 1, dy: 1)
            return !obstacles.contains { $0.intersects(probe) }
        }

        func nearest(_ candidates: [NSRect]) -> NSRect? {
            candidates
                .filter(isFree)
                .min { hypot($0.minX - raw.minX, $0.minY - raw.minY) < hypot($1.minX - raw.minX, $1.minY - raw.minY) }
        }

        // 1. Join the grid of a nearby widget: same cell pitch, aligned rows and columns.
        let onScreenObstacles = obstacles.filter { $0.intersects(visible) }
        let neighborCandidates = onScreenObstacles.flatMap { gridCandidates(anchoredAt: $0, size: size, around: raw) }
        if let best = nearest(neighborCandidates),
           hypot(best.minX - raw.minX, best.minY - raw.minY) <= neighborSnapRadius {
            return best
        }

        // 2. Otherwise use the system's desktop grid for this screen, kept the same distance from
        //    the left or the right edge (widgets can hug either side, like the system ones).
        let cell = WidgetSizeFamily.gridCell
        let top = visible.maxY - systemGridOrigin.y - cell
        let leftAnchor = NSRect(x: visible.minX + systemGridOrigin.x, y: top, width: cell, height: cell)
        let rightAnchor = NSRect(x: visible.maxX - systemGridOrigin.x - cell, y: top, width: cell, height: cell)
        let screenCandidates = gridCandidates(anchoredAt: leftAnchor, size: size, around: raw, reach: 12)
            + gridCandidates(anchoredAt: rightAnchor, size: size, around: raw, reach: 12)
                .map { $0.offsetBy(dx: cell - size.width, dy: 0) }
        if let best = nearest(screenCandidates) {
            return best
        }

        // 3. No free cell at all: keep the drop point, inside the screen.
        return NSRect(
            x: min(max(raw.minX, visible.minX), visible.maxX - size.width),
            y: min(max(raw.minY, visible.minY), visible.maxY - size.height),
            width: size.width,
            height: size.height
        )
    }

    /// Cells of the grid that `anchor` sits on, near `raw`. Rows are counted from the anchor's top
    /// edge downwards, the way Notification Center stacks widgets.
    private static func gridCandidates(anchoredAt anchor: NSRect, size: CGSize, around raw: NSRect, reach: Int = 4) -> [NSRect] {
        let cell = WidgetSizeFamily.gridCell
        let column = ((raw.minX - anchor.minX) / cell).rounded()
        let row = ((anchor.maxY - raw.maxY) / cell).rounded()
        var result: [NSRect] = []
        for dc in -reach...reach {
            for dr in -reach...reach {
                let x = anchor.minX + (column + CGFloat(dc)) * cell
                let top = anchor.maxY - (row + CGFloat(dr)) * cell
                result.append(NSRect(x: x, y: top - size.height, width: size.width, height: size.height))
            }
        }
        return result
    }
}

/// Translucent placeholder showing where a dragged widget will land, like the system widgets do.
@MainActor
final class WidgetLandingPreview {
    private var window: NSWindow?

    func show(frame: NSRect, cornerRadius: CGFloat, level: NSWindow.Level) {
        let win = window ?? makeWindow(level: level)
        window = win
        win.contentView = NSHostingView(rootView: PlaceholderShape(cornerRadius: cornerRadius))
        if win.frame != frame {
            win.setFrame(frame, display: true, animate: false)
        }
        win.orderFrontRegardless()
    }

    func hide() {
        window?.orderOut(nil)
    }

    private func makeWindow(level: NSWindow.Level) -> NSWindow {
        let win = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = false
        win.ignoresMouseEvents = true
        win.isReleasedWhenClosed = false
        win.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        win.level = level
        return win
    }

    private struct PlaceholderShape: View {
        let cornerRadius: CGFloat

        var body: some View {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.white.opacity(0.16))
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
                }
                .padding(WidgetSizeFamily.cardInset)
        }
    }
}
