import SwiftUI

/// Combined session overview: the blocks in order, then one guided run.
struct SessionView: View {
    let routine: Routine
    @State private var playing: Routine?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            RoundButton(icon: "chevron.left", size: 44, fg: .ink, bg: .white, label: "Back") { dismiss() }
            VStack(alignment: .leading, spacing: 4) {
                Text(routine.title).font(.system(size: 28, weight: .bold))
                Text("\(routine.blocks.count) blocks · \(minutes(routine.total)) min · guided start to finish")
                    .font(.system(size: 14)).foregroundStyle(Color.muted)
            }
            ScrollView {
                VStack(spacing: 10) { ForEach(routine.blocks, id: \.lowerBound) { card($0) } }
            }
            Button { playing = routine } label: {
                Text("Start · first block in \(Int(routine.lead)) s").font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 56).foregroundStyle(.white).background(Color.ink, in: Capsule())
            }
        }
        .padding(20)
        .foregroundStyle(Color.ink).background(Color.ground)
        .fullScreenCover(item: $playing) { PlayerView(routine: $0) }
    }

    private func card(_ b: Range<Int>) -> some View {
        let m = routine.steps[b.lowerBound].mode
        return HStack(alignment: .top, spacing: 12) {
            Circle().fill(m.deep).frame(width: 14, height: 14).padding(.top, 18)
            VStack(alignment: .leading, spacing: 6) {
                HStack { Text(m.rawValue).font(.system(size: 17, weight: .bold)); Spacer()
                    Text("\(minutes(routine.length(b))) min").font(.system(size: 14, weight: .semibold)) }
                Text(b.count == 1 ? routine.steps[b.lowerBound].name : "\(b.count) exercises · \(Int(routine.transition)) s transitions")
                Text("♪ \(Jellyfin.source(m)?.name ?? "Soft ambient") · \(b.count == 1 ? "ends softly" : "chime between moves")")
            }
            .font(.system(size: 13)).foregroundStyle(m.deep).padding(16)
            .background(m.tint, in: RoundedRectangle(cornerRadius: 20))
        }
    }
}

func minutes(_ s: Double) -> Int { Int((s / 60).rounded()) }
