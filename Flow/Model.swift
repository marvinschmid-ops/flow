import Foundation

struct Step: Hashable { let name: String; let seconds: Double }

struct Routine: Identifiable {
    let title: String, mode: Mode, steps: [Step]
    var transition: Double = 0          // pause between steps (not before first / after last)
    var id: String { title }
    var total: Double { steps.reduce(0) { $0 + $1.seconds } + transition * Double(max(steps.count - 1, 0)) }
    func start(of i: Int) -> Double { steps.prefix(i).reduce(0) { $0 + $1.seconds } + transition * Double(i) }

    /// Where the session is after `elapsed` seconds.
    func clock(_ elapsed: Double) -> Clock {
        var t = max(elapsed, 0)
        for (i, s) in steps.enumerated() {
            if t < s.seconds { return Clock(step: i, transition: false, remaining: s.seconds - t, length: s.seconds) }
            t -= s.seconds
            guard i < steps.count - 1 else { break }
            if t < transition { return Clock(step: i + 1, transition: true, remaining: transition - t, length: transition) }
            t -= transition
        }
        return Clock(step: steps.count - 1, transition: false, remaining: 0, length: steps.last?.seconds ?? 0, done: true)
    }

    static let calm = Routine(title: "Calm · breath focus", mode: .meditate, steps: [Step(name: "Breath focus", seconds: 600)])
    static let evening = Routine(title: "Evening stretch", mode: .stretch, steps: [
        "Neck rolls", "Cat–cow", "Child's pose", "Seated forward fold", "Low lunge · left",
        "Low lunge · right", "Pigeon · left", "Pigeon · right", "Supine twist",
    ].map { Step(name: $0, seconds: 45) }, transition: 10)
}

/// `step` during a transition is the upcoming step.
struct Clock: Equatable {
    let step: Int, transition: Bool, remaining: Double, length: Double
    var done = false
}
