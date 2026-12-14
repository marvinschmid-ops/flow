// Self-check: swiftc Flow/Model.swift Flow/Jellyfin.swift Flow/Lift.swift checks/main.swift -o /tmp/c && /tmp/c [server] [export.csv]
// Server: also asks it for a Quick Connect code. Export: also parses a real file and prints totals.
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

// gym: CSV import, ranking, templates (made-up data)
let csv = #"""
title,start_time,end_time,description,exercise_title,superset_id,exercise_notes,set_index,set_type,weight_kg,reps,distance_km,duration_seconds,rpe\#r
"A, ""one""","1 Sep 2024, 07:49","1 Sep 2024, 08:30","","Row (Cable)",,"two\#r
lines",0,"warmup",20,12,,,\#r
"A, ""one""","1 Sep 2024, 07:49","1 Sep 2024, 08:30","","Row (Cable)",,"",1,"normal",42.5,8,,,8.5\#r
"B","3 Sep 2024, 07:00","3 Sep 2024, 08:00","","Dead Hang",,"",0,"normal",,,,45,\#r
"B","3 Sep 2024, 07:00","3 Sep 2024, 08:00","","Row (Cable)",,"",0,"normal",45,8,,,\#r

"""#
let ws = try WorkoutCSV.parse(Data(csv.utf8))
assert(ws.map(\.title) == ["B", "A, \"one\""] && ws[1].entries[0].sets.count == 2 && ws[1].entries[0].sets[0].kind == .warmup)
assert(ws[1].volume == 20 * 12 + 42.5 * 8)
let past = Lift.past(ws)
assert(Lift.ranked(past) == ["Row (Cable)", "Dead Hang"] && past["Row (Cable)"]!.sets.map(\.kg) == [45])
assert(Lift.entry("Dead Hang", past).timed && Lift.entry("New", past).sets.count == 3)
assert(Lift.isPull("Dumbbell Row") && !Lift.isPull("Rowing Machine") && !Lift.isPull("Lying Leg Curl (Machine)"))
assert(Lift.pullDay([:]).entries.count == 4 && Lift.pullDay(past).entries.flatMap(\.sets).count == 13)
assert(!Lift.others(["plank": Past()]).contains("Plank"))
assert((try? WorkoutCSV.parse(Data("a,b\n1,2".utf8))) == nil)
assert(ws[0].finished().entries.count == 2 && Lift.pullDay([:]).finished().entries.isEmpty)
assert(parseNum("12,5") == 12.5 && parseNum("-1") == nil && num(60) == "60")
let back = try JSONDecoder().decode([Workout].self, from: JSONEncoder().encode(ws))
assert(back == ws)

// progress and records: warm-ups don't count, first session wins a tie
let row = Lift.progress("Row (Cable)", ws)
assert(row.map(\.sets.count) == [2, 1] && row[0].value(.weight) == 42.5 && row[0].value(.volume) == 340)
assert(Lift.metrics(row) == [.weight, .oneRep, .reps, .volume] && Lift.record(row, .weight)!.date == ws[0].start)
assert(Lift.record(row, .reps)!.date == ws[1].start && Lift.metrics(Lift.progress("Dead Hang", ws)) == [.hold])
assert(Lift.oneRep(LiftSet(kg: 100, reps: 1)) == 100 && Lift.oneRep(LiftSet(kg: 60, reps: 10)) == 80 && Lift.oneRep(LiftSet(kg: 60, reps: 13)) == nil)
assert(Lift.matches("Bench Press (Barbell)", "bar bench") && !Lift.matches("Squat", "bench") && Lift.matches("Squat", ""))

// second argument: a real export; prints totals only
if CommandLine.arguments.count > 2 {
    let t = Date.now, real = try WorkoutCSV.parse(Data(contentsOf: URL(filePath: CommandLine.arguments[2])))
    let p = Lift.past(real)
    print(real.count, "workouts", real.flatMap(\.entries).flatMap(\.sets).count, "sets", p.count, "exercises in", Date.now.timeIntervalSince(t), "s")
    print("top:", Lift.ranked(p).prefix(8).joined(separator: ", "))
    print("pull:", Lift.pullDay(p).entries.map(\.exercise).joined(separator: ", "))
    let t2 = Date.now, bench = Lift.progress(Lift.ranked(p)[0], real)
    print("progress of top exercise:", bench.count, "sessions,", Lift.metrics(bench).map(\.rawValue), "in", Date.now.timeIntervalSince(t2), "s")
    print("not used yet:", Lift.others(p).count, "json kB:", try JSONEncoder().encode(real).count / 1000)
}
print("gym ok")
