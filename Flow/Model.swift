import Foundation

struct Step: Hashable { let name: String, seconds: Double, mode: Mode }

struct Routine: Identifiable {
    let title: String, steps: [Step]
    var transition: Double = 0          // pause between steps (not before first / after last)
    var lead: Double = 0                // countdown before the first step; elapsed runs from -lead
    var id: String { title }
    var total: Double { steps.reduce(0) { $0 + $1.seconds } + transition * Double(max(steps.count - 1, 0)) }
    func start(of i: Int) -> Double { steps.prefix(i).reduce(0) { $0 + $1.seconds } + transition * Double(i) }

    var next: String?                   // name of the block that follows this run

    /// Runs of steps with the same mode.
    var blocks: [Range<Int>] {
        steps.indices.reduce(into: []) { out, i in
            if let b = out.last, steps[b.lowerBound].mode == steps[i].mode { out[out.count - 1] = b.lowerBound..<i + 1 } else { out.append(i..<i + 1) }
        }
    }
    func block(of step: Int) -> Range<Int> { blocks.first { $0.contains(step) }! }
    func end(_ b: Range<Int>) -> Double { start(of: b.upperBound - 1) + steps[b.upperBound - 1].seconds }
    func length(_ b: Range<Int>) -> Double { end(b) - start(of: b.lowerBound) }

    /// Where the session is after `elapsed` seconds.
    func clock(_ elapsed: Double) -> Clock {
        if elapsed < 0 { return Clock(step: 0, transition: true, remaining: -elapsed, length: max(lead, -elapsed)) }
        var t = elapsed
        for (i, s) in steps.enumerated() {
            if t < s.seconds { return Clock(step: i, transition: false, remaining: s.seconds - t, length: s.seconds) }
            t -= s.seconds
            guard i < steps.count - 1 else { break }
            if t < transition { return Clock(step: i + 1, transition: true, remaining: transition - t, length: transition) }
            t -= transition
        }
        return Clock(step: steps.count - 1, transition: false, remaining: 0, length: steps.last?.seconds ?? 0, done: true)
    }

    static let calm = Routine(title: "Calm · breath focus", steps: [Step(name: "Breath focus", seconds: 600, mode: .meditate)])
    static let evening = Routine(title: "Evening stretch", steps: stretches(45), transition: 10)
    static func stretches(_ seconds: Double) -> [Step] {
        poses.map { Step(name: $0, seconds: seconds, mode: .stretch) }
    }
    static let poses = ["Neck rolls", "Cat–cow", "Child's pose", "Seated forward fold", "Low lunge · left",
                        "Low lunge · right", "Pigeon · left", "Pigeon · right", "Supine twist"]
}

/// `step` during a transition is the upcoming step.
struct Clock: Equatable {
    let step: Int, transition: Bool, remaining: Double, length: Double
    var done = false
}

/// One block of the combined session.
struct Block: Codable, Identifiable, Equatable {
    var id = UUID()
    var mode: Mode
    var minutes: Int            // meditate and stretch; a lift takes as long as its routine
    var template = "pull"       // lift: id of a saved routine, or push / pull / legs = suggested from the history
}

struct SessionPlan: Codable, Equatable {
    var title: String, blocks: [Block]
    static let reset = SessionPlan(title: "Evening reset", blocks: [Block(mode: .meditate, minutes: 8), Block(mode: .stretch, minutes: 14), Block(mode: .lift, minutes: 0)])

    enum Part { case guided(Routine), lift(String) }

    /// Neighbouring meditate/stretch blocks run as one guided routine, each lift is its own part.
    func parts(name: (String) -> String) -> [Part] {
        var out: [Part] = [], steps: [Step] = []
        func flush(next: String?) {
            if !steps.isEmpty { out.append(.guided(Routine(title: title, steps: steps, transition: Self.transition, lead: 10, next: next))) }
            steps = []
        }
        for b in blocks {
            switch b.mode {
            case .meditate: steps.append(Step(name: "Calm · breath focus", seconds: Double(b.minutes) * 60, mode: .meditate))
            case .stretch:
                let n = Double(Routine.poses.count)
                steps += Routine.stretches(max(((Double(b.minutes) * 60 - Self.transition * (n - 1)) / n).rounded(), 10))
            case .lift: flush(next: name(b.template)); out.append(.lift(b.template))
            }
        }
        flush(next: nil)
        return out
    }
    static let transition = 10.0
}
