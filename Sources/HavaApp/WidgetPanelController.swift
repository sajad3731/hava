import AppKit
import HavaCore
import Observation
import SwiftUI

private final class DesktopWidgetPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Height of the top band that keeps the edit toolbar (size, remove, done) clickable in edit mode.
    static let editToolbarHeight: CGFloat = 44

    var isEditingEnabled: () -> Bool = { false }
    var onDragFinished: ((NSPoint) -> Void)?

    private var dragStartMouseLocation: NSPoint?
    private var dragStartWindowOrigin: NSPoint?
    private var isDragging = false

    /// Moves the panel at the window level, so the drag works no matter which SwiftUI or
    /// AppKit subview sits under the cursor and even though the panel never becomes key.
    override func sendEvent(_ event: NSEvent) {
        guard isEditingEnabled() else {
            resetDrag()
            super.sendEvent(event)
            return
        }

        switch event.type {
        case .leftMouseDown:
            if event.locationInWindow.y >= frame.height - Self.editToolbarHeight {
                resetDrag()
                super.sendEvent(event)
                return
            }
            dragStartMouseLocation = NSEvent.mouseLocation
            dragStartWindowOrigin = frame.origin
            isDragging = false

        case .leftMouseDragged:
            guard let startMouse = dragStartMouseLocation, let startOrigin = dragStartWindowOrigin else {
                super.sendEvent(event)
                return
            }
            let current = NSEvent.mouseLocation
            let dx = current.x - startMouse.x
            let dy = current.y - startMouse.y
            if !isDragging {
                guard hypot(dx, dy) >= 3 else { return }
                isDragging = true
                NSCursor.closedHand.push()
            }
            setFrameOrigin(NSPoint(x: startOrigin.x + dx, y: startOrigin.y + dy))

        case .leftMouseUp:
            guard dragStartMouseLocation != nil else {
                super.sendEvent(event)
                return
            }
            let moved = isDragging
            resetDrag()
            if moved {
                onDragFinished?(frame.origin)
            }

        default:
            super.sendEvent(event)
        }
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
    let onDoneEditing: () -> Void
    let onRemoveWidget: () -> Void
    let onStartEditing: () -> Void
    let onHideWidget: () -> Void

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
            isEditing: monitor.preferences.isEditingWidgets,
            isAnimationPaused: pauseState.isPaused,
            canRemoveInEditMode: monitor.preferences.widgetInstances.count > 1,
            onPickCity: onPickCity,
            onRetry: { Task { await monitor.refreshNow() } },
            onSelectSize: onSelectSize,
            onDoneEditing: onDoneEditing,
            onRemoveWidget: onRemoveWidget,
            onStartEditing: onStartEditing,
            onHideWidget: onHideWidget
        )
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
    }

    func invalidate() {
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
                updatePanel(existing.panel, config: config, index: index, isEditing: prefs.isEditingWidgets)
            } else {
                createPanel(for: config, index: index, isEditing: prefs.isEditingWidgets)
            }
        }
    }

    private func observePreferences() {
        withObservationTracking {
            _ = monitor.preferences.showDesktopWidgets
            _ = monitor.preferences.isEditingWidgets
            _ = monitor.preferences.widgetInstances
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.syncPanels()
                self?.observePreferences()
            }
        }
    }

    private func createPanel(for config: WidgetInstanceConfig, index: Int, isEditing: Bool) {
        let screen = targetScreen(for: config) ?? NSScreen.main ?? NSScreen.screens.first
        let dispKey = screen.map(Self.displayKey(for:)) ?? "default"
        let sizeFamily = config.size(forDisplay: dispKey)
        let origin = resolvedOrigin(for: config, index: index, size: sizeFamily.size, on: screen, displayKey: dispKey)
        let frame = NSRect(origin: origin, size: sizeFamily.size)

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
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.level = isEditing ? .floating : Self.desktopLevel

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
            onDoneEditing: { [weak self] in
                self?.monitor.preferences.isEditingWidgets = false
            },
            onRemoveWidget: { [weak self] in
                self?.monitor.preferences.removeWidget(id: config.id)
            },
            onStartEditing: { [weak self] in
                self?.monitor.preferences.isEditingWidgets = true
            },
            onHideWidget: { [weak self] in
                self?.monitor.preferences.showDesktopWidgets = false
            }
        )

        let hosting = WidgetHostingView(rootView: rootView)
        hosting.sizingOptions = []
        panel.isEditingEnabled = { [weak self] in
            self?.monitor.preferences.isEditingWidgets ?? false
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

    private func updatePanel(_ panel: DesktopWidgetPanel, config: WidgetInstanceConfig, index: Int, isEditing: Bool) {
        panel.level = isEditing ? .floating : Self.desktopLevel
        if isEditing {
            panel.orderFrontRegardless()
        }

        let screen = screenContaining(point: NSPoint(x: panel.frame.midX, y: panel.frame.midY))
            ?? targetScreen(for: config)
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let dispKey = screen.map(Self.displayKey(for:)) ?? "default"
        entries[config.id]?.displayKey = dispKey

        let sizeFamily = config.size(forDisplay: dispKey)
        let targetOrigin: NSPoint
        if let saved = config.originsByDisplay[dispKey] {
            targetOrigin = clampOrigin(NSPoint(x: saved.x, y: saved.y), size: sizeFamily.size, on: screen)
        } else {
            targetOrigin = resolvedOrigin(for: config, index: index, size: sizeFamily.size, on: screen, displayKey: dispKey)
        }

        let targetFrame = NSRect(origin: targetOrigin, size: sizeFamily.size)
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

    private func handleDragFinished(widgetId: UUID, rawOrigin: NSPoint) {
        guard let entry = entries[widgetId] else { return }
        let panel = entry.panel
        let frame = panel.frame
        let dropCenter = NSPoint(x: rawOrigin.x + frame.width / 2, y: rawOrigin.y + frame.height / 2)
        let screen = screenContaining(point: dropCenter) ?? NSScreen.main ?? NSScreen.screens.first
        let dispKey = screen.map(Self.displayKey(for:)) ?? entry.displayKey

        let snapped = snapOrigin(rawOrigin, size: frame.size, on: screen)
        panel.setFrameOrigin(snapped)

        entries[widgetId]?.displayKey = dispKey
        monitor.preferences.updateWidgetOrigin(
            id: widgetId,
            displayKey: dispKey,
            origin: StoredPoint(x: snapped.x, y: snapped.y)
        )
    }

    private func snapOrigin(_ origin: NSPoint, size: CGSize, on screen: NSScreen?) -> NSPoint {
        guard let screen else { return origin }
        let visible = screen.visibleFrame
        let grid: CGFloat = 16
        let margin: CGFloat = 20

        let relX = origin.x - visible.minX
        let relY = origin.y - visible.minY
        let snappedX = visible.minX + (relX / grid).rounded() * grid
        let snappedY = visible.minY + (relY / grid).rounded() * grid

        var result = NSPoint(x: snappedX, y: snappedY)
        if abs(result.x - (visible.minX + margin)) < 14 { result.x = visible.minX + margin }
        if abs((visible.maxX - margin - size.width) - result.x) < 14 { result.x = visible.maxX - margin - size.width }
        if abs(result.y - (visible.minY + margin)) < 14 { result.y = visible.minY + margin }
        if abs((visible.maxY - margin - size.height) - result.y) < 14 { result.y = visible.maxY - margin - size.height }

        return clampOrigin(result, size: size, on: screen)
    }

    private func clampOrigin(_ origin: NSPoint, size: CGSize, on screen: NSScreen?) -> NSPoint {
        guard let visible = screen?.visibleFrame else { return origin }
        let pad: CGFloat = 8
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
        if let saved = config.originsByDisplay[displayKey] {
            return clampOrigin(NSPoint(x: saved.x, y: saved.y), size: size, on: screen)
        }
        guard let visible = screen?.visibleFrame else {
            return NSPoint(x: 40, y: 40)
        }
        let margin: CGFloat = 24
        let yOffset = CGFloat(index) * (WidgetSizeFamily.medium.size.height + 16)
        let x = visible.maxX - size.width - margin
        let y = visible.maxY - size.height - margin - yOffset
        return clampOrigin(NSPoint(x: x, y: y), size: size, on: screen)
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
