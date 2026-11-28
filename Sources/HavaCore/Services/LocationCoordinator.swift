import CoreLocation
import Foundation
import MapKit
import Observation

public struct ResolvedLocation: Sendable, Equatable {
    public let latitude: Double
    public let longitude: Double
    public let countryCode: String
    public let cityNameEn: String
    public let cityNameFa: String
    public let matchedIranCity: City?

    public func toRequest(stationMode: StationMode, language: AppLanguage) -> AQIRequest {
        if let matchedIranCity, countryCode.uppercased() == "IR" {
            return matchedIranCity.toRequest(
                stationMode: stationMode,
                preferredLanguageCode: language.resolvedCode
            )
        }
        return AQIRequest(
            latitude: latitude,
            longitude: longitude,
            countryCode: countryCode,
            cityNameEn: cityNameEn,
            cityNameFa: cityNameFa,
            doeStateId: nil,
            doeRegionId: nil,
            isTehranAQCC: false,
            stationMode: stationMode,
            preferredLanguageCode: language.resolvedCode
        )
    }
}

@MainActor
@Observable
public final class LocationCoordinator: NSObject, CLLocationManagerDelegate {
    public enum Status: Equatable, Sendable {
        case idle
        case locating
        case resolved(ResolvedLocation)
        case permissionDenied
        case failed(String)
    }

    public private(set) var status: Status = .idle
    public var onResolved: ((ResolvedLocation) -> Void)?

    private let manager = CLLocationManager()
    private var geocodeRequest: MKReverseGeocodingRequest?
    private var timeoutTask: Task<Void, Never>?

    public override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    public func requestLocation() {
        timeoutTask?.cancel()

        guard CLLocationManager.locationServicesEnabled() else {
            status = .permissionDenied
            return
        }

        let auth = manager.authorizationStatus
        switch auth {
        case .denied, .restricted:
            status = .permissionDenied
            return
        case .notDetermined:
            // No timeout here: the user may take any time to answer the permission prompt.
            // The location request (and its timeout) starts once authorization arrives.
            status = .locating
            manager.requestWhenInUseAuthorization()
        case .authorized, .authorizedAlways:
            status = .locating
            manager.requestLocation()
            startTimeout()
        @unknown default:
            status = .permissionDenied
        }
    }

    private func startTimeout() {
        timeoutTask?.cancel()
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled, let self else { return }
            if case .locating = self.status {
                self.status = .failed("Location request timed out")
            }
        }
    }

    public nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let auth = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self else { return }
            switch auth {
            case .authorized, .authorizedAlways:
                // Also recover from an earlier failure (for example a timeout) once access is granted.
                switch self.status {
                case .locating, .failed, .permissionDenied:
                    self.status = .locating
                    self.manager.requestLocation()
                    self.startTimeout()
                case .idle, .resolved:
                    break
                }
            case .denied, .restricted:
                self.timeoutTask?.cancel()
                self.status = .permissionDenied
            case .notDetermined:
                break
            @unknown default:
                self.timeoutTask?.cancel()
                self.status = .permissionDenied
            }
        }
    }

    public nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.timeoutTask?.cancel()
            await self.reverseGeocode(location)
        }
    }

    public nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let nsError = error as NSError
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.timeoutTask?.cancel()
            if nsError.domain == kCLErrorDomain && nsError.code == CLError.denied.rawValue {
                self.status = .permissionDenied
            } else {
                self.status = .failed(error.localizedDescription)
            }
        }
    }

    private func reverseGeocode(_ location: CLLocation) async {
        let lat = location.coordinate.latitude
        let lon = location.coordinate.longitude

        geocodeRequest?.cancel()
        guard let request = MKReverseGeocodingRequest(location: location) else {
            status = .failed("Unable to create reverse geocoding request")
            return
        }
        geocodeRequest = request

        do {
            let mapItems = try await request.mapItems
            let item = mapItems.first
            let address = item?.addressRepresentations
            let countryCode = (address?.region?.identifier ?? "").uppercased()
            let locality = address?.cityName ?? item?.name

            if countryCode == "IR" {
                let matched = CityCatalog.matchIranianCity(cityName: locality, latitude: lat, longitude: lon)
                let resolved = ResolvedLocation(
                    latitude: lat,
                    longitude: lon,
                    countryCode: "IR",
                    cityNameEn: matched?.nameEn ?? locality ?? "Iran",
                    cityNameFa: matched?.nameFa ?? locality ?? "ایران",
                    matchedIranCity: matched
                )
                status = .resolved(resolved)
                onResolved?(resolved)
            } else if !countryCode.isEmpty {
                let name = locality ?? countryCode
                let resolved = ResolvedLocation(
                    latitude: lat,
                    longitude: lon,
                    countryCode: countryCode,
                    cityNameEn: name,
                    cityNameFa: name,
                    matchedIranCity: nil
                )
                status = .resolved(resolved)
                onResolved?(resolved)
            } else {
                status = .failed("Could not determine country from location")
            }
        } catch {
            // If reverse geocoding fails offline, match inside Iran bounding box if applicable.
            if (24.0...40.0).contains(lat) && (44.0...64.0).contains(lon),
               let matched = CityCatalog.matchIranianCity(cityName: nil, latitude: lat, longitude: lon) {
                let resolved = ResolvedLocation(
                    latitude: lat,
                    longitude: lon,
                    countryCode: "IR",
                    cityNameEn: matched.nameEn,
                    cityNameFa: matched.nameFa,
                    matchedIranCity: matched
                )
                status = .resolved(resolved)
                onResolved?(resolved)
            } else {
                status = .failed(error.localizedDescription)
            }
        }
    }
}
