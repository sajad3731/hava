import AppKit
import HavaCore
import Observation
import SwiftUI

private final class DesktopWidgetPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    var onDragStarted: (() -> Void)?
    var onDragMoved: ((NSPoint) -> Void)?
    var onDragFinished: ((NSPoint) -> Void)?

    /// Distance the mouse must travel before a press turns into a move instead of a click.
    private static let dragThreshold: CGFloat = 3

    private var dragStartMouseLocation: NSPoint?
    private var dragStartWindowOrigin: NSPoint?
    private(set) var isDragging = false

    /// Drag-to-move at any time, like the system desktop widgets. Handled at the window level so
    /// it works whichever SwiftUI or AppKit subview is under the cursor, and even though the panel
    /// never becomes key. A press that doesn't move stays a normal click for the content.
    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            dragStartMouseLocation = NSEvent.mouseLocation
            dragStartWindowOrigin = frame.origin
            isDragging = false
            super.sendEvent(event)

        case .leftMouseDragged:
            guard let startMouse = dragStartMouseLocation, let startOrigin = dragStartWindowOrigin else {
                super.sendEvent(event)
                return
            }
            let current = NSEvent.mouseLocation
            let dx = current.x - startMouse.x
            let dy = current.y - startMouse.y
            if !isDragging {
                guard hypot(dx, dy) >= Self.dragThreshold else {
                    super.sendEvent(event)
                    return
                }
                isDragging = true
                cancelContentPress(basedOn: event)
                NSCursor.closedHand.push()
                onDragStarted?()
            }
            let origin = NSPoint(x: startOrigin.x + dx, y: startOrigin.y + dy)
            setFrameOrigin(origin)
            onDragMoved?(origin)

        case .leftMouseUp:
            let moved = isDragging
            resetDrag()
            if moved {
                onDragFinished?(frame.origin)
            } else {
                super.sendEvent(event)
            }

        default:
            super.sendEvent(event)
        }
    }

    /// Ends the press the content saw on mouse-down with a release far outside the window,
    /// so a button under the cursor cancels instead of firing when a drag starts.
    private func cancelContentPress(basedOn event: NSEvent) {
        guard let release = NSEvent.mouseEvent(
            with: .leftMouseUp,
            location: NSPoint(x: -10_000, y: -10_000),
            modifierFlags: event.modifierFlags,
            timestamp: event.timestamp,
            windowNumber: windowNumber,
            context: nil,
            eventNumber: event.eventNumber,
            clickCount: 1,
            pressure: 0
        ) else { return }
        super.sendEvent(release)
    }

    private func resetDrag() {
        if isDragging {
            NSCursor.pop()
        }
        dragStartMouseLocation = nil
        dragStartWindowOrigin = nil
        isDragging = false
    }
}

@MainActor
private final class WidgetHostingView<Content: View>: NSHostingView<Content> {
    /// The panel is never key, so every click is a "first mouse" click; accept it.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
@Observable
private final class PanelPauseState {
    var isCovered = false
    var isScreenAsleep = false
    var isPaused: Bool { isCovered || isScreenAsleep }
}

private struct DesktopWidgetHostView: View {
    @Bindable var monitor: AirQualityMonitor
    let widgetId: UUID
    let displayKey: String?
    let pauseState: PanelPauseState
    let onPickCity: () -> Void
    let onSelectSize: (WidgetSizeFamily) -> Void
    let onRemoveWidget: () -> Void
    let onHideWidget: () -> Void
    let onOpenSettings: () -> Void
    let onQuit: () -> Void

    private var widgetConfig: WidgetInstanceConfig {
        monitor.preferences.widgetInstances.first(where: { $0.id == widgetId })
            ?? WidgetInstanceConfig(id: widgetId)
    }

    private var activeSize: WidgetSizeFamily {
        widgetConfig.size(forDisplay: displayKey)
    }

