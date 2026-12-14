import Foundation

struct Step: Hashable { let name: String, seconds: Double, mode: Mode }

struct Routine: Identifiable {
    let title: String, steps: [Step]
    var transition: Double = 0          // pause between steps (not before first / after last)
    var lead: Double = 0                // countdown before the first step; elapsed runs from -lead
    var id: String { title }
    var total: Double { steps.reduce(0) { $0 + $1.seconds } + transition * Double(max(steps.count - 1, 0)) }
    func start(of i: Int) -> Double { steps.prefix(i).reduce(0) { $0 + $1.seconds } + transition * Double(i) }

    var pull = false                    // a Pull day workout follows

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
    static let reset = Routine(title: "Evening reset", steps: [Step(name: "Calm · breath focus", seconds: 480, mode: .meditate)] + stretches(85),
                               transition: 10, lead: 10, pull: true)

    private static func stretches(_ seconds: Double) -> [Step] {
        ["Neck rolls", "Cat–cow", "Child's pose", "Seated forward fold", "Low lunge · left",
         "Low lunge · right", "Pigeon · left", "Pigeon · right", "Supine twist"].map { Step(name: $0, seconds: seconds, mode: .stretch) }
    }
}

/// `step` during a transition is the upcoming step.
struct Clock: Equatable {
    let step: Int, transition: Bool, remaining: Double, length: Double
    var done = false
}
