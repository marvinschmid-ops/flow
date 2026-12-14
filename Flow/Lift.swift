import Foundation

struct LiftSet: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, CaseIterable {
        case normal, warmup, dropset, failure
        var label: String {
            switch self { case .normal: "Normal set"; case .warmup: "Warm-up"; case .dropset: "Drop set"; case .failure: "To failure" }
        }
    }
    var id = UUID()
    var kind = Kind.normal
    var kg: Double?, reps: Double?, seconds: Double?, km: Double?, rpe: Double?
    var done = false

    var volume: Double { (kg ?? 0) * (reps ?? 0) }
    var isFilled: Bool { reps != nil || seconds != nil || km != nil }

    /// "60 × 8", "× 12", "45 s"
    var summary: String {
        var parts: [String] = []
        if let r = reps { parts.append((kg.map { num($0) + " " } ?? "") + "× " + num(r)) } else if let k = kg { parts.append(num(k) + " kg") }
        if let d = km { parts.append(num(d) + " km") }
        if let s = seconds { parts.append(num(s) + " s") }
        return parts.isEmpty ? "–" : parts.joined(separator: " · ")
    }
}

struct LiftEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var exercise: String
    var note = ""
    var rest = 120            // seconds
    var timed = false         // log seconds instead of reps
    var sets: [LiftSet] = []
}

struct Workout: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var title: String
    var start = Date.now
    var end: Date?
    var entries: [LiftEntry] = []

    var doneSets: [LiftSet] { entries.flatMap(\.sets).filter(\.done) }
    var volume: Double { doneSets.reduce(0) { $0 + $1.volume } }

    /// What gets saved: only ticked sets.
    func finished(at end: Date = .now) -> Workout {
        var w = self
        w.end = end
        w.entries = entries.compactMap { e in var e = e; e.sets.removeAll { !$0.done }; return e.sets.isEmpty ? nil : e }
        return w
    }
}

/// A saved routine: exercises with their sets, no weights (those come from last time).
struct Template: Codable, Identifiable, Equatable {
    struct Item: Codable, Identifiable, Equatable {
        var id = UUID()
        var exercise: String, kinds: [LiftSet.Kind], rest = 120, timed = false

        init(_ e: LiftEntry) { exercise = e.exercise; kinds = e.sets.map(\.kind); rest = e.rest; timed = e.timed }
    }
    var id = UUID().uuidString
    var name: String
    var entries: [Item]

    var sets: Int { entries.reduce(0) { $0 + $1.kinds.count } }
    var minutes: Int { max(Int((Double(sets) * 1.5).rounded()), 1) }     // ponytail: 90 s per set incl. rest; use the real history if it's off
    var isValid: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && !entries.isEmpty }

    var workout: Workout {
        Workout(title: name, entries: entries.map { i in
            LiftEntry(exercise: i.exercise, rest: i.rest, timed: i.timed, sets: i.kinds.map { LiftSet(kind: $0) })
        })
    }
}

extension Template {
    init(_ w: Workout) { self.init(name: w.title, entries: w.entries.map(Item.init)) }
}

/// What the history says about one exercise.
struct Past: Equatable { var workouts = 0, last = Date.distantPast, sets: [LiftSet] = [], note = "" }

enum Lift {
    static func past(_ workouts: [Workout]) -> [String: Past] {
        var out: [String: Past] = [:]
        for w in workouts {
            for (name, entries) in Dictionary(grouping: w.entries, by: \.exercise) {
                var p = out[name] ?? Past()
                p.workouts += 1
                if w.start > p.last { p.last = w.start; p.sets = entries.flatMap(\.sets); p.note = entries.first { !$0.note.isEmpty }?.note ?? "" }
                out[name] = p
            }
        }
        return out
    }

    /// Used exercises: most workouts first, then most recent.
    static func ranked(_ past: [String: Past]) -> [String] {
        past.sorted { ($0.value.workouts, $0.value.last, $1.key) > ($1.value.workouts, $1.value.last, $0.key) }.map(\.key)
    }

    /// Catalog exercises that are not in the history yet.
    static func others(_ past: [String: Past]) -> [String] {
        let used = Set(past.keys.map { $0.lowercased() })
        return catalog.filter { !used.contains($0.lowercased()) }
    }

    /// New entry shaped like last time: same number and kind of sets.
    static func entry(_ name: String, _ past: [String: Past], sets: Int? = nil) -> LiftEntry {
        let last = past[name]?.sets ?? []
        let n = sets ?? min(max(last.count, last.isEmpty ? 3 : 1), 10)
        return LiftEntry(exercise: name, timed: !last.isEmpty && last.allSatisfy { $0.reps == nil && $0.seconds != nil },
                         sets: (0..<n).map { LiftSet(kind: $0 < last.count ? last[$0].kind : .normal) })
    }