    var body: some View {
        WidgetCardView(
            state: monitor.state(for: widgetConfig),
            sizeFamily: activeSize,
            language: monitor.preferences.language,
            isAnimationPaused: pauseState.isPaused,
            canRemove: monitor.preferences.widgetInstances.count > 1,
            onPickCity: onPickCity,
            onRetry: { Task { await monitor.refreshNow() } },
            onSelectSize: onSelectSize,
            onRemoveWidget: onRemoveWidget,
            onHideWidget: onHideWidget,
            onOpenSettings: onOpenSettings,
            onQuit: onQuit
        )
        .padding(WidgetSizeFamily.cardInset)
    }
}

@MainActor
final class WidgetPanelController {
    private struct PanelEntry {
        let panel: DesktopWidgetPanel
        let pauseState: PanelPauseState
        var displayKey: String
    }

    private let monitor: AirQualityMonitor
    private var entries: [UUID: PanelEntry] = [:]
    private var screenObserver: NSObjectProtocol?
    private var sleepObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var activeAppObserver: NSObjectProtocol?
    private var occlusionObservers: [UUID: NSObjectProtocol] = [:]
    private var occlusionTimer: Timer?
    private var cityPickerWindow: NSWindow?
    private var systemWidgetTimer: Timer?
    private var lastSystemWidgetFrames: [NSRect] = []
    private var systemWidgetsMovingUntil = Date.distantPast
    private var isWatchingFast = false
    private var desktopSlidingUntil = Date.distantPast
    private let landingPreview = WidgetLandingPreview()
    private var dragObstacles: [NSRect] = []
    var onOpenSettings: () -> Void = {}

    private static let desktopLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)

