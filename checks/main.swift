// Session clock self-check: swiftc Flow/Model.swift checks/main.swift -o /tmp/c && /tmp/c
enum Mode { case meditate, stretch, lift }
let r = Routine(title: "t", mode: .stretch, steps: [Step(name: "a", seconds: 45), Step(name: "b", seconds: 45)], transition: 10)
assert(r.total == 100)
assert(r.clock(0) == Clock(step: 0, transition: false, remaining: 45, length: 45))
assert(r.clock(50) == Clock(step: 1, transition: true, remaining: 5, length: 10))
assert(r.clock(55) == Clock(step: 1, transition: false, remaining: 45, length: 45))
assert(r.start(of: 1) == 55)
assert(r.clock(100).done && r.clock(999).done && !r.clock(99).done)
assert(Routine.evening.clock(Routine.evening.start(of: 3)).step == 3)
print("ok")
