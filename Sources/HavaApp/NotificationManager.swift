import Foundation
import HavaCore
import UserNotifications

@MainActor
final class NotificationManager {
    private let defaults = UserDefaults.standard
    private let minimumInterval: TimeInterval = 2 * 3600

    private enum Keys {
        static let wasUnhealthy = "hava.notify.wasUnhealthy"
        static let lastSentAt = "hava.notify.lastSentAt"
    }

    private var wasUnhealthy: Bool {
        get { defaults.bool(forKey: Keys.wasUnhealthy) }
        set { defaults.set(newValue, forKey: Keys.wasUnhealthy) }
    }

    private var lastSentAt: Date? {
        get { defaults.object(forKey: Keys.lastSentAt) as? Date }
        set { defaults.set(newValue, forKey: Keys.lastSentAt) }
    }

    func requestPermissionIfNeeded() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func handleReading(_ reading: AQIReading, enabled: Bool, language: AppLanguage) {
        guard enabled, Bundle.main.bundleIdentifier != nil else { return }

        let isUnhealthyNow = reading.band >= .unhealthy
        let isImprovedNow = reading.band <= .moderate
        let now = Date()

        // While rate-limited, keep the last notified state untouched so a crossing that
        // happens inside the window still fires once the window has passed.
        if let lastSentAt, now.timeIntervalSince(lastSentAt) < minimumInterval {
            return
        }

        if isUnhealthyNow && !wasUnhealthy {
            wasUnhealthy = true
            lastSentAt = now
            postAlert(reading: reading, unhealthy: true, language: language)
        } else if isImprovedNow && wasUnhealthy {
            wasUnhealthy = false
            lastSentAt = now
            postAlert(reading: reading, unhealthy: false, language: language)
        }
    }

    private func postAlert(reading: AQIReading, unhealthy: Bool, language: AppLanguage) {
        let city = HavaFormatter.cityName(for: reading, language: language)
        let aqiStr = HavaFormatter.integer(reading.nowAQI, language: language)
        let bandStr = HavaFormatter.bandName(for: reading, language: language)

        let titleKey = unhealthy ? "notify.unhealthy_title" : "notify.improved_title"
        let bodyKey = unhealthy ? "notify.unhealthy_body" : "notify.improved_body"

        let content = UNMutableNotificationContent()
        content.title = HavaStrings.format(titleKey, language: language, city)
        content.body = HavaStrings.format(bodyKey, language: language, aqiStr, bandStr)
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "ir.hava.aqi.\(unhealthy ? "alert" : "improved").\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
