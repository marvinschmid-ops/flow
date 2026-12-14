import SwiftUI
import UniformTypeIdentifiers

/// Me tab: link Jellyfin with a Quick Connect code, choose the music per mode.
struct MeView: View {
    @AppStorage("server") private var address = ""
    @State private var user = Jellyfin.account?.user
    @State private var code: String?
    @State private var message: String?
    @State private var login: Task<Void, Never>?
    @State private var sources: [Source] = []
    @State private var picks: [Mode: Source] = [:]
    private let modes: [Mode] = Mode.allCases
    @State private var importing = false
    @Bindable private var backup = Backup.shared
    @State private var imported: String?

    var body: some View {
        NavigationStack { form }
    }

    private var form: some View {
        Form {
            Section {
                if let user {
                    LabeledContent("Connected as", value: user)
                    Button("Disconnect", role: .destructive) { Jellyfin.logout(); self.user = nil; sources = []; message = nil }
                } else if let code {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(code).font(.system(size: 40, weight: .bold)).monospacedDigit().textSelection(.enabled)
                        Text("In Jellyfin, open your profile, then Quick Connect, and enter this code. Then come back here.")
                            .font(.footnote).foregroundStyle(Color.muted)
                    }
                    Button("Cancel") { login?.cancel(); self.code = nil }
                } else {
                    TextField("Server address", text: $address, prompt: Text("Server address").foregroundColor(.muted))
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Connect") { connect() }.disabled(address.isEmpty)
                }
            } header: { Text("Jellyfin").foregroundStyle(Color.muted) } footer: { if let message { Text(message).foregroundStyle(Color.alert) } }

            if user != nil {
                Section {
                    ForEach(modes, id: \.self) { m in
                        Picker(m.rawValue, selection: pick(m)) {
                            Text(m == .lift ? "None" : "Soft ambient").tag(Source?.none)
                            ForEach(options(m), id: \.self) { Text($0.name).tag(Source?.some($0)) }
                        }
                        .pickerStyle(.navigationLink)
                    }
                } header: { Text("Music").foregroundStyle(Color.muted) } footer: { Text("Shuffled. Soft ambient plays when the server can't be reached. With None for Lift, music from other apps keeps playing.").foregroundStyle(Color.muted) }
            }

            Section {
                LabeledContent("Workouts", value: "\(LiftLog.shared.workouts.count)")
                Button("Import workout CSV") { importing = true }
            } header: { Text("Training history").foregroundStyle(Color.muted) } footer: {
                Text(imported ?? "Reads a Hevy export. It stays on this phone and puts your exercises first. Importing the file again doesn't double anything.").foregroundStyle(Color.muted)
            }

            Section {
                TextField("Backup server", text: $backup.address, prompt: Text("Backup server").foregroundColor(.muted))
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Back up now") { Task { await backup.run() } }.disabled(backup.busy || LiftLog.shared.workouts.isEmpty)
                Button("Restore from server") { Task { await backup.restore() } }.disabled(backup.busy)
            } header: { Text("Backup").foregroundStyle(Color.muted) } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    if !backup.status.isEmpty { Text(backup.status).foregroundStyle(backup.failed ? Color.alert : Color.muted) }
                    Text("Runs by itself after every workout, import and routine change. Needs Tailscale. Restoring only adds what is missing here.").foregroundStyle(Color.muted)
                }
            }
        }
        .foregroundStyle(Color.ink, Color.muted)   // second one: values and chevrons
        .scrollContentBackground(.hidden).background(Color.ground)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.commaSeparatedText, .plainText]) { r in
            do {
                let url = try r.get(), scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                imported = "Imported \(try LiftLog.shared.importCSV(Data(contentsOf: url))) workouts."
            } catch { imported = error.localizedDescription }
        }
        .task(id: user) { await load() }
    }

    /// Keeps the saved choice selectable while the list loads or the server is away.
    private func options(_ m: Mode) -> [Source] {
        guard let p = picks[m], !sources.contains(p) else { return sources }
        return [p] + sources
    }

    private func pick(_ m: Mode) -> Binding<Source?> {
        Binding(get: { picks[m] }, set: { picks[m] = $0; Jellyfin.setSource($0, for: m) })
    }

    private func load() async {
        guard user != nil else { return }
        for m in modes { picks[m] = Jellyfin.source(m) }
        do { sources = try await Jellyfin.sources(); message = nil }
        catch { if !Task.isCancelled { message = error.localizedDescription } }
    }

    private func connect() {
        guard let server = Jellyfin.server(from: address) else { message = "Enter an https address."; return }
        message = nil
        login?.cancel()
        login = Task { @MainActor in
            do {
                let p = try await Jellyfin.begin(server)
                try Task.checkCancellation()
                code = p.code
                while true {
                    try await Task.sleep(for: .seconds(2))
                    // Connection drops while you approve the code in another app; only a server answer ends the wait.
                    do {
                        if let a = try await Jellyfin.poll(server, p) {
                            try Task.checkCancellation()
                            Jellyfin.account = a; code = nil; user = a.user
                            await backup.catchUp()
                            return
                        }
                    } catch is URLError {}
                }
            } catch is CancellationError {
            } catch let f as Jellyfin.Failure where f.status == 404 { code = nil; message = "The code expired. Connect again."
            } catch { code = nil; message = error.localizedDescription }
        }
    }
}
