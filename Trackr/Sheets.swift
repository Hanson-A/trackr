import SwiftUI

/// The frame every add and edit screen uses.
struct SheetFrame<Content: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    var title: String
    var saveLabel: String
    var canSave: Bool
    var save: () -> Void
    var delete: (() -> Void)?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Icon("close", size: 20).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                Spacer()
                Text(title).font(.headline)
                Spacer()
                if let delete {
                    Button {
                        delete()
                        dismiss()
                    } label: {
                        Icon("trash", size: 22).frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delete")
                } else {
                    Color.clear.frame(width: 44, height: 44)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    content
                    Button(saveLabel) {
                        save()
                        dismiss()
                    }
                    .buttonStyle(FlatButton())
                    .disabled(!canSave)
                    .opacity(canSave ? 1 : 0.4)
                }
                .padding(24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(theme.background.ignoresSafeArea())
    }
}

private func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

// MARK: Add

struct AddSheet: View {
    enum Kind: String, CaseIterable, Identifiable {
        case task, routine, food, medicine, workout
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .task: return "today"
            case .routine: return "repeat"
            case .food: return "apple"
            case .medicine: return "pill"
            case .workout: return "dumbbell"
            }
        }
    }
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State private var kind = Kind.task

    private var kinds: [Kind] {
        Kind.allCases.filter {
            switch $0 {
            case .food: return store.settings.showNutrition
            case .medicine: return store.settings.showMedicine
            case .workout: return store.settings.showWorkouts
            default: return true
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(kinds) { item in choice(item) }
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            form.id(kind)
        }
        .background(theme.background.ignoresSafeArea())
    }

    private func choice(_ item: Kind) -> some View {
        let on = item == kind
        return Button { kind = item } label: {
            VStack(spacing: 8) {
                Icon(item.icon, size: 26)
                Text(item.rawValue.capitalized).font(.footnote).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(on ? theme.onAction : theme.ink)
            .frame(maxWidth: .infinity, minHeight: 74)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 20).fill(theme.action)
                    RoundedRectangle(cornerRadius: 20).strokeBorder(theme.actionOutline, lineWidth: outlineWidth)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private var form: some View {
        switch kind {
        case .task: ItemSheet(item: PlanItem(day: store.today))
        case .routine: ItemSheet(item: PlanItem(isRoutine: true, weekdays: Set(1...7)))
        case .food: FoodSheet(entry: FoodEntry(day: store.today))
        case .medicine: MedicineSheet(medicine: Medicine())
        case .workout: RoutineSheet(routine: WorkoutRoutine())
        }
    }
}

/// Opens the right form for a line on the Today screen.
struct EditSheet: View {
    @EnvironmentObject private var store: Store
    var row: DayRow
    var body: some View {
        switch row.source {
        case .item(let id):
            if let item = store.data.items.first(where: { $0.id == id }) { ItemSheet(item: item) }
        case .medicine(let id):
            if let medicine = store.data.medicines.first(where: { $0.id == id }) { MedicineSheet(medicine: medicine) }
        case .workout(let id):
            if let routine = store.data.routines.first(where: { $0.id == id }) { RoutineSheet(routine: routine) }
        }
    }
}

// MARK: Forms

struct ItemSheet: View {
    @EnvironmentObject private var store: Store
    @State var item: PlanItem

    private var exists: Bool { store.data.items.contains { $0.id == item.id } }
    private var kind: String { item.isRoutine ? "routine" : "task" }
    private var day: Binding<Date> {
        Binding(get: { Day.date(fromKey: item.day) ?? Date() }, set: { item.day = Day.key($0) })
    }

    var body: some View {
        SheetFrame(title: (exists ? "Edit " : "New ") + kind, saveLabel: exists ? "Save" : "Add \(kind)",
                   canSave: !trimmed(item.title).isEmpty && !(item.isRoutine && item.weekdays.isEmpty),
                   save: save, delete: exists ? { store.data.items.removeAll { $0.id == item.id } } : nil) {
            Field(title: "Name", prompt: item.isRoutine ? "Water the plants" : "Finish the lab report", text: $item.title)
            Field(title: "Note (optional)", prompt: "Bring the textbook", text: $item.note)
            if item.isRoutine {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Repeat on").font(.headline)
                    WeekdayPicker(days: $item.weekdays)
                }
            } else {
                DatePicker("Day", selection: day, displayedComponents: .date).font(.headline)
            }
            TimeRow(minutes: $item.minutes)
            if item.minutes != nil { Toggle("Remind me", isOn: $item.remind).font(.headline) }
        }
    }

    private func save() {
        item.title = trimmed(item.title)
        item.note = trimmed(item.note)
        if item.minutes == nil { item.remind = false }
        if let i = store.data.items.firstIndex(where: { $0.id == item.id }) {
            store.data.items[i] = item
        } else {
            store.data.items.append(item)
        }
        if item.remind { Task { _ = await Reminders.ask(); await Reminders.refresh(store.data) } }
    }
}

struct MedicineSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State var medicine: Medicine

    private var exists: Bool { store.data.medicines.contains { $0.id == medicine.id } }

    private func time(_ index: Int) -> Binding<Date> {
        Binding(get: { Day.date(minutes: index < medicine.times.count ? medicine.times[index] : 480) },
                set: { if index < medicine.times.count { medicine.times[index] = Day.minutes($0) } })
    }

    var body: some View {
        SheetFrame(title: exists ? "Edit medicine" : "New medicine", saveLabel: exists ? "Save" : "Add medicine",
                   canSave: !trimmed(medicine.name).isEmpty,
                   save: save, delete: exists ? { store.data.medicines.removeAll { $0.id == medicine.id } } : nil) {
            Field(title: "Name", prompt: "Medicine name", text: $medicine.name)
            Field(title: "Dose", prompt: "1 capsule", text: $medicine.dose)
            VStack(alignment: .leading, spacing: 12) {
                Text("Every day at").font(.headline)
                ForEach(medicine.times.indices, id: \.self) { i in
                    HStack {
                        DatePicker("Time \(i + 1)", selection: time(i), displayedComponents: .hourAndMinute)
                        if medicine.times.count > 1 {
                            Button { medicine.times.remove(at: i) } label: {
                                Icon("close", size: 16).frame(width: 44, height: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove time \(i + 1)")
                        }
                    }
                }
                if medicine.times.count < 6 {
                    Button("Add a time") { medicine.times.append(min(23 * 60, (medicine.times.last ?? 480) + 240)) }
                        .buttonStyle(FlatButton(quiet: true, height: 44))
                }
            }
            Toggle("Remind me", isOn: $medicine.remind).font(.headline)
            Text("Reminders stop if the app's weekly signing lapses, so keep a backup in Apple's Health app.")
                .font(.footnote).foregroundStyle(theme.secondary)
        }
    }

    private func save() {
        medicine.name = trimmed(medicine.name)
        medicine.dose = trimmed(medicine.dose)
        medicine.times = Array(Set(medicine.times)).sorted()
        if let i = store.data.medicines.firstIndex(where: { $0.id == medicine.id }) {
            store.data.medicines[i] = medicine
        } else {
            store.data.medicines.append(medicine)
        }
        if medicine.remind { Task { _ = await Reminders.ask(); await Reminders.refresh(store.data) } }
    }
}

struct FoodSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State var entry: FoodEntry

    private var exists: Bool { store.data.foods.contains { $0.id == entry.id } }

    /// The last few different foods, for logging the same thing again.
    private var recent: [FoodEntry] {
        var seen = Set<String>()
        return store.data.foods.reversed().filter { seen.insert($0.name.lowercased()).inserted }.prefix(5).map { $0 }
    }

    var body: some View {
        SheetFrame(title: exists ? "Edit food" : "Log food", saveLabel: exists ? "Save" : "Add food",
                   canSave: !trimmed(entry.name).isEmpty,
                   save: save, delete: exists ? { store.data.foods.removeAll { $0.id == entry.id } } : nil) {
            HStack(spacing: 4) {
                ForEach(FoodKind.allCases) { kind in choice(kind) }
            }
            Field(title: "What did you have?", prompt: "Chicken wrap", text: $entry.name)
            VStack(spacing: 0) {
                NumberRow(title: "Calories", value: $entry.calories)
                Line()
                NumberRow(title: "Protein", unit: "g", value: $entry.protein)
                Line()
                NumberRow(title: "Carbs", unit: "g", value: $entry.carbs)
                Line()
                NumberRow(title: "Fat", unit: "g", value: $entry.fat)
            }
            if !exists && !recent.isEmpty { again }
        }
    }

    private var again: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Recent").font(.headline)
            ForEach(recent) { old in
                Button {
                    var copy = old
                    copy.id = entry.id
                    copy.day = entry.day
                    entry = copy
                } label: {
                    HStack {
                        Text(old.name)
                        Spacer()
                        Text("\(old.calories) Cals").foregroundStyle(theme.secondary)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func choice(_ kind: FoodKind) -> some View {
        let on = entry.kind == kind
        return Button { entry.kind = kind } label: {
            VStack(spacing: 6) {
                Icon(kind.icon, size: 36)
                Text(kind.label).font(.footnote)
            }
            .foregroundStyle(on ? theme.onHighlight : theme.ink)
            .frame(maxWidth: .infinity, minHeight: 78)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 20).fill(theme.highlight)
                    RoundedRectangle(cornerRadius: 20).strokeBorder(theme.outline, lineWidth: outlineWidth)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func save() {
        entry.name = trimmed(entry.name)
        if let i = store.data.foods.firstIndex(where: { $0.id == entry.id }) {
            store.data.foods[i] = entry
        } else {
            store.data.foods.append(entry)
        }
    }
}

struct RoutineSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.theme) private var theme
    @State var routine: WorkoutRoutine
    @State private var choosing = false

    private var exists: Bool { store.data.routines.contains { $0.id == routine.id } }

    var body: some View {
        SheetFrame(title: exists ? "Edit routine" : "New routine", saveLabel: exists ? "Save" : "Add routine",
                   canSave: !trimmed(routine.name).isEmpty,
                   save: save, delete: exists ? { store.data.routines.removeAll { $0.id == routine.id } } : nil) {
            Field(title: "Name", prompt: "Push day", text: $routine.name)
            VStack(alignment: .leading, spacing: 8) {
                Text("Exercises").font(.headline)
                ForEach($routine.exercises) { $exercise in
                    line($exercise)
                    Line()
                }
                Button { choosing = true } label: {
                    Label { Text("Add exercise") } icon: { Icon("plus", size: 18) }
                }
                .buttonStyle(FlatButton(quiet: true, height: 48))
                .padding(.top, 4)
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("Show on Today (optional)").font(.headline)
                WeekdayPicker(days: $routine.weekdays)
            }
            if !routine.weekdays.isEmpty { TimeRow(minutes: $routine.minutes) }
        }
        .animation(.spring(duration: 0.4, bounce: 0.25), value: routine.exercises.map(\.id))
        .sheet(isPresented: $choosing) {
            LibrarySheet { names in routine.exercises += names.map { Exercise(name: $0) } }.styled(store)
        }
    }

    private func line(_ exercise: Binding<Exercise>) -> some View {
        let item = exercise.wrappedValue
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                ExerciseThumb(name: item.name)
                Text(item.name).font(.headline)
                Spacer(minLength: 0)
                Menu {
                    Button("Move up") { move(item.id, -1) }.disabled(item.id == routine.exercises.first?.id)
                    Button("Move down") { move(item.id, 1) }.disabled(item.id == routine.exercises.last?.id)
                    Button("Remove", role: .destructive) { routine.exercises.removeAll { $0.id == item.id } }
                } label: {
                    Icon("dots", size: 20).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Options for \(item.name)")
            }
            HStack {
                RestMenu(rest: item.rest ?? store.settings.restSeconds) { exercise.wrappedValue.rest = $0 }
                Spacer()
                Stepper(item.sets == 1 ? "1 set" : "\(item.sets) sets", value: exercise.sets, in: 1...12)
                    .font(.subheadline.weight(.medium))
                    .fixedSize()
            }
        }
        .padding(.vertical, 6)
    }

    private func move(_ id: UUID, _ by: Int) {
        guard let i = routine.exercises.firstIndex(where: { $0.id == id }),
              routine.exercises.indices.contains(i + by) else { return }
        routine.exercises.swapAt(i, i + by)
    }

    private func save() {
        routine.name = trimmed(routine.name)
        routine.exercises.removeAll { trimmed($0.name).isEmpty }
        if let i = store.data.routines.firstIndex(where: { $0.id == routine.id }) {
            store.data.routines[i] = routine
        } else {
            store.data.routines.append(routine)
        }
    }
}
