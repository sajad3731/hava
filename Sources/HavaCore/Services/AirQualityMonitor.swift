import Foundation
import Network
import Observation

@MainActor
@Observable
public final class AirQualityMonitor {
    public enum ViewState: Equatable, Sendable {
        case loading
        case loaded(AQIReading)
        case stale(AQIReading, error: String)
        case error(String)
        case needsLocation
    }

    public private(set) var primaryState: ViewState = .loading
    public private(set) var extraReadings: [String: ViewState] = [:]
    public private(set) var lastAttemptDate: Date?

    public let preferences: HavaPreferences
    public let locationCoordinator: LocationCoordinator
    public var onReadingUpdated: ((AQIReading) -> Void)?

    private let service: AQIService
    private var refreshTask: Task<Void, Never>?
    private var periodicTask: Task<Void, Never>?
    private var backoffTask: Task<Void, Never>?
    private var consecutiveFailures = 0
    private var pathMonitor: NWPathMonitor?
    private var lastNetworkWasSatisfied = true

    public init(
        preferences: HavaPreferences = HavaPreferences(),
        locationCoordinator: LocationCoordinator = LocationCoordinator(),
        service: AQIService = AQIService()
    ) {
        self.preferences = preferences
        self.locationCoordinator = locationCoordinator
        self.service = service

        self.locationCoordinator.onResolved = { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refreshNow()
            }
        }
    }

    public func start() {
        startPeriodicTimer()
        startNetworkMonitor()
        if preferences.locationMode == .automatic {
            locationCoordinator.requestLocation()
        }
        Task { [weak self] in
            await self?.refreshNow()
        }
    }

    public func stop() {
        refreshTask?.cancel()
        periodicTask?.cancel()
        backoffTask?.cancel()
        pathMonitor?.cancel()
        pathMonitor = nil
    }

    public func handleSystemWake() {
        Task { [weak self] in
            if self?.preferences.locationMode == .automatic {
                self?.locationCoordinator.requestLocation()
            }
            await self?.refreshNow()
        }
    }

    public func selectManualCity(_ city: City) {
        preferences.pinManualCity(city)
        Task { [weak self] in
            await self?.refreshNow()
        }
    }

    public func setLocationMode(_ mode: LocationMode) {
        preferences.locationMode = mode
        if mode == .automatic {
            locationCoordinator.requestLocation()
        }
        Task { [weak self] in
            await self?.refreshNow()
        }
    }

    public func retryLocation() {
        preferences.locationMode = .automatic
        locationCoordinator.requestLocation()
        primaryState = .loading
        Task { [weak self] in
            await self?.refreshNow()
        }
    }

    public func setStationMode(_ mode: StationMode) {
        preferences.stationMode = mode
        Task { [weak self] in
            await self?.refreshNow()
        }
    }

    public func setProviderOverride(_ override: ProviderOverride) {
        preferences.providerOverride = override
        Task { [weak self] in
            await self?.refreshNow()
        }
    }

    public func refreshNow() async {
        refreshTask?.cancel()
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.performRefresh()
        }
        refreshTask = task
        await task.value
    }

    public func resolvedPrimaryRequest() -> AQIRequest? {
        switch preferences.locationMode {
        case .manual:
            if let city = preferences.manualCity {
                return city.toRequest(
                    stationMode: preferences.stationMode,
                    preferredLanguageCode: preferences.language.resolvedCode
                )
            }
            return nil
        case .automatic:
            switch locationCoordinator.status {
            case .resolved(let loc):
                return loc.toRequest(
                    stationMode: preferences.stationMode,
                    language: preferences.language
                )
            case .locating, .idle:
                return nil
            case .permissionDenied, .failed:
                if let manual = preferences.manualCity {
                    return manual.toRequest(
                        stationMode: preferences.stationMode,
                        preferredLanguageCode: preferences.language.resolvedCode
                    )
                }
                return nil
            }
        }
    }

    public func state(for widget: WidgetInstanceConfig) -> ViewState {
        let baseState: ViewState
        if let cityId = widget.cityId,
           let city = CityCatalog.allCities.first(where: { $0.id == cityId }) {
            baseState = extraReadings[city.id] ?? .loading
        } else {
            baseState = primaryState
        }

        if let debugBand = preferences.debugPreviewBand {
            return .loaded(Self.previewReading(for: debugBand, language: preferences.language))
        }
        return baseState
    }

    private func performRefresh() async {
        lastAttemptDate = Date()

        // Determine primary request or wait/prompt for city picker if unavailable.
        if let request = resolvedPrimaryRequest() {
            if case .needsLocation = primaryState {
                primaryState = .loading
            } else if case .error = primaryState {
                primaryState = .loading
            }
            if case .loading = primaryState, let cached = await service.cachedReading(for: request) {
                primaryState = .stale(cached, error: "")
            }

            do {
                let outcome = try await service.fetchReading(for: request, override: preferences.providerOverride)
                if outcome.reading.isStale {
                    // Every live source failed and the service fell back to the cache: retry with backoff.
                    consecutiveFailures += 1
                    primaryState = .stale(outcome.reading, error: outcome.underlyingErrorDescription ?? "")
                    scheduleBackoffRetry()
                } else {
                    consecutiveFailures = 0
                    backoffTask?.cancel()
                    primaryState = .loaded(outcome.reading)
                    onReadingUpdated?(outcome.reading)
                }
            } catch let err as ProviderError where err == .cancelled {
                return
            } catch {
                consecutiveFailures += 1
                if let cached = await service.cachedReading(for: request) {
                    primaryState = .stale(cached, error: error.localizedDescription)
                } else {
                    primaryState = .error(error.localizedDescription)
                }
                scheduleBackoffRetry()
            }
        } else {
            switch locationCoordinator.status {
            case .idle, .locating:
                primaryState = .loading
                // Wait briefly for CoreLocation before showing city-picker CTA.
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(11))
                    guard !Task.isCancelled, let self else { return }
                    if self.resolvedPrimaryRequest() == nil {
                        self.primaryState = .needsLocation
                    }
                }
            case .permissionDenied, .failed:
                primaryState = .needsLocation
            case .resolved:
                break
            }
        }

        await refreshExtraWidgetCities()
    }

    private func refreshExtraWidgetCities() async {
        let extraCityIds = Set(preferences.widgetInstances.compactMap(\.cityId))
        for cityId in extraCityIds {
            guard let city = CityCatalog.allCities.first(where: { $0.id == cityId }) else { continue }
            let req = city.toRequest(
                stationMode: preferences.stationMode,
                preferredLanguageCode: preferences.language.resolvedCode
            )
            do {
                let outcome = try await service.fetchReading(for: req, override: preferences.providerOverride)
                extraReadings[cityId] = outcome.reading.isStale
                    ? .stale(outcome.reading, error: outcome.underlyingErrorDescription ?? "")
                    : .loaded(outcome.reading)
            } catch let err as ProviderError where err == .cancelled {
                return
            } catch {
                if let cached = await service.cachedReading(for: req) {
                    extraReadings[cityId] = .stale(cached, error: error.localizedDescription)
                } else {
                    extraReadings[cityId] = .error(error.localizedDescription)
                }
            }
        }
    }

    private func startPeriodicTimer() {
        periodicTask?.cancel()
        periodicTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15 * 60))
                guard !Task.isCancelled, let self else { return }
                await self.refreshNow()
            }
        }
    }

    private func scheduleBackoffRetry() {
        backoffTask?.cancel()
        let delaySeconds = min(300, 15 * (1 << min(consecutiveFailures - 1, 4)))
        backoffTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delaySeconds))
            guard !Task.isCancelled, let self else { return }
            await self.refreshNow()
        }
    }

    private func startNetworkMonitor() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let isSatisfied = path.status == .satisfied
            Task { @MainActor [weak self] in
                guard let self else { return }
                if isSatisfied && !self.lastNetworkWasSatisfied {
                    await self.refreshNow()
                }
                self.lastNetworkWasSatisfied = isSatisfied
            }
        }
        monitor.start(queue: DispatchQueue(label: "ir.hava.network-monitor"))
        pathMonitor = monitor
    }

    public static func previewReading(for band: AQIBand, language: AppLanguage) -> AQIReading {
        let now = Date()
        let baseAQI = band.previewSampleAQI
        let sampleSeries = (-11...0).map { offset -> HourlyAQIPoint in
            let d = now.addingTimeInterval(TimeInterval(offset * 3600))
            let delta = Int((sin(Double(offset) * 0.6) * 14).rounded())
            return HourlyAQIPoint(date: d, aqi: max(8, baseAQI + delta))
        }
        return AQIReading(
            cityNameEn: "Tehran",
            cityNameFa: "تهران",
            countryCode: "IR",
            latitude: 35.70418,
            longitude: 51.39467,
            nowAQI: baseAQI,
            todayAverageAQI: max(10, baseAQI - 7),
            band: band,
            officialBandNameFa: band.nameFa,
            dominantPollutant: .pm25,
            pollutants: [
                PollutantValue(kind: .pm25, value: Double(baseAQI), unit: .aqiSubIndex, isDominant: true),
                PollutantValue(kind: .pm10, value: Double(max(12, Int(Double(baseAQI) * 0.72))), unit: .aqiSubIndex),
                PollutantValue(kind: .no2, value: Double(max(10, Int(Double(baseAQI) * 0.55))), unit: .aqiSubIndex),
                PollutantValue(kind: .o3, value: 24, unit: .aqiSubIndex),
                PollutantValue(kind: .so2, value: 18, unit: .aqiSubIndex),
                PollutantValue(kind: .co, value: 29, unit: .aqiSubIndex)
            ],
            hourlyHistory: sampleSeries,
            nearestStations: [],
            tomorrowForecast: nil,
            source: .tehranAQCC,
            isOfficial: true,
            isModelEstimate: false,
            semantics: .tehranAQCC,
            observedAt: now,
            fetchedAt: now
        )
    }
}