    init(monitor: AirQualityMonitor) {
        self.monitor = monitor

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncPanels()
            }
        }

        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.setScreensAsleep(true)
            }
        }

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.setScreensAsleep(false)
            }
        }

        activeAppObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshCoverageStates()
            }
        }

        occlusionTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshCoverageStates()
            }
        }

        observePreferences()
        scheduleSystemWidgetWatch(fast: false)
    }

    func invalidate() {
        systemWidgetTimer?.invalidate()
        systemWidgetTimer = nil
        occlusionTimer?.invalidate()
        occlusionTimer = nil
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        if let sleepObserver { NSWorkspace.shared.notificationCenter.removeObserver(sleepObserver) }
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        if let activeAppObserver { NSWorkspace.shared.notificationCenter.removeObserver(activeAppObserver) }
        screenObserver = nil
        sleepObserver = nil
        wakeObserver = nil
        activeAppObserver = nil
        for id in Array(entries.keys) {
            removePanel(id: id)
        }
    }

    func syncPanels() {
        let prefs = monitor.preferences

        guard prefs.showDesktopWidgets else {
            for id in Array(entries.keys) {
                removePanel(id: id)
            }
            return
        }

        let desiredIds = Set(prefs.widgetInstances.map(\.id))
        for existingId in Array(entries.keys) where !desiredIds.contains(existingId) {
            removePanel(id: existingId)
        }

        for (index, config) in prefs.widgetInstances.enumerated() {
            if let existing = entries[config.id] {
                updatePanel(existing.panel, config: config, index: index)
            } else {
                createPanel(for: config, index: index)
            }
        }
    }

    private func observePreferences() {
        withObservationTracking {
            _ = monitor.preferences.showDesktopWidgets
            _ = monitor.preferences.widgetInstances
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.syncPanels()
                self?.observePreferences()
            }
        }
    }

    private func createPanel(for config: WidgetInstanceConfig, index: Int) {
        let screen = targetScreen(for: config) ?? NSScreen.main ?? NSScreen.screens.first
        let dispKey = screen.map(Self.displayKey(for:)) ?? "default"
        let sizeFamily = config.size(forDisplay: dispKey)
        let origin = resolvedOrigin(for: config, index: index, size: sizeFamily.windowSize, on: screen, displayKey: dispKey)
        let frame = NSRect(origin: origin, size: sizeFamily.windowSize)

        let panel = DesktopWidgetPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isFloatingPanel = false
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = false
        // Desktop-like: every regular Space, unaffected by Exposé. No canJoinAllApplications, which
        // would also put it into full-screen app Spaces.
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.level = Self.desktopLevel

        let pauseState = PanelPauseState()

        let rootView = DesktopWidgetHostView(
            monitor: monitor,
            widgetId: config.id,
            displayKey: dispKey,
            pauseState: pauseState,
            onPickCity: { [weak self] in
                self?.presentCityPicker(forWidgetId: config.id)
            },
            onSelectSize: { [weak self] newSize in
                guard let self else { return }
                let currentDisp = self.entries[config.id]?.displayKey ?? dispKey
                self.monitor.preferences.updateWidgetSize(id: config.id, displayKey: currentDisp, size: newSize)
                self.syncPanels()
            },
            onRemoveWidget: { [weak self] in
                self?.monitor.preferences.removeWidget(id: config.id)
            },
            onHideWidget: { [weak self] in
                self?.monitor.preferences.showDesktopWidgets = false
            },
            onOpenSettings: { [weak self] in
                self?.onOpenSettings()
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )

        let hosting = WidgetHostingView(rootView: rootView)
        hosting.sizingOptions = []
        panel.onDragStarted = { [weak self] in
            self?.handleDragStarted(widgetId: config.id)
        }
        panel.onDragMoved = { [weak self] rawOrigin in
            self?.handleDragMoved(widgetId: config.id, rawOrigin: rawOrigin)
        }
        panel.onDragFinished = { [weak self] rawOrigin in
            self?.handleDragFinished(widgetId: config.id, rawOrigin: rawOrigin)
        }
        panel.contentView = hosting
        panel.orderFrontRegardless()

        let occlusionToken = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification,
            object: panel,
            queue: .main
        ) { [weak self, weak pauseState, weak panel] _ in
            Task { @MainActor in
                guard let panel, let pauseState else { return }
                let appKitCovered = !panel.occlusionState.contains(.visible)
                let windowCovered = self?.isPanelCoveredByWindows(panel) ?? false
                pauseState.isCovered = appKitCovered || windowCovered
            }
        }
        occlusionObservers[config.id] = occlusionToken
        entries[config.id] = PanelEntry(panel: panel, pauseState: pauseState, displayKey: dispKey)
        refreshCoverageStates()
    }

    private func updatePanel(_ panel: DesktopWidgetPanel, config: WidgetInstanceConfig, index: Int) {

        let screen = screenContaining(point: NSPoint(x: panel.frame.midX, y: panel.frame.midY))
            ?? targetScreen(for: config)
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let dispKey = screen.map(Self.displayKey(for:)) ?? "default"
        entries[config.id]?.displayKey = dispKey

        let sizeFamily = config.size(forDisplay: dispKey)
        let targetOrigin = resolvedOrigin(for: config, index: index, size: sizeFamily.windowSize, on: screen, displayKey: dispKey)

        let targetFrame = NSRect(origin: targetOrigin, size: sizeFamily.windowSize)
        if panel.frame != targetFrame {
            panel.setFrame(targetFrame, display: true, animate: true)
        }
    }

    private func removePanel(id: UUID) {
        if let token = occlusionObservers.removeValue(forKey: id) {
            NotificationCenter.default.removeObserver(token)
        }
        if let entry = entries.removeValue(forKey: id) {
            entry.panel.orderOut(nil)
            entry.panel.close()
        }
    }

    // MARK: - Living next to the system widgets

    /// Polls the system widgets' frames: once a second when idle, ten times a second while one is
    /// being dragged. macOS's own layout doesn't know Hava exists, so Hava makes room itself.
    private func scheduleSystemWidgetWatch(fast: Bool) {
        isWatchingFast = fast
        systemWidgetTimer?.invalidate()
        systemWidgetTimer = Timer.scheduledTimer(withTimeInterval: fast ? 0.1 : 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.watchSystemWidgets()
            }
        }
    }

    private func watchSystemWidgets() {
        guard monitor.preferences.showDesktopWidgets, !entries.isEmpty else { return }
        let frames = WidgetSnapping.systemWidgetFrames()
        let now = Date()
        if frames != lastSystemWidgetFrames {
            let previous = lastSystemWidgetFrames
            lastSystemWidgetFrames = frames
            // Every widget moving by the same offset is the desktop sliding (Space swipe, or the
            // rubber band when swiping past the first/last desktop), not a widget being dragged.
            if Self.isWholeDesktopShift(from: previous, to: frames) {
                desktopSlidingUntil = now.addingTimeInterval(0.6)
            } else if !previous.isEmpty, now >= desktopSlidingUntil {
                systemWidgetsMovingUntil = now.addingTimeInterval(1.5)
            }
        }
        if now < desktopSlidingUntil { return }
        let isSystemDragActive = now < systemWidgetsMovingUntil
        if isSystemDragActive != isWatchingFast {
            scheduleSystemWidgetWatch(fast: isSystemDragActive)
        }

        // A Space switch slides every widget window off screen for a moment; don't react to that.
        let screens = NSScreen.screens.map(\.frame)
        let isMidSpaceSwitch = frames.contains { frame in !screens.contains { $0.contains(frame) } }
        if isMidSpaceSwitch { return }

        for (id, entry) in entries where !entry.panel.isDragging {
            makeRoom(for: id, entry: entry, systemFrames: frames, settled: !isSystemDragActive)
        }
    }

    /// True when all (at least two) widgets moved by one common offset between two polls.
    static func isWholeDesktopShift(from old: [NSRect], to new: [NSRect]) -> Bool {
        guard old.count >= 2, old.count == new.count, let firstNew = new.first else { return false }
        func matches(_ a: NSRect, _ b: NSRect) -> Bool {
            abs(a.minX - b.minX) < 1 && abs(a.minY - b.minY) < 1 && abs(a.width - b.width) < 1 && abs(a.height - b.height) < 1
        }
        for candidate in old where abs(candidate.width - firstNew.width) < 1 && abs(candidate.height - firstNew.height) < 1 {
            let dx = firstNew.minX - candidate.minX
            let dy = firstNew.minY - candidate.minY
            guard abs(dx) >= 1 || abs(dy) >= 1 else { continue }
            let shifted = old.map { $0.offsetBy(dx: dx, dy: dy) }
            if shifted.allSatisfy({ s in new.contains { matches(s, $0) } }) {
                return true
            }
        }
        return false
    }

    // While a system widget is being dragged, macOS takes every window of every other app off
    // screen (any level or collection behavior; the app itself is not hidden), and puts them back on
    // drop. There is no public API to opt out, so Hava doesn't fight it; only a real WidgetKit
    // widget would stay visible.

    /// Steps aside when a system widget covers this widget's home cell, goes back home once the
    /// cell is free again, and adopts the new cell when the system widget was dropped there.
    private func makeRoom(for id: UUID, entry: PanelEntry, systemFrames: [NSRect], settled: Bool) {
        guard let config = monitor.preferences.widgetInstances.first(where: { $0.id == id }),
              let screen = screenContaining(point: NSPoint(x: entry.panel.frame.midX, y: entry.panel.frame.midY))
                ?? targetScreen(for: config)
        else { return }
        let size = entry.panel.frame.size
        let others = entries.filter { $0.key != id }.map { $0.value.panel.frame }
        let home = config.originsByDisplay[entry.displayKey].map { NSPoint(x: $0.x, y: $0.y) } ?? entry.panel.frame.origin
        let target = WidgetSnapping.landingFrame(rawOrigin: home, size: size, obstacles: systemFrames + others, screen: screen)

        if !entry.panel.frame.equalTo(target) {
            entry.panel.setFrame(target, display: true, animate: true)
        }
        if settled, abs(target.minX - home.x) > 0.5 || abs(target.minY - home.y) > 0.5 {
            monitor.preferences.updateWidgetOrigin(
                id: id,
                displayKey: entry.displayKey,
                origin: StoredPoint(x: target.minX, y: target.minY)
            )
        }
    }

    private func handleDragStarted(widgetId: UUID) {
        dragObstacles = obstacleFrames(excluding: widgetId)
    }

    private func handleDragMoved(widgetId: UUID, rawOrigin: NSPoint) {
        guard let panel = entries[widgetId]?.panel else { return }
        let size = panel.frame.size
        let center = NSPoint(x: rawOrigin.x + size.width / 2, y: rawOrigin.y + size.height / 2)
        guard let screen = screenContaining(point: center) ?? NSScreen.main else { return }
        let landing = WidgetSnapping.landingFrame(rawOrigin: rawOrigin, size: size, obstacles: dragObstacles, screen: screen)
        let radius = WidgetSizeFamily.small.cornerRadius
        landingPreview.show(frame: landing, cornerRadius: radius, level: Self.desktopLevel)
        panel.order(.above, relativeTo: 0)
    }

    private func handleDragFinished(widgetId: UUID, rawOrigin: NSPoint) {
        landingPreview.hide()
        guard let entry = entries[widgetId] else { return }
        let panel = entry.panel
        let size = panel.frame.size
        let dropCenter = NSPoint(x: rawOrigin.x + size.width / 2, y: rawOrigin.y + size.height / 2)
        let screen = screenContaining(point: dropCenter) ?? NSScreen.main ?? NSScreen.screens.first
        let dispKey = screen.map(Self.displayKey(for:)) ?? entry.displayKey

        let obstacles = dragObstacles.isEmpty ? obstacleFrames(excluding: widgetId) : dragObstacles
        dragObstacles = []
        let landing = screen.map {
            WidgetSnapping.landingFrame(rawOrigin: rawOrigin, size: size, obstacles: obstacles, screen: $0)
        } ?? NSRect(origin: rawOrigin, size: size)
        panel.setFrame(landing, display: true, animate: true)

        entries[widgetId]?.displayKey = dispKey
        monitor.preferences.updateWidgetOrigin(
            id: widgetId,
            displayKey: dispKey,
            origin: StoredPoint(x: landing.minX, y: landing.minY)
        )
    }

    /// System desktop widgets plus the other Hava widgets: the frames a widget must not overlap.
    private func obstacleFrames(excluding widgetId: UUID) -> [NSRect] {
        let own = entries.filter { $0.key != widgetId }.map { $0.value.panel.frame }
        return WidgetSnapping.systemWidgetFrames() + own
    }

    private func clampOrigin(_ origin: NSPoint, size: CGSize, on screen: NSScreen?) -> NSPoint {
        guard let visible = screen?.visibleFrame else { return origin }
        let pad: CGFloat = 0
        let minX = visible.minX + pad
        let maxX = max(minX, visible.maxX - size.width - pad)
        let minY = visible.minY + pad
        let maxY = max(minY, visible.maxY - size.height - pad)
        return NSPoint(
            x: min(max(origin.x, minX), maxX),
            y: min(max(origin.y, minY), maxY)
        )
    }

    private func resolvedOrigin(
        for config: WidgetInstanceConfig,
        index: Int,
        size: CGSize,
        on screen: NSScreen?,
        displayKey: String
    ) -> NSPoint {
        guard let screen else {
            return NSPoint(x: 40, y: 40)
        }
        // Saved spots (including ones from before the grid existed) are re-seated on the grid;
        // new widgets take the first free cell from the top-right.
        let visible = screen.visibleFrame
        let preferred = config.originsByDisplay[displayKey].map { NSPoint(x: $0.x, y: $0.y) }
            ?? NSPoint(x: visible.maxX - size.width, y: visible.maxY - size.height)
        let landing = WidgetSnapping.landingFrame(
            rawOrigin: preferred,
            size: size,
            obstacles: obstacleFrames(excluding: config.id),
            screen: screen
        )
        return landing.origin
    }

    private func targetScreen(for config: WidgetInstanceConfig) -> NSScreen? {
        for screen in NSScreen.screens {
            let key = Self.displayKey(for: screen)
            if config.originsByDisplay[key] != nil {
                return screen
            }
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func screenContaining(point: NSPoint) -> NSScreen? {
        NSScreen.screens.first(where: { $0.frame.contains(point) })
    }

    private static func displayKey(for screen: NSScreen) -> String {
        if let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return "display-\(num.uint32Value)"
        }
        return "display-\(screen.localizedName)"
    }

    private func setScreensAsleep(_ asleep: Bool) {
        for entry in entries.values {
            entry.pauseState.isScreenAsleep = asleep
        }
    }

    private func refreshCoverageStates() {
        for entry in entries.values {
            let appKitCovered = !entry.panel.occlusionState.contains(.visible)
            let windowCovered = isPanelCoveredByWindows(entry.panel)
            let next = appKitCovered || windowCovered
            if entry.pauseState.isCovered != next {
                entry.pauseState.isCovered = next
            }
        }
    }

    private func isPanelCoveredByWindows(_ panel: NSPanel) -> Bool {
        guard panel.windowNumber > 0,
              let screenHeight = NSScreen.screens.first?.frame.height ?? NSScreen.main?.frame.height else {
            return false
        }
        // Convert AppKit bottom-left origin rect to CoreGraphics top-left origin rect.
        let appKitFrame = panel.frame
        let cgPanelRect = CGRect(
            x: appKitFrame.minX,
            y: screenHeight - appKitFrame.maxY,
            width: appKitFrame.width,
            height: appKitFrame.height
        )
        let panelArea = cgPanelRect.width * cgPanelRect.height
        guard panelArea > 0 else { return false }

        let windowList = CGWindowListCopyWindowInfo([.optionOnScreenAboveWindow, .excludeDesktopElements], CGWindowID(panel.windowNumber)) as? [[String: Any]] ?? []
        for info in windowList {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  let alpha = info[kCGWindowAlpha as String] as? Double, alpha > 0.8,
                  let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
                  let winRect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else {
                continue
            }
            let intersection = cgPanelRect.intersection(winRect)
            if !intersection.isNull {
                let coveredRatio = (intersection.width * intersection.height) / panelArea
                if coveredRatio >= 0.85 {
                    return true
                }
            }
        }
        return false
    }

    private func presentCityPicker(forWidgetId widgetId: UUID) {
        cityPickerWindow?.close()

        let isPrimary = monitor.preferences.widgetInstances.first?.id == widgetId
        let currentCityId: String? = isPrimary
            ? monitor.preferences.manualCityId
            : monitor.preferences.widgetInstances.first(where: { $0.id == widgetId })?.cityId

        let picker = CityPickerView(
            language: monitor.preferences.language,
            selectedCityId: currentCityId
        ) { [weak self] city in
            guard let self else { return }
            if isPrimary {
                self.monitor.selectManualCity(city)
            } else {
                self.monitor.preferences.updateWidgetCity(id: widgetId, cityId: city.id)
                Task { await self.monitor.refreshNow() }
            }
            self.cityPickerWindow?.close()
            self.cityPickerWindow = nil
        }

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 500),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        win.title = HavaStrings.string("picker.title", language: monitor.preferences.language)
        win.contentView = NSHostingView(rootView: picker)
        win.center()
        win.isReleasedWhenClosed = false
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
        cityPickerWindow = win
    }
}
