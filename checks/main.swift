// Self-check: swiftc Flow/Model.swift Flow/Jellyfin.swift checks/main.swift -o /tmp/c && /tmp/c
// With a server address as argument it also asks that server for a Quick Connect code.
import Foundation

enum Mode: String { case meditate, stretch, lift }
func step(_ n: String, _ m: Mode = .stretch) -> Step { Step(name: n, seconds: 45, mode: m) }

let r = Routine(title: "t", steps: [step("a"), step("b")], transition: 10)
assert(r.total == 100)
assert(r.clock(0) == Clock(step: 0, transition: false, remaining: 45, length: 45))
assert(r.clock(50) == Clock(step: 1, transition: true, remaining: 5, length: 10))
assert(r.clock(55) == Clock(step: 1, transition: false, remaining: 45, length: 45))
assert(r.start(of: 1) == 55)
assert(r.clock(100).done && r.clock(999).done && !r.clock(99).done)
assert(Routine.evening.clock(Routine.evening.start(of: 3)).step == 3)

// combined session: countdown, then 8 min + 14 min blocks
let e = Routine.reset
assert(e.clock(-10) == Clock(step: 0, transition: true, remaining: 10, length: 10))
assert(e.blocks == [0..<1, 1..<10] && e.block(of: 4) == 1..<10)
assert(e.length(0..<1) == 480 && (e.length(1..<10) / 60).rounded() == 14)
assert(e.end(1..<10) == e.total)
assert(e.clock(485) == Clock(step: 1, transition: true, remaining: 5, length: 10))

assert(Jellyfin.server(from: " host.ts.net/ ")?.absoluteString == "https://host.ts.net")
assert(Jellyfin.server(from: "http://host") == nil && Jellyfin.server(from: "") == nil)
let p: Jellyfin.Pending = try Jellyfin.decode(Data(#"{"Authenticated":false,"Secret":"s","Code":"123456","DeviceId":"x"}"#.utf8))
assert(p.secret == "s" && p.code == "123456")

if let s = CommandLine.arguments.dropFirst().first.flatMap(Jellyfin.server) {
    let q = try await Jellyfin.begin(s)
    let waiting = try await Jellyfin.poll(s, q) == nil
    assert(q.code.count == 6 && waiting)
    print("server ok")
}
print("ok")
