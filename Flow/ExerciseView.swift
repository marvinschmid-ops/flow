import Charts
import SwiftUI

/// One exercise: progress chart, records, every session.
struct ExerciseView: View {
    let name: String
    @State private var metric: Lift.Metric?
    @State private var span = Span.all
    private enum Span: String, CaseIterable { case quarter = "3 months", year = "Year", all = "All" }

    var body: some View {
        let all = Lift.progress(name, LiftLog.shared.workouts), metrics = Lift.metrics(all)
        List {
            if let m = metric ?? metrics.first {
                Section {
                    chart(all.filter { $0.date >= from }, m)
                    Picker("Period", selection: $span) { ForEach(Span.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented)
                    if metrics.count > 1 {
                        Picker("Show", selection: Binding(get: { m }, set: { metric = $0 })) { ForEach(metrics, id: \.self) { Text($0.rawValue).tag($0) } }
                    }
                }
                Section {
                    ForEach(metrics, id: \.self) { m in
                        if let r = Lift.record(all, m) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(m.rawValue)
                                    Text(r.date.formatted(date: .abbreviated, time: .omitted)).font(.system(size: 14)).foregroundStyle(Color.muted)
                                }
                                Spacer()
                                Text(m == .weight ? r.top.summary : value(r.value(m) ?? 0, m)).bold().foregroundStyle(Mode.lift.deep)
                            }
                        }
                    }
                } header: { Text("Personal records").foregroundStyle(Color.muted) } footer: {
                    if metrics.contains(.oneRep) { Text("Est. 1RM is calculated from sets of up to 12 reps. Warm-ups don't count.").foregroundStyle(Color.muted) }
                }
                ForEach(all.reversed()) { p in
                    Section {
                        ForEach(p.sets) { SetLine(set: $0) }
                    } header: { Text("\(p.date.formatted(date: .abbreviated, time: .omitted)) · \(p.title)").foregroundStyle(Color.muted) }
                }
            }
        }
        .overlay { if all.isEmpty { ContentUnavailableView("Not logged yet", systemImage: "dumbbell", description: Text("Your progress shows up after the first workout with this exercise.")) } }
        .foregroundStyle(Color.ink, Color.muted)
        .scrollContentBackground(.hidden).background(Color.ground)
        .navigationTitle(name).navigationBarTitleDisplayMode(.inline)
    }

    private var from: Date {
        switch span {
        case .quarter: Calendar.current.date(byAdding: .month, value: -3, to: .now)!
        case .year: Calendar.current.date(byAdding: .year, value: -1, to: .now)!
        case .all: .distantPast
        }
    }

    private func value(_ v: Double, _ m: Lift.Metric) -> String { num((v * 10).rounded() / 10) + " " + m.unit }

    @ViewBuilder private func chart(_ p: [Lift.Progress], _ m: Lift.Metric) -> some View {
        let pts = p.filter { $0.value(m) != nil }
        if pts.isEmpty {
            Text("No sessions in this period.").foregroundStyle(Color.muted).frame(maxWidth: .infinity, minHeight: 180)
        } else {
            Chart(pts) { d in
                LineMark(x: .value("Date", d.date), y: .value(m.rawValue, d.value(m) ?? 0)).foregroundStyle(Mode.lift.deep)
                if pts.count <= 40 { PointMark(x: .value("Date", d.date), y: .value(m.rawValue, d.value(m) ?? 0)).foregroundStyle(Mode.lift.deep) }
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXAxis { AxisMarks { AxisGridLine(); AxisValueLabel().foregroundStyle(Color.muted) } }
            .chartYAxis { AxisMarks { AxisGridLine(); AxisValueLabel().foregroundStyle(Color.muted) } }
            .chartYAxisLabel(m.unit)
            .frame(height: 200).padding(.vertical, 8)
        }
    }
}

struct SetLine: View {
    let set: LiftSet
    var body: some View {
        HStack {
            Text(set.summary)
            Spacer()
            Text([set.kind == .normal ? nil : set.kind.label, set.rpe.map { "RPE \(num($0))" }].compactMap { $0 }.joined(separator: " · "))
                .font(.system(size: 14)).foregroundStyle(Color.muted)
        }
    }
}

/// Library tab: own exercises first, then the rest.
struct LibraryView: View {
    private let log = LiftLog.shared
    @State private var search = ""

    var body: some View {
        let mine = log.ranked.filter { Lift.matches($0, search) }, rest = Lift.others(log.past).filter { Lift.matches($0, search) }
        NavigationStack {
            List {
                if !mine.isEmpty { Section { ForEach(mine, id: \.self) { row($0) } } header: { Text("Your exercises").foregroundStyle(Color.muted) } }
                if !rest.isEmpty { Section { ForEach(rest, id: \.self) { row($0) } } header: { Text("Others").foregroundStyle(Color.muted) } }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
            .foregroundStyle(Color.ink, Color.muted)
            .scrollContentBackground(.hidden).background(Color.ground)
            .navigationTitle("Library")
        }
    }

    private func row(_ n: String) -> some View { NavigationLink { ExerciseView(name: n) } label: { ExerciseLabel(name: n, past: log.past[n]) } }
}

struct ExerciseLabel: View {
    let name: String, past: Past?
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.ink)
            if let p = past {
                Text("\(p.workouts)× · last \(p.last.formatted(date: .abbreviated, time: .omitted))").font(.system(size: 14)).foregroundStyle(Color.muted)
            }
        }
    }
}
