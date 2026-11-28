import Foundation

public struct OpenMeteoProvider: AQIProvider {
    public let kind: DataSourceKind = .openMeteo
    private let http: HTTPClient

    public init(http: HTTPClient = HTTPClient()) {
        self.http = http
    }

    public func fetchReading(for request: AQIRequest) async throws -> AQIReading {
        var components = URLComponents(string: "https://air-quality-api.open-meteo.com/v1/air-quality")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(request.latitude)),
            URLQueryItem(name: "longitude", value: String(request.longitude)),
            URLQueryItem(name: "current", value: "us_aqi,pm2_5,pm10,ozone,nitrogen_dioxide,sulphur_dioxide,carbon_monoxide"),
            URLQueryItem(name: "hourly", value: "us_aqi,pm2_5"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "past_days", value: "1"),
            URLQueryItem(name: "forecast_days", value: "2")
        ]
        guard let url = components.url else {
            throw ProviderError.parsingFailed("Failed to build Open-Meteo URL")
        }
        let data = try await http.get(url: url)
        return try OpenMeteoParser.parse(data, request: request)
    }
}
