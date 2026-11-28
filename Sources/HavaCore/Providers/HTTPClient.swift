import Foundation

public struct HTTPClient: Sendable {
    private let session: URLSession

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 15
            config.timeoutIntervalForResource = 25
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            config.httpCookieAcceptPolicy = .never
            self.session = URLSession(configuration: config)
        }
    }

    public func data(for urlRequest: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            try Task.checkCancellation()
            let (data, response) = try await session.data(for: urlRequest)
            guard let http = response as? HTTPURLResponse else {
                throw ProviderError.parsingFailed("Non-HTTP response")
            }
            if http.statusCode == 401 {
                throw ProviderError.unauthorized
            }
            guard (200...299).contains(http.statusCode) else {
                throw ProviderError.httpStatus(http.statusCode)
            }
            return (data, http)
        } catch is CancellationError {
            throw ProviderError.cancelled
        } catch let err as ProviderError {
            throw err
        } catch let urlErr as URLError {
            switch urlErr.code {
            case .cancelled:
                throw ProviderError.cancelled
            case .timedOut:
                throw ProviderError.timeout
            default:
                throw ProviderError.networkUnavailable
            }
        } catch {
            throw ProviderError.networkUnavailable
        }
    }

    public func get(url: URL, headers: [String: String] = [:]) async throws -> Data {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("Hava/1.0 (macOS)", forHTTPHeaderField: "User-Agent")
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }
        let (data, _) = try await data(for: req)
        return data
    }

    public func postJSON(url: URL, body: Data, headers: [String: String] = [:]) async throws -> Data {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpBody = body
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("Hava/1.0 (macOS)", forHTTPHeaderField: "User-Agent")
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }
        let (data, _) = try await data(for: req)
        return data
    }

    public func postForm(url: URL, formBody: String, headers: [String: String] = [:]) async throws -> Data {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpBody = Data(formBody.utf8)
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("Hava/1.0 (macOS)", forHTTPHeaderField: "User-Agent")
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }
        let (data, _) = try await data(for: req)
        return data
    }
}
