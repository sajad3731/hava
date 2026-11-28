import SwiftUI

public struct SettingsView: View {
    @Bindable public var monitor: AirQualityMonitor
    public let isLaunchAtLoginEnabled: () -> Bool
    public let setLaunchAtLogin: (Bool) -> Void
    public let onWidgetsChanged: () -> Void
    public let onNotificationsToggled: (Bool) -> Void

    @State private var showCityPicker = false
    @State private var showAddWidgetCityPicker = false
    @State private var launchAtLogin = false

    public init(
        monitor: AirQualityMonitor,
        isLaunchAtLoginEnabled: @escaping () -> Bool = { false },
        setLaunchAtLogin: @escaping (Bool) -> Void = { _ in },
        onWidgetsChanged: @escaping () -> Void = {},
        onNotificationsToggled: @escaping (Bool) -> Void = { _ in }
    ) {
        self.monitor = monitor
        self.isLaunchAtLoginEnabled = isLaunchAtLoginEnabled
        self.setLaunchAtLogin = setLaunchAtLogin
        self.onWidgetsChanged = onWidgetsChanged
        self.onNotificationsToggled = onNotificationsToggled
    }

    private var prefs: HavaPreferences { monitor.preferences }
    private var lang: AppLanguage { prefs.language }

    public var body: some View {
        TabView {
            generalTab
                .tabItem {
                    Label(HavaStrings.string("settings.tab.general", language: lang), systemImage: "gearshape")
                }

            widgetsTab
                .tabItem {
                    Label(HavaStrings.string("settings.tab.widgets", language: lang), systemImage: "square.grid.2x2")
                }
        }
        .frame(width: 520, height: 470)
        .havaFont(.body)
        .environment(\.locale, lang.locale)
        .environment(\.layoutDirection, lang.layoutDirection)
        .onAppear {
            launchAtLogin = isLaunchAtLoginEnabled()
        }
        .sheet(isPresented: $showCityPicker) {
            CityPickerView(language: lang, selectedCityId: prefs.manualCityId) { city in
                monitor.selectManualCity(city)
            }
        }
        .sheet(isPresented: $showAddWidgetCityPicker) {
            CityPickerView(language: lang, selectedCityId: nil) { city in
                prefs.addWidget(for: city, size: .medium)
                onWidgetsChanged()
                Task { await monitor.refreshNow() }
            }
        }
    }

