import AppKit
import HavaCore
import SwiftUI

@MainActor
final class HavaAppDelegate: NSObject, NSApplicationDelegate {
    let monitor = AirQualityMonitor()
    let notifications = NotificationManager()
    private(set) var panelController: WidgetPanelController?
    private var wakeObserver: NSObjectProtocol?
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let idx = CommandLine.arguments.firstIndex(of: "--render-previews"),
           idx + 1 < CommandLine.arguments.count {
            let outputDir = CommandLine.arguments[idx + 1]
            NSApp.setActivationPolicy(.prohibited)
            PreviewScreenshotRenderer.renderAll(to: outputDir)
            NSApp.terminate(nil)
            return
        }

        NSApp.setActivationPolicy(.accessory)

        let controller = WidgetPanelController(monitor: monitor)
        controller.onOpenSettings = { [weak self] in
            self?.showSettings()
        }
        self.panelController = controller
        controller.syncPanels()

        monitor.onReadingUpdated = { [weak self] reading in
            guard let self else { return }
            self.notifications.handleReading(
                reading,
                enabled: self.monitor.preferences.notificationsEnabled,
                language: self.monitor.preferences.language
            )
        }
        if monitor.preferences.notificationsEnabled {
            notifications.requestPermissionIfNeeded()
        }

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.monitor.handleSystemWake()
            }
        }

        monitor.start()
    }

    /// Launching Hava again while it runs (Finder, Spotlight, Launchpad) brings the widget back and
    /// opens Settings, so the app stays reachable with the widget hidden and no menu bar icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        monitor.preferences.showDesktopWidgets = true
        showSettings()
        return false
    }

    /// Settings in a window we own: `openSettings` isn't reachable from the AppKit-hosted widget.
    func showSettings() {
        if settingsWindow == nil {
            let view = SettingsView(
                monitor: monitor,
                isLaunchAtLoginEnabled: { LaunchAtLoginManager.isEnabled() },
                setLaunchAtLogin: { LaunchAtLoginManager.setEnabled($0) },
                onWidgetsChanged: { [weak self] in self?.panelController?.syncPanels() },
                onNotificationsToggled: { [weak self] enabled in
                    if enabled {
                        self?.notifications.requestPermissionIfNeeded()
                    }
                }
            )
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 520, height: 460),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.contentView = NSHostingView(rootView: view)
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        settingsWindow?.title = HavaStrings.string("menu.settings", language: monitor.preferences.language)
            .replacingOccurrences(of: "…", with: "")
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        panelController?.invalidate()
        monitor.stop()
    }
}

@main
struct HavaApp: App {
    @NSApplicationDelegateAdaptor(HavaAppDelegate.self) private var delegate

    private var monitor: AirQualityMonitor { delegate.monitor }

    private var menuBarState: AirQualityMonitor.ViewState {
        if let debugBand = monitor.preferences.debugPreviewBand {
            return .loaded(AirQualityMonitor.previewReading(for: debugBand, language: monitor.preferences.language))
        }
        return monitor.primaryState
    }

    var body: some Scene {
        MenuBarExtra(isInserted: Binding(
            get: { monitor.preferences.showMenuBarIcon },
            set: { monitor.preferences.showMenuBarIcon = $0 }
        )) {
            MenuBarPopoverView(
                monitor: monitor,
                onToggleDesktopWidget: {
                    monitor.preferences.showDesktopWidgets.toggle()
                },
                onQuit: {
                    NSApp.terminate(nil)
                }
            )
        } label: {
            Image(nsImage: MenuBarBadgeRenderer.renderBadge(
                state: menuBarState,
                language: monitor.preferences.language
            ))
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(
                monitor: monitor,
                isLaunchAtLoginEnabled: { LaunchAtLoginManager.isEnabled() },
                setLaunchAtLogin: { LaunchAtLoginManager.setEnabled($0) },
                onWidgetsChanged: { delegate.panelController?.syncPanels() },
                onNotificationsToggled: { enabled in
                    if enabled {
                        delegate.notifications.requestPermissionIfNeeded()
                    }
                }
            )
        }
    }
}
