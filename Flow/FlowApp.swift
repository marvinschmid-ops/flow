import SwiftUI

// Flow — Soft Dawn design system (see Claude artifact "Flow — Design (Stage 1)").
extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
    static let ground = Color(hex: 0xF6F3EE), card = Color.white, ink = Color(hex: 0x1E2430)
    // Contrast on ground/card/soft: muted 7+, edge 3+ (outline of input fields), alert 6+.
    static let muted = Color(hex: 0x474F5C), line = Color(hex: 0xE4DED5), edge = Color(hex: 0x7F8793), alert = Color(hex: 0x9A3B3B)
}

enum Mode: String, CaseIterable {
    case meditate = "Meditate", stretch = "Stretch", lift = "Lift"
    var tint: Color { [.meditate: Color(hex: 0xE6E1F5), .stretch: Color(hex: 0xFBE3D6), .lift: Color(hex: 0xD7EDE6)][self]! }
    var deep: Color { [.meditate: Color(hex: 0x4B3F8F), .stretch: Color(hex: 0x8F4420), .lift: Color(hex: 0x1F6B57)][self]! }
    var icon: String { [.meditate: "moon", .stretch: "water.waves", .lift: "dumbbell"][self]! }
}

@main
struct FlowApp: App {
    init() { UITabBar.appearance().unselectedItemTintColor = UIColor(Color.muted) }
    var body: some Scene {
        WindowGroup {
            TabView {
                TodayView().tabItem { Label("Today", systemImage: "sun.max") }
                Placeholder(title: "Library").tabItem { Label("Library", systemImage: "books.vertical") }
                LogView().tabItem { Label("Log", systemImage: "list.bullet") }
                MeView().tabItem { Label("Me", systemImage: "person") }
            }
            .tint(.ink)
        }
    }
}

struct TodayView: View {
    @State private var playing: Routine?
    @State private var session: Routine?
    @State private var gym = false
    private let log = LiftLog.shared
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Date.now, format: .dateTime.weekday(.wide).day().month()).font(.footnote).foregroundStyle(Color.muted)
                    Text(greeting).font(.system(size: 28, weight: .bold))
                }
                plan(.reset)
                VStack(alignment: .leading, spacing: 10) {
                    Caption("Quick start")
                    HStack(spacing: 10) {
                        ForEach(Mode.allCases, id: \.self) { m in
                            Button { start(m) } label: {
                                VStack(alignment: .leading) {
                                    Image(systemName: m.icon).font(.title3)
                                    Spacer()
                                    Text(m.rawValue).font(.system(size: 15, weight: .bold))
                                    if m == .lift, log.current != nil { Text("Continue").font(.caption) }
                                }
                                .foregroundStyle(m.deep).padding(14)
                                .frame(maxWidth: .infinity, minHeight: 104, alignment: .leading)
                                .background(m.tint, in: RoundedRectangle(cornerRadius: 20))
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
        .fullScreenCover(item: $playing) { PlayerView(routine: $0) }
        .fullScreenCover(item: $session) { SessionView(routine: $0) }
        .fullScreenCover(isPresented: $gym) { GymView() }
        .foregroundStyle(Color.ink)
        .background(Color.ground)
    }

    private func start(_ m: Mode) {
        switch m {
        case .meditate: playing = .calm
        case .stretch: playing = .evening
        case .lift:
            if log.current == nil { log.current = Workout(title: "Workout") }
            gym = true
        }
    }

    private func plan(_ r: Routine) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Caption("Today's plan"); Spacer(); Text("\(r.minutesWithPull) min").font(.system(size: 13)).foregroundStyle(Color.muted) }
            Text(r.title).font(.system(size: 22, weight: .bold))
            HStack(spacing: 6) {
                ForEach(r.blocks, id: \.lowerBound) { b in
                    let m = r.steps[b.lowerBound].mode
                    chip("\(m.rawValue) \(minutes(r.length(b)))", m)
                }
                if r.pull { chip("Pull \(Routine.pullMinutes)", .lift) }
            }
            Button { session = r } label: {
                Text("Start session").font(.system(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 52).foregroundStyle(.white).background(Color.ink, in: Capsule())
            }
        }
        .padding(20).background(Color.card, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.line))
    }

    private func chip(_ t: String, _ m: Mode) -> some View {
        Text(t).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(m.deep)
            .padding(10).frame(maxWidth: .infinity, alignment: .leading).background(m.tint, in: RoundedRectangle(cornerRadius: 14))
    }

    var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "Good morning"
        case 12..<18: "Good afternoon"
        default: "Good evening"
        }
    }
}

struct Caption: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text.uppercased()).font(.system(size: 13, weight: .semibold)).kerning(1).foregroundStyle(Color.muted)
    }
}

struct Placeholder: View {
    let title: String
    var body: some View {
        Text(title).font(.title2.bold()).foregroundStyle(Color.muted)
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.ground)
    }
}
