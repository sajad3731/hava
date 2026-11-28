import Foundation

public struct DOEProvider: AQIProvider {
    public let kind: DataSourceKind = .doeAQMS
    private let http: HTTPClient
    private let authStore = AuthStore()
    private let metadataStore = MetadataStore()

    private static let loginURL = URL(string: "https://aqms.doe.ir/Service/api/webapp_login/")!
    private static let baseAPI = "https://aqms.doe.ir/Service/api"

    public init(http: HTTPClient = HTTPClient()) {
        self.http = http
    }

    public func fetchReading(for request: AQIRequest) async throws -> AQIReading {
        let resolvedRequest = resolveStateAndRegion(for: request)
        guard let stateId = resolvedRequest.doeStateId else {
            throw ProviderError.noDataForLocation
        }

        do {
            return try await performFetch(stateId: stateId, request: resolvedRequest)
        } catch ProviderError.unauthorized {
            await authStore.invalidate()
            return try await performFetch(stateId: stateId, request: resolvedRequest)
        }
    }

    private func performFetch(stateId: Int, request: AQIRequest) async throws -> AQIReading {
        let token = try await validToken()
        let headers = ["Accept": "application/json", "Authorization": "Bearer \(token)"]

        async let aqiDataTask = http.get(
            url: URL(string: "\(Self.baseAPI)/v2/AQI/Get/?StateId=\(stateId)")!,
            headers: headers
        )
        async let metaTask = metadata(forStateId: stateId, headers: headers)

        let aqiData = try await aqiDataTask
        let rows = try DOEParser.parseAQIRows(aqiData)
        let (regions, stations) = try await metaTask

        return try DOEParser.buildReading(
            rows: rows,
            stations: stations,
            regions: regions,
            request: request
        )
    }

    private func validToken() async throws -> String {
        if let cached = await authStore.validToken() {
            return cached
        }
        let data = try await http.postForm(url: Self.loginURL, formBody: "grant_type=password")
        let login = try DOEParser.parseLogin(data)
        await authStore.store(token: login.accessToken, expiresIn: login.expiresIn)
        return login.accessToken
    }

    private func metadata(forStateId stateId: Int, headers: [String: String]) async throws -> ([DOERegionDTO], [DOEStationDTO]) {
        if let cached = await metadataStore.cached(stateId: stateId) {
            return cached
        }
        async let regData = http.get(
            url: URL(string: "\(Self.baseAPI)/v1/Region/Get/?StateId=\(stateId)")!,
            headers: headers
        )
        async let stData = http.get(
            url: URL(string: "\(Self.baseAPI)/v2/Station/GetStationsByStateId/?StateId=\(stateId)")!,
            headers: headers
        )
        let regions = try DOEParser.parseRegions(try await regData)
        let stations = try DOEParser.parseStations(try await stData)
        await metadataStore.save(stateId: stateId, regions: regions, stations: stations)
        return (regions, stations)
    }

    private func resolveStateAndRegion(for request: AQIRequest) -> AQIRequest {
        if request.doeStateId != nil {
            return request
        }
        guard let matched = CityCatalog.matchIranianCity(
            cityName: request.cityNameEn ?? request.cityNameFa,
            latitude: request.latitude,
            longitude: request.longitude
        ) else {
            return request
        }
        return AQIRequest(
            latitude: request.latitude,
            longitude: request.longitude,
            countryCode: request.countryCode,
            cityNameEn: request.cityNameEn ?? matched.nameEn,
            cityNameFa: request.cityNameFa ?? matched.nameFa,
            doeStateId: matched.doeStateId,
            doeRegionId: matched.doeRegionId,
            isTehranAQCC: matched.isTehranAQCC,
            stationMode: request.stationMode,
            preferredLanguageCode: request.preferredLanguageCode
        )
    }

    private actor AuthStore {
        private var token: String?
        private var expiresAt: Date = .distantPast

        func validToken() -> String? {
            guard let token, Date().addingTimeInterval(60) < expiresAt else {
                return nil
            }
            return token
        }

        func store(token: String, expiresIn: Int) {
            self.token = token
            self.expiresAt = Date().addingTimeInterval(TimeInterval(expiresIn))
        }

        func invalidate() {
            self.token = nil
            self.expiresAt = .distantPast
        }
    }

    private actor MetadataStore {
        private var regionsByState: [Int: [DOERegionDTO]] = [:]
        private var stationsByState: [Int: [DOEStationDTO]] = [:]

        func cached(stateId: Int) -> ([DOERegionDTO], [DOEStationDTO])? {
            guard let r = regionsByState[stateId], let s = stationsByState[stateId] else {
                return nil
            }
            return (r, s)
        }

        func save(stateId: Int, regions: [DOERegionDTO], stations: [DOEStationDTO]) {
            regionsByState[stateId] = regions
            stationsByState[stateId] = stations
        }
    }
}