    /// Push, pull or legs, read from the name. nil = none of them (core, cardio, unknown).
    enum Focus: String, CaseIterable {
        case push, pull, legs
        var title: String { rawValue.capitalized + " day" }
        fileprivate var defaults: [String] {
            switch self {
            case .push: ["Bench Press (Barbell)", "Overhead Press (Barbell)", "Incline Bench Press (Dumbbell)", "Triceps Pushdown"]
            case .pull: ["Pull Up", "Bent Over Row (Barbell)", "Lat Pulldown (Cable)", "Bicep Curl (Dumbbell)"]
            case .legs: ["Squat (Barbell)", "Romanian Deadlift (Barbell)", "Leg Press (Machine)", "Standing Calf Raise"]
            }
        }
    }

    static func focus(_ name: String) -> Focus? {
        let n = name.lowercased()
        func has(_ w: String...) -> Bool { w.contains { n.contains($0) } }
        if has("wrist") { return nil }
        // legs before pull ("leg curl"), pull before push ("reverse fly")
        if has("squat", "leg press", "leg curl", "leg extension", "lunge", "deadlift", "hip thrust", "calf", "glute", "hip abduction", "hip adduction", "good morning", "step up") { return .legs }
        if n.split(whereSeparator: { !$0.isLetter }).contains("row") { return .pull }
        if has("pulldown", "pull up", "pull-up", "pullup", "chin up", "chin-up", "curl", "face pull", "rear delt", "reverse fly") { return .pull }
        if has("bench press", "chest press", "chest fly", "chest dip", "cable fly", "push up", "push-up", "triceps", "skullcrusher", "overhead press", "shoulder press",
               "arnold press", "lateral raise", "front raise") { return .push }
        return nil
    }

    /// 4 exercises, 13 sets: the most used ones of that kind, filled up from defaults.
    static func suggest(_ f: Focus, _ past: [String: Past]) -> Template {
        var names = Array(ranked(past).filter { focus($0) == f }.prefix(4))
        for d in f.defaults where names.count < 4 && !names.contains(d) { names.append(d) }
        return Template(id: f.rawValue, name: f.title, entries: names.enumerated().map { Template.Item(entry($1, past, sets: $0 == 0 ? 4 : 3)) })
    }

