import SwiftUI

/// Workout in progress. Everything reads and writes LiftLog.current by id, so removed rows can't be addressed by a stale index.
struct GymView: View {
    /// Called when the workout was saved, not when it was minimized or discarded.
    var finished: () -> Void = {}
    private let log = LiftLog.shared
    @State private var adding = false
    @State private var finishing = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 14) {
                    if let p = log.problem { Text(p).font(.footnote).foregroundStyle(Color.alert) }
                    ForEach(log.current?.entries ?? []) { e in
                        EntryCard(entry: bind(e), past: log.past[e.exercise]) { change(e, $0) }
                    }
                    Button { adding = true } label: { WideLabel("+ Add exercise") }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.immediately)
            .safeAreaInset(edge: .bottom) { RestBar() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(Color.ink).background(Color.ground)
        .onAppear { Gym.shared.open() }
        .fullScreenCover(isPresented: $adding) { ExercisePicker { names in
            log.current?.entries += names.map { Lift.entry($0, log.past) }
        } }
        .confirmationDialog("Finish workout?", isPresented: $finishing, titleVisibility: .visible) {
            if done > 0 {
                Button("Save workout") { save() }
                Button("Save workout and make it a routine") { save(routine: true) }
            }
            Button("Discard workout", role: .destructive) { log.current = nil; leave() }
            Button("Keep going", role: .cancel) {}
        } message: { Text(open > 0 ? "\(done) sets done. \(open) sets without a tick are not saved." : "\(done) sets done.") }
    }

    private var done: Int { log.current?.doneSets.count ?? 0 }
    private var open: Int { (log.current?.entries.flatMap(\.sets).count ?? 0) - done }

    private func save(routine: Bool = false) {
        let t = log.current.map { Template($0.finished()) }
        guard log.finish() else { return }
        if routine, let t { log.save(t) }
        finished()
        leave()
    }

    private func leave() { Gym.shared.close(); dismiss() }

    private var header: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                RoundButton(icon: "chevron.down", size: 44, fg: .ink, bg: .ground, label: "Minimize workout") { dismiss() }
                Text(log.current?.title ?? "").font(.system(size: 20, weight: .bold))
                Spacer()
                Button { finishing = true } label: {
                    Text("Finish").font(.system(size: 15, weight: .semibold)).padding(.horizontal, 18).frame(height: 44)
                        .foregroundStyle(.white).background(Mode.lift.deep, in: Capsule())
                }
            }
            HStack {
                WorkoutClock(start: log.current?.start ?? .now)
                Stat("Volume", "\(num((log.current?.volume ?? 0).rounded())) kg")
                Stat("Sets", "\(done)")
            }
            TrackLine()
        }
        .padding(16).background(Color.card)
    }

    private func bind(_ e: LiftEntry) -> Binding<LiftEntry> {
        Binding(get: { log.current?.entries.first { $0.id == e.id } ?? e },
                set: { v in if let i = log.current?.entries.firstIndex(where: { $0.id == e.id }) { log.current?.entries[i] = v } })
    }

    private func change(_ e: LiftEntry, _ a: EntryCard.Action) {
        guard let i = log.current?.entries.firstIndex(where: { $0.id == e.id }) else { return }
        switch a {
        case .remove: log.current?.entries.remove(at: i)
        case .up: if i > 0 { log.current?.entries.swapAt(i, i - 1) }
        }
    }
}

// Small views that follow the 4 Hz clock, so the cards don't redraw while typing.
private struct WorkoutClock: View {
    let start: Date
    var body: some View { Stat("Duration", clockText(Gym.shared.now.timeIntervalSince(start)), tint: Mode.lift.deep) }
}

private struct TrackLine: View {
    var body: some View {
        if let t = Gym.shared.track { Text("♪ \(t)").font(.footnote).lineLimit(1).foregroundStyle(Color.muted).frame(maxWidth: .infinity, alignment: .leading) }
    }
}

