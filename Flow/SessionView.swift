import SwiftUI

/// Combined session: shows the blocks, then runs them one after the other.
struct SessionView: View {
    private let log = LiftLog.shared
    @State private var parts: [SessionPlan.Part] = []   // fixed while running
    @State private var at = 0
    @State private var completed = false                // the open part was finished, not just closed
    @State private var playing: Routine?
    @State private var gym = false
    @State private var editing = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let plan = log.plan
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                RoundButton(icon: "chevron.left", size: 44, fg: .ink, bg: .white, label: "Back") { dismiss() }
                Spacer()
                Button { editing = true } label: {
                    Text("Edit").font(.system(size: 15, weight: .semibold)).padding(.horizontal, 16).frame(height: 44).background(.white, in: Capsule())
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(plan.title).font(.system(size: 28, weight: .bold))
                Text("\(plan.blocks.count) \(plan.blocks.count == 1 ? "block" : "blocks") · \(log.minutes(plan)) min · guided start to finish")
                    .font(.system(size: 14)).foregroundStyle(Color.muted)
            }
            ScrollView {
                VStack(spacing: 10) { ForEach(plan.blocks) { card($0) } }
            }
            Button { parts = plan.parts { log.template($0).name }; run(0) } label: {
                Text(plan.blocks.first?.mode == .lift ? "Start" : "Start · first block in 10 s").font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 56).foregroundStyle(.white).background(Color.ink, in: Capsule())
            }
        }
        .padding(20)
        .foregroundStyle(Color.ink).background(Color.ground)
        .fullScreenCover(item: $playing, onDismiss: advance) { r in PlayerView(routine: r) { completed = true } }
        .fullScreenCover(isPresented: $gym, onDismiss: advance) { GymView { completed = true } }
        .fullScreenCover(isPresented: $editing) { SessionEditor(draft: log.plan) }
    }

    private func advance() {
        guard completed else { return }
        completed = false
        run(at + 1)
    }

    private func run(_ i: Int) {
        guard i < parts.count else { return }
        at = i
        switch parts[i] {
        case .guided(let r): playing = r
        case .lift(let id):
            if log.current == nil { log.current = log.template(id).workout }   // an open workout is continued, never replaced
            gym = true
        }
    }

    private func card(_ b: Block) -> some View {
        let m = b.mode, music = Jellyfin.source(m)?.name, t = m == .lift ? log.template(b.template) : nil
        return HStack(alignment: .top, spacing: 12) {
            Circle().fill(m.deep).frame(width: 14, height: 14).padding(.top, 18)
            VStack(alignment: .leading, spacing: 6) {
                HStack { Text(log.title(b)).font(.system(size: 17, weight: .bold)); Spacer()
                    Text("\(m == .lift ? "~" : "")\(log.minutes(b)) min").font(.system(size: 14, weight: .semibold)) }
                if let t {
                    Text("\(t.entries.count) exercises · \(t.sets) sets")
                    Text(t.entries.map(\.exercise).joined(separator: ", "))
                    if let music { Text("♪ \(music) · lowered in rest") }
                } else {
                    Text(m == .meditate ? "Calm · breath focus" : "\(Routine.poses.count) exercises · \(Int(SessionPlan.transition)) s transitions")
                    Text("♪ \(music ?? "Soft ambient") · \(m == .meditate ? "ends softly" : "chime between moves")")
                }
            }
            .font(.system(size: 14)).foregroundStyle(m.deep).padding(16)
            .background(m.tint, in: RoundedRectangle(cornerRadius: 20))
        }
    }
}

extension LiftLog {
    func title(_ b: Block) -> String { b.mode == .lift ? template(b.template).name : b.mode.rawValue }
    func minutes(_ b: Block) -> Int { b.mode == .lift ? template(b.template).minutes : b.minutes }
    func minutes(_ p: SessionPlan) -> Int { p.blocks.reduce(0) { $0 + minutes($1) } }
}

func minutes(_ s: Double) -> Int { Int((s / 60).rounded()) }
