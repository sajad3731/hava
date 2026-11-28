import SwiftUI

public struct MenuBarPopoverView: View {
    @Environment(\.openSettings) private var openSettings
    @Environment(\.colorScheme) private var colorScheme
    @Bindable public var monitor: AirQualityMonitor
    public let onToggleEditWidget: () -> Void
    public let onToggleDesktopWidget: () -> Void
    public let onQuit: () -> Void

    @State private var showCityPicker = false

    public init(
        monitor: AirQualityMonitor,
        onToggleEditWidget: @escaping () -> Void = {},
        onToggleDesktopWidget: @escaping () -> Void = {},
        onQuit: @escaping () -> Void = {}
    ) {
        self.monitor = monitor
        self.onToggleEditWidget = onToggleEditWidget
        self.onToggleDesktopWidget = onToggleDesktopWidget
        self.onQuit = onQuit
    }

    private var lang: AppLanguage { monitor.preferences.language }

    private var activeState: AirQualityMonitor.ViewState {
        if let debugBand = monitor.preferences.debugPreviewBand {
            return .loaded(AirQualityMonitor.previewReading(for: debugBand, language: lang))
        }
        return monitor.primaryState
    }

    public var body: some View {
        VStack(spacing: 10) {
            WidgetCardView(
                state: activeState,
                sizeFamily: .large,
                language: lang,
                isEditing: false,
                onPickCity: { showCityPicker = true },
                onRetry: { Task { await monitor.refreshNow() } }
            )

            HStack(spacing: 8) {
                Button {
                    Task { await monitor.refreshNow() }
                } label: {
                    Label(HavaStrings.string("status.refresh", language: lang), systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r", modifiers: .command)

                Button {
                    showCityPicker = true
                } label: {
                    Label(HavaStrings.string("status.choose_city", language: lang), systemImage: "mappin.and.ellipse")
                }

                Spacer()

                Button {
                    onToggleEditWidget()
                } label: {
                    Image(systemName: monitor.preferences.isEditingWidgets ? "checkmark.circle.fill" : "arrow.up.and.down.and.arrow.left.and.right")
                }
                .help(HavaStrings.string(monitor.preferences.isEditingWidgets ? "menu.done_editing" : "menu.edit_widget", language: lang))

                Button {
                    NSApp.activate(ignoringOtherApps: true)
                    openSettings()
                } label: {
                    Image(systemName: "gearshape")
                }
                .help(HavaStrings.string("menu.settings", language: lang))
                .keyboardShortcut(",", modifiers: .command)

                Button {
                    onQuit()
                } label: {
                    Image(systemName: "power")
                }
                .help(HavaStrings.string("menu.quit", language: lang))
                .keyboardShortcut("q", modifiers: .command)
            }
            .controlSize(.small)
            .padding(.horizontal, 8)
            .padding(.bottom, 6)
        }
        .padding(8)
        .frame(width: 380)
        .havaFont(.body)
        .environment(\.locale, lang.locale)
        .environment(\.layoutDirection, lang.layoutDirection)
        .sheet(isPresented: $showCityPicker) {
            CityPickerView(language: lang, selectedCityId: monitor.preferences.manualCityId) { city in
                monitor.selectManualCity(city)
            }
        }
    }
}
