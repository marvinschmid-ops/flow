import SwiftUI

/// Today: saved routines, then suggestions from the history.
struct RoutinesSection: View {
    /// Opens the workout screen.
    let open: () -> Void
    private let log = LiftLog.shared
    @State private var editing: Template?
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Caption("Routines")
                Spacer()
                Button("New", systemImage: "plus") { editing = Template(name: "", entries: []) }
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(Mode.lift.deep).frame(minHeight: 44)
            }
            ForEach(log.templates) { card($0, own: true) }
            ForEach(log.suggestions) { card($0, own: false) }
        }
        .sheet(item: $editing) { TemplateEditor(draft: $0) }
        .alert("A workout is still open", isPresented: $busy) {
            Button("Continue it", action: open)
            Button("Cancel", role: .cancel) {}
        } message: { Text("Finish it before you start another routine.") }
    }

    private func card(_ t: Template, own: Bool) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(t.name).font(.system(size: 17, weight: .bold))
                Text("\(t.entries.count) exercises · \(t.sets) sets · ~\(t.minutes) min\(own ? "" : " · suggested")").font(.system(size: 14)).foregroundStyle(Color.muted)
                Text(t.entries.map(\.exercise).joined(separator: ", ")).font(.system(size: 14)).foregroundStyle(Color.muted).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Menu {
                // A suggestion becomes an own routine once it is saved.
                Button(own ? "Edit" : "Edit and save", systemImage: "pencil") { editing = own ? t : Template(name: t.name, entries: t.entries) }
                if own { Button("Delete routine", systemImage: "trash", role: .destructive) { log.delete(t) } }
            } label: { Image(systemName: "ellipsis").frame(width: 36, height: 44) }
                .foregroundStyle(Color.muted).accessibilityLabel("Options for \(t.name)")
            RoundButton(icon: "play.fill", size: 48, fg: .white, bg: Mode.lift.deep, label: "Start \(t.name)") {
                if log.current != nil { busy = true } else { log.current = t.workout; open() }
            }
        }
        .padding(16).background(Color.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.line))
    }
}

struct TemplateEditor: View {
    @State var draft: Template
    @State private var adding = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Name", text: $draft.name, prompt: Text("Name, e.g. Push day").foregroundColor(.muted)) }
                Section {
                    ForEach($draft.entries) { $e in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(e.exercise).font(.system(size: 15, weight: .semibold))
                            Stepper("\(e.kinds.count) \(e.kinds.count == 1 ? "set" : "sets")", onIncrement: { if e.kinds.count < 20 { e.kinds.append(.normal) } },
                                    onDecrement: { if e.kinds.count > 1 { e.kinds.removeLast() } })
                            Picker("Rest", selection: $e.rest) { RestOptions(including: e.rest) }
                        }
                    }
                    .onDelete { draft.entries.remove(atOffsets: $0) }
                    .onMove { draft.entries.move(fromOffsets: $0, toOffset: $1) }
                    Button("Add exercise", systemImage: "plus") { adding = true }
                } header: { Text("Exercises").foregroundStyle(Color.muted) } footer: {
                    Text("Weights are not stored here. They always come from your last workout. Tap Edit to reorder.").foregroundStyle(Color.muted)
                }
            }
            .foregroundStyle(Color.ink, Color.muted)
            .navigationTitle("Routine").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { EditButton() }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { LiftLog.shared.save(draft); dismiss() }.disabled(!draft.isValid) }
            }
            .sheet(isPresented: $adding) { ExercisePicker { names in
                draft.entries += names.map { Template.Item(Lift.entry($0, LiftLog.shared.past)) }
            } }
        }
        .interactiveDismissDisabled()
    }
}

/// Rest times; keeps an unusual saved value selectable.
struct RestOptions: View {
    let including: Int
    var body: some View {
        Text("No rest").tag(0)
        ForEach(Set([30, 45, 60, 90, 120, 150, 180, 240, 300, including]).subtracting([0]).sorted(), id: \.self) { Text(clockText(Double($0))).tag($0) }
    }
}

/// Edit the combined session: blocks in any order.
struct SessionEditor: View {
    @State var draft: SessionPlan
    private let log = LiftLog.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Name", text: $draft.title, prompt: Text("Name").foregroundColor(.muted)) }
                Section {
                    ForEach($draft.blocks) { $b in
                        if b.mode == .lift {
                            Picker("Lift", selection: $b.template) {
                                ForEach(Lift.Focus.allCases, id: \.rawValue) { Text(log.template($0.rawValue).name).tag($0.rawValue) }
                                ForEach(own(b)) { Text($0.name).tag($0.id) }
                            }
                        } else {
                            Picker(b.mode.rawValue, selection: $b.minutes) {
                                ForEach(b.mode == .meditate ? [3, 5, 8, 10, 15, 20, 30] : [5, 8, 10, 14, 20, 30], id: \.self) { Text("\($0) min").tag($0) }
                            }
                        }
                    }
                    .onDelete { draft.blocks.remove(atOffsets: $0) }
                    .onMove { draft.blocks.move(fromOffsets: $0, toOffset: $1) }
                    Menu {
                        Button("Meditate", systemImage: Mode.meditate.icon) { draft.blocks.append(Block(mode: .meditate, minutes: 8)) }
                        Button("Stretch", systemImage: Mode.stretch.icon) { draft.blocks.append(Block(mode: .stretch, minutes: 14)) }
                        Button("Lift", systemImage: Mode.lift.icon) { draft.blocks.append(Block(mode: .lift, minutes: 0)) }
                    } label: { Label("Add block", systemImage: "plus") }
                } header: { Text("Blocks").foregroundStyle(Color.muted) } footer: {
                    Text("Tap Edit to reorder, or swipe a block to remove it.").foregroundStyle(Color.muted)
                }
            }
            .foregroundStyle(Color.ink, Color.muted)
            .navigationTitle("Edit session").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { EditButton() }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { log.plan = draft; dismiss() }
                        .disabled(draft.blocks.isEmpty || draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .interactiveDismissDisabled()
    }

    /// Push/pull/legs already stand for an own routine of that name. A block that points to exactly that one keeps it in the list.
    private func own(_ b: Block) -> [Template] {
        log.templates.filter { t in t.id == b.template || !Lift.Focus.allCases.contains { $0.title == t.name } }
    }
}
