import SwiftUI

/// Running session. Time = Date deltas, so it stays right after backgrounding; the timer
/// keeps firing in background because the audio session keeps the app alive.
@Observable final class Session {
    let routine: Routine
    private(set) var clock: Clock
    private(set) var paused = false
    private(set) var track: String?
    @ObservationIgnored private var base = 0.0
    @ObservationIgnored private var since = Date.now
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private let audio = Audio()

    init(_ r: Routine) {
        routine = r
        base = -r.lead
        clock = r.clock(-r.lead)
    }

    var mode: Mode { routine.steps[clock.step].mode }
    var elapsed: Double { base + (paused ? 0 : Date.now.timeIntervalSince(since)) }

    func start() {
        guard timer == nil else { return }
        since = .now
        Gym.shared.close()   // one player at a time; a minimized workout stays saved
        audio.start { [weak self] in self?.toggle() }
        audio.enter(mode)
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        publish()
    }

    private func tick() {
        let c = routine.clock(elapsed)
        let changed = c.step != clock.step || c.transition != clock.transition || c.done != clock.done
        if changed { audio.chime() }
        let before = mode
        clock = c
        if mode != before { audio.enter(mode) }
        if !paused { audio.update(quiet: routine.end(routine.block(of: c.step)) - elapsed < 10) }   // each block ends softly
        if track != audio.track { track = audio.track }
        if c.done { timer?.invalidate(); timer = nil; track = nil; audio.pause() }
        if changed { publish() }
    }

    func toggle() {
        guard !clock.done else { return }
        if paused { since = .now; paused = false; audio.resume() } else { base = elapsed; paused = true; audio.pause() }
        publish()
    }

    private func seek(_ t: Double) {
        base = min(max(t, 0), routine.total - 0.01)
        since = .now
        tick()
        publish()
    }

    func back() {
        guard !clock.done else { return }
        let i = clock.step, into = elapsed - routine.start(of: i)
        if mode == .meditate, into > 3 { return seek(max(elapsed - 30, routine.start(of: i))) }
        seek(routine.start(of: into > 3 || i == 0 ? i : i - 1))
    }

    func next() {
        let i = clock.transition ? clock.step : clock.step + 1
        if !clock.done, i < routine.steps.count { seek(routine.start(of: i)) }
    }

    func end() { timer?.invalidate(); timer = nil; audio.stop() }

    var title: String {
        clock.done ? "Well done" : clock.transition ? "Get ready" : routine.steps[clock.step].name
    }

    private func publish() {
        audio.nowPlaying(title: title, routine: routine.title, length: clock.length,
                         at: clock.length - clock.remaining, playing: !paused && !clock.done)
    }
}

struct PlayerView: View {
    @State private var s: Session
    @Environment(\.dismiss) private var dismiss
    private let finished: () -> Void
    init(routine: Routine, finished: @escaping () -> Void = {}) { _s = State(initialValue: Session(routine)); self.finished = finished }

    var body: some View {
        let r = s.routine, c = s.clock, m = s.mode, calm = m == .meditate, solo = r.steps.count == 1
        VStack(spacing: 20) {
            HStack {
                RoundButton(icon: "xmark", size: 44, fg: m.deep, bg: .white, label: "Close") { close() }
                Spacer()
                if !solo { Text(position).font(.system(size: 20, weight: .bold)) }
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            ZStack {
                Circle().stroke(m.deep.opacity(0.15), lineWidth: 10)
                Circle().trim(from: 0, to: c.length > 0 ? 1 - c.remaining / c.length : 1)
                    .stroke(m.deep, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(-90))
                Circle().fill(.white).padding(22)
                if !calm || c.transition || c.done {
                    Image(systemName: c.done ? "checkmark" : calm ? "moon" : "figure.flexibility").font(.system(size: 96, weight: .light))
                } else {
                    TimelineView(.animation(paused: s.paused || c.done)) { _ in breath(s.elapsed - r.start(of: c.step), m) }
                }
            }
            .frame(width: 300, height: 300)
            Text(s.title).font(.system(size: 26, weight: .bold)).multilineTextAlignment(.center)
            Text(time(c.remaining)).font(.system(size: 72, weight: .bold)).monospacedDigit()
            VStack(spacing: 6) {
                Text(subtitle)
                if !c.done { Text("♪ \(s.track ?? "Soft ambient")").lineLimit(1) }
            }
            .font(.system(size: 14))
            Spacer()
            HStack(spacing: 24) {
                RoundButton(icon: "backward.fill", size: 64, fg: m.deep, bg: .white, label: calm ? "Back 30 seconds" : "Previous exercise") { s.back() }
                RoundButton(icon: c.done ? "checkmark" : s.paused ? "play.fill" : "pause.fill", size: 84, fg: .white, bg: m.deep,
                            label: c.done ? "Finish" : s.paused ? "Play" : "Pause") { c.done ? close() : s.toggle() }
                if !solo {
                    RoundButton(icon: "forward.fill", size: 64, fg: m.deep, bg: .white, label: "Next") { s.next() }
                } else {
                    RoundButton(icon: "stop.fill", size: 64, fg: m.deep, bg: .white, label: "End meditation") { close() }
                }
            }
        }
        .padding(EdgeInsets(top: 16, leading: 24, bottom: 32, trailing: 24))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(m.deep)
        .background(m.tint)
        .onAppear { s.start() }
        .onDisappear { s.end() }
    }

    /// Place in the current block, plus the block in a combined session.
    private var position: String {
        let r = s.routine, i = s.clock.step, b = r.block(of: i), all = r.blocks
        let step = b.count > 1 ? "\(i - b.lowerBound + 1) of \(b.count)" : nil
        let block = all.count > 1 ? "Block \(all.firstIndex(of: b)! + 1)/\(all.count)" : nil
        return [block, step].compactMap { $0 }.joined(separator: " · ")
    }

    private var subtitle: String {
        let r = s.routine, c = s.clock
        if c.done { return "\(minutes(r.total)) min · \(r.next.map { "next: \($0)" } ?? "nice work")" }
        if c.transition { return "Next: \(r.steps[c.step].name)" }
        if r.steps.count == 1 { return "Fades out at the end" }
        return c.step + 1 < r.steps.count ? "Next: \(r.steps[c.step + 1].name) · \(Int(r.transition)) s transition" : "Last one"
    }

    private func close() { if s.clock.done { finished() }; s.end(); dismiss() }

    private func time(_ t: Double) -> String {
        let n = Int(t.rounded(.up))
        return "\(n / 60):" + String(format: "%02d", n % 60)
    }

    /// 4 s in, 4 s out.
    private func breath(_ e: Double, _ m: Mode) -> some View {
        let p = 0.5 - 0.5 * cos(2 * .pi * e / 8)
        return ZStack {
            Circle().fill(m.tint).frame(width: 190, height: 190)
            Circle().fill(m.deep.opacity(0.25)).frame(width: 120 + 70 * p, height: 120 + 70 * p)
            Text(e.truncatingRemainder(dividingBy: 8) < 4 ? "breathe in" : "breathe out").font(.system(size: 15, weight: .semibold))
        }
    }
}

struct RoundButton: View {
    let icon: String, size: CGFloat, fg: Color, bg: Color, label: String, action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size * 0.36, weight: .semibold))
                .frame(width: size, height: size).foregroundStyle(fg).background(bg, in: Circle())
        }
        .accessibilityLabel(label)
    }
}
