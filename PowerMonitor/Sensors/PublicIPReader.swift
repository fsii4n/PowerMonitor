import Foundation

// Split-tunnel proxies send mainland and overseas traffic out through different exits,
// so the WAN address is asked of a domestic service and an overseas one separately.
enum PublicIPRoute: CaseIterable {
    case domestic
    case overseas

    fileprivate var endpoints: [URL] {
        switch self {
            case .domestic:
                return [
                    URL(string: "https://ipv4.ddnspod.com")!,
                    URL(string: "https://myip.ipip.net/s")!,
                    URL(string: "https://ip.3322.net")!
                ]
            case .overseas:
                return [
                    URL(string: "https://api.ipify.org")!,
                    URL(string: "https://ipv4.icanhazip.com")!,
                    URL(string: "https://v4.ident.me")!
                ]
        }
    }
}

// Each route asks its plain-text IPv4 echo services in turn; the first one that
// returns a parseable address wins.
final class PublicIPReader {
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 4
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    func fetch(route: PublicIPRoute, completion: @escaping (String?) -> Void) {
        fetch(from: route.endpoints[...], completion: completion)
    }

    private func fetch(from remaining: ArraySlice<URL>, completion: @escaping (String?) -> Void) {
        guard let url = remaining.first else {
            completion(nil)
            return
        }

        session.dataTask(with: url) { [weak self] data, response, _ in
            if let data,
               (response as? HTTPURLResponse)?.statusCode == 200,
               let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               Self.isIPv4Address(text) {
                completion(text)
                return
            }
            self?.fetch(from: remaining.dropFirst(), completion: completion)
        }.resume()
    }

    private static func isIPv4Address(_ text: String) -> Bool {
        var address = in_addr()
        return inet_pton(AF_INET, text, &address) == 1
    }
}
