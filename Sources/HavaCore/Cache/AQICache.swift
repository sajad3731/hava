import Foundation

public actor AQICache {
    private struct CacheEnvelope: Codable {
        var entries: [String: AQIReading]
    }

    private let fileURL: URL
    private var entries: [String: AQIReading] = [:]
    private var loaded = false

    public init(directoryURL: URL? = nil) {
        let baseDir: URL
        if let directoryURL {
            baseDir = directoryURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
            baseDir = appSupport.appendingPathComponent("Hava", isDirectory: true)
        }
        self.fileURL = baseDir.appendingPathComponent("aqi-cache.json", isDirectory: false)
    }

    public func reading(for key: String) -> AQIReading? {
        loadIfNeeded()
        return entries[key]
    }

    public func save(_ reading: AQIReading, for key: String) {
        loadIfNeeded()
        entries[key] = reading
        persist()
    }

    public func clear() {
        entries = [:]
        loaded = true
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode(CacheEnvelope.self, from: data) {
            entries = decoded.entries
        }
    }

    private func persist() {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(CacheEnvelope(entries: entries)) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
