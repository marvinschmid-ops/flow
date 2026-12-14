import Foundation
import Observation

/// Copies all workouts and routines to the home server (study API, /api/flow). The server knows the user from Tailscale, so there is no password.
/// It merges by workout id and never deletes.
@Observable final class Backup {
    static let shared = Backup()
    private(set) var status = ""
    private(set) var failed = false
    private(set) var busy = false
    private struct Payload: Codable { var workouts: [Workout], routines: [Template]? }
    private struct Reply: Decodable { let ok: Bool, count: Int }

    var address: String { didSet { UserDefaults.standard.set(address, forKey: "backup.server") } }
    /// Set when there is something the server does not have yet; survives a restart.
    private var pending: Bool {
        get { UserDefaults.standard.object(forKey: "backup.pending") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "backup.pending") }
    }

    private init() {
        address = UserDefaults.standard.string(forKey: "backup.server") ?? ""
        if let d = UserDefaults.standard.object(forKey: "backup.last") as? Date { status = Self.done(d) }
    }

    private static func done(_ d: Date) -> String { "Last backup: \(d.formatted(date: .abbreviated, time: .shortened))." }

    /// Both services sit in the same tailnet: media.<net>.ts.net → study.<net>.ts.net
    static func guess(from jellyfin: URL?) -> String? {
        guard let h = jellyfin?.host, h.hasSuffix(".ts.net"), let dot = h.firstIndex(of: ".") else { return nil }
        return "https://study" + h[dot...]
    }

    private var endpoint: URL? {
        if address.isEmpty, let g = Self.guess(from: Jellyfin.account?.server) { address = g }
        return Jellyfin.server(from: address)?.appending(path: "api/flow")
    }

    /// After a workout, an import or a changed routine.
    @MainActor func changed() { pending = true; Task { await run() } }

    /// When the app comes to the front: catches up on what failed earlier.
    @MainActor func catchUp() async { if pending { await run() } }

    @MainActor func run() async {
        guard !busy, let url = endpoint, !(LiftLog.shared.workouts.isEmpty && LiftLog.shared.templates.isEmpty) else { return }
        busy = true
        defer { busy = false }
        repeat {
            pending = false   // a workout finished during the upload sets it again
            do {
                let all = LiftLog.shared.workouts
                var r = URLRequest(url: url, timeoutInterval: 60)
                r.httpMethod = "POST"
                r.setValue("application/json", forHTTPHeaderField: "Content-Type")
                r.httpBody = try JSONEncoder().encode(Payload(workouts: all, routines: LiftLog.shared.templates))
                let reply = try JSONDecoder().decode(Reply.self, from: try await send(r))
                guard reply.ok, reply.count >= all.count else { throw URLError(.badServerResponse) }
                UserDefaults.standard.set(Date.now, forKey: "backup.last")
                status = Self.done(.now); failed = false
            } catch {
                pending = true; failed = true
                status = "Backup failed: \(error.localizedDescription) Flow tries again the next time you open it."
                return
            }
        } while pending
    }

    @MainActor func restore() async {
        guard !busy, let url = endpoint else { return }
        busy = true
        defer { busy = false }
        do {
            let p = try JSONDecoder().decode(Payload.self, from: try await send(URLRequest(url: url, timeoutInterval: 60)))
            let (added, routines) = try LiftLog.shared.add(p.workouts, p.routines ?? [])
            status = added + routines == 0 ? "Nothing to restore: everything on the server is already here." : "Restored \(added) workouts and \(routines) routines."
            failed = false
        } catch { failed = true; status = "Restore failed: \(error.localizedDescription)" }
    }

    private func send(_ r: URLRequest) async throws -> Data {
        let (d, resp) = try await URLSession.shared.data(for: r)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw WorkoutCSV.Failure(errorDescription: "the server answered with error \(code).") }
        return d
    }
}
