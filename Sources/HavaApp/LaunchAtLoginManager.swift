import Foundation
import ServiceManagement

enum LaunchAtLoginManager {
    private static let launchAgentLabel = "ir.hava.app"

    private static var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
            .appendingPathComponent("\(launchAgentLabel).plist", isDirectory: false)
    }

    static func isEnabled() -> Bool {
        if SMAppService.mainApp.status == .enabled {
            return true
        }
        return FileManager.default.fileExists(atPath: launchAgentURL.path)
    }

    static func setEnabled(_ enabled: Bool) {
        if enabled {
            do {
                try SMAppService.mainApp.register()
                if SMAppService.mainApp.status == .enabled {
                    removeLaunchAgentPlist()
                    return
                }
            } catch {
                // Ad-hoc signed bundles outside Xcode often reject SMAppService; fall back to LaunchAgent plist.
            }
            writeLaunchAgentPlist()
        } else {
            try? SMAppService.mainApp.unregister()
            removeLaunchAgentPlist()
        }
    }

    private static func writeLaunchAgentPlist() {
        let dir = launchAgentURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let executablePath = Bundle.main.executablePath
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Applications/Hava.app/Contents/MacOS/Hava")
                .path

        let plist: [String: Any] = [
            "Label": launchAgentLabel,
            "ProgramArguments": [executablePath],
            "RunAtLoad": true,
            "KeepAlive": false
        ]
        if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
            try? data.write(to: launchAgentURL, options: .atomic)
        }
    }

    private static func removeLaunchAgentPlist() {
        try? FileManager.default.removeItem(at: launchAgentURL)
    }
}
