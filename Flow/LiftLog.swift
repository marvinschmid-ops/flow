import Foundation
import Observation

/// All workouts plus the one in progress, as JSON files on the phone.
@Observable final class LiftLog {
    static let shared = LiftLog()
    private(set) var workouts: [Workout] = []          // newest first
    private(set) var past: [String: Past] = [:]
    private(set) var ranked: [String] = []
    private(set) var problem: String?
    private(set) var templates: [Template] = []
    /// The combined session on Today.
    var plan = SessionPlan.reset { didSet { if plan != oldValue { keep(plan, "plan.json") } } }
    /// Written on every change, so a killed app loses nothing.
    var current: Workout? { didSet { if current != oldValue { keepCurrent() } } }

    private init() {
        show(Self.read("workouts.json") ?? [])
        current = Self.read("current.json")
        templates = Self.read("templates.json") ?? []
        if let p: SessionPlan = Self.read("plan.json") { plan = p }
    }

    /// True when it is safely on disk; otherwise the workout stays open.
    func finish() -> Bool {
        guard let w = current?.finished(), !w.entries.isEmpty else { return false }
        guard store([w] + workouts.filter { $0.id != w.id }) else { return false }
        current = nil
        Task { @MainActor in Backup.shared.changed() }
        return true
    }

    /// Returns how many workouts were in the file.
    func importCSV(_ data: Data) throws -> Int {
        let new = try WorkoutCSV.parse(data), ids = Set(new.map(\.id))
        guard store(new + workouts.filter { !ids.contains($0.id) }) else { throw WorkoutCSV.Failure(errorDescription: problem) }
        Task { @MainActor in Backup.shared.changed() }
        return new.count
    }

    /// Restore: adds what is missing, keeps what is here. Returns how many of each were added.
    func add(_ w: [Workout], _ t: [Template]) throws -> (Int, Int) {
        let have = Set(workouts.map(\.id) + templates.map(\.id)), new = w.filter { !have.contains($0.id) }, plans = t.filter { !have.contains($0.id) }
        guard new.isEmpty || store(workouts + new) else { throw WorkoutCSV.Failure(errorDescription: problem) }
        if !plans.isEmpty { templates += plans; keep(templates, "templates.json") }
        return (new.count, plans.count)
    }

    // MARK: routines

    /// Suggestions disappear once there is an own routine with that name.
    var suggestions: [Template] { Lift.Focus.allCases.filter { f in !templates.contains { $0.name == f.title } }.map { Lift.suggest($0, past) } }

    /// By id; push / pull / legs mean the own routine of that name, else the suggestion. A deleted routine falls back to pull.
    func template(_ ref: String) -> Template {
        if let t = templates.first(where: { $0.id == ref }) { return t }
        let f = Lift.Focus(rawValue: ref) ?? .pull
        return templates.first { $0.name == f.title } ?? Lift.suggest(f, past)
    }

    func save(_ t: Template) {
        if let i = templates.firstIndex(where: { $0.id == t.id }) { templates[i] = t } else { templates.append(t) }
        keep(templates, "templates.json")
        Task { @MainActor in Backup.shared.changed() }
    }

    func delete(_ t: Template) { templates.removeAll { $0.id == t.id }; keep(templates, "templates.json") }

    private func show(_ w: [Workout]) {
        workouts = w.sorted { $0.start > $1.start }
        past = Lift.past(workouts)
        ranked = Lift.ranked(past)
    }

    private func store(_ w: [Workout]) -> Bool {
        do { try Self.write(w, "workouts.json"); problem = nil; show(w); return true }
        catch { problem = "Could not save: \(error.localizedDescription)"; return false }
    }

    private func keepCurrent() {
        if let current { keep(current, "current.json") } else { try? FileManager.default.removeItem(at: Self.url("current.json")) }
    }

    private func keep<T: Encodable>(_ v: T, _ name: String) {
        do { try Self.write(v, name) } catch { problem = "Could not save: \(error.localizedDescription)" }
    }

    private static func url(_ name: String) -> URL { URL.applicationSupportDirectory.appending(path: name) }

    private static func write<T: Encodable>(_ v: T, _ name: String) throws {
        try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try JSONEncoder().encode(v).write(to: url(name), options: .atomic)
    }

    /// An unreadable file is set aside, never overwritten.
    private static func read<T: Decodable>(_ name: String) -> T? {
        guard let d = try? Data(contentsOf: url(name)) else { return nil }
        if let v = try? JSONDecoder().decode(T.self, from: d) { return v }
        try? FileManager.default.moveItem(at: url(name), to: url("\(Int(Date.now.timeIntervalSince1970))-broken-\(name)"))
        return nil
    }
}

/// Clock, rest timer and music while a workout is open. Keeps running when the screen is minimized.
@Observable final class Gym {
    static let shared = Gym()
    private(set) var now = Date.now
    private(set) var restEnd: Date?
    private(set) var track: String?
    @ObservationIgnored private var audio: Audio?
    @ObservationIgnored private var timer: Timer?
    private init() {}

    var rest: Double? { restEnd.map { max($0.timeIntervalSince(now), 0) } }

    func open() {
        guard audio == nil else { return }
        // Without own music the session mixes, so another app's music keeps playing.
        let a = Audio(mixing: Jellyfin.source(.lift) == nil)
        a.start { [weak a] in a?.toggleMusic() }
        a.enter(.lift)
        audio = a
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)   // also while scrolling
        timer = t
        publish()
    }

    func close() {
        timer?.invalidate(); timer = nil
        audio?.stop(); audio = nil
        restEnd = nil; track = nil
    }

    func startRest(_ s: Int) { now = .now; restEnd = s > 0 ? now.addingTimeInterval(Double(s)) : nil; publish() }
    func adjust(_ s: Double) { if let e = restEnd { restEnd = max(e.addingTimeInterval(s), .now); publish() } }
    func skip() { restEnd = nil; publish() }

    private func tick() {
        now = .now
        if let e = restEnd, now >= e { restEnd = nil; audio?.chime(); publish() }
        audio?.update(quiet: false, duck: restEnd != nil)
        if track != audio?.track { track = audio?.track; publish() }
    }

    private func publish() {
        let start = LiftLog.shared.current?.start ?? now
        let r = rest
        audio?.nowPlaying(title: r == nil ? track ?? "Workout" : "Rest", routine: LiftLog.shared.current?.title ?? "Workout",
                          length: r ?? 0, at: r == nil ? now.timeIntervalSince(start) : 0, playing: true)
    }
}
