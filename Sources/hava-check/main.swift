import Foundation
import HavaCore

@main
struct HavaCheckCLI {
    static func main() async {
        let args = Array(CommandLine.arguments.dropFirst())
        if args.contains("--fixtures") {
            let root = findRepoRoot()
            let passed = await runFixtureChecks(repoRoot: root)
            Foundation.exit(passed ? 0 : 1)
        }

        let service = AQIService()

        if let cityIdx = args.firstIndex(of: "--city"), cityIdx + 1 < args.count {
            let query = args[cityIdx + 1]
            if let city = CityCatalog.find(byName: query) {
                let stationMode: StationMode = args.contains("--nearest") ? .nearestStation : .cityIndex
                await fetchAndPrint(
                    title: "\(city.nameEn) (\(city.nameFa))",
                    request: city.toRequest(stationMode: stationMode),
                    service: service
                )
            } else {
                fputs("City not found in catalog: \(query)\n", stderr)
                Foundation.exit(1)
            }
            return
        }

        print("=== Hava Live Provider Check ===\n")

        let tehran = CityCatalog.tehran
        await fetchAndPrint(
            title: "Tehran (airnow.tehran.ir — city index)",
            request: tehran.toRequest(stationMode: .cityIndex),
            service: service
        )
        await fetchAndPrint(
            title: "Tehran (airnow.tehran.ir — nearest station to Azadi Square)",
            request: AQIRequest(
                latitude: 35.6997,
                longitude: 51.3380,
                countryCode: "IR",
                cityNameEn: "Tehran",
                cityNameFa: "تهران",
                doeStateId: 2,
                doeRegionId: 2,
                isTehranAQCC: true,
                stationMode: .nearestStation
            ),
            service: service
        )

        if let isfahan = CityCatalog.find(byName: "Isfahan") {
            await fetchAndPrint(
                title: "Isfahan (aqms.doe.ir)",
                request: isfahan.toRequest(stationMode: .cityIndex),
                service: service
            )
        }

        if let paris = CityCatalog.find(byName: "Paris") {
            await fetchAndPrint(
                title: "Paris (air-quality-api.open-meteo.com)",
                request: paris.toRequest(stationMode: .cityIndex),
                service: service
            )
        }
    }

    private static func fetchAndPrint(title: String, request: AQIRequest, service: AQIService) async {
        print("--- \(title) ---")
        do {
            let outcome = try await service.fetchReading(for: request)
            let r = outcome.reading
            let iso = ISO8601DateFormatter()
            iso.timeZone = ParsingHelpers.tehranTimeZone
            print("  City:       \(r.cityNameEn) / \(r.cityNameFa)")
            if let stEn = r.stationNameEn, let stFa = r.stationNameFa {
                print("  Station:    \(stEn) / \(stFa)")
            }
            print("  Now AQI:    \(r.nowAQI) — \(r.band.nameEn) (\(r.officialBandNameFa ?? r.band.nameFa))")
            print("  Today Avg:  \(r.todayAverageAQI.map(String.init) ?? "N/A")")
            print("  Dominant:   \(r.dominantPollutant?.symbolText ?? "N/A")")
            print("  Source:     \(r.source.displayNameEn) [official=\(r.isOfficial), model=\(r.isModelEstimate)]")
            print("  Semantics:  Now='\(r.semantics.nowLabelEn)' | Today='\(r.semantics.todayLabelEn)'")
            print("  Observed:   \(r.observedAt.map { iso.string(from: $0) } ?? "unknown")\(r.sourceJalaliDateText.map { " (\($0))" } ?? "")")
            if !r.pollutants.isEmpty {
                let summary = r.pollutants.map { p in
                    let domMark = p.isDominant ? "*" : ""
                    let valStr = p.unit == .aqiSubIndex ? "\(Int(p.value.rounded()))" : String(format: "%.1f", p.value)
                    return "\(p.kind.symbolText)\(domMark)=\(valStr) \(p.unit.labelEn)"
                }.joined(separator: ", ")
                print("  Pollutants: \(summary)")
            }
            if !r.hourlyHistory.isEmpty {
                let first = r.hourlyHistory.first!.aqi
                let last = r.hourlyHistory.last!.aqi
                print("  Hourly pts: \(r.hourlyHistory.count) (oldest=\(first), latest=\(last))")
            }
            if let forecast = r.tomorrowForecast {
                print("  Tomorrow:   avg \(forecast.averageAQI)\(forecast.maxAQI.map { ", max \($0)" } ?? "") (\(forecast.sourceNoteEn))")
            }
            if !r.nearestStations.isEmpty {
                let top3 = r.nearestStations.prefix(3).map {
                    "\($0.nameEn): \($0.aqi.map(String.init) ?? "N/A") (\(String(format: "%.1f", $0.distanceKm ?? 0)) km)"
                }.joined(separator: " | ")
                print("  Stations:   \(top3)")
            }
            if outcome.usedFallbackNotice {
                print("  Fallback:   true (\(outcome.underlyingErrorDescription ?? ""))")
            }
        } catch {
            print("  ERROR: \(error.localizedDescription)")
        }
        print("")
    }