    private var generalTab: some View {
        Form {
            Section(HavaStrings.string("settings.location_section", language: lang)) {
                Picker(
                    HavaStrings.string("settings.location_mode", language: lang),
                    selection: Binding(
                        get: { prefs.locationMode },
                        set: { monitor.setLocationMode($0) }
                    )
                ) {
                    Text(HavaStrings.string("settings.location_auto", language: lang))
                        .tag(LocationMode.automatic)
                    Text(HavaStrings.string("settings.location_manual", language: lang))
                        .tag(LocationMode.manual)
                }

                HStack {
                    Text(HavaStrings.string("settings.selected_city", language: lang))
                    Spacer()
                    if let city = prefs.manualCity {
                        Text(lang.isPersian ? city.nameFa : city.nameEn)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("—")
                            .foregroundStyle(.tertiary)
                    }
                    Button(HavaStrings.string("settings.change_city", language: lang)) {
                        showCityPicker = true
                    }
                }

                if prefs.locationMode == .automatic {
                    HStack {
                        locationStatusText
                            .havaFont(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(HavaStrings.string("settings.use_current_location", language: lang)) {
                            monitor.retryLocation()
                        }
                    }
                }

                Picker(
                    HavaStrings.string("settings.station_mode", language: lang),
                    selection: Binding(
                        get: { prefs.stationMode },
                        set: { monitor.setStationMode($0) }
                    )
                ) {
                    Text(HavaStrings.string("settings.station_city", language: lang))
                        .tag(StationMode.cityIndex)
                    Text(HavaStrings.string("settings.station_nearest", language: lang))
                        .tag(StationMode.nearestStation)
                }
            }

            Section(HavaStrings.string("settings.provider_section", language: lang)) {
                Picker(
                    HavaStrings.string("settings.provider_override", language: lang),
                    selection: Binding(
                        get: { prefs.providerOverride },
                        set: { monitor.setProviderOverride($0) }
                    )
                ) {
                    Text(HavaStrings.string("settings.provider_auto", language: lang)).tag(ProviderOverride.automatic)
                    Text(HavaStrings.string("settings.provider_tehran", language: lang)).tag(ProviderOverride.tehranAQCC)
                    Text(HavaStrings.string("settings.provider_doe", language: lang)).tag(ProviderOverride.doeAQMS)
                    Text(HavaStrings.string("settings.provider_openmeteo", language: lang)).tag(ProviderOverride.openMeteo)
                }
            }

            Section(HavaStrings.string("settings.appearance_section", language: lang)) {
                Picker(
                    HavaStrings.string("settings.language", language: lang),
                    selection: Binding(
                        get: { prefs.language },
                        set: { prefs.language = $0 }
                    )
                ) {
                    Text(HavaStrings.string("settings.lang_system", language: lang)).tag(AppLanguage.system)
                    Text(HavaStrings.string("settings.lang_english", language: lang)).tag(AppLanguage.english)
                    Text(HavaStrings.string("settings.lang_persian", language: lang)).tag(AppLanguage.persian)
                }

                Toggle(HavaStrings.string("settings.launch_at_login", language: lang), isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        setLaunchAtLogin(newValue)
                    }

                Toggle(
                    isOn: Binding(
                        get: { prefs.notificationsEnabled },
                        set: {
                            prefs.notificationsEnabled = $0
                            onNotificationsToggled($0)
                        }
                    )
                ) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(HavaStrings.string("settings.notifications", language: lang))
                        Text(HavaStrings.string("settings.notifications_help", language: lang))
                            .havaFont(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Picker(
                    HavaStrings.string("settings.debug_preview", language: lang),
                    selection: Binding(
                        get: { prefs.debugPreviewBand },
                        set: { prefs.debugPreviewBand = $0 }
                    )
                ) {
                    Text(HavaStrings.string("settings.debug_live", language: lang)).tag(AQIBand?.none)
                    ForEach(AQIBand.allCases, id: \.self) { band in
                        Text("\(lang.isPersian ? band.nameFa : band.nameEn) (\(HavaFormatter.integer(band.previewSampleAQI, language: lang)))")
                            .tag(AQIBand?.some(band))
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var widgetsTab: some View {
        Form {
            Section {
                Toggle(
                    HavaStrings.string("menu.show_widget", language: lang),
                    isOn: Binding(
                        get: { prefs.showDesktopWidgets },
                        set: {
                            prefs.showDesktopWidgets = $0
                            onWidgetsChanged()
                        }
                    )
                )

                Toggle(
                    HavaStrings.string("settings.edit_mode", language: lang),
                    isOn: Binding(
                        get: { prefs.isEditingWidgets },
                        set: {
                            prefs.isEditingWidgets = $0
                            onWidgetsChanged()
                        }
                    )
                )

                Button(HavaStrings.string("settings.reset_position", language: lang)) {
                    prefs.resetWidgetPositions()
                    onWidgetsChanged()
                }
            }

            Section(HavaStrings.string("settings.tab.widgets", language: lang)) {
                ForEach(Array(prefs.widgetInstances.enumerated()), id: \.element.id) { index, widget in
                    HStack {
                        Text(widgetTitle(for: widget, index: index))
                        Spacer()
                        Picker("", selection: Binding(
                            get: { widget.size },
                            set: {
                                prefs.updateWidgetSize(id: widget.id, size: $0)
                                onWidgetsChanged()
                            }
                        )) {
                            Text(HavaStrings.string("settings.size_small", language: lang)).tag(WidgetSizeFamily.small)
                            Text(HavaStrings.string("settings.size_medium", language: lang)).tag(WidgetSizeFamily.medium)
                            Text(HavaStrings.string("settings.size_large", language: lang)).tag(WidgetSizeFamily.large)
                        }
                        .labelsHidden()
                        .frame(width: 110)

                        if index > 0 {
                            Button(role: .destructive) {
                                prefs.removeWidget(id: widget.id)
                                onWidgetsChanged()
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help(HavaStrings.string("settings.remove_widget", language: lang))
                        }
                    }
                }

                Button {
                    showAddWidgetCityPicker = true
                } label: {
                    Label(HavaStrings.string("settings.add_widget", language: lang), systemImage: "plus.circle")
                }
            }
        }
        .formStyle(.grouped)
    }

    private func widgetTitle(for widget: WidgetInstanceConfig, index: Int) -> String {
        if let cid = widget.cityId,
           let city = CityCatalog.allCities.first(where: { $0.id == cid }) {
            return lang.isPersian ? city.nameFa : city.nameEn
        }
        return index == 0
            ? (lang.isPersian ? "موقعیت اصلی" : "Primary Location")
            : "#\(index + 1)"
    }

    @ViewBuilder
    private var locationStatusText: some View {
        switch monitor.locationCoordinator.status {
        case .idle:
            Text("—")
        case .locating:
            Text(HavaStrings.string("status.loading", language: lang))
        case .resolved(let loc):
            Text("\(lang.isPersian ? loc.cityNameFa : loc.cityNameEn) (\(loc.countryCode))")
        case .permissionDenied:
            Text(HavaStrings.string("status.location_needed", language: lang))
        case .failed(let msg):
            Text(msg)
        }
    }
}