    /// Every typed word must appear, in any order.
    static func matches(_ name: String, _ search: String) -> Bool {
        search.split(separator: " ").allSatisfy { name.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    // MARK: progress

    enum Metric: String, CaseIterable {
        case weight = "Heaviest set", oneRep = "Est. 1RM", reps = "Most reps", volume = "Session volume", hold = "Longest time", distance = "Distance"
        var unit: String {
            switch self { case .weight, .oneRep, .volume: "kg"; case .reps: "reps"; case .hold: "s"; case .distance: "km" }
        }
    }

    /// One session of one exercise. Numbers come from working sets only.
    struct Progress: Identifiable {
        let id: String, title: String, date: Date, sets: [LiftSet]
        var work: [LiftSet] { sets.filter { $0.kind != .warmup } }
        /// Heaviest, then most reps.
        var top: LiftSet { work.max { ($0.kg ?? 0, $0.reps ?? 0) < ($1.kg ?? 0, $1.reps ?? 0) } ?? sets[0] }

        /// nil = this session says nothing about the metric.
        func value(_ m: Metric) -> Double? {
            let v: Double? = switch m {
            case .weight: work.compactMap(\.kg).max()
            case .oneRep: work.compactMap(Lift.oneRep).max()
            case .reps: work.compactMap(\.reps).max()
            case .volume: work.reduce(0) { $0 + $1.volume }
            case .hold: work.compactMap(\.seconds).max()
            case .distance: work.compactMap(\.km).max()
            }
            return v.flatMap { $0 > 0 ? $0 : nil }
        }
    }

    /// Epley; only up to 12 reps, above that it is a guess.
    static func oneRep(_ s: LiftSet) -> Double? {
        guard let k = s.kg, let r = s.reps, k > 0, r >= 1, r <= 12 else { return nil }
        return r == 1 ? k : k * (1 + r / 30)
    }

    /// Oldest first.
    static func progress(_ name: String, _ workouts: [Workout]) -> [Progress] {
        workouts.compactMap { w in
            let s = w.entries.filter { $0.exercise == name }.flatMap(\.sets)
            return s.isEmpty ? nil : Progress(id: w.id, title: w.title, date: w.start, sets: s)
        }.sorted { $0.date < $1.date }
    }

    static func metrics(_ p: [Progress]) -> [Metric] { Metric.allCases.filter { m in p.contains { $0.value(m) != nil } } }

    /// Best session; the first one that reached it.
    static func record(_ p: [Progress], _ m: Metric) -> Progress? {
        if m == .weight { return p.filter { $0.value(m) != nil }.max { ($0.top.kg ?? 0, $0.top.reps ?? 0, $1.date) < ($1.top.kg ?? 0, $1.top.reps ?? 0, $0.date) } }
        return p.filter { $0.value(m) != nil }.max { ($0.value(m)!, $1.date) < ($1.value(m)!, $0.date) }
    }

    static let catalog = [
        "Ab Wheel", "Arnold Press (Dumbbell)", "Back Extension (Hyperextension)", "Bench Press (Barbell)", "Bench Press (Dumbbell)",
        "Bent Over Row (Barbell)", "Bicep Curl (Barbell)", "Bicep Curl (Dumbbell)", "Bulgarian Split Squat", "Cable Crunch", "Cable Fly Crossovers",
        "Chest Dip", "Chin Up", "Crunch", "Deadlift (Barbell)", "Deadlift (Trap Bar)", "Dumbbell Row", "Face Pull", "Front Squat", "Glute Bridge",
        "Goblet Squat", "Good Morning (Barbell)", "Hack Squat (Machine)", "Hammer Curl (Dumbbell)", "Hanging Leg Raise", "Hip Abduction (Machine)",
        "Hip Thrust (Barbell)", "Incline Bench Press (Dumbbell)", "Inverted Row", "Kettlebell Swing", "Lat Pulldown (Cable)", "Lateral Raise (Dumbbell)",
        "Leg Extension (Machine)", "Leg Press (Machine)", "Lunge (Dumbbell)", "Lying Leg Curl (Machine)", "Overhead Press (Barbell)", "Pistol Squat",
        "Plank", "Preacher Curl (Barbell)", "Pull Up", "Push Up", "Romanian Deadlift (Barbell)", "Romanian Deadlift (Dumbbell)", "Seated Calf Raise",
        "Seated Leg Curl (Machine)", "Shrug (Dumbbell)", "Side Plank", "Squat (Barbell)", "Standing Calf Raise", "Step Up", "Straight Arm Lat Pulldown (Cable)",
        "T Bar Row", "Triceps Dip", "Triceps Pushdown", "Upright Row (Barbell)", "Walking Lunge", "Wrist Curl (Dumbbell)",
    ]
}

/// Workout CSV as exported by Hevy: one row per set.
enum WorkoutCSV {
    struct Failure: LocalizedError { let errorDescription: String? }

    /// Ids come from the start time, so importing the same file again replaces instead of doubling.
    static func parse(_ data: Data) throws -> [Workout] {
        let rows = table(data)
        guard let head = rows.first else { throw Failure(errorDescription: "The file is empty.") }
        let col = Dictionary(head.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        for need in ["title", "start_time", "exercise_title", "set_index", "weight_kg", "reps"] where col[need] == nil {
            throw Failure(errorDescription: "This is not a workout export: the column \(need) is missing.")
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "d MMM yyyy, HH:mm"
        var out: [String: Workout] = [:]
        for (line, r) in rows.enumerated().dropFirst() {
            func s(_ c: String) -> String { col[c].flatMap { $0 < r.count ? r[$0] : nil } ?? "" }
            func n(_ c: String) -> Double? { Double(s(c)).flatMap { $0.isFinite ? $0 : nil } }
            let id = "csv-" + s("start_time")
            if out[id] == nil {
                guard let start = f.date(from: s("start_time")) else { throw Failure(errorDescription: "Row \(line + 1) has no readable start time.") }
                out[id] = Workout(id: id, title: s("title"), start: start, end: f.date(from: s("end_time")))
            }
            let set = LiftSet(kind: .init(rawValue: s("set_type")) ?? .normal, kg: n("weight_kg"), reps: n("reps"), seconds: n("duration_seconds"),
                              km: n("distance_km"), rpe: n("rpe"), done: true)
            if out[id]!.entries.last?.exercise != s("exercise_title") || n("set_index") == 0 {
                out[id]!.entries.append(LiftEntry(exercise: s("exercise_title"), note: s("exercise_notes"), timed: set.reps == nil && set.seconds != nil))
            }
            out[id]!.entries[out[id]!.entries.count - 1].sets.append(set)
        }
        return out.values.sorted { $0.start > $1.start }
    }

    /// Quoted fields may hold commas, line breaks and doubled quotes. Works on bytes: Swift sees CRLF as one Character.
    static func table(_ data: Data) -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], field: [UInt8] = [], quoted = false
        let b = [UInt8](data.starts(with: [0xEF, 0xBB, 0xBF]) ? data.dropFirst(3) : data)
        func endField() { row.append(String(decoding: field, as: UTF8.self)); field = [] }
        func endRow() { endField(); if row != [""] { rows.append(row) }; row = [] }
        var i = 0
        while i < b.count {
            let c = b[i]
            if quoted {
                if c == 0x22 { if i + 1 < b.count, b[i + 1] == 0x22 { field.append(c); i += 1 } else { quoted = false } } else { field.append(c) }
            } else if c == 0x22 { quoted = true } else if c == 0x2C { endField() } else if c == 0x0A { endRow() } else if c != 0x0D { field.append(c) }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty { endRow() }
        return rows
    }
}

/// 12.5 → "12.5", 60.0 → "60"
func num(_ d: Double) -> String { d.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "en_US_POSIX"))) }
/// Accepts a decimal comma; nothing negative.
func parseNum(_ s: String) -> Double? { Double(s.replacingOccurrences(of: ",", with: ".")).flatMap { $0.isFinite && $0 >= 0 ? $0 : nil } }