private struct RestBar: View {
    var body: some View {
        let g = Gym.shared
        if let r = g.rest {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(g.track == nil ? "Rest" : "Rest · music lowered").font(.system(size: 14, weight: .semibold))
                    Text(clockText(r.rounded(.up))).font(.system(size: 26, weight: .bold)).monospacedDigit()
                }
                Spacer()
                pill("−15", "15 seconds less") { g.adjust(-15) }
                pill("+15", "15 seconds more") { g.adjust(15) }
                pill("Skip", "Skip rest", strong: true) { g.skip() }
            }
            .foregroundStyle(Mode.lift.deep).padding(.horizontal, 14).padding(.vertical, 12)
            .background(Mode.lift.tint, in: RoundedRectangle(cornerRadius: 18)).padding(.horizontal, 16).padding(.bottom, 8)
        }
    }

    private func pill(_ t: String, _ label: String, strong: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(t).font(.system(size: 14, weight: .semibold)).frame(minWidth: 50, minHeight: 44)
                .foregroundStyle(strong ? .white : Mode.lift.deep).background(strong ? Mode.lift.deep : .white, in: Capsule())
        }
        .accessibilityLabel(label)
    }
}

private struct Stat: View {
    let name: String, value: String, tint: Color
    init(_ n: String, _ v: String, tint: Color = .ink) { name = n; value = v; self.tint = tint }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.system(size: 14)).foregroundStyle(Color.muted)
            Text(value).font(.system(size: 17, weight: .bold)).monospacedDigit().foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct WideLabel: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text).font(.system(size: 16, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(.white).background(Color.ink, in: Capsule())
    }
}

