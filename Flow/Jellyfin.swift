import Foundation
import Security

/// What plays during a mode. nil (nothing chosen) = bundled ambient.
struct Source: Codable, Hashable {
    enum Kind: String, Codable { case playlist, genre, all }
    let kind: Kind, id: String, name: String
}

struct Track { let url: URL, label: String }

/// Minimal Jellyfin client: Quick Connect login, playlists/genres, random tracks.
enum Jellyfin {
    struct Account: Codable { let server: URL, token: String, userId: String, user: String }
    struct Failure: LocalizedError { let status: Int; var errorDescription: String? { "Jellyfin answered with error \(status)." } }

    struct Pending: Decodable { let secret: String, code: String }
    private struct QuickState: Decodable { let authenticated: Bool }
    private struct Login: Decodable { struct User: Decodable { let id: String, name: String }; let accessToken: String, user: User }
    private struct Item: Decodable { let id: String, name: String?, artists: [String]?, collectionType: String? }
    private struct Items: Decodable { let items: [Item] }

    // MARK: account + choices

    static var account: Account? = Keychain.load().flatMap { try? JSONDecoder().decode(Account.self, from: $0) } {
        didSet { Keychain.save(account.flatMap { try? JSONEncoder().encode($0) }) }
    }

    static func source(_ m: Mode) -> Source? {
        guard account != nil else { return nil }
        return UserDefaults.standard.data(forKey: "music.\(m)").flatMap { try? JSONDecoder().decode(Source.self, from: $0) }
    }

    static func setSource(_ s: Source?, for m: Mode) {
        UserDefaults.standard.set(s.flatMap { try? JSONEncoder().encode($0) }, forKey: "music.\(m)")
    }

    // MARK: login

    /// Accepts "host" or "https://host/"; only https, because the token travels in a header.
    static func server(from text: String) -> URL? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.contains("://") { t = "https://" + t }
        while t.hasSuffix("/") { t.removeLast() }
        guard let u = URL(string: t), u.scheme?.lowercased() == "https", let h = u.host, !h.isEmpty else { return nil }
        return u
    }

    static func begin(_ server: URL) async throws -> Pending { try await call(server, "QuickConnect/Initiate", method: "POST") }

    /// Account once the code is approved, nil while waiting.
    static func poll(_ server: URL, _ p: Pending) async throws -> Account? {
        let s: QuickState = try await call(server, "QuickConnect/Connect", ["secret": p.secret])
        guard s.authenticated else { return nil }
        let l: Login = try await call(server, "Users/AuthenticateWithQuickConnect", method: "POST", body: ["Secret": p.secret])
        return Account(server: server, token: l.accessToken, userId: l.user.id, user: l.user.name)
    }

    static func logout() {
        if let a = account { Task { _ = try? await data(a.server, "Sessions/Logout", method: "POST", token: a.token) } }
        account = nil
    }

    // MARK: music

    static func sources() async throws -> [Source] {
        guard let a = account else { return [] }
        let lists = try await items(a, "Items", ["includeItemTypes": "Playlist", "recursive": "true", "sortBy": "SortName"])
        // Music genres are only returned for a music library as parent.
        let lib = try await library(a)
        let genres = lib == nil ? [] : (try? await items(a, "Genres", ["parentId": lib!, "sortBy": "SortName"])) ?? []
        return (lib == nil ? [] : [Source(kind: .all, id: "", name: "All music")])
            + lists.map { Source(kind: .playlist, id: $0.id, name: $0.name ?? "Playlist") }
            + genres.map { Source(kind: .genre, id: $0.id, name: $0.name ?? "Genre") }
    }

    /// The music library, so shuffles never pull in audiobooks. An audiobook library can have the music type too, hence the name first.
    private static func library(_ a: Account) async throws -> String? {
        let m = try await items(a, "UserViews", [:]).filter { $0.collectionType == "music" }
        return (m.first { ["music", "musik"].contains($0.name?.lowercased()) } ?? m.first)?.id
    }

    /// Up to 40 shuffled tracks, about 2 hours.
    static func tracks(_ s: Source) async throws -> [Track] {
        guard let a = account else { return [] }
        let found: [Item]
        if s.kind == .playlist {
            found = try await items(a, "Playlists/\(s.id)/Items", [:]).shuffled()
        } else {
            guard let lib = try await library(a) else { return [] }
            var q = ["parentId": lib, "includeItemTypes": "Audio", "recursive": "true", "sortBy": "Random", "limit": "40"]
            if s.kind == .genre { q["genreIds"] = s.id }
            found = try await items(a, "Items", q)
        }
        return found.prefix(40).map { i in
            // static = original file; iOS plays the library's m4a, flac and mp3 itself.
            Track(url: a.server.appending(path: "Audio/\(i.id)/stream").appending(queryItems: [URLQueryItem(name: "static", value: "true")]),
                  label: [i.name, i.artists?.first].compactMap { $0 }.joined(separator: " · "))
        }
    }

    // MARK: http

    private static func items(_ a: Account, _ path: String, _ q: [String: String]) async throws -> [Item] {
        let r: Items = try await call(a.server, path, q.merging(["userId": a.userId]) { $1 }, token: a.token)
        return r.items
    }

    private static func call<T: Decodable>(_ server: URL, _ path: String, _ q: [String: String] = [:], method: String = "GET",
                                           body: [String: String]? = nil, token: String? = nil) async throws -> T {
        try decode(try await data(server, path, q, method: method, body: body, token: token))
    }

    /// Jellyfin sends PascalCase keys.
    static func decode<T: Decodable>(_ d: Data) throws -> T {
        let dec = JSONDecoder()
        dec.keyDecodingStrategy = .custom { path in
            let k = path.last!.stringValue
            return Key(stringValue: k.prefix(1).lowercased() + k.dropFirst())
        }
        return try dec.decode(T.self, from: d)
    }

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }

    private static let device: String = {
        if let d = UserDefaults.standard.string(forKey: "deviceId") { return d }
        let d = UUID().uuidString
        UserDefaults.standard.set(d, forKey: "deviceId")
        return d
    }()

    private static func data(_ server: URL, _ path: String, _ q: [String: String] = [:], method: String = "GET",
                             body: [String: String]? = nil, token: String? = nil) async throws -> Data {
        var url = server.appending(path: path)
        if !q.isEmpty { url.append(queryItems: q.map { URLQueryItem(name: $0.key, value: $0.value) }) }
        var r = URLRequest(url: url, timeoutInterval: 10)
        r.httpMethod = method
        r.setValue("MediaBrowser Client=\"Flow\", Device=\"iPhone\", DeviceId=\"\(device)\", Version=\"1\""
            + (token.map { ", Token=\"\($0)\"" } ?? ""), forHTTPHeaderField: "Authorization")
        if let body {
            r.httpBody = try JSONEncoder().encode(body)
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (d, resp) = try await URLSession.shared.data(for: r)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard 200..<300 ~= status else { throw Failure(status: status) }
        return d
    }
}

enum Keychain {
    private static let item: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "flow.jellyfin", kSecAttrAccount: "account"]

    static func load() -> Data? {
        var out: CFTypeRef?
        SecItemCopyMatching(item.merging([kSecReturnData: true]) { $1 } as CFDictionary, &out)
        return out as? Data
    }

    static func save(_ d: Data?) {
        SecItemDelete(item as CFDictionary)
        guard let d else { return }
        SecItemAdd(item.merging([kSecValueData: d, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 } as CFDictionary, nil)
    }
}
