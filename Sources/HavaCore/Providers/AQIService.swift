import Foundation

public struct AQIFetchOutcome: Sendable, Equatable {
    public let reading: AQIReading
    public let usedFallbackNotice: Bool
    public let underlyingErrorDescription: String?

    public init(reading: AQIReading, usedFallbackNotice: Bool = false, underlyingErrorDescription: String? = nil) {
        self.reading = reading
        self.usedFallbackNotice = usedFallbackNotice
        self.underlyingErrorDescription = underlyingErrorDescription
    }
}

public actor AQIService {
    private let tehranProvider: TehranAQCCProvider
    private let doeProvider: DOEProvider
    private let openMeteoProvider: OpenMeteoProvider
    private let cache: AQICache

    /// Cached readings older than this are not shown at all; the UI goes to its unavailable state.
    public static let maximumCacheAge: TimeInterval = 6 * 3600

    public init(
        http: HTTPClient = HTTPClient(),
        cache: AQICache = AQICache()
    ) {
        self.tehranProvider = TehranAQCCProvider(http: http)
        self.doeProvider = DOEProvider(http: http)
        self.openMeteoProvider = OpenMeteoProvider(http: http)
        self.cache = cache
    }

    /// Resolves the best provider for the request (or respects a manual override),
    /// falling back to Open-Meteo (marked as model estimate) for non-Tehran Iran if DOE fails,
    /// and returning stale cached data if all live sources fail.
    public func fetchReading(
        for request: AQIRequest,
        override: ProviderOverride = .automatic
    ) async throws -> AQIFetchOutcome {
        do {
            let result = try await fetchLive(for: request, override: override)
            await cache.save(result.reading, for: request.cacheKey)
            return result
        } catch let error as ProviderError where error == .cancelled {
            throw error
        } catch {
            if let cached = await usableCachedReading(for: request) {
                return AQIFetchOutcome(
                    reading: cached.markedStale(),
                    usedFallbackNotice: true,
                    underlyingErrorDescription: error.localizedDescription
                )
            }
            throw error
        }
    }

    public func cachedReading(for request: AQIRequest) async -> AQIReading? {
        await usableCachedReading(for: request)?.markedStale()
    }

    private func usableCachedReading(for request: AQIRequest) async -> AQIReading? {
        guard let cached = await cache.reading(for: request.cacheKey) else { return nil }
        let referenceDate = cached.observedAt ?? cached.fetchedAt
        guard Date().timeIntervalSince(referenceDate) <= Self.maximumCacheAge else { return nil }
        return cached
    }

    private func fetchLive(for request: AQIRequest, override: ProviderOverride) async throws -> AQIFetchOutcome {
        switch override {
        case .tehranAQCC:
            let reading = try await tehranProvider.fetchReading(for: request)
            return AQIFetchOutcome(reading: reading)
        case .doeAQMS:
            let reading = try await doeProvider.fetchReading(for: request)
            return AQIFetchOutcome(reading: reading)
        case .openMeteo:
            let reading = try await openMeteoProvider.fetchReading(for: request)
            return AQIFetchOutcome(reading: reading)
        case .automatic:
            if request.isIran {
                if isTehranCity(request) {
                    do {
                        let reading = try await tehranProvider.fetchReading(for: request)
                        return AQIFetchOutcome(reading: reading)
                    } catch let err as ProviderError where err == .cancelled {
                        throw err
                    } catch {
                        // Fall back to DOE for Tehran if AQCC is unavailable, then Open-Meteo.
                        if let doeReading = try? await doeProvider.fetchReading(for: tehranDOERequest(from: request)) {
                            return AQIFetchOutcome(reading: doeReading, usedFallbackNotice: true, underlyingErrorDescription: error.localizedDescription)
                        }
                        let omReading = try await openMeteoProvider.fetchReading(for: request)
                        return AQIFetchOutcome(reading: omReading, usedFallbackNotice: true, underlyingErrorDescription: error.localizedDescription)
                    }
                } else {
                    do {
                        let reading = try await doeProvider.fetchReading(for: request)
                        return AQIFetchOutcome(reading: reading)
                    } catch let err as ProviderError where err == .cancelled {
                        throw err
                    } catch {
                        let omReading = try await openMeteoProvider.fetchReading(for: request)
                        return AQIFetchOutcome(reading: omReading, usedFallbackNotice: true, underlyingErrorDescription: error.localizedDescription)
                    }
                }
            } else {
                let reading = try await openMeteoProvider.fetchReading(for: request)
                return AQIFetchOutcome(reading: reading)
            }
        }
    }

    private func isTehranCity(_ request: AQIRequest) -> Bool {
        if request.isTehranAQCC { return true }
        if request.doeStateId == 2 && request.doeRegionId == 2 { return true }
        if let name = request.cityNameEn?.lowercased(), name == "tehran" { return true }
        if let nameFa = request.cityNameFa, nameFa == "تهران" { return true }
        return false
    }

    private func tehranDOERequest(from request: AQIRequest) -> AQIRequest {
        AQIRequest(
            latitude: request.latitude,
            longitude: request.longitude,
            countryCode: "IR",
            cityNameEn: "Tehran",
            cityNameFa: "تهران",
            doeStateId: 2,
            doeRegionId: 2,
            isTehranAQCC: false,
            stationMode: request.stationMode,
            preferredLanguageCode: request.preferredLanguageCode
        )
    }
}