struct EntryCard: View {
    enum Action { case remove, up }
    @Binding var entry: LiftEntry
    let past: Past?
    let act: (Action) -> Void
    private let soft = Color(hex: 0xF1EDE6)
    @State private var progress = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { progress = true } label: {
                    HStack(spacing: 6) {
                        Text(entry.exercise).font(.system(size: 17, weight: .bold)).multilineTextAlignment(.leading)
                        Image(systemName: "chart.line.uptrend.xyaxis").font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(Mode.lift.deep).frame(minHeight: 44)
                }
                .accessibilityHint("Shows progress and records")
                .fullScreenCover(isPresented: $progress) {
                    NavigationStack {
                        ExerciseView(name: entry.exercise)
                            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { progress = false } } }
                    }
                }
                Spacer()
                Menu {
                    Button(entry.timed ? "Log reps" : "Log seconds", systemImage: "stopwatch") { entry.timed.toggle() }
                    Button("Move up", systemImage: "arrow.up") { act(.up) }
                    Button("Remove exercise", systemImage: "trash", role: .destructive) { act(.remove) }
                } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                .foregroundStyle(Color.muted).accessibilityLabel("Exercise options")
            }
            HStack(spacing: 8) {
                Menu {
                    Picker("Rest", selection: $entry.rest) {
                        RestOptions(including: entry.rest)
                    }
                } label: {
                    Text(entry.rest == 0 ? "No rest" : "Rest \(clockText(Double(entry.rest)))").font(.system(size: 14, weight: .semibold))
                        .padding(.horizontal, 12).frame(height: 36).background(soft, in: Capsule())
                }
                TextField("Note", text: $entry.note,
                          prompt: Text(past.map(\.note).flatMap { $0.isEmpty ? nil : "Last time: \($0)" } ?? "Add note").foregroundColor(.muted))
                    .font(.system(size: 14))
            }
            HStack(spacing: 6) {
                Text("Set").frame(width: 36)
                Text("Previous").frame(maxWidth: .infinity, alignment: .leading)
                Text("kg").frame(width: 56)
                Text(entry.timed ? "Sec" : "Reps").frame(width: 56)
                Text("RPE").frame(width: 44)
                Text("Done").frame(width: 40)
            }
            .font(.system(size: 12, weight: .semibold)).lineLimit(1).foregroundStyle(Color.muted)
            ForEach(Array(entry.sets.enumerated()), id: \.element.id) { i, s in row(i, s) }
            Button { entry.sets.append(LiftSet()) } label: {
                Text("+ Add set").font(.system(size: 14, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 44)
                    .background(soft, in: RoundedRectangle(cornerRadius: 14))
            }
        }
        .padding(14).background(Color.card, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.line))
    }

    /// Grey values: same set last time, else the set above.
    private func hint(_ i: Int) -> LiftSet? {
        if let p = past?.sets, i < p.count { return p[i] }
        return i > 0 && i <= entry.sets.count ? entry.sets[i - 1] : nil
    }

    private func row(_ i: Int, _ s: LiftSet) -> some View {
        let b = bind(s), h = hint(i), mark = badge(i)   // computed now: a later redraw of the menu may outlive the row
        return HStack(spacing: 6) {
            Menu {
                Picker("Kind", selection: b.kind) { ForEach(LiftSet.Kind.allCases, id: \.self) { Text($0.label).tag($0) } }
                Button("Delete set", systemImage: "trash", role: .destructive) { entry.sets.removeAll { $0.id == s.id } }
            } label: {
                let c = colors(s.kind)
                Text(mark).font(.system(size: 15, weight: .bold)).frame(width: 36, height: 36)
                    .foregroundStyle(c.0).background(c.1, in: RoundedRectangle(cornerRadius: 10))
            }
            .accessibilityLabel("Set \(i + 1), \(s.kind.label)")
            Text(past.flatMap { i < $0.sets.count ? $0.sets[i].summary : nil } ?? "–").font(.system(size: 14)).foregroundStyle(Color.muted)
                .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading)
            NumField(value: b.kg, hint: h?.kg, width: 56, done: s.done, label: "Kilograms")
            NumField(value: entry.timed ? b.seconds : b.reps, hint: entry.timed ? h?.seconds : h?.reps, width: 56, done: s.done, label: entry.timed ? "Seconds" : "Reps")
            NumField(value: b.rpe, hint: nil, width: 44, done: s.done, label: "RPE")
            Button { tick(i) } label: {
                Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).frame(width: 40, height: 36)
                    .foregroundStyle(s.done ? .white : Color.muted).background(s.done ? Mode.lift.deep : soft, in: RoundedRectangle(cornerRadius: 10))
            }
            .accessibilityLabel(s.done ? "Set done" : "Mark set done")
        }
    }

    private func bind(_ s: LiftSet) -> Binding<LiftSet> {
        Binding(get: { entry.sets.first { $0.id == s.id } ?? s },
                set: { v in if let i = entry.sets.firstIndex(where: { $0.id == s.id }) { entry.sets[i] = v } })
    }

    /// Empty fields take the grey values. A set with nothing in it can't be ticked.
    private func tick(_ i: Int) {
        guard i < entry.sets.count else { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        var s = entry.sets[i]
        if s.done { entry.sets[i].done = false; return }
        let h = hint(i)
        if s.kg == nil { s.kg = h?.kg }
        if entry.timed { s.reps = nil; s.seconds = s.seconds ?? h?.seconds } else { s.seconds = nil; s.reps = s.reps ?? h?.reps }
        guard s.isFilled else { return }
        s.done = true
        entry.sets[i] = s
        let dropNext = i + 1 < entry.sets.count && entry.sets[i + 1].kind == .dropset
        if entry.rest > 0, !dropNext { Gym.shared.startRest(entry.rest) }
    }

    private func badge(_ i: Int) -> String {
        switch entry.sets[i].kind {
        case .warmup: "W"
        case .dropset: "D"
        case .failure: "F"
        case .normal: "\(entry.sets[...i].filter { $0.kind == .normal }.count)"
        }
    }

    private func colors(_ k: LiftSet.Kind) -> (Color, Color) {
        switch k {
        case .normal: (.ink, soft)
        case .warmup: (Color(hex: 0x7A5A00), Color(hex: 0xFFF1CC))
        case .dropset: (Color(hex: 0x2F5B8F), Color(hex: 0xDCE8F7))
        case .failure: (Color(hex: 0x9A3B3B), Color(hex: 0xF8DDDD))
        }
    }
}

private struct NumField: View {
    @Binding var value: Double?
    let hint: Double?, width: CGFloat, done: Bool, label: String
    @State private var text = ""