    private static func findRepoRoot() -> URL {
        var dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        for _ in 0..<5 {
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("Tests/Fixtures").path) {
                return dir
            }
            dir = dir.deletingLastPathComponent()
        }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    }

    private static func runFixtureChecks(repoRoot: URL) async -> Bool {
        let fixturesDir = repoRoot.appendingPathComponent("Tests/Fixtures")
        var failures: [String] = []

        func check(_ condition: Bool, _ message: String) {
            if !condition {
                failures.append(message)
                print("FAIL: \(message)")
            } else {
                print("PASS: \(message)")
            }
        }

        // 1. AQI Bands
        check(AQIBand.from(aqi: 0) == .good && AQIBand.from(aqi: 50) == .good, "AQI 0..50 maps to Good")
        check(AQIBand.from(aqi: 51) == .moderate && AQIBand.from(aqi: 100) == .moderate, "AQI 51..100 maps to Moderate")
        check(AQIBand.from(aqi: 101) == .unhealthyForSensitive && AQIBand.from(aqi: 150) == .unhealthyForSensitive, "AQI 101..150 maps to Unhealthy for Sensitive Groups")
        check(AQIBand.from(aqi: 151) == .unhealthy && AQIBand.from(aqi: 200) == .unhealthy, "AQI 151..200 maps to Unhealthy")
        check(AQIBand.from(aqi: 201) == .veryUnhealthy && AQIBand.from(aqi: 300) == .veryUnhealthy, "AQI 201..300 maps to Very Unhealthy")
        check(AQIBand.from(aqi: 301) == .hazardous && AQIBand.from(aqi: 500) == .hazardous, "AQI 301..500 maps to Hazardous")

        // 2. City Catalog
        check(CityCatalog.allCities.count >= 250, "CityCatalog loaded \(CityCatalog.allCities.count) cities")
        check(CityCatalog.allCities.first?.id == "tehran", "Tehran is first in CityCatalog")
        check(CityCatalog.search("اصفهان").contains(where: { $0.nameEn == "Isfahan" }), "Persian search finds Isfahan")
        check(CityCatalog.search("شيراز").contains(where: { $0.nameEn == "Shiraz" }), "Arabic-Yeh normalized search finds Shiraz")

        // 3. Tehran Home HTML fixture
        do {
            let homeURL = fixturesDir.appendingPathComponent("tehran/home.html")
            let html = try String(contentsOf: homeURL, encoding: .utf8)
            let snap = try TehranAQCCParser.parseHomeHTML(html)
            check(snap.nowAQI == 98, "Tehran home.html nowAQI == 98 (got \(snap.nowAQI))")
            check(snap.today24hAQI == 101, "Tehran home.html today24hAQI == 101 (got \(snap.today24hAQI ?? -1))")
            check(snap.nowDominantPollutant == .pm25, "Tehran home.html dominant == PM2.5")
            check(snap.nowBandDescFa == "قابل قبول", "Tehran home.html bandFa == قابل قبول")
            check(snap.todayBandDescFa == "ناسالم برای گروه‌های حساس", "Tehran home.html 24h bandFa includes nested <small>")
            check(snap.jalaliDateText == "شنبه 1405/09/07", "Tehran home.html lblDate == شنبه 1405/09/07")
            check(snap.hourly48h.count == 49, "Tehran home.html parsed 49 hourly points (got \(snap.hourly48h.count))")
            check(snap.hourly48h.last?.aqi == 98, "Tehran home.html latest hourly AQI == 98")
            if let lastDate = snap.hourly48h.last?.date {
                var cal = Calendar(identifier: .gregorian)
                cal.timeZone = ParsingHelpers.tehranTimeZone
                check(cal.component(.hour, from: lastDate) == 12, "Tehran hourly timestamp resolves to 12:00 Tehran time")
            }
        } catch {
            check(false, "Tehran home.html parsing threw: \(error)")
        }

        // 4. Tehran OnlineAQI & GetPointList fixtures
        do {
            let onlineHTML = try String(contentsOf: fixturesDir.appendingPathComponent("tehran/online_aqi.html"), encoding: .utf8)
            let details = TehranAQCCParser.parseOnlineAQIHTML(onlineHTML)
            check(details.count == 6, "OnlineAQI parsed 6 pollutants (got \(details.count))")
            check(details.first(where: { $0.kind == .pm25 })?.current == 98, "OnlineAQI PM2.5 current == 98")

            let ptsData = try Data(contentsOf: fixturesDir.appendingPathComponent("tehran/get_point_list.json"))
            let pts = try TehranAQCCParser.parsePointListJSON(ptsData)
            check(pts.count == 24, "GetPointList parsed 24 stations (got \(pts.count))")
        } catch {
            check(false, "Tehran OnlineAQI/GetPointList threw: \(error)")
        }

        // 5. DOE Isfahan fixtures
        do {
            let loginData = try Data(contentsOf: fixturesDir.appendingPathComponent("doe/login.json"))
            let login = try DOEParser.parseLogin(loginData)
            check(login.expiresIn == 1799, "DOE login fixture parsed expiresIn == 1799")

            let aqiData = try Data(contentsOf: fixturesDir.appendingPathComponent("doe/aqi_isfahan.json"))
            let stData = try Data(contentsOf: fixturesDir.appendingPathComponent("doe/stations_isfahan.json"))
            let regData = try Data(contentsOf: fixturesDir.appendingPathComponent("doe/regions_isfahan.json"))
            let isfahanReq = CityCatalog.find(byName: "Isfahan")!.toRequest()
            let reading = try DOEParser.buildReading(
                rows: try DOEParser.parseAQIRows(aqiData),
                stations: try DOEParser.parseStations(stData),
                regions: try DOEParser.parseRegions(regData),
                request: isfahanReq
            )
            check(reading.nowAQI == 147, "DOE Isfahan nowAQI == 147 (got \(reading.nowAQI))")
            check(reading.todayAverageAQI == 133, "DOE Isfahan aqI11 == 133 (got \(reading.todayAverageAQI ?? -1))")
            check(reading.dominantPollutant == .pm25, "DOE Isfahan dominant == PM2.5")
            check(reading.isOfficial && !reading.isModelEstimate, "DOE Isfahan marked official")
            check(reading.nearestStations.first?.nameEn.hasPrefix("Station ") == false, "DOE Isfahan station name decoded (\(reading.nearestStations.first?.nameEn ?? "none"))")
        } catch {
            check(false, "DOE Isfahan fixture threw: \(error)")
        }

        // 6. Open-Meteo Paris fixture
        do {
            let omData = try Data(contentsOf: fixturesDir.appendingPathComponent("openmeteo/paris.json"))
            let parisReq = CityCatalog.find(byName: "Paris")!.toRequest()
            let reading = try OpenMeteoParser.parse(omData, request: parisReq)
            check(reading.nowAQI == 80, "Open-Meteo Paris nowAQI == 80 (got \(reading.nowAQI))")
            check(reading.todayAverageAQI != nil, "Open-Meteo Paris computed todayAverageAQI == \(reading.todayAverageAQI ?? -1)")
            check(reading.tomorrowForecast != nil, "Open-Meteo Paris computed tomorrowForecast")
            check(!reading.isOfficial && reading.isModelEstimate, "Open-Meteo Paris marked model estimate")
        } catch {
            check(false, "Open-Meteo Paris fixture threw: \(error)")
        }

        // 7. Cache round-trip
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("hava-cache-test-\(UUID().uuidString)")
        let cache = AQICache(directoryURL: tmpDir)
        let sample = AQIReading(
            cityNameEn: "Tehran",
            cityNameFa: "تهران",
            countryCode: "IR",
            latitude: 35.7,
            longitude: 51.4,
            nowAQI: 98,
            todayAverageAQI: 101,
            source: .tehranAQCC,
            isOfficial: true,
            isModelEstimate: false,
            semantics: .tehranAQCC,
            observedAt: Date()
        )
        await cache.save(sample, for: "test-key")
        let cache2 = AQICache(directoryURL: tmpDir)
        let loaded = await cache2.reading(for: "test-key")
        check(loaded?.nowAQI == 98 && loaded?.todayAverageAQI == 101, "AQICache persists and reloads AQIReading")
        try? FileManager.default.removeItem(at: tmpDir)

        print("\nFixture checks complete: \(failures.isEmpty ? "ALL PASSED" : "\(failures.count) FAILED")")
        return failures.isEmpty
    }
}
