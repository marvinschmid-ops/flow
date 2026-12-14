import SwiftUI

/// Combined session overview: the blocks in order, then one guided run.
struct SessionView: View {
    let routine: Routine
    @State private var playing: Routine?
    @State private var warm = false     // mind and body done, weights next
    @State private var gym = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            RoundButton(icon: "chevron.left", size: 44, fg: .ink, bg: .white, label: "Back") { dismiss() }
            VStack(alignment: .leading, spacing: 4) {
                Text(routine.title).font(.system(size: 28, weight: .bold))
                Text("\(routine.blocks.count + (routine.pull ? 1 : 0)) blocks · \(routine.minutesWithPull) min · guided start to finish")
                    .font(.system(size: 14)).foregroundStyle(Color.muted)
            }
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(routine.blocks, id: \.lowerBound) { card($0) }
                    if routine.pull { pullCard }
                }
            }
            Button { playing = routine } label: {
                Text("Start · first block in \(Int(routine.lead)) s").font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 56).foregroundStyle(.white).background(Color.ink, in: Capsule())
            }
        }
        .padding(20)
        .foregroundStyle(Color.ink).background(Color.ground)
        .fullScreenCover(item: $playing, onDismiss: { if warm { warm = false; openPull() } }) { r in
            PlayerView(routine: r) { warm = r.pull }
        }
        .fullScreenCover(isPresented: $gym) { GymView() }
    }

    /// A workout already in progress is continued, never replaced.
    private func openPull() {
        let log = LiftLog.shared
        if log.current == nil { log.current = Lift.pullDay(log.past) }
        gym = true
    }

    private var pullCard: some View {
        let w = Lift.pullDay(LiftLog.shared.past)
        return Button { openPull() } label: {
            block(.lift, "Pull day", "~\(Routine.pullMinutes) min", "\(w.entries.count) exercises · \(w.entries.flatMap(\.sets).count) sets",
                  w.entries.map(\.exercise).joined(separator: ", "))
        }
        .accessibilityHint("Starts only this block")
    }

    private func card(_ b: Range<Int>) -> some View {
        let m = routine.steps[b.lowerBound].mode
        return block(m, m.rawValue, "\(minutes(routine.length(b))) min",
                     b.count == 1 ? routine.steps[b.lowerBound].name : "\(b.count) exercises · \(Int(routine.transition)) s transitions",
                     "♪ \(Jellyfin.source(m)?.name ?? "Soft ambient") · \(b.count == 1 ? "ends softly" : "chime between moves")")
    }

    private func block(_ m: Mode, _ title: String, _ time: String, _ line: String, _ more: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Circle().fill(m.deep).frame(width: 14, height: 14).padding(.top, 18)
            VStack(alignment: .leading, spacing: 6) {
                HStack { Text(title).font(.system(size: 17, weight: .bold)); Spacer()
                    Text(time).font(.system(size: 14, weight: .semibold)) }
                Text(line)
                Text(more).multilineTextAlignment(.leading)
            }
            .font(.system(size: 13)).foregroundStyle(m.deep).padding(16)
            .background(m.tint, in: RoundedRectangle(cornerRadius: 20))
        }
    }
}

extension Routine {
    static let pullMinutes = 20   // estimate from the design
    var minutesWithPull: Int { minutes(total) + (pull ? Self.pullMinutes : 0) }
}

func minutes(_ s: Double) -> Int { Int((s / 60).rounded()) }