    var body: some View {
        TextField(label, text: $text, prompt: Text(hint.map(num) ?? "–").foregroundColor(.muted).fontWeight(.regular))
            .keyboardType(.decimalPad).multilineTextAlignment(.center).font(.system(size: 16, weight: .bold)).foregroundStyle(Color.ink)
            .frame(width: width, height: 36)
            .background(done ? Mode.lift.tint : .white, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(done ? .clear : Color.edge))
            .accessibilityLabel(label)
            .onAppear { text = value.map(num) ?? "" }
            .onChange(of: text) { if parseNum(text) != value { value = parseNum(text) } }
            .onChange(of: value) { if parseNum(text) != value { text = value.map(num) ?? "" } }
    }
}

/// Own exercises first (most used on top), then the rest of the catalog, then whatever is typed.
struct ExercisePicker: View {
    let add: ([String]) -> Void
    private let log = LiftLog.shared
    @State private var search = ""
    @State private var picked: [String] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let mine = log.ranked.filter { Lift.matches($0, search) }, rest = Lift.others(log.past).filter { Lift.matches($0, search) }, typed = search.trimmingCharacters(in: .whitespaces)
        NavigationStack {
            List {
                if !mine.isEmpty { Section("Your exercises") { ForEach(mine, id: \.self) { row($0) } } }
                if !rest.isEmpty { Section(mine.isEmpty ? "Exercises" : "Others") { ForEach(rest, id: \.self) { row($0) } } }
                if !typed.isEmpty, !(mine + rest).contains(where: { $0.lowercased() == typed.lowercased() }) {
                    Section("New") { row(typed) }
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search or type a new one")
            .navigationTitle("Add exercise").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(picked.isEmpty ? "Add" : "Add \(picked.count)") { add(picked); dismiss() }.disabled(picked.isEmpty)
                }
            }
        }
    }

    private func row(_ n: String) -> some View {
        Button { if let i = picked.firstIndex(of: n) { picked.remove(at: i) } else { picked.append(n) } } label: {
            HStack {
                ExerciseLabel(name: n, past: log.past[n])
                Spacer()
                Image(systemName: picked.contains(n) ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(Mode.lift.deep)
            }
        }
        .accessibilityAddTraits(picked.contains(n) ? .isSelected : [])
    }
}

/// Log tab: finished and imported workouts.
struct LogView: View {
    private let log = LiftLog.shared
    @State private var template: Template?
    var body: some View {
        NavigationStack {
            List(log.workouts) { w in
                NavigationLink { detail(w) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(w.title).font(.system(size: 15, weight: .semibold))
                        Text("\(w.start.formatted(date: .abbreviated, time: .shortened)) · \(w.doneSets.count) sets · \(num(w.volume.rounded())) kg")
                            .font(.system(size: 14)).foregroundStyle(Color.muted)
                    }
                }
            }
            .overlay { if log.workouts.isEmpty { ContentUnavailableView("No workouts yet", systemImage: "dumbbell", description: Text("Finish one, or import your history in Me.")) } }
            .scrollContentBackground(.hidden).background(Color.ground)
            .navigationTitle("Log")
        }
        .fullScreenCover(item: $template) { TemplateEditor(draft: $0) }
    }

    private func detail(_ w: Workout) -> some View {
        List(w.entries) { e in
            Section(e.exercise) {
                if !e.note.isEmpty { Text(e.note).font(.footnote).foregroundStyle(Color.muted) }
                ForEach(e.sets) { SetLine(set: $0) }
                NavigationLink("Progress and records") { ExerciseView(name: e.exercise) }.foregroundStyle(Mode.lift.deep)
            }
        }
        .navigationTitle(w.title).navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Save as routine") { template = Template(w) } }
    }
}

func clockText(_ t: Double) -> String {
    let n = max(Int(t), 0), h = n / 3600
    return (h > 0 ? "\(h):" + String(format: "%02d", n / 60 % 60) : "\(n / 60)") + ":" + String(format: "%02d", n % 60)
}
