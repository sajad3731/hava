import AppKit
import HavaCore
import SwiftUI

@MainActor
final class HavaAppDelegate: NSObject, NSApplicationDelegate {
    let monitor = AirQualityMonitor()
    let notifications = NotificationManager()
    private(set) var panelController: WidgetPanelController?
    private var wakeObserver: NSObjectProtocol?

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
        MenuBarExtra {
            MenuBarPopoverView(
                monitor: monitor,
                onToggleEditWidget: {
                    monitor.preferences.isEditingWidgets.toggle()
                },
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
