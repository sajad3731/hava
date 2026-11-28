import Foundation
import Observation

public enum WidgetSizeFamily: String, Codable, CaseIterable, Sendable {
    case small
    case medium
    case large

    /// Standard macOS widget family dimensions (matching macOS desktop widgets).
    public var size: CGSize {
        switch self {
        case .small: CGSize(width: 170, height: 170)
        case .medium: CGSize(width: 364, height: 170)
        case .large: CGSize(width: 364, height: 376)
        }
    }

    public var cornerRadius: CGFloat {
        26
    }
}

public enum LocationMode: String, Codable, CaseIterable, Sendable {
    case automatic
    case manual
}

public struct StoredPoint: Codable, Sendable, Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct WidgetInstanceConfig: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public var cityId: String?
    public var size: WidgetSizeFamily
    public var originsByDisplay: [String: StoredPoint]
    public var sizesByDisplay: [String: WidgetSizeFamily]

    public init(
        id: UUID = UUID(),
        cityId: String? = nil,
        size: WidgetSizeFamily = .medium,
        originsByDisplay: [String: StoredPoint] = [:],
        sizesByDisplay: [String: WidgetSizeFamily] = [:]
    ) {
        self.id = id
        self.cityId = cityId
        self.size = size
        self.originsByDisplay = originsByDisplay
        self.sizesByDisplay = sizesByDisplay
    }

    public func size(forDisplay displayKey: String?) -> WidgetSizeFamily {
        if let displayKey, let perDisplay = sizesByDisplay[displayKey] {
            return perDisplay
        }
        return size
    }

    enum CodingKeys: String, CodingKey {
        case id, cityId, size, originsByDisplay, sizesByDisplay
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        cityId = try c.decodeIfPresent(String.self, forKey: .cityId)
        size = try c.decodeIfPresent(WidgetSizeFamily.self, forKey: .size) ?? .medium
        originsByDisplay = try c.decodeIfPresent([String: StoredPoint].self, forKey: .originsByDisplay) ?? [:]
        sizesByDisplay = try c.decodeIfPresent([String: WidgetSizeFamily].self, forKey: .sizesByDisplay) ?? [:]
    }
}

@MainActor
@Observable
public final class HavaPreferences {
    private enum Keys {
        static let locationMode = "hava.locationMode"
        static let manualCityId = "hava.manualCityId"
        static let stationMode = "hava.stationMode"
        static let providerOverride = "hava.providerOverride"
        static let language = "hava.language"
        static let notificationsEnabled = "hava.notificationsEnabled"
        static let showDesktopWidgets = "hava.showDesktopWidgets"
        static let widgetInstances = "hava.widgetInstances"
    }

    private let defaults: UserDefaults

    public var locationMode: LocationMode {
        didSet { defaults.set(locationMode.rawValue, forKey: Keys.locationMode) }
    }

    public var manualCityId: String? {
        didSet { defaults.set(manualCityId, forKey: Keys.manualCityId) }
    }

    public var stationMode: StationMode {
        didSet { defaults.set(stationMode.rawValue, forKey: Keys.stationMode) }
    }

    public var providerOverride: ProviderOverride {
        didSet { defaults.set(providerOverride.rawValue, forKey: Keys.providerOverride) }
    }

    public var language: AppLanguage {
        didSet { defaults.set(language.rawValue, forKey: Keys.language) }
    }

    public var notificationsEnabled: Bool {
        didSet { defaults.set(notificationsEnabled, forKey: Keys.notificationsEnabled) }
    }

    public var showDesktopWidgets: Bool {
        didSet { defaults.set(showDesktopWidgets, forKey: Keys.showDesktopWidgets) }
    }

    public var widgetInstances: [WidgetInstanceConfig] {
        didSet { persistWidgets() }
    }

    public var isEditingWidgets: Bool = false
    public var debugPreviewBand: AQIBand? = nil

    public var manualCity: City? {
        guard let manualCityId else { return nil }
        return CityCatalog.allCities.first(where: { $0.id == manualCityId })
    }

    public var primaryWidgetSize: WidgetSizeFamily {
        get { widgetInstances.first?.size ?? .medium }
        set {
            if widgetInstances.isEmpty {
                widgetInstances = [WidgetInstanceConfig(size: newValue)]
            } else {
                widgetInstances[0].size = newValue
            }
        }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.locationMode = LocationMode(rawValue: defaults.string(forKey: Keys.locationMode) ?? "") ?? .automatic
        self.manualCityId = defaults.string(forKey: Keys.manualCityId)
        self.stationMode = StationMode(rawValue: defaults.string(forKey: Keys.stationMode) ?? "") ?? .cityIndex
        self.providerOverride = ProviderOverride(rawValue: defaults.string(forKey: Keys.providerOverride) ?? "") ?? .automatic
        self.language = AppLanguage(rawValue: defaults.string(forKey: Keys.language) ?? "") ?? .system
        self.notificationsEnabled = defaults.bool(forKey: Keys.notificationsEnabled)
        if defaults.object(forKey: Keys.showDesktopWidgets) == nil {
            self.showDesktopWidgets = true
        } else {
            self.showDesktopWidgets = defaults.bool(forKey: Keys.showDesktopWidgets)
        }

        if let data = defaults.data(forKey: Keys.widgetInstances),
           let decoded = try? JSONDecoder().decode([WidgetInstanceConfig].self, from: data),
           !decoded.isEmpty {
            self.widgetInstances = decoded
        } else {
            self.widgetInstances = [WidgetInstanceConfig(size: .medium)]
        }
    }

    public func pinManualCity(_ city: City) {
        manualCityId = city.id
        locationMode = .manual
    }

    public func addWidget(for city: City? = nil, size: WidgetSizeFamily = .medium) {
        widgetInstances.append(WidgetInstanceConfig(cityId: city?.id, size: size))
    }

    public func removeWidget(id: UUID) {
        guard widgetInstances.count > 1 else { return }
        widgetInstances.removeAll { $0.id == id }
    }

    public func updateWidgetSize(id: UUID, displayKey: String? = nil, size: WidgetSizeFamily) {
        guard let idx = widgetInstances.firstIndex(where: { $0.id == id }) else { return }
        widgetInstances[idx].size = size
        if let displayKey {
            widgetInstances[idx].sizesByDisplay[displayKey] = size
        }
    }

    public func updateWidgetCity(id: UUID, cityId: String?) {
        guard let idx = widgetInstances.firstIndex(where: { $0.id == id }) else { return }
        widgetInstances[idx].cityId = cityId
    }

    public func updateWidgetOrigin(id: UUID, displayKey: String, origin: StoredPoint) {
        guard let idx = widgetInstances.firstIndex(where: { $0.id == id }) else { return }
        widgetInstances[idx].originsByDisplay[displayKey] = origin
    }

    public func resetWidgetPositions() {
        for idx in widgetInstances.indices {
            widgetInstances[idx].originsByDisplay.removeAll()
        }
    }

    private func persistWidgets() {
        if let data = try? JSONEncoder().encode(widgetInstances) {
            defaults.set(data, forKey: Keys.widgetInstances)
        }
    }
}
